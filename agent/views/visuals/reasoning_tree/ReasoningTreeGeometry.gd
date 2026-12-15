extends RefCounted

## A wind-shaped tree, in design units relative to the waterline. Junctions are knots
## shared by parent and child. The fourth float on each vertex routes a tool's pulse
## through its own branch, including the foliage and the hanging flower at its tip.

const SPAN := Vector2(1600.0, 1000.0)
const ROOT := Vector2(800.0, 812.0)
const BOUGH_COUNT := 12
const SPINE: Array[Vector2] = [
	Vector2(8, 46), Vector2(17, -56), Vector2(-6, -111), Vector2(-57, -168),
	Vector2(-59, -214), Vector2(-16, -262), Vector2(58, -311), Vector2(77, -355),
	Vector2(54, -397), Vector2(2, -443), Vector2(-10, -495), Vector2(29, -547),
	Vector2(102, -593), Vector2(116, -646),
]

enum Stroke { BARK, SILK, TWIG, THREAD, PENDANT, WISP }
enum Motif { LEAF, SPARK, HAZE, PETAL, BUD, MOTE, GEM, SHOWER, POLLEN, BEACON, DROP, TRAIL }


## One indexed surface per material. UV describes the cross-section or sprite quad,
## COLOR packs style/tint/seed/opacity, CUSTOM0 holds the continuous animation data.
class Batch:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var parameters := PackedVector4Array()
	var indices := PackedInt32Array()

	func push(point: Vector2, uv: Vector2, color: Color, data: Vector4) -> void:
		points.append(point)
		uvs.append(uv)
		colors.append(color)
		parameters.append(data)
		pass

	func quad(index: int) -> void:
		indices.append(index)
		indices.append(index + 1)
		indices.append(index + 2)
		indices.append(index + 2)
		indices.append(index + 1)
		indices.append(index + 3)
		pass

	func bake() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_CUSTOM0] = parameters.to_byte_array().to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return mesh


var wood := Batch.new()
var foliage := Batch.new()
var rng := RandomNumberGenerator.new()
var flowers := PackedVector2Array()


func grow() -> void:
	rng.seed = 0x53494C4B
	limb(SPINE, 84.0, 0.0, 0.80, -1)
	roots()
	# Each arm has a distinct silhouette. Leave windows between the low tiers
	# and the high crown, including the opening for the moon on the right.
	bough(5, [Vector2(-118, -282), Vector2(-201, -242), Vector2(-304, -262), Vector2(-391, -313), Vector2(-479, -295), Vector2(-558, -317)], 35, -168)
	bough(4, [Vector2(16, -205), Vector2(95, -254), Vector2(202, -233), Vector2(288, -259), Vector2(369, -324), Vector2(470, -309), Vector2(548, -366)], 32, -216)
	bough(8, [Vector2(-51, -373), Vector2(-134, -389), Vector2(-220, -443), Vector2(-305, -450), Vector2(-399, -428), Vector2(-472, -465)], 23, -214)
	bough(7, [Vector2(148, -363), Vector2(218, -409), Vector2(282, -415), Vector2(369, -393), Vector2(436, -449)], 20, -136)
	bough(10, [Vector2(-70, -533), Vector2(-160, -524), Vector2(-241, -562), Vector2(-355, -582)], 16, -124)
	bough(11, [Vector2(111, -539), Vector2(183, -516), Vector2(266, -553)], 13, -161)
	bough(6, [Vector2(-65, -310), Vector2(-150, -327), Vector2(-234, -345), Vector2(-272, -389)], 18, -186)
	bough(6, [Vector2(138, -297), Vector2(220, -313), Vector2(271, -350), Vector2(345, -371)], 17, -205)
	bough(9, [Vector2(-56, -453), Vector2(-149, -490), Vector2(-189, -485)], 12, -136)
	bough(8, [Vector2(107, -438), Vector2(176, -450), Vector2(185, -494)], 13, -102)
	bough(11, [Vector2(-16, -582), Vector2(-107, -614), Vector2(-119, -646)], 10, -79)
	bough(12, [Vector2(128, -625), Vector2(102, -656)], 7, -148)
	assert(flowers.size() == BOUGH_COUNT)
	spray(SPINE[-1], Vector2(35, -29), 0.81, -1, 1.0)
	spray(SPINE[-2], Vector2(-44, -85), 0.75, -1, 1.2)
	spray(SPINE[-2], Vector2(-115, -42), 0.75, -1, 1.0)
	atmosphere()
	currents()
	# Draw the traveling lights last so they remain visible across the canopy.
	for id in range(flowers.size()):
		for i in range(36, -1, -1):
			var t := float(i) / 36.0
			var radius := 32.0 if i == 0 else lerpf(14.0, 2.0, t)
			mark(flowers[id], Motif.TRAIL, radius, t, 1.0, id, 1.0, 1.0 - t)
	pass


func roots() -> void:
	for side: int in [-1, 1]:
		for i in range(7):
			var reach := rng.randf_range(138.0, 398.0)
			var path: Array[Vector2] = [
				SPINE[2].lerp(SPINE[1], float(i) / 10.0),
				Vector2(side * rng.randf_range(6.0, 42.0) + 15.0, -60.0),
				Vector2(side * rng.randf_range(52.0, 99.0), rng.randf_range(-42.0, -4.0)),
				Vector2(side * reach * 0.65, rng.randf_range(-19.0, 9.0)),
				Vector2(side * reach, rng.randf_range(2.0, 17.0)),
			]
			limb(path, 26.0 - i * 3.0, 0.06, 0.26 + i * 0.019, -1)
	pass


func bough(knot: int, path: Array[Vector2], width: float, flower_height: float) -> void:
	var id := flowers.size()
	var bend := SPINE[knot].lerp((SPINE[knot - 1] + path[0]) * 0.5, 0.35)
	path.push_front(bend)
	path.push_front(SPINE[knot - 1])
	var start := 0.80 * float(knot - 1) / float(SPINE.size() - 1)
	var end := 0.67 + start * 0.35 + rng.randf_range(-0.04, 0.04)
	limb(path, width, start, end, id)
	var side := signf(path[-1].x)
	for j in range(maxi(2, path.size() - 4), path.size()):
		var t := float(j) / float(path.size() - 1)
		var reach := rng.randf_range(40, 96) if j != path.size() - 1 else 28.0
		var rise := rng.randf_range(35, 88) if j != path.size() - 1 else 26.0
		spray(path[j], Vector2(side * reach, -rise), lerpf(start, end, t), id, rng.randf_range(0.85, 1.24))
		if j == path.size() - 2:
			spray(path[j], Vector2(-side * 39, -90), lerpf(start, end, t), id, 0.92)
	var anchor := path[-1]
	var flower := Vector2(anchor.x, flower_height)
	flowers.append(flower)
	var thread := arc(anchor, anchor.lerp(flower, 0.5), flower)
	stroke(thread, 0.85, 1.02, end, end + 0.10, id, Stroke.PENDANT, 1.0, 0.72)
	mark(flower, Motif.GEM, 48.0, 0.0, end + 0.11, id, 1.0, 1.0)
	for k in range(24):
		mark(flower, Motif.POLLEN, rng.randf_range(4.0, 15.0), k * 2.4, end + 0.11, id, 1.0, 1.0)
	# Extra glints and drops must not shift the seed sequence of the next limb.
	var saved := rng.state
	mark(flower, Motif.DROP, 21.0, 0.0, end + 0.11, id, 1.0, 1.0)
	rng.state = saved
	pass


## Interleaved strands follow a tapered spline, crossing like fibers twisting around
## a core. All strands share its longitudinal clock so forks open in connected order.
func limb(knots: Array[Vector2], width: float, start: float, end: float, id: int) -> void:
	var line := PackedVector2Array()
	for i in range(knots.size() - 1):
		var a := knots[maxi(0, i - 1)]
		var b := knots[i]
		var c := knots[i + 1]
		var d := knots[mini(knots.size() - 1, i + 2)]
		for step in range(9):
			line.append(b.cubic_interpolate(c, a, d, float(step) / 9.0))
	line.append(knots[-1])
	if start == 0.0 or id >= 0:
		var saved := rng.state
		for i in range(0, line.size(), 2):
			var t := float(i) / float(line.size() - 1)
			var p := line[i] + Vector2.from_angle(rng.randf() * TAU) * width * (1.0 - t) * rng.randf_range(0.15, 0.62)
			var axis := line[mini(line.size() - 1, i + 1)] - line[maxi(0, i - 1)]
			mark(p, Motif.BEACON, rng.randf_range(9.0, 23.0), axis.angle(), lerpf(start, end, t), id, 1.0, rng.randf_range(0.6, 1.0))
		rng.state = saved
	stroke(line, width, 0.8, start, end, id, Stroke.BARK, 0.12, 0.79)
	var count := clampi(roundi(width * 0.46), 4, 32)
	for j in range(count):
		var phase := rng.randf_range(0.0, TAU)
		var twists := rng.randf_range(5.0, 9.0) if width < 40.0 else rng.randf_range(10.0, 16.0)
		var radius := rng.randf_range(0.21, 0.62) if j > 2 else 0.86
		var strand := PackedVector2Array()
		for i in range(line.size()):
			var t := float(i) / float(line.size() - 1)
			var axis := (line[mini(i + 1, line.size() - 1)] - line[maxi(0, i - 1)]).normalized()
			var offset := radius * sin(t * twists + phase) + 0.06 * sin(23.0 * t + phase)
			var fork := smoothstep(0.0, 0.21, t) if start > 0.0 else 1.0
			strand.append(line[i] + axis.orthogonal() * width * fork * offset * (1.0 - t))
		var gold := rng.randf() > 0.36
		stroke(strand, rng.randf_range(0.9, 2.8), 0.27, start, end, id, Stroke.SILK, 1.0 if gold else 0.0, rng.randf_range(0.45, 0.98))
	pass


## Fan out from each twig in a few uneven sprays. Leaves turn with the twig,
## then spill downward on the outer edge. Empty gaps are part of the silhouette.
func spray(origin: Vector2, vector: Vector2, start: float, id: int, weight: float) -> void:
	var tip := origin + vector
	var control := origin + Vector2(vector.x * 0.29, vector.y * 0.82)
	var stem := arc(origin, control, tip)
	var end := start + vector.length() * 0.00095
	stroke(stem, 3.6, 0.65, start, end, id, Stroke.TWIG, 0.75, 0.85)
	for j in range(6):
		var joint := rng.randi_range(3, 8)
		var center := stem[joint]
		var reach := Vector2(rng.randf_range(27, 74) * (-1.0 if j % 2 == 0 else 1.0), rng.randf_range(-53, 9)) * weight
		var twig := arc(center, center + Vector2(reach.x * 0.55, reach.y * 0.24 - 20.0), center + reach)
		var birth := lerpf(start, end, float(joint) / 8.0)
		var tint := 0.98 if rng.randf() < 0.13 else rng.randf_range(0.02, 0.59)
		stroke(twig, 1.6, 0.2, birth, birth + 0.065, id, Stroke.TWIG, tint, 0.76)
		mark(twig[5], Motif.HAZE, 72.0 * weight, 0.0, birth + 0.06, id, tint, 0.12)
		for k in range(22):
			var index := rng.randi_range(2, 8)
			var p := twig[index] + Vector2(rng.randfn(0.0, 10.0), rng.randfn(0.0, 8.0)) * weight
			var angle := rng.randfn(-0.99, 0.67) + (0.95 if k % 3 == 0 else 0.0)
			var size := rng.randf_range(3.0, 12.5) * weight
			var when := birth + float(index) * 0.008 + rng.randf_range(0.0, 0.09)
			mark(p, Motif.LEAF, size, angle, when, id, clampf(tint + rng.randfn(0.0, 0.13), 0.0, 1.0), rng.randf_range(0.50, 1.0))
		mark(twig[-1], Motif.BUD, rng.randf_range(6.0, 16.0), 0, birth + 0.1, id, tint, 0.94)
		if rng.randf() < 0.28:
			tassel(twig[-2], rng.randf_range(36, 123), birth + 0.08, id, tint)
		if rng.randf() < 0.43:
			mark(twig[-1], Motif.PETAL, rng.randf_range(3.0, 8.0), 0.0, birth, id, tint, 0.82)
	pass


func tassel(origin: Vector2, length: float, start: float, id: int, tint: float) -> void:
	var end := origin + Vector2(rng.randf_range(-9, 12), length)
	var path := arc(origin, origin + Vector2(9, length * 0.66), end)
	stroke(path, 1.0, 0.16, start, start + 0.14, id, Stroke.THREAD, tint, 0.57)
	for k in range(15):
		var t := rng.randf_range(0.0, 0.99)
		var point := path[roundi(t * 8.0)] + Vector2(rng.randfn(0.0, 4.0), rng.randf_range(-4.0, 4.0))
		mark(point, Motif.LEAF, (1.0 - t) * 6.5 + 1.5, rng.randf_range(0.65, 2.65), start + t * 0.14, id, tint, 0.78)
	mark(end, Motif.BUD, 9.0, 0.0, start + 0.14, id, 1.0, 0.7)
	pass


func atmosphere() -> void:
	for i in range(780):
		var point := Vector2(rng.randf_range(-730, 730), rng.randf_range(-730, -4))
		var gold := rng.randf() < 0.68
		mark(point, Motif.MOTE, rng.randf_range(2.5, 12.0), rng.randf_range(0.0, TAU), rng.randf_range(0.02, 0.87), -1, 1.0 if gold else 0.35, rng.randf_range(0.32, 0.99))
	for i in range(145):
		var angle := rng.randf_range(0.0, TAU)
		var point := Vector2.from_angle(angle) * rng.randfn(362, 6) + Vector2(0, -374)
		mark(point, Motif.SPARK, rng.randf_range(3, 15), 0, 0.35, -1, 1.0, rng.randf_range(0.45, 1.0))
	# The final gust plucks real leaves from the crown, including the high tips.
	var original_count := foliage.points.size()
	for i in range(0, original_count, 92):
		if roundi(foliage.colors[i].r * 255.0) == Motif.LEAF:
			var bud := foliage.parameters[i]
			mark(foliage.points[i], Motif.SHOWER, bud.x, rng.randf_range(0, TAU), bud.z, -1, rng.randf(), 1.0)
	pass


## Thin traveling strands wrap the lower trunk. Their phase is applied to all
## vertices of a strand in the shader, so the lines move as continuous paths.
func currents() -> void:
	for i in range(3):
		var curve := PackedVector2Array()
		for j in range(141):
			var t := float(j) / 140.0
			curve.append(Vector2(-9.0 - 39.0 * sin(6.8 * t), 5.0 - 471.0 * t))
		stroke(curve, 1.3, 0.36, 0.04, 0.59, -1, Stroke.WISP, i * 0.39, 0.87)
	pass


static func arc(a: Vector2, b: Vector2, c: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	for i in range(9):
		var t := float(i) / 8.0
		path.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	return path


func stroke(path: PackedVector2Array, width: float, taper: float, start: float, end: float, id: int, style: Stroke, tint: float, alpha: float) -> void:
	var color := Color(float(style) / 255.0, tint, rng.randf(), alpha)
	var count := path.size() - 1
	for i in range(count + 1):
		var normal := (path[mini(i + 1, count)] - path[maxi(i - 1, 0)]).normalized().orthogonal()
		var t := float(i) / float(count)
		var radius := lerpf(width, taper, t) * 0.5
		if style == Stroke.BARK and start > 0.0:
			radius *= smoothstep(0.0, 0.21, t)
		var data := Vector4(radius, start, lerpf(start, end, t), id)
		var offset := normal * (radius + 1.4)
		if i < count:
			wood.quad(wood.points.size())
		wood.push(path[i] - offset, Vector2(-radius - 1.4, t), color, data)
		wood.push(path[i] + offset, Vector2(radius + 1.4, t), color, data)
	pass


func mark(point: Vector2, kind: Motif, radius: float, angle: float, birth: float, id: int, tint: float, alpha: float) -> void:
	var data := Vector4(radius, angle, birth, id)
	var color := Color(float(kind) / 255.0, tint, rng.randf(), alpha)
	foliage.quad(foliage.points.size())
	foliage.push(point, Vector2(-1, -1), color, data)
	foliage.push(point, Vector2(1, -1), color, data)
	foliage.push(point, Vector2(-1, 1), color, data)
	foliage.push(point, Vector2(1, 1), color, data)
	pass
