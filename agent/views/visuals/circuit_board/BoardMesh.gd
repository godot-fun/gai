extends RefCounted

## Batch the whole board into a handful of indexed meshes. All dimensions are
## board units, with the routing plane in XZ and the component height along Y.
enum Finish { RESIN, METAL, LED, MASK, DIE, SHADOW, COIL, GRILLE, VIA, DIFFUSER, HALO, BLADE, CONTACT }

const BLACK := Color("101827")
const NAVY := Color("1d3049")
const STEEL := Color("91adc4")
const GOLD := Color("efac56")
const BRONZE := Color("ba692c")
const ICE := Color("bcf6ff")
const WHITE := Color.WHITE

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uv := PackedVector2Array()
var track_uv := PackedVector2Array()
var indices := PackedInt32Array()
var contacts := PackedVector3Array()


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	if not track_uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = track_uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func xyz(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


func point(p: Vector3, n: Vector3, color: Color, data: Vector2) -> void:
	vertices.append(p)
	normals.append(n)
	colors.append(color)
	uv.append(data)
	pass


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color, data: Vector2) -> void:
	var i := vertices.size()
	point(a, normal, color, data)
	point(b, normal, color, data)
	point(c, normal, color, data)
	point(d, normal, color, data)
	indices.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))
	pass


func outline(center: Vector2, size: Vector2, cut: float, angle: float) -> PackedVector2Array:
	var x := size.x * 0.5
	var z := size.y * 0.5
	var poly := PackedVector2Array()
	for sign_x: float in [1.0, -1.0]:
		poly.append(center + Vector2(x, -z + cut).rotated(angle) * sign_x)
		poly.append(center + Vector2(x, z - cut).rotated(angle) * sign_x)
		if cut > 0:
			poly.append(center + Vector2(x - cut, z).rotated(angle) * sign_x)
			poly.append(center + Vector2(-x + cut, z).rotated(angle) * sign_x)
	return poly


func solid(poly: PackedVector2Array, bottom: float, height: float, color: Color, finish: Finish, bevel: float = 0.0, lid: bool = true) -> void:
	var top := bottom + height
	var data := Vector2(finish, 0)
	var cap := poly.duplicate()
	for j in poly.size():
		var a := poly[j]
		var b := poly[(j + 1) % poly.size()]
		var n := (b - a).orthogonal().normalized()
		if bevel > 0:
			var before := (a - poly[j - 1]).orthogonal().normalized()
			cap[j] -= (before + n) * bevel / (1.0 + before.dot(n))
		quad(xyz(a, bottom), xyz(b, bottom), xyz(b, top - bevel), xyz(a, top - bevel), xyz(n, 0), color, data)
	if bevel > 0:
		for j in poly.size():
			var k := (j + 1) % poly.size()
			var normal := xyz((poly[k] - poly[j]).orthogonal().normalized(), 1).normalized()
			quad(xyz(poly[j], top - bevel), xyz(poly[k], top - bevel), xyz(cap[k], top), xyz(cap[j], top), normal, color, data)
	if not lid:
		return
	var start := vertices.size()
	for p in cap:
		point(xyz(p, top), Vector3.UP, color, data)
	for j in range(1, cap.size() - 1):
		indices.append_array(PackedInt32Array([start, start + j, start + j + 1]))
	pass


func box(center: Vector2, size: Vector2, y: float, h: float, color: Color, finish: Finish = Finish.RESIN, angle: float = 0, cut: float = 0, bevel: float = 0) -> void:
	solid(outline(center, size, cut, angle), y, h, color, finish, bevel)
	pass


func cylinder(center: Vector2, radius: float, y: float, h: float, color: Color, finish: Finish, segments: int = 20, bevel: float = 0) -> void:
	var poly := PackedVector2Array()
	for i in segments:
		poly.append(center + Vector2.from_angle(i * TAU / segments) * radius)
	solid(poly, y, h, color, finish, bevel)
	pass


func ring(center: Vector2, radius: float, width: float, y: float, color: Color, finish: Finish, segments: int = 48) -> void:
	for i in segments:
		var a := Vector2.from_angle(i * TAU / segments)
		var b := Vector2.from_angle((i + 1) * TAU / segments)
		quad(xyz(center + a * radius, y), xyz(center + b * radius, y), xyz(center + b * (radius - width), y), xyz(center + a * (radius - width), y), Vector3.UP, color, Vector2(finish, 0))
	pass


## Raised copper ribbon. A shared miter at each elbow keeps both edges and
## the interpolated signal travel distance continuous around the bend.
func track(route: CircuitBoard.Route, lane: int, width: float, height: float, tint: Color) -> void:
	var points := route.points
	for j in points.size():
		var axis := (points[mini(j + 1, points.size() - 1)] - points[maxi(0, j - 1)]).normalized()
		var direction := axis
		if j > 0 and j + 1 < points.size():
			direction = (points[j + 1] - points[j]).normalized()
			axis = (direction + (points[j] - points[j - 1]).normalized()).normalized()
		var offset := axis.orthogonal() * (0.5 * width / axis.dot(direction))
		var data := Vector2(route.distances[j], lane)
		var index := vertices.size()
		track_uv.append_array(PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]))
		point(xyz(points[j] + offset, height), Vector3.UP, tint, data)
		point(xyz(points[j] - offset, height), Vector3.UP, tint, data)
		point(xyz(points[j] + offset, 0), Vector3.UP, tint.darkened(0.65), data)
		point(xyz(points[j] - offset, 0), Vector3.UP, tint.darkened(0.65), data)
		if j > 0:
			var prev := index - 4
			indices.append_array(PackedInt32Array([
				prev, prev + 1, index, index, prev + 1, index + 1,
				prev, index, prev + 2, prev + 2, index, index + 2,
				prev + 1, prev + 3, index + 1, index + 1, prev + 3, index + 3
			]))
	pass


func package() -> void:
	var origin := Vector2.ZERO
	box(origin, Vector2(206, 206), 0.1, 1.2, BLACK, Finish.SHADOW, 0, 18)
	box(origin, Vector2(188, 188), 1, 8, BLACK, Finish.RESIN, 0, 13, 1.8)
	box(origin, Vector2(182, 182), 9, 2, GOLD, Finish.METAL, 0, 12, 0.6)
	box(origin, Vector2(179, 179), 11, 16, NAVY, Finish.METAL, 0, 12, 2.5)
	box(origin, Vector2(172, 172), 27, 1.2, WHITE, Finish.LED, 0, 11)
	box(origin, Vector2(169, 169), 28.2, 4.8, BLACK, Finish.METAL, 0, 11, 1.5)
	box(origin, Vector2(156, 156), 33, 0.7, STEEL, Finish.METAL, 0, 9)
	box(origin, Vector2(153, 153), 33.7, 1.3, BLACK, Finish.RESIN, 0, 9)
	# Recessed front readout above the center bank of contacts.
	box(Vector2(0, 94), Vector2(90, 11), 8, 15, NAVY, Finish.METAL, 0, 1.5, 1)
	box(Vector2(0, 99), Vector2(84, 2), 10, 11, BLACK, Finish.RESIN)
	for side: int in [-1, 1]:
		box(Vector2(side * 39, 100), Vector2(1, 1), 12, 7, ICE, Finish.LED)
	var socket := Vector2(0, -10)
	cylinder(socket, 62, 35, 3, STEEL, Finish.METAL, 80, 1.2)
	cylinder(socket, 60, 38, 1, BLACK, Finish.RESIN, 80)
	ring(socket, 58, 1.3, 39.2, WHITE, Finish.LED, 80)
	ring(socket, 51, 2, 39.2, GOLD, Finish.METAL, 80)
	for i in 64:
		var angle := i * TAU / 64
		box(socket + Vector2.from_angle(angle) * 54.5, Vector2(3.4, 1.5), 39, 0.6, STEEL, Finish.METAL, angle)
	for side in 4:
		var a := side * PI / 2
		var axis := Vector2.from_angle(a)
		var tangent := axis.orthogonal()
		var screw := (axis + tangent) * 68
		cylinder(screw, 5, 35, 2.5, GOLD, Finish.METAL, 20, 0.8)
		cylinder(screw, 2.5, 37.5, 0.3, BLACK, Finish.RESIN, 6)
		for i in 20:
			var lead := tangent * ((i - 9.5) * 8)
			box(axis * 98 + lead, Vector2(16, 5), 1, 2.5, GOLD, Finish.METAL, a, 0, 0.65)
			box(axis * 94 + lead, Vector2(4, 5), 3, 14, BRONZE, Finish.METAL, a)
			box(axis * 91 + lead, Vector2(11, 5), 16, 3.2, GOLD, Finish.METAL, a, 0, 0.8)
			box(axis * 90 + lead, Vector2(4, 3), 20, 4, ICE, Finish.LED, a)
			box(axis * 81 + lead * 0.87, Vector2(2.5, 3.3), 33, 0.5, GOLD, Finish.METAL, a)
	pass


## The top die has an open through-silicon via. Connect the perimeter to a
## circular inner rim. The camera actually crosses the opening in both directions.
func pierced_plate(width: float, cut: float, y: float, height: float, color: Color, finish: Finish) -> void:
	var outside := outline(Vector2.ZERO, Vector2.ONE * width, cut, 0)
	solid(outside, y, height, color, finish, 0.0, false)
	var aperture := 2.55
	for side in outside.size():
		var a := outside[side]
		var b := outside[(side + 1) % outside.size()]
		for i in 12:
			var p := a.lerp(b, i / 12.0)
			var q := a.lerp(b, (i + 1) / 12.0)
			var r := p.normalized() * aperture
			var s := q.normalized() * aperture
			var top := y + height
			quad(xyz(p, top), xyz(q, top), xyz(s, top), xyz(r, top), Vector3.UP, color, Vector2(finish, 0))
			quad(xyz(r, top), xyz(s, top), xyz(s, y), xyz(r, y), xyz(-(r + s).normalized(), 0), BRONZE, Vector2(Finish.METAL, 0))
	pass


func wafer(top: bool) -> void:
	solid(outline(Vector2.ZERO, Vector2(70, 70), 4, 0), 0, 5.5, NAVY, Finish.METAL, 1.2, not top)
	solid(outline(Vector2.ZERO, Vector2(71, 71), 4, 0), 1, 1.2, WHITE, Finish.LED, 0.0, not top)
	if top:
		pierced_plate(67, 3, 5.5, 0.8, GOLD, Finish.METAL)
		pierced_plate(64, 2, 6.3, 0.65, ICE, Finish.DIE)
		pierced_plate(16, 2, 6.95, 1.0, GOLD, Finish.METAL)
		pierced_plate(15, 2, 7.95, 1.25, BLACK, Finish.METAL)
		ring(Vector2.ZERO, 6.4, 0.20, 9.24, GOLD, Finish.METAL)
		ring(Vector2.ZERO, 3.65, 0.75, 9.25, WHITE, Finish.LED)
		ring(Vector2.ZERO, 2.88, 0.33, 9.27, GOLD, Finish.METAL)
		for i in 32:
			var angle := i * TAU / 32
			var normal := Vector2.from_angle(angle)
			box(normal * 5, Vector2(1.9, 0.46), 9.2, 0.23, GOLD if i % 4 else ICE, Finish.METAL if i % 4 else Finish.LED, angle, 0.05, 0.045)
	else:
		box(Vector2.ZERO, Vector2(67, 67), 5.5, 0.8, GOLD, Finish.METAL, 0, 3)
		box(Vector2.ZERO, Vector2(64, 64), 6.3, 0.65, ICE, Finish.DIE, 0, 2)
	for side in 4:
		var a := side * PI / 2
		var axis := Vector2.from_angle(a)
		for i in 12:
			var center := axis * 35.1 + axis.orthogonal() * (i - 5.5) * 5
			box(center, Vector2(0.7, 1.6), 2.5, 2, GOLD, Finish.METAL, a)
	pass


func inductor(p: Vector2) -> void:
	cylinder(p, 42, 0.3, 1, BLACK, Finish.SHADOW, 40)
	cylinder(p, 36, 1.3, 6, NAVY, Finish.METAL, 48, 1.5)
	cylinder(p, 29, 7, 13, BLACK, Finish.RESIN, 48, 1.5)
	cylinder(p, 17, 20, 2, STEEL, Finish.METAL, 40, 0.9)
	cylinder(p, 14, 22, 1, NAVY, Finish.METAL, 40)
	ring(p, 13, 2, 23.2, WHITE, Finish.LED)
	cylinder(p, 6, 23, 3, ICE, Finish.LED, 24, 1)
	for i in 28:
		var a := i * TAU / 28
		var axis := Vector2.from_angle(a)
		box(p + axis * 25, Vector2(14, 3.2), 6, 18, GOLD if i % 2 == 0 else BRONZE, Finish.METAL, a, 0, 1.2)
		box(p + axis * 34, Vector2(2.5, 4), 7.2, 0.8, WHITE, Finish.COIL, a)
	pass


func capacitor(p: Vector2, h: float) -> void:
	cylinder(p, 11, 0.18, 0.3, BLACK, Finish.SHADOW, 16)
	cylinder(p, 8.8, 0.5, h, NAVY, Finish.METAL, 32, 1)
	cylinder(p, 9.1, 1, 2.4, BLACK, Finish.RESIN, 32, 0.5)
	cylinder(p, 8.95, 4, 0.55, STEEL, Finish.METAL, 32)
	cylinder(p, 8.95, h - 8, 0.7, STEEL, Finish.METAL, 32)
	cylinder(p, 9, h - 5, 1.7, GOLD, Finish.METAL, 32)
	cylinder(p, 8, h + 0.5, 1.3, STEEL, Finish.METAL, 20, 0.7)
	ring(p, 8, 1.65, h + 1.86, STEEL, Finish.CONTACT, 20)
	contacts.append(xyz(p, h + 2.3))
	for side in 2:
		box(p, Vector2(11, 0.85), h + 1.8, 0.3, BLACK, Finish.RESIN, side * PI / 2)
	pass


func memory(p: Vector2, angle: float) -> void:
	var axis := Vector2.from_angle(angle)
	var side := axis.orthogonal()
	box(p, Vector2(62, 31), 0.3, 1, BLACK, Finish.SHADOW, angle)
	box(p, Vector2(53, 22), 1, 11, BLACK, Finish.RESIN, angle, 2, 1.4)
	box(p, Vector2(46, 17), 12, 1.1, NAVY, Finish.GRILLE, angle, 1)
	for i in 10:
		for sign_y: int in [-1, 1]:
			var pin := p + axis * (i - 4.5) * 5 + side * 12.5 * sign_y
			box(pin, Vector2(2.7, 6), 0.7, 6, STEEL, Finish.METAL, angle, 0, 0.7)
	var indicator := p - axis * 18
	box(indicator, Vector2(3, 8), 13.1, 0.7, WHITE, Finish.LED, angle)
	contacts.append(xyz(indicator, 14.0))
	pass


func resistor(p: Vector2, a: float) -> void:
	box(p, Vector2(12, 5), 0.3, 3, STEEL, Finish.METAL, a, 0, 0.6)
	box(p, Vector2(7, 5.3), 0.3, 3.3, BLACK, Finish.RESIN, a)
	pass


func peripherals(half: Vector2) -> void:
	for side in 4:
		var a := side * PI / 2
		var axis := Vector2.from_angle(a)
		var span := absf(half.dot(axis))
		for sy: int in [-1, 1]:
			var lateral := axis.orthogonal() * sy
			memory(axis * 262 + lateral * 41, a)
			for k in 6:
				resistor(axis * (232 + k * 9) + lateral * 110, a + PI / 2)
			for k in 3:
				capacitor(axis * (254 + k * 24) + lateral * 178, 28 + k * 4)
			# The long approach bank now carries the DIMM sockets.
			var slots := (side == 2 and sy == -1) if half.x >= half.y else (side == 1 and sy == 1)
			if span > 535 and not slots:
				var drift := minf(380, span - 390)
				memory(axis * (span - 117) + lateral * (110 + drift * 0.21), a)
				for k in 5:
					resistor(axis * (span - 166 + k * 9) + lateral * (42 + drift * 0.14), a + PI / 2)
				for k in 3:
					capacitor(axis * (span - 157 + k * 24) + lateral * (179 + drift * 0.25), 22 + k * 4)
		inductor((axis + axis.orthogonal()) * 287)
	pass


## Fine signal columns span the gaps between the moving silicon layers.
func interconnects() -> void:
	for side in 4:
		var axis := Vector2.from_angle(side * PI / 2)
		for i in 9:
			var pos := axis * 29 + axis.orthogonal() * (i - 4) * 6
			box(pos, Vector2(0.72, 0.72), 0, 1, ICE, Finish.VIA)
	pass


func strip(a: Vector2, b: Vector2, width: float, color: Color, finish: Finish = Finish.METAL) -> void:
	var delta := (b - a).normalized().orthogonal() * width * 0.5
	quad(xyz(a + delta, 0.32), xyz(a - delta, 0.32), xyz(b - delta, 0.32), xyz(b + delta, 0.32), Vector3.UP, color, Vector2(finish, 0))
	pass


func backplane(half: Vector2) -> void:
	for side in 4:
		var a := side * PI / 2
		var axis := Vector2.from_angle(a)
		var tangent := axis.orthogonal()
		var span := absf(half.dot(axis))
		var length := absf(half.dot(tangent))
		# Chamfered perimeter with a fine gold border and board-edge contacts.
		var corner := axis * (span + 5) + tangent * (length - 37)
		strip(axis * (span + 5) - tangent * (length - 37), corner, 1.8, BRONZE)
		strip(corner, corner + (tangent - axis) * 42, 1.8, BRONZE)
		var hole := axis * (span - 23) + tangent * (length - 23)
		cylinder(hole, 13, 0, 2, STEEL, Finish.METAL, 24, 1.3)
		cylinder(hole, 9, 2, 1.3, BLACK, Finish.RESIN, 24)
		ring(hole, 8.5, 2, 3.5, GOLD, Finish.CONTACT, 24)
		contacts.append(xyz(hole, 4.0))
		for i in 3:
			var port := axis * (span - 1) + tangent * (i - 1) * (length * 0.58)
			contacts.append(xyz(port, 5.4))
			box(port, Vector2(18, 100), 0, 3.4, BLACK, Finish.METAL, a, 2, 0.8)
			for k in 14:
				box(port + tangent * (k - 6.5) * 6.6, Vector2(16, 4.4), 3.4, 1.1, GOLD, Finish.CONTACT, a, 0, 0.4)
		# A separate diagonal bus feeds each toroidal inductor.
		var radial := (axis + tangent).normalized()
		for k in range(-3, 4):
			var start := radial * 150 + radial.orthogonal() * k * 6
			var end := radial * 371 + radial.orthogonal() * k * 6
			strip(start, end, 1.5, BRONZE if k == 0 else NAVY)
			cylinder(start, 1.95, 0, 0.85, STEEL, Finish.METAL, 8)
		for sy: int in [-1, 1]:
			var across := tangent * sy
			for k in 4:
				var start := axis * (222 + k * 6) + across * (94 + k * 5)
				var mid := axis * (318 - k * 4) + across * (94 + k * 5)
				var offset := 8 + minf(380, span - 380) * 0.18
				var beyond := mid + (axis + across) * offset
				var end := axis * (span - 37 - k * 6) + across * (94 + k * 5 + offset)
				strip(start, mid, 1.25, NAVY)
				strip(mid, beyond, 1.25, NAVY)
				strip(beyond, end, 1.25, NAVY)
				cylinder(end, 2.1, 0, 0.8, BRONZE, Finish.METAL, 8)
			if span > 520:
				for k in 9:
					var socket := axis * (span - 236 + k * 11) + across * (minf(span, 1200) * 0.017 + 330)
					box(socket, Vector2(7, 24), 0, 6, NAVY, Finish.METAL, a, 0, 0.7)
					box(socket, Vector2(5, 19), 6, 1, STEEL, Finish.CONTACT, a)
	pass


## Short jumper bridges leave a clear 38 × 24 passage above the signal bank.
func jumper(p: Vector2, a: float, height: float) -> void:
	var lateral := Vector2.from_angle(a).orthogonal()
	for sign_y: int in [-1, 1]:
		var leg := p + lateral * 22 * sign_y
		box(leg, Vector2(12, 6), 0.5, 3, GOLD, Finish.METAL, a, 1, 0.7)
		box(leg, Vector2(8, 4), 3, height, NAVY, Finish.METAL, a, 1, 0.6)
		box(leg, Vector2(8.3, 4.4), height - 4, 1.5, ICE, Finish.LED, a)
		box(leg, Vector2(8.3, 4.4), 5, 0.9, GOLD, Finish.METAL, a)
		for i in 3:
			var contact := leg - lateral * sign_y * 2.05 + Vector2.from_angle(a) * (i - 1) * 1.9
			box(contact, Vector2(0.85, 0.25), 8, height - 14, STEEL, Finish.METAL, a)
	box(p, Vector2(11, 50), height, 5, BLACK, Finish.METAL, a, 1, 1)
	box(p, Vector2(11.3, 46), height + 1, 0.9, ICE, Finish.LED, a)
	for i in 8:
		box(p + lateral * (i - 3.5) * 5, Vector2(10, 2.4), height + 5, 0.6, GOLD, Finish.METAL, a)
	pass


func heat_sink(p: Vector2, a: float) -> void:
	var axis := Vector2.from_angle(a)
	var across := axis.orthogonal()
	box(p, Vector2(47, 23), 0.5, 4, BLACK, Finish.RESIN, a, 2, 0.7)
	box(p, Vector2(46, 22), 4.5, 1, GOLD, Finish.METAL, a, 1, 0.35)
	box(p, Vector2(46, 22), 5.5, 3, NAVY, Finish.METAL, a, 1, 0.5)
	for i in 11:
		var fin := p + axis * (i - 5) * 4
		var height := 32.0 - absf(i - 5) * 1.2
		box(fin, Vector2(2, 21), 8, height, STEEL, Finish.METAL, a, 0.5, 0.45)
		for side: int in [-1, 1]:
			box(fin + across * 10.5 * side, Vector2(1.1, 0.3), height + 3, 3, ICE, Finish.LED, a)
	pass


## A wound copper wire on a ferrite core beside the last banked turn.
func solenoid(p: Vector2, a: float) -> void:
	var axis := Vector2.from_angle(a)
	var across := xyz(axis.orthogonal(), 0)
	var along := xyz(axis, 0)
	box(p, Vector2(54, 32), 0.5, 3, BLACK, Finish.RESIN, a, 2, 0.8)
	box(p, Vector2(54, 30), 3.5, 1, GOLD, Finish.METAL, a, 1.5, 0.3)
	box(p, Vector2(49, 17), 12, 17, NAVY, Finish.METAL, a, 3, 3)
	for side: int in [-1, 1]:
		var mount := p + axis * 22.5 * side
		box(mount, Vector2(6, 29), 4.5, 32, BLACK, Finish.METAL, a, 1.5, 1)
		box(mount, Vector2(6.3, 29.3), 28, 1.3, ICE, Finish.LED, a)
	var first := vertices.size()
	const SEGMENTS := 7 * 24
	const SIDES := 9
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		var angle := (t * 7.0 - 0.25) * TAU
		var radial := across * cos(angle) + Vector3.UP * sin(angle)
		var center := xyz(p, 20.5) + along * ((t - 0.5) * 35) + radial * 14
		for j in SIDES:
			var n := along * cos(j * TAU / SIDES) + radial * sin(j * TAU / SIDES)
			point(center + n * 2.05, n, Color("f89043"), Vector2(Finish.METAL, 0))
			if i > 0:
				var k := first + i * SIDES + j
				var next := first + i * SIDES + (j + 1) % SIDES
				indices.append_array(PackedInt32Array([k, next, k - SIDES, k - SIDES, next, next - SIDES]))
	pass


func passage(half: Vector2) -> void:
	var a := PI if half.x >= half.y else PI / 2
	var axis := Vector2.from_angle(a)
	var lateral := Vector2.DOWN if half.x >= half.y else Vector2.LEFT
	var span := maxf(half.x, half.y)
	heat_sink(axis * 196 + lateral * 56, a)
	solenoid(axis * 164 + lateral * 126, (axis + lateral).angle())
	heat_sink(axis * 352 + lateral * 110, a)
	jumper(axis * 289 + lateral * 140, a, 25)
	jumper(axis * 247 + lateral * 140, a, 29)
	var shift := minf(380, span - 390) * 0.222
	var center := axis * (span - 215) + lateral * (140 + shift)
	jumper(center, a, 31)
	for i in 3:
		capacitor(center + axis * (i - 1) * 23 + lateral * 34, 39 + i * 5)
	pass
