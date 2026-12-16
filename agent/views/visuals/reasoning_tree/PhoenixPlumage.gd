extends "TreeMesh.gd"

## Rest pose for the ascent. Positive Y points upwards in the bird's local frame.
## Every vane has its own shaft curve, width profile and overlap order. The
## shader articulates this one surface at the shoulders, elbows and wrists.

enum Part { BODY, WING, TAIL, CREST }
enum Ink { PRIMARY, COVERT, PLUME, SILK, BLADE, JEWEL, FACE, EYE, IRIS, WAKE }

const FINGERS := [
	Vector2(480, 338), Vector2(552, 321), Vector2(608, 287), Vector2(644, 240),
	Vector2(659, 190), Vector2(644, 143), Vector2(623, 98), Vector2(589, 51),
	Vector2(555, 11), Vector2(525, -25), Vector2(493, -55), Vector2(452, -76),
	Vector2(417, -95),
]

var rng := RandomNumberGenerator.new()
var part := Part.BODY
var side := 1.0
var depth := 0.0
var tips := PackedInt32Array()
var vane_vertices := 0


func build() -> void:
	rng.seed = 0x415343454E54
	tail()
	part = Part.WING
	for sign_x: float in [-1.0, 1.0]:
		side = sign_x
		wing()
	side = 1.0
	body()
	head()
	vane_vertices = points.size()
	draw_wakes()
	pass


## A spread wing has long, separated primaries and a fan of secondaries.
## Shorter rows shingle over their roots and form a continuous leading edge.
func wing() -> void:
	depth = -18.0
	for i in range(FINGERS.size()):
		var t := float(i) / float(FINGERS.size() - 1)
		var end: Vector2 = FINGERS[i] + Vector2(rng.randf_range(-7, 7), rng.randf_range(-7, 7))
		var origin := Vector2(247.0, 139.0) + Vector2(46, 47) * (1.0 - t)
		var bend := origin + Vector2(90.0, 82.0 - 148.0 * t)
		var tip := end - Vector2(94.0, 142.0 - 160.0 * t)
		var heat := 0.7 if i % 4 == 0 else 0.11 + 0.45 * (1.0 - t)
		vane(origin, bend, tip, end, 21.5 + sin(t * PI) * 10.0, Ink.PRIMARY, heat, 24)
		if i in [0, 2, 4, 7, 11]:
			tips.append(points.size() - 2)
		if i < 6:
			vane(origin, bend + Vector2(0, 19), tip + Vector2(-20, 0), end + Vector2(28, 28), 1.2, Ink.SILK, 0.93, 26)
	for i in range(13, -1, -1):
		var t := float(i) / 13.0
		var origin := joint(t * 0.78)
		var end := Vector2(70.0 + 345.0 * t, -157.0 + 62.0 * pow(t, 2.2) + rng.randf_range(-6.0, 6.0))
		var a := origin + Vector2(15.0 + 88.0 * t, -44)
		var b := end - Vector2(41.0 + 3.0 * t, -55.0 + 37.0 * t)
		vane(origin, a, b, end, 20.0 + 9.0 * t, Ink.PRIMARY, 0.21 + rng.randf_range(0, 0.16), 21)
	depth = -3.0
	vane(Vector2(0, 21), Vector2(154, 87), Vector2(231, 188), Vector2(364, 211), 31.0, Ink.BLADE, 0.29, 30)
	for row in range(4):
		depth = float(row) * 5.0
		var count := 14 + 3 * row
		for i in range(count, -1, -1):
			var t := float(i) / float(count)
			var origin := joint(t)
			var reach := (1.12 - 0.245 * row) * rng.randf_range(0.93, 1.07)
			var end := origin + Vector2(35.0 + 147.0 * t, -143.0 + 160.0 * pow(t, 2.3)) * reach
			var a := origin + Vector2(53.0, -28.0 + 78.0 * t) * reach
			var b := end - Vector2(41.0 + 30.0 * t, -49.0 + 88.0 * t) * reach
			var heat := [0.54, 0.14, 0.68, 0.94][row] as float
			vane(origin, a, b, end, (24.0 - 3.6 * row) * (1.0 - t * 0.18), Ink.COVERT, heat + rng.randf_range(-0.08, 0.09), 12)
	depth = 17.0
	for i in range(21, -1, -1):
		var t := float(i) / 21.0
		var origin := joint(t * 0.83)
		var length := 79.0 + t * 47.0
		var end := origin + Vector2(length, 90.0 - t * 53.0 + rng.randf_range(-6.0, 8.0))
		var a := origin + Vector2(35, 48.0 - 25.0 * t)
		var b := end - Vector2(length * 0.48, 45.0 + 4.0 * sin(t * 21.0))
		vane(origin, a, b, end, 10.5 - 3.0 * t, Ink.COVERT, 0.31 if i % 4 else 0.88, 14)
	for i in range(8):
		var t := float(i) / 8.0
		var end := Vector2(505.0 - 173.0 * t, 323.0 - 85.0 * t + 13.0 * sin(t * 12.0))
		vane(Vector2(9, 22), Vector2(128.0, 139.0 - t * 80.0), end - Vector2(119, 162.0 - t * 118.0), end,
			lerpf(0.9, 4.2, t), Ink.SILK, 0.92, 42)
	pass


static func joint(t: float) -> Vector2:
	return Vector2(19, 20).bezier_interpolate(Vector2(164, 128), Vector2(235, 228), Vector2(346, 220), t)


func tail() -> void:
	part = Part.TAIL
	depth = -27.0
	for sign_x: float in [-1.0, 1.0]:
		side = sign_x
		for i in range(8):
			var t := float(i) / 7.0
			var origin := Vector2(3 + i, -24)
			var x := 497.0 - t * 386.0 + 34.0 * sin(i * 3.7 + side)
			var end := Vector2(x, -183.0 - 185.0 * pow(t, 0.69) + 29.0 * sin(i * 3.1 + side))
			var a := Vector2(274.0 - 208.0 * t, -111.0 + 40.0 * sin(i * 7.6))
			var b := Vector2(29.0 + 113.0 * cos(i * 1.7), -449.0 + 158.0 * t)
			vane(origin, a, b, end, 11.0 + t * 5.0, Ink.PLUME, 0.19 if i % 3 != 0 else 0.73, 40)
			if i in [0, 3, 6]:
				tips.append(points.size() - 2)
			for k in range(2):
				var bend := b + Vector2(k * 115.0 - 52.0, -9.0 - k * 49.0)
				vane(origin, a * (1.21 - 0.16 * k), bend, end + Vector2(85.0 * (1.0 - t), 33.0 - t * 71.0), 0.87 + 0.19 * k, Ink.SILK, 0.89, 43)
		for i in range(6):
			var t := float(i) / 6.0
			var end := Vector2(238.0 - t * 180.0, -182.0 - t * 138.0)
			vane(Vector2(0, 5), Vector2(78, -60), Vector2(160 - t * 137, -164), end, 19.0 - t * 7.0, Ink.COVERT, 0.48 + t * 0.51, 24)
	depth = 0.0
	side = 1.0
	for i in range(18):
		var t := float(i) / 17.0
		var a := Vector2(-186.0 + 210.0 * t, -147)
		var b := Vector2(207.0 - 55.0 * t, -223.0)
		var end := Vector2(66.0 - t * 160.0, -364.0 - 55.0 * sin(t * PI))
		var ink := Ink.PLUME if i % 3 == 0 else Ink.SILK
		vane(Vector2(0, 5), a, b, end, 16.0 if ink == Ink.PLUME else 1.5, ink, 0.75 - t * 0.51, 42)
	pass


func body() -> void:
	part = Part.BODY
	side = 1.0
	depth = 17.0
	vane(Vector2(1, -118), Vector2(32, -12), Vector2(-42, 31), Vector2(0, 89), 48.0, Ink.BLADE, 0.33, 26)
	for sign_x: float in [-1.0, 1.0]:
		side = sign_x
		for i in range(9):
			var t := float(i) / 8.0
			var end := Vector2(17.0 + 105.0 * t, -162.0 + 121.0 * t)
			vane(Vector2(-12, 64), Vector2(56, 53), end + Vector2(-28, 58), end, 18.0 - 5.0 * t, Ink.COVERT, 0.88 - 0.45 * t)
		for i in range(6):
			var t := float(i) / 5.0
			var end := Vector2(2.0 + 81.0 * t, -114 + t * 87)
			vane(Vector2(-5, 65), Vector2(37, 31), end + Vector2(0, 49), end, 13, Ink.COVERT, 0.70 + t * 0.24)
	side = 1.0
	vane(Vector2(0, 83), Vector2(-38, 31), Vector2(28, -20), Vector2(0, -93), 28, Ink.PLUME, 0.32, 20)
	pass


func head() -> void:
	part = Part.CREST
	depth = 18.0
	for i in range(16):
		var t := float(i) / 15.0
		var end := Vector2(-137.0 + t * 89.0, 258.0 - 174.0 * t)
		var a := Vector2(1, 246.0 - t * 72.0)
		var b := end + Vector2(61.0, -87.0 + t * 141.0)
		var ink := Ink.SILK if i % 3 == 0 else Ink.PLUME
		vane(Vector2(31.0, 161.0 - t * 57.0), a, b, end, 1.2 if ink == Ink.SILK else 4.5 + 7.0 * t, ink, 1.0 - t * 0.58, 23)
	part = Part.BODY
	depth = 26.0
	# The neck is a single tapered S. Fine mantle feathers sweep over the breast.
	vane(Vector2(-1, -38), Vector2(28, 58), Vector2(-61, 151), Vector2(52, 174), 26.0, Ink.FACE, 0.86, 32)
	for i in range(9):
		var t := float(i) / 8.0
		var end := Vector2(-78.0 + 71.0 * t, 43.0 - t * 99.0)
		vane(Vector2(17, 157), Vector2(-24, 111.0 + t * 19.0), end + Vector2(42, 38), end, 10.0 - t * 4.0, Ink.COVERT, 0.66 + t * 0.34)
	vane(Vector2(0, 117), Vector2(-10, 178), Vector2(36, 185), Vector2(65, 161), 17.0, Ink.FACE, 0.99, 18)
	for i in range(6):
		var t := float(i) / 5.0
		vane(Vector2(47, 171), Vector2(18, 174 + i * 3), Vector2(-6, 156 + t * 50), Vector2(-51 + t * 57, 203 + t * 36), 4.2 - 2.5 * t, Ink.COVERT, 0.88)
	# Curved mandibles, dark eye stripe and a raised brow.
	vane(Vector2(39, 162), Vector2(54, 159), Vector2(73, 158), Vector2(81, 149), 6.7, Ink.EYE, 0.05)
	vane(Vector2(44, 160), Vector2(57, 153), Vector2(69, 153), Vector2(79, 151), 3.0, Ink.BLADE, 0.72)
	vane(Vector2(47, 168), Vector2(69, 166), Vector2(84, 159), Vector2(81, 146), 5.6, Ink.BLADE, 0.89)
	vane(Vector2(58, 165), Vector2(60, 166), Vector2(62, 164), Vector2(64, 164), 0.94, Ink.EYE, 0.04, 8)
	vane(Vector2(2, 179), Vector2(29, 175), Vector2(32, 155), Vector2(58, 165), 6.0, Ink.EYE, 0.15)
	vane(Vector2(8, 172), Vector2(33, 164), Vector2(31, 154), Vector2(50, 158), 0.92, Ink.BLADE, 0.98)
	vane(Vector2(19, 166), Vector2(32, 161), Vector2(29, 153), Vector2(39, 150), 0.85, Ink.SILK, 0.91)
	vane(Vector2(34, 167), Vector2(39, 165), Vector2(47, 164), Vector2(51, 166), 4.7, Ink.IRIS, 0.96)
	vane(Vector2(-4, 190), Vector2(34, 167), Vector2(35, 174), Vector2(61, 167), 3.7, Ink.BLADE, 1.0)
	vane(Vector2(43, 167), Vector2(44, 167), Vector2(45, 167), Vector2(46, 167), 1.18, Ink.JEWEL, 1.0, 6)
	pass


## UV.x measures signed distance across a feather and UV.y runs along the shaft.
## The same tangent controls the outline and the glint travelling down the vane.
func vane(a: Vector2, b: Vector2, c: Vector2, d: Vector2, width: float, ink: Ink, heat: float, steps: int = 15) -> void:
	var variation := rng.randf()
	var color := Color(float(ink) / 255.0, clampf(heat, 0.0, 1.0), variation, 1.0)
	var data := Vector4(part, depth + 5.0 * variation, side, variation)
	var flip := Vector2(side, 1.0)
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var center := a.bezier_interpolate(b, c, d, t)
		var axis := a.bezier_derivative(b, c, d, t).normalized()
		var radius := width * pow(maxf(0.0, sin(t * PI)), 0.68)
		if ink == Ink.SILK:
			radius = maxf(0.48, radius)
		if ink == Ink.PRIMARY:
			radius *= 1.32 - 0.66 * t
		# Leave a transparent texel on both edges for analytic antialiasing.
		var pad := 1.0 + 1.25 / maxf(0.95, radius)
		var normal := axis.orthogonal() * radius * pad
		if i < steps:
			quad(points.size())
		push((center - normal) * flip, Vector2(-pad, t), color, data)
		push((center + normal) * flip, Vector2(pad, t), color, data)
	pass


## Each ribbon samples the recent path of a single primary or tail plume.
## Put its triangles behind the opaque vanes without a second draw call.
func draw_wakes() -> void:
	const STEPS := 52
	var vanes := indices
	indices = PackedInt32Array()
	for index in tips:
		var color := colors[index]
		color.r = float(Ink.WAKE) / 255.0
		var rig := parameters[index]
		var tip := (points[index] + points[index + 1]) * 0.5
		for j in range(STEPS + 1):
			var t := float(j) / STEPS
			if j < STEPS:
				quad(points.size())
			push(tip, Vector2(-1.0, t), color, rig)
			push(tip, Vector2(1.0, t), color, rig)
	indices.append_array(vanes)
	pass
