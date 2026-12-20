extends Curve3D

## A crossing is chosen in screen fractions, independently of the current window.
## Keep the same choices through resizes and only rebake the camera-space curve.
enum Passage { THROUGH, DIVE, EMERGE, PEEK, ROLL }
const FOCAL := 610.0
const MARGIN := 310.0
const HIDDEN_LENGTH := 540.0
const MEMORY := 3
var passage := Passage.THROUGH
var recent: Array[Vector4] = []
var entry := Vector2.ZERO
var exit_point := Vector2.ZERO
var bend_a := Vector2.ZERO
var bend_b := Vector2.ZERO
var zoom := Vector4.ONE
var entry_distance := 0.0
var exit_distance := 0.0


func _init() -> void:
	bake_interval = 5.0
	up_vector_enabled = false
	pass


static func rim(rng: RandomNumberGenerator) -> Vector2:
	var along := rng.randf_range(0.06, 0.94)
	match rng.randi_range(0, 3):
		0: return Vector2(0.0, along)
		1: return Vector2(1.0, along)
		2: return Vector2(along, 0.0)
		_: return Vector2(along, 1.0)


static func cloud(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(rng.randf_range(0.21, 0.79), rng.randf_range(0.20, 0.80))


func is_glimpse() -> bool:
	return passage == Passage.PEEK or passage == Passage.ROLL


## Coordinates along an edge stay clear of both corners, so only the
## component on the boundary rounds to a nonzero value.
static func outward(edge: Vector2) -> Vector2:
	return (edge - Vector2(0.5, 0.5)).round()


func allows(start: Vector2, finish: Vector2) -> bool:
	var span := start.distance_to(finish)
	if passage == Passage.THROUGH:
		if span < 0.92 or absf(start.x - finish.x) < 0.36:
			return false
	else:
		# Keep a visible stretch of sky on either side of a disappearance.
		if span < 0.48 or span > 0.82 or absf(start.x - finish.x) < 0.31:
			return false
		if passage == Passage.EMERGE and start.distance_to(exit_point) < 0.34:
			return false
	if recent.is_empty():
		return true
	var last := recent[-1]
	var previous_start := Vector2(last.x, last.y)
	var previous_end := Vector2(last.z, last.w)
	if previous_start.distance_to(start) < 0.25 or previous_end.distance_to(finish) < 0.20:
		return false
	if outward(start) == outward(previous_start) and outward(finish) == outward(previous_end):
		return false
	# Two passes can look alike even with one in between, or in reverse.
	var forward := Vector4(start.x, start.y, finish.x, finish.y)
	var reverse := Vector4(finish.x, finish.y, start.x, start.y)
	for crossing in recent:
		if crossing.distance_to(forward) < 0.36 or crossing.distance_to(reverse) < 0.24:
			return false
	return true


## Draw both ends together so a corner cannot force a short hop. Leave enough
## lateral travel to keep the dragon in profile even in a near-vertical dive.
func choose(rng: RandomNumberGenerator, kind: Passage) -> void:
	passage = kind
	if is_glimpse():
		# A single bank, with no projected crossing or change to route memory.
		# Leave room on both sides of the arch even in a portrait window.
		var margin := 0.32 if passage == Passage.ROLL else 0.24
		entry = exit_point
		while entry.distance_to(exit_point) < 0.24:
			entry = Vector2(rng.randf_range(margin, 1.0 - margin), rng.randf_range(0.29, 0.74))
		exit_point = entry
		return
	var start := Vector2.ZERO
	var finish := Vector2.ZERO
	while not allows(start, finish):
		start = cloud(rng) if passage == Passage.EMERGE else rim(rng)
		finish = cloud(rng) if passage == Passage.DIVE else rim(rng)
	entry = start
	exit_point = finish
	recent.append(Vector4(start.x, start.y, finish.x, finish.y))
	if recent.size() > MEMORY:
		recent.pop_front()

	# Vary the height of the whole arc independently of the undulation along it.
	bend_a = entry.lerp(exit_point, rng.randf_range(0.24, 0.40))
	bend_b = entry.lerp(exit_point, rng.randf_range(0.60, 0.76))
	var level := rng.randf_range(0.33, 0.67)
	var swing := rng.randf_range(-0.24, 0.24)
	# A diagonal with both bends on the chord would leave the spine rigid.
	if absf(level + swing - bend_a.y) < 0.13 and absf(level - swing - bend_b.y) < 0.13:
		swing += 0.20 if swing < 0.0 else -0.20
	bend_a.y = lerpf(bend_a.y, level + swing, 0.80)
	bend_b.y = lerpf(bend_b.y, level - swing, 0.80)
	# Surface near the viewer at either bend. The other may sink into the fog.
	var near_scale := rng.randf_range(1.11, 1.34)
	var far_scale := rng.randf_range(0.78, 1.08)
	zoom.x = rng.randf_range(0.76, 1.05)
	zoom.w = rng.randf_range(0.74, 1.03)
	var emerge_early := passage == Passage.DIVE or (passage == Passage.THROUGH and rng.randf() < 0.5)
	zoom.y = near_scale if emerge_early else far_scale
	zoom.z = far_scale if emerge_early else near_scale
	if passage == Passage.DIVE:
		zoom.z = rng.randf_range(1.03, 1.19)
		zoom.w = 0.88
	elif passage == Passage.EMERGE:
		zoom.x = 0.90
		zoom.y = rng.randf_range(1.05, 1.22)
	pass


## Extend beyond the chosen edge, with room for the pearl and antlers even
## when the path approaches at a shallow angle on an ultrawide screen.
static func outside(edge: Vector2, inward: Vector2) -> Vector2:
	var normal := outward(edge)
	var direction := normal - inward.normalized()
	return direction * (MARGIN / direction.dot(normal))


func project(span: Vector2) -> void:
	var a := (entry - Vector2(0.5, 0.5)) * span
	var b := (bend_a - Vector2(0.5, 0.5)) * span
	var c := (bend_b - Vector2(0.5, 0.5)) * span
	var d := (exit_point - Vector2(0.5, 0.5)) * span
	# In a narrow window a crest can turn into a hairpin. Ease both bends
	# towards the chord as lateral room runs out, keeping the chosen edges.
	var room := minf(1.0, absf(d.x - a.x) / span.y)
	b.y = lerpf(remap(b.x, a.x, d.x, a.y, d.y), b.y, room)
	c.y = lerpf(remap(c.x, a.x, d.x, a.y, d.y), c.y, room)
	# A shallow crossing could now hug the top or bottom of a tall window.
	# Shift both bends together, preserving their relative height.
	var mid := (b.y + c.y) * 0.5
	var lift := clampf(mid, -0.26 * span.y, 0.26 * span.y) - mid
	b.y += lift
	c.y += lift
	# Behind the bank keep depth constant. Otherwise perspective can shorten
	# this hidden run and expose the pearl before the cloud has gathered.
	var emerging := passage == Passage.EMERGE
	var diving := passage == Passage.DIVE
	var lead := (a - b).normalized() * HIDDEN_LENGTH * zoom.x if emerging else outside(entry, b - a)
	var trail := (d - c).normalized() * HIDDEN_LENGTH * zoom.w if diving else outside(exit_point, c - d)
	var points := PackedVector2Array([a + lead, a, b, c, d, d + trail])
	var scales := PackedFloat32Array([zoom.x if emerging else 0.72, zoom.x, zoom.y, zoom.z, zoom.w, zoom.w if diving else 0.72])
	clear_points()
	for i in points.size():
		var p := points[i]
		var left := points[maxi(i - 1, 0)]
		var right := points[mini(i + 1, points.size() - 1)]
		# Shape the tangents in the image plane. Depth changes then cannot
		# pull a bend backwards or reverse the side on which the belly lies.
		var tangent := (right - left) / 6.0
		if (emerging and i == 1) or (diving and i == 4):
			# Keep the hidden segment straight, with its precise arc length,
			# even when a very tall window greatly stretches its neighbour.
			tangent = (right - left).normalized() * minf(p.distance_to(left), p.distance_to(right)) / 3.0
		elif i > 0 and i < points.size() - 1:
			var limit := 0.48 * minf(absf(p.x - left.x), absf(p.x - right.x))
			tangent.x = clampf(tangent.x, -limit, limit)
		var handle := Vector3(tangent.x, tangent.y, 0.0) / scales[i]
		add_point(Vector3(p.x, p.y, FOCAL) / scales[i], -handle, handle)
	entry_distance = get_closest_offset(get_point_position(1))
	exit_distance = get_closest_offset(get_point_position(4))
	pass


## Extend the ends into the wings. Clamping here would collect the trailing
## joints into a bright knot as the head enters or leaves the screen.
func sample_track(offset: float) -> Vector3:
	var length := get_baked_length()
	if offset >= 0.0 and offset <= length:
		return sample_baked(offset, true)
	var end := clampf(offset, 0.0, length)
	var origin := sample_baked(end)
	var neighbor := sample_baked(end + (6.0 if offset < 0.0 else -6.0))
	var tangent := origin - neighbor
	tangent.z = 0.0
	return origin + tangent.normalized() * absf(offset - end)
