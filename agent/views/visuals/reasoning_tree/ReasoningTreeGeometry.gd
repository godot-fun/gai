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

enum Stroke { BARK, SILK, TWIG, THREAD, PENDANT, WISP, SNOW }
enum Motif { LEAF, SPARK, HAZE, PETAL, BUD, MOTE, GEM, SHOWER, POLLEN, BEACON, DROP, TRAIL, SPLASH, FLURRY, WISTERIA, FIREFLY }


const Batch := preload("TreeMesh.gd")
const Plumage := preload("PhoenixPlumage.gd")
const Landscape := preload("InkLandscape.gd")
const Koi := preload("InkKoi.gd")

var landscape := Landscape.new()
var koi := Koi.new()
var phoenix := Plumage.new()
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
	landscape.build()
	koi.build()
	phoenix.build()
	# Draw the traveling lights last so they remain visible across the canopy.
	for id in range(flowers.size()):
		for i in range(36, -1, -1):
			var t := float(i) / 36.0
			var radius := 32.0 if i == 0 else lerpf(14.0, 2.0, t)
			mark(flowers[id], Motif.TRAIL, radius, t, 1.0, id, 1.0, 1.0 - t)
	# Use the same impact point for the droplet, short returning arcs and crest.
	for id in range(-1, flowers.size()):
		var x := 0.0 if id < 0 else flowers[id].x
		for j in range(34 if id < 0 else 12):
			var speed := rng.randf_range(-164.0, 164.0)
			mark(Vector2(x, 0.0), Motif.SPLASH, rng.randf_range(3.7, 9.2), speed, 0.0, id, 1.0, 1.0)
	# Far snow is behind the tree, a much thinner layer crosses in front.
	for i in range(560):
		var point := Vector2(rng.randf_range(-751, 751), rng.randf_range(-798, -12))
		var depth := rng.randf()
		var radius := 1.0 + 1.8 * depth + 11.8 * pow(depth, 26.0)
		mark(point, Motif.FLURRY, radius, rng.randf() * TAU, 0.41, -1, rng.randf(), depth)
	for i in range(68):
		var point := Vector2(rng.randf_range(-678.0, 678.0), rng.randf_range(-156.0, -32.0))
		mark(point, Motif.FIREFLY, rng.randf_range(8.0, 21.0), rng.randf() * TAU, 0.68, -1, rng.randf(), 0.83)
	shade_canopy()
	match_leaves_to_feathers()
	pass


## Bake broad light and shadow from a small height field of the actual crown.
## This runs once on the worker. A leaf stores the local gradient, its depth
## and the density between it and the moon. Bucket ordering keeps one draw call.
func shade_canopy() -> void:
	const CELL := 16.0
	const STRIDE := 108
	var mass := PackedFloat32Array()
	mass.resize(STRIDE * 72)
	var cells := PackedInt32Array()
	cells.resize(foliage.points.size() >> 2)
	for i in range(0, foliage.points.size(), 4):
		if roundi(foliage.colors[i].r * 255.0) != Motif.LEAF:
			continue
		var p := (foliage.points[i] + ROOT) / CELL
		var cell := clampi(floori(p.y) + 4, 3, 68) * STRIDE + clampi(floori(p.x) + 4, 3, STRIDE - 4)
		cells[i >> 2] = cell
		var weight := foliage.parameters[i].x * 0.13
		var u := fposmod(p.x, 1.0)
		var v := fposmod(p.y, 1.0)
		mass[cell] += (1.0 - u) * (1.0 - v) * weight
		mass[cell + 1] += u * (1.0 - v) * weight
		mass[cell + STRIDE] += (1.0 - u) * v * weight
		mass[cell + STRIDE + 1] += u * v * weight
	var layers: Array[PackedInt32Array] = []
	for i in range(11):
		layers.append(PackedInt32Array())
	for i in range(0, foliage.points.size(), 4):
		var motif := roundi(foliage.colors[i].r * 255.0)
		var layer := 10
		if motif == Motif.LEAF:
			var n := cells[i >> 2]
			var dx := mass[n - 1] - mass[n + 1]
			var dy := mass[n - STRIDE] - mass[n + STRIDE]
			var normal := Vector3(dx, dy, 5.0).normalized()
			var shade := mass[n - STRIDE + 1] + 0.58 * (mass[n - STRIDE] + mass[n + 1]) + 0.42 * mass[n - STRIDE * 2 + 2]
			var occlusion := 1.0 - exp(-shade * 0.072)
			var z := clampf((foliage.colors[i].a - 0.5) * 1.48 + mass[n] * 0.033, 0.0, 1.0)
			# CanvasItem exposes only CUSTOM0 and CUSTOM1. The signs of UV are
			# still the quad corners. Pack three bits of depth and five of shadow.
			var relief := Vector2(2.0 + normal.x, 2.0 + normal.y)
			var pigment := foliage.colors[i]
			pigment.a = float(roundi(z * 7.0) * 32 + roundi(occlusion * 31.0)) / 255.0
			for j in range(4):
				foliage.uvs[i + j] *= relief
				foliage.colors[i + j] = pigment
			layer = 1 + mini(6, int(z * 7.0))
		elif motif == Motif.HAZE or motif == Motif.SPARK or motif == Motif.MOTE:
			layer = 0
		elif motif == Motif.FLURRY:
			layer = 9 if foliage.colors[i].a > 0.82 else 0
		elif motif == Motif.BEACON:
			layer = 5
		elif motif == Motif.WISTERIA:
			var t := absf(foliage.parameters[i].y)
			layer = 1 + mini(7, int(4.0 * foliage.colors[i].g + 6.1 * t))
		elif motif == Motif.BUD or motif == Motif.PETAL:
			layer = 8
		elif motif == Motif.SHOWER or motif == Motif.FIREFLY:
			layer = 9
		layers[layer].append(i)
	for layer in layers:
		for i in layer:
			foliage.quad(i)
	pass


## Store a point on a real shaft for each leaf. The two shaders share the
## same articulated pose, so a moving feather and its last sparks stay aligned.
func match_leaves_to_feathers() -> void:
	var left := PackedVector4Array()
	var right := PackedVector4Array()
	for i in range(0, phoenix.vane_vertices, 2):
		var p := (phoenix.points[i] + phoenix.points[i + 1]) * 0.5
		var rig := phoenix.parameters[i]
		# The integer is the body part. Its fraction carries the phase of this
		# particular feather, so a tail plume and its falling leaves move together.
		var anchor := Vector4(p.x, p.y, rig.x + rig.w * 0.5, rig.y)
		if p.x < 0:
			left.append(anchor)
		else:
			right.append(anchor)
	foliage.destinations.resize(foliage.points.size())
	for i in range(0, foliage.points.size(), 4):
		if roundi(foliage.colors[i].r * 255.0) != Motif.LEAF:
			continue
		var anchors := left if foliage.points[i].x < 0 else right
		var target := anchors[rng.randi_range(0, anchors.size() - 1)]
		for j in range(4):
			foliage.destinations[i + j] = target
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
	var profile := PackedFloat32Array()
	for i in range(line.size()):
		profile.append(swell(start, id, float(i) / float(line.size() - 1)))
	var count := clampi(roundi(width * 0.46), 4, 32)
	for j in range(count):
		var phase := rng.randf_range(0.0, TAU)
		var twists := rng.randf_range(5.0, 9.0) if width < 40.0 else rng.randf_range(10.0, 16.0)
		var radius := rng.randf_range(0.21, 0.62) if j > 2 else 0.86
		var strand := PackedVector2Array()
		var depths := PackedFloat32Array()
		for i in range(line.size()):
			var t := float(i) / float(line.size() - 1)
			var axis := (line[mini(i + 1, line.size() - 1)] - line[maxi(0, i - 1)]).normalized()
			var angle := t * twists + phase
			var offset := radius * sin(angle) + 0.06 * sin(23.0 * t + phase)
			depths.append(cos(angle))
			var fork := smoothstep(0.0, 0.21, t) if start > 0.0 else 1.0
			strand.append(line[i] + axis.orthogonal() * width * profile[i] * fork * offset * (1.0 - t))
		var gold := rng.randf() > 0.36
		stroke(strand, rng.randf_range(0.9, 2.8), 0.27, start, end, id, Stroke.SILK, 1.0 if gold else 0.0, rng.randf_range(0.52, 0.99), depths, line)
	if id >= 0:
		snow_ridge(line, width, start, end, id)
	pass


## Lay a separate strip on the upward-facing part of each bough. It shares
## the bark's knots and age. The same winter front moves through both layers.
func snow_ridge(path: PackedVector2Array, width: float, start: float, end: float, id: int) -> void:
	var last := path.size() - 1
	for i in range(last + 1):
		var t := float(i) / float(last)
		var normal := (path[mini(i + 1, last)] - path[maxi(i - 1, 0)]).normalized().orthogonal()
		if normal.y > 0.0:
			normal = -normal
		var exposure := smoothstep(0.46, 0.88, -normal.y) * smoothstep(0.12, 0.32, t)
		var bark := 0.5 * lerpf(width, 0.8, t) * swell(start, id, t) * smoothstep(0.0, 0.21, t)
		var top := path[i] + normal * bark
		var drift := 0.74 + 0.18 * cos(top.x * 0.118 + id) + 0.08 * sin(top.x * 0.43)
		var radius := drift * (2.35 + 0.15 * bark) * exposure
		var color := Color(float(Stroke.SNOW) / 255.0, 0.0, t, exposure)
		var data := Vector4(radius, 0.0, lerpf(start, end, t), id)
		var anchor := Vector4(top.x, top.y, 0.0, 0.0)
		wood.destinations.append(anchor)
		wood.destinations.append(anchor)
		if i < last:
			wood.quad(wood.points.size())
		wood.push(top + Vector2.UP * (radius * 1.58 + 1.4), Vector2(-radius - 1.4, t), color, data)
		wood.push(top + Vector2.DOWN * (radius * 0.42 + 1.4), Vector2(radius + 1.4, t), color, data)
	pass


static func swell(start: float, id: int, t: float) -> float:
	if start == 0.0:
		return 1.24 + 0.123 * sin(21.0 * t) + 0.37 * exp(-16.0 * t)
	return 1.14 + 0.09 * cos(t * 15.0) if id >= 0 else 1.0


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
	if length > 69.0 and absf(origin.x) > 81.0 and end.y < -249.0:
		wisteria(path, length, start, id)
	pass


## Alternate blossoms on an existing tassel. Emit from the tip up to the
## bough so each overhanging pair shades the smaller buds immediately below.
func wisteria(path: PackedVector2Array, length: float, start: float, id: int) -> void:
	var saved := rng.state
	var tone := rng.randf()
	var count := roundi(length / 4.6)
	for j in range(count, 0, -1):
		var t := (j - rng.randf_range(0.0, 0.65)) / count
		var span := t * float(path.size() - 1)
		var k := mini(path.size() - 2, floori(span))
		var p := path[k].lerp(path[k + 1], span - k)
		var side := -1.0 if j % 2 == 0 else 1.0
		var fullness := 0.77 + 0.28 * sin(t * PI) - 0.49 * t
		var size := rng.randf_range(5.9, 11.3) * fullness * (0.81 + 0.30 * tone)
		p.x += side * size * rng.randf_range(0.15, 1.13)
		mark(p, Motif.WISTERIA, size, side * t, start + t * 0.14, id, tone, 0.96)
	rng.state = saved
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


## One ribbon for reasoning and one for the response. The shader wraps them
## around this axis and extrudes a cross-section wide enough for the light spill.
func currents() -> void:
	var axis := PackedVector2Array()
	for j in range(161):
		axis.append(Vector2(0, 2.0 - 488.0 * float(j) / 160.0))
	for i in range(2):
		stroke(axis, 26.0, 13.0, 0.04, 0.59, -1, Stroke.WISP, float(i), 1.0)
	pass


static func arc(a: Vector2, b: Vector2, c: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	for i in range(9):
		var t := float(i) / 8.0
		path.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	return path


func stroke(path: PackedVector2Array, width: float, taper: float, start: float, end: float, id: int, style: Stroke, tint: float, alpha: float, depths: PackedFloat32Array = PackedFloat32Array(), core: PackedVector2Array = PackedVector2Array()) -> void:
	var color := Color(float(style) / 255.0, tint, rng.randf(), alpha)
	var count := path.size() - 1
	for i in range(count + 1):
		var normal := (path[mini(i + 1, count)] - path[maxi(i - 1, 0)]).normalized().orthogonal()
		var t := float(i) / float(count)
		var radius := lerpf(width, taper, t) * 0.5
		if style == Stroke.BARK:
			radius *= swell(start, id, t)
			if start > 0.0:
				radius *= smoothstep(0.0, 0.21, t)
		if (style == Stroke.BARK or style == Stroke.SILK) and start > 0.0:
			color.a = alpha * (smoothstep(0.09, 0.57, t) if id < 0 else smoothstep(0.01, 0.24, t))
		var depth := start if depths.is_empty() else depths[i]
		var data := Vector4(radius, depth, lerpf(start, end, t), id)
		# Collapse each growing tip onto the exact centerline of its parent spline.
		var center := path[i] if core.is_empty() else core[i]
		var anchor := Vector4(center.x, center.y, 0.0, 0.0)
		wood.destinations.append(anchor)
		wood.destinations.append(anchor)
		var offset := normal * (radius + 1.4)
		if i < count:
			wood.quad(wood.points.size())
		wood.push(path[i] - offset, Vector2(-radius - 1.4, t), color, data)
		wood.push(path[i] + offset, Vector2(radius + 1.4, t), color, data)
	pass


func mark(point: Vector2, kind: Motif, radius: float, angle: float, birth: float, id: int, tint: float, alpha: float) -> void:
	var data := Vector4(radius, angle, birth, id)
	var color := Color(float(kind) / 255.0, tint, rng.randf(), alpha)
	foliage.push(point, Vector2(-1, -1), color, data)
	foliage.push(point, Vector2(1, -1), color, data)
	foliage.push(point, Vector2(-1, 1), color, data)
	foliage.push(point, Vector2(1, 1), color, data)
	pass
