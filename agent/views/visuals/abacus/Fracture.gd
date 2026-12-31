extends RefCounted

## A sheet of glass in units of the shorter image dimension, Y down.
## Every segment has a single birth line and two half-edges. Cutting it
## again preserves that line on both halves, down to the last splinter.
const WELD := 0.000004
const BINS := 16
const SPOKES := 35
const REBOUND := 0.14

class Seam extends RefCounted:
	var a: int
	var b: int
	var start: float
	var finish: float
	var power: float

	func _init(first: int, last: int, t: float, end: float, weight: float) -> void:
		a = first
		b = last
		start = t
		finish = end
		power = weight
		pass

	func vertex(reverse: bool) -> int:
		return b if reverse else a


var field := Vector2.ONE
var points := PackedVector2Array()
var seams: Array[Seam] = []
var pieces: Array[PackedInt32Array] = []
var bins: Array[Array] = []
var random := RandomNumberGenerator.new()


func pin(p: Vector2) -> int:
	points.append(p)
	return points.size() - 1


func bin_at(p: Vector2) -> Vector2i:
	var uv := Vector2(0.5, 0.5) + p / field
	return Vector2i(uv * BINS).clamp(Vector2i.ZERO, Vector2i.ONE * (BINS - 1))


func join(a: int, b: int, start: float, finish: float, weight: float) -> void:
	var seam := Seam.new(a, b, start, finish, weight)
	seams.append(seam)
	var low := bin_at(points[a].min(points[b]))
	var high := bin_at(points[a].max(points[b]))
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			bins[x + y * BINS].append(seam)
	pass


func split(edge: Seam, fraction: float) -> int:
	var a := points[edge.a]
	var b := points[edge.b]
	var limit := WELD / maxf(WELD, a.distance_to(b))
	if fraction < limit:
		return edge.a
	if fraction > 1.0 - limit:
		return edge.b
	var index := pin(a.lerp(b, fraction))
	var arrival := lerpf(edge.start, edge.finish, fraction)
	join(index, edge.b, arrival, edge.finish, edge.power)
	edge.b = index
	edge.finish = arrival
	return index


## A running crack kinks, forks and terminates at the first older cut.
## Checking only the swept bins keeps tiny secondary forks inexpensive.
func run(origin: int, angle: float, t: float, weight: float) -> void:
	var at := origin
	var bearing := angle
	var scale := clampf(absf(weight), 0.28, 1.0)
	var step_time := random.randf_range(0.267, 0.468) / (field.length() * (0.65 + 0.35 * scale))
	var stride := clampf(field.length() * 0.48, 0.92, 1.65)
	while true:
		var p := points[at]
		var delta := Vector2.from_angle(bearing) * stride * random.randf_range(0.044, 0.132) * (0.35 + 0.65 * scale)
		var q := p + delta
		var low := bin_at(p.min(q))
		var high := bin_at(p.max(q))
		var hit: Seam
		var nearest := 1.0
		var fraction := 0.0
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				for edge: Seam in bins[x + y * BINS]:
					if edge.a == at or edge.b == at:
						continue
					var a := points[edge.a]
					var v := points[edge.b] - a
					var det := delta.cross(v)
					if absf(det) < 1e-11:
						continue
					var along := (a - p).cross(v) / det
					if along <= 0.0 or along > nearest:
						continue
					var with_edge := (a - p).cross(delta) / det
					if with_edge < -0.000001 or with_edge > 1.000001:
						continue
					nearest = along
					fraction = with_edge
					hit = edge
		if hit == null and (absf(q.x) > field.x * 0.5 or absf(q.y) > field.y * 0.5):
			return
		var count := points.size()
		var next := split(hit, fraction) if hit != null else pin(q)
		if next < count:
			var cell := bin_at(p)
			for edge: Seam in bins[cell.x + cell.y * BINS]:
				if (edge.a == at and edge.b == next) or (edge.b == at and edge.a == next):
					return
		var stop := t + step_time * p.distance_to(points[next])
		if at != next:
			join(at, next, t, stop, weight)
		if hit != null:
			return
		t = stop
		at = next
		bearing = angle + random.randf_range(-0.244, 0.244)
	pass


func branch(edge: Seam, weight: float, cross_cut: bool) -> void:
	var direction := points[edge.b] - points[edge.a]
	if direction.length_squared() < 0.00004:
		return
	var at := split(edge, random.randf_range(0.21, 0.79))
	var bank := 1.0 if random.randf() < 0.5 else -1.0
	var angle := random.randf_range(0.38, 1.37) * bank
	var start := edge.finish + random.randf_range(0.003, 0.038)
	# Reflections from the perimeter are revealed only by the wave.
	var side := signf(edge.power) if edge.power != 0.0 else bank
	var power := side * (REBOUND if absf(edge.power) <= REBOUND else weight)
	run(at, direction.angle() + angle, start, power)
	if cross_cut:
		run(at, direction.angle() - 1.456 * bank, start, power)
	pass


## Circulate around each junction. The directed edge with the smallest
## clockwise gap from the incoming ray belongs to the same pane.
func trace_faces() -> void:
	var exits: Array[Array] = []
	exits.resize(points.size())
	for i in range(seams.size()):
		var edge := seams[i]
		exits[edge.a].append(2 * i)
		exits[edge.b].append(2 * i + 1)
	var next := PackedInt32Array()
	next.resize(2 * seams.size())
	for directions: Array in exits:
		for incoming: int in directions:
			var ray := vector(incoming)
			var closest := TAU + 0.01
			for leaving: int in directions:
				if incoming == leaving:
					continue
				var turn := fposmod(vector(leaving).angle_to(ray), TAU)
				if turn < closest:
					closest = turn
					next[incoming ^ 1] = leaving
	for start in range(next.size()):
		if next[start] < 0:
			continue
		var face := PackedInt32Array()
		var area := 0.0
		var origin := point(start)
		var step := start
		while next[step] >= 0:
			face.append(step)
			var after := next[step]
			area += (point(step) - origin).cross(point(after) - origin)
			next[step] = -1
			step = after
		if area > 0.0 and step == start:
			pieces.append(face)
	pass


func point(step: int) -> Vector2:
	var seam := seams[step >> 1]
	return points[seam.vertex(bool(step & 1))]


func vector(step: int) -> Vector2:
	return point(step ^ 1) - point(step)


func polygon(face: PackedInt32Array) -> PackedVector2Array:
	var vertices := PackedVector2Array()
	for step in face:
		vertices.append(point(step))
	return vertices


## The ear test uses an absolute tolerance. Work in subpixel units so
## even a three-way fork near the hub triangulates consistently.
static func triangulate(vertices: PackedVector2Array) -> PackedInt32Array:
	if vertices.size() == 3:
		return PackedInt32Array([0, 1, 2])
	var projection := Transform2D(0.0, -vertices[0]).scaled(Vector2.ONE * 8192.0)
	return Geometry2D.triangulate_polygon(projection * vertices)


func cut(bounds: Vector2, polarity: float) -> void:
	field = bounds / minf(bounds.x, bounds.y)
	random.seed = 18819 if polarity > 0.0 else 53077
	bins.resize(BINS * BINS)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		pin(corner * field * 0.5)
	for i in range(4):
		join(i, (i + 1) % 4, 0.0, 0.0, 0.0)
	# Let every primary split start on the optical axis. Lay out the
	# long fractures before cutting shorter, offset forks between them.
	var hub := pin(Vector2.ZERO)
	for i in range(SPOKES):
		var angle := TAU * (i + random.randf_range(-0.34, 0.34)) / SPOKES
		# The first few stress lines catch the light. The rest open as
		# the wavefront arrives, leaving the eclipse visible underneath.
		var strength := random.randf_range(0.59, 0.97) if i % 2 == 0 else REBOUND
		var weight := strength * polarity * signf(cos(angle))
		run(hub, angle, random.randf_range(0.0, 0.035), weight)
	var spokes := seams.size()
	for i in range(4, spokes):
		var edge := seams[i]
		var span := points[edge.a].distance_to(points[edge.b])
		if random.randf() < 8.51 * span:
			branch(edge, random.randf_range(0.44, 0.79), random.randf() < 0.17)
	var forks := seams.size()
	for i in range(4, forks):
		var edge := seams[i]
		var span := points[edge.a].distance_to(points[edge.b])
		if random.randf() < 3.73 * span:
			branch(edge, random.randf_range(0.21, 0.47), false)
	var rim := seams.size()
	for i in range(4, rim):
		var edge := seams[i]
		var span := points[edge.a].distance_to(points[edge.b])
		if random.randf() < span * 4.83:
			branch(edge, REBOUND, false)
	bins.clear()
	trace_faces()
	pass
