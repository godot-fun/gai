extends "res://agent/views/visuals/abacus/Mill.gd"

## One set of dies for all nine positions. Each array is a single rigid
## part, including its fasteners. Only transforms change during a turn.
const Motion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const Carving := preload("res://agent/views/visuals/abacus/Carving.gd")
const RIM := Motion.RADIUS + Carving.RAIL
const OUTER := 9.27
const AXLE := 1.637
const KNUCKLE := 0.298
const DRIVER_TEETH := 20
const PINION_TEETH := 12
const MODULE := 0.052
const DRIVER := MODULE * DRIVER_TEETH * 0.5
const PINION := MODULE * PINION_TEETH * 0.5
const ARM := DRIVER + PINION
const CAM := 0.866
const TIES := [0.36, 0.959]
const ROTOR_TEETH := 54
const RACE := 2.024
const TOP_LAND := RACE * (1.0 + ADDENDUM * 2.0 / ROTOR_TEETH)
const BOLT_REACH := 0.926
const DOG := [
	Vector2(-0.054, 0.857), Vector2(0.054, 0.857),
	Vector2(0.031, 1.039), Vector2(-0.031, 1.039)
]
const HOME := Motion.RADIUS - TOP_LAND - BOLT_REACH - 0.005
enum Part { CRADLE, DRIVE, IDLER, ARM, CAP, LEFT, RIGHT, GUIDE, BARREL, KEY, CAM, TONGUE, TRACK, ROTOR, IRIS, BOLT, STRUT, MORTISE, VENT, COUNT }


func arrays() -> Array:
	var result: Array = []
	cradle()
	result.append(take())
	wheel(DRIVER_TEETH, DRIVER, Finish.GOLD, 5)
	result.append(take())
	wheel(PINION_TEETH, PINION, Finish.STEEL, 4)
	result.append(take())
	arm()
	result.append(take())
	jewel(Vector3.ZERO, 0.143, Finish.RUBY)
	result.append(take())
	for side: float in [-1.0, 1.0]:
		wing(side)
		result.append(take())
	guide()
	result.append(take())
	barrel()
	result.append(take())
	key()
	result.append(take())
	cam()
	result.append(take())
	tongue()
	result.append(take())
	track()
	result.append(take())
	rotor()
	result.append(take())
	iris()
	result.append(take())
	bolt()
	result.append(take())
	strut()
	result.append(take())
	mortise()
	result.append(take())
	vent()
	result.append(take())
	return result


func screw(at: Vector3, radius: float, angle: float) -> void:
	ring(at, 0.0, radius, 0.46 * radius, Finish.STEEL, 16)
	plate(at + Vector3.BACK * radius * 0.236, Vector3(1.51, 0.217, 0.032) * radius, 0.027 * radius, Finish.INK, angle)
	pass


func jewel(at: Vector3, r: float, stone: int) -> void:
	ring(at, 0.0, r, r * 0.44, Finish.BRONZE, 24)
	ring(at + Vector3.BACK * (0.235 * r), 0.68 * r, r * 0.94, 0.195 * r, Finish.GOLD, 24)
	var first := uv.size()
	lathe(at, PackedVector2Array([
		Vector2(0.7, 0.18) * r, Vector2(0.693, 0.33) * r,
		Vector2(0.51, 0.537) * r, Vector2(0.28, 0.621) * r, Vector2(0.0, 0.641) * r
	]), Finish.EMERALD if stone == Finish.JADE else Finish.GARNET, 14)
	# Normalize the gem coordinates independently of its setting.
	for i in range(first, uv.size()):
		uv[i] = (uv[i] - Vector2(at.x, at.y)) / (0.70 * r)
	pass


func cradle() -> void:
	plate(Vector3(0, -0.01, -0.225), Vector3(0.69, 1.16, 0.248), 0.22, Finish.BRONZE)
	ring(Vector3(0, 0, -0.167), 0.123, 0.596, 0.117, Finish.BLUED)
	ring(Vector3(0, 0, -0.106), 0.521, 0.603, 0.041, Finish.GOLD)
	ring(Vector3(0, 0, -0.081), 0.0, 0.135, 0.43, Finish.STEEL, 24)
	for side: float in [-1.0, 1.0]:
		plate(Vector3(0.405 * side, -0.339, -0.18), Vector3(0.153, 0.55, 0.19), 0.043, Finish.GOLD, side * 0.31)
	pass


func wheel(count: int, pitch: float, finish: int, spokes: int) -> void:
	teeth(count, pitch, 0.62 * pitch, 0.0, 0.135, finish)
	ring(Vector3(0, 0, 0.032), pitch * 0.553, pitch * 0.671, 0.086, Finish.BRONZE, count * 4)
	ring(Vector3(0, 0, 0.081), pitch * 0.575, pitch * 0.621, 0.016, Finish.IVORY, count * 4)
	ring(Vector3.ZERO, 0.152 * pitch, 0.315 * pitch, 0.168, finish, count * 2)
	for i in range(spokes):
		var angle := TAU * i / spokes
		var dir := Vector2.from_angle(angle) * pitch
		plate(Vector3(0.418 * dir.x, 0.418 * dir.y, 0.006), Vector3(0.42 * pitch, 0.143 * pitch, 0.1), 0.024, finish, angle)
		plate(Vector3(0.426 * dir.x, 0.426 * dir.y, 0.058), Vector3(0.229 * pitch, 0.047 * pitch, 0.008), 0.008, Finish.INK, angle)
	if count == DRIVER_TEETH:
		for i in range(count):
			var angle := TAU * i / count
			var dir := Vector2.from_angle(angle) * pitch * 0.755
			plate(Vector3(dir.x, dir.y, 0.071), Vector3(0.064, 0.023, 0.009), 0.005, Finish.INK if i % 4 else Finish.JADE, angle)
	pass


func arm() -> void:
	plate(Vector3(0.44, 0, -0.155), Vector3(1.03, 0.262, 0.122), 0.102, Finish.BRONZE)
	var axle := Vector3(ARM, 0, 0)
	ring(axle - Vector3.BACK * 0.147, 0.0, 0.355, 0.083, Finish.BLUED, 32)
	ring(axle, 0.0, 0.09, 0.34, Finish.BRONZE, 20)
	jewel(axle + Vector3.BACK * 0.144, 0.094, Finish.JADE)
	pass


static func socket(side: float, u: float) -> Vector3:
	var xy := Vector2(0, RIM) + Vector2.UP.rotated(side * u * Motion.ANGLE * 0.5) * 7.747
	return Vector3(xy.x, xy.y, -0.03)


## Two shutters on either side of every rod unfold into a continuous
## graduated ring. Together the eighteen scales have 360 subdivisions.
func wing(side: float) -> void:
	var o := Vector2(0.0, RIM)
	var half := Motion.ANGLE * 0.5
	var a := -half if side < 0.0 else 0.0
	var b := a + half
	arc(o, 8.37, OUTER, a, b, 0.0, 0.284, Finish.BRONZE, 32)
	arc(o, 8.445, 9.21, a + 0.001, b - 0.001, 0.143, 0.096, Finish.BLUED, 32)
	arc(o, 8.4, 8.503, a, b, 0.169, 0.086, Finish.GOLD, 32)
	arc(o, 9.16, OUTER, a, b, 0.165, 0.097, Finish.GOLD, 32)
	arc(o, 8.804, 8.843, a, b, 0.201, 0.027, Finish.GOLD, 28)
	arc(o, 8.534, 8.564, a, b, 0.201, 0.029, Finish.JADE, 28)
	for i in range(20):
		var angle := a + half * (i + 0.5) / 20.0
		var dir := Vector2.UP.rotated(angle)
		var length := 0.259 if i % 5 == 0 else (0.189 if i % 2 == 0 else 0.106)
		var p := o + dir * (9.132 - length * 0.5)
		plate(Vector3(p.x, p.y, 0.201), Vector3(0.048 if i % 5 == 0 else 0.026, length, 0.026), 0.011, Finish.IVORY, angle)
		if i % 5 == 0:
			var stud := o + dir * 8.686
			jewel(Vector3(stud.x, stud.y, 0.209), 0.092, Finish.RUBY if i == 0 else Finish.JADE)
		else:
			var cell := o + dir * 8.689
			plate(Vector3(cell.x, cell.y, 0.2), Vector3(0.055, 0.055, 0.022), 0.011, Finish.GOLD, angle + PI * 0.25)
	for i in range(8):
		var angle := a + half * (i + 0.5) / 8.0
		var pos := o + Vector2.UP.rotated(angle) * 9.323
		plate(Vector3(pos.x, pos.y, -0.062), Vector3(0.216, 0.253, 0.205), 0.039, Finish.BRONZE, angle)
		plate(Vector3(pos.x, pos.y, 0.043), Vector3(0.14, 0.184, 0.021), 0.017, Finish.GOLD, angle)
	# Pierced end braces tie the scale back to its rail.
	for u: float in TIES:
		var angle := side * u * half
		var center := o + Vector2.UP.rotated(angle) * 8.036
		plate(Vector3(center.x, center.y, -0.079), Vector3(0.164, 0.972, 0.138), 0.046, Finish.GOLD, angle + 0.228 * side)
		plate(Vector3(center.x, center.y, -0.005), Vector3(0.079, 0.64, 0.016), 0.031, Finish.BLUED, angle + 0.228 * side)
		var end := socket(side, u)
		ring(end, 0.032, 0.136, 0.19, Finish.BRONZE, 20)
		screw(end + Vector3.BACK * 0.101, 0.079, 2.07 * u)
	pass


func guide() -> void:
	plate(Vector3(0.0, 0.0, -0.095), Vector3(0.277, 1.036, 0.143), 0.085, Finish.GOLD)
	plate(Vector3(0.0, 0.0, 0.0), Vector3(0.167, 0.87, 0.11), 0.065, Finish.BLUED)
	plate(Vector3(0.0, 0.0, 0.046), Vector3(0.072, 0.7, 0.067), 0.026, Finish.LUME)
	jewel(Vector3(0, -0.423, 0.053), 0.126, Finish.RUBY)
	pass


## Both leaves come from the same die. Rotate the opposite leaf half a
## turn and its three hollow knuckles fit the three vacant intervals.
func barrel() -> void:
	plate(Vector3(-0.877, 0, -0.089), Vector3(1.267, 1.904, 0.274), 0.214, Finish.BRONZE)
	plate(Vector3(-0.908, 0, 0.052), Vector3(1.119, 1.759, 0.123), 0.206, Finish.GOLD)
	plate(Vector3(-0.925, 0, 0.119), Vector3(0.978, 1.634, 0.072), 0.171, Finish.ENAMEL)
	for sign_y: float in [-1.0, 1.0]:
		screw(Vector3(-1.195, sign_y * 0.647, 0.173), 0.082, sign_y * 0.69)
		plate(Vector3(-0.797, sign_y * 0.675, 0.171), Vector3(0.521, 0.112, 0.063), 0.036, Finish.BLUED)
		for i in range(5):
			plate(Vector3(-0.975 + 0.089 * i, sign_y * 0.675, 0.207), Vector3(0.047, 0.089, 0.024), 0.01, Finish.GOLD, 0.161)
	for i in range(3):
		var y := (2 * i - 2.5) * KNUCKLE
		plate(Vector3(-0.299, y, -0.016), Vector3(0.274, 0.253, 0.164), 0.042, Finish.BRONZE)
		base = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, y, 0.0))
		ring(Vector3.ZERO, 0.121, 0.228, 0.286, Finish.GOLD, 36)
		ring(Vector3.ZERO, 0.225, 0.233, 0.141, Finish.BLUED, 36)
		for side: float in [-1.0, 1.0]:
			ring(Vector3(0, 0, side * 0.095), 0.225, 0.237, 0.028, Finish.IVORY, 36)
		base = Transform3D.IDENTITY
		plate(Vector3(0.0, y, 0.233), Vector3(0.066, 0.066, 0.021), 0.013, Finish.JADE, 0.785)
	var pivot := Vector3(-CAM, 0, 0.159)
	ring(pivot, 0.0, 0.551, 0.056, Finish.BLUED)
	ring(pivot + Vector3.BACK * 0.033, 0.481, 0.546, 0.057, Finish.GOLD)
	ring(pivot + Vector3.BACK * 0.071, 0.328, 0.356, 0.029, Finish.IVORY)
	for i in range(32):
		var angle := TAU * i / 32.0
		var dir := Vector2.from_angle(angle)
		plate(pivot + Vector3(dir.x * 0.415, dir.y * 0.415, 0.037), Vector3(0.083, 0.025, 0.023), 0.006, Finish.RUBY if i % 8 == 0 else Finish.GOLD, angle)
	pass


## A polished pin with a tapered nose. Only the wider shoulder stops at
## the first knuckle. The working diameter clears every bore by 0.01.
func key() -> void:
	base = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	lathe(Vector3.ZERO, PackedVector2Array([
		Vector2(0, -1.007), Vector2(0.205, -1.007), Vector2(0.235, -0.962), Vector2(0.235, -0.894),
		Vector2(0.111, -0.894), Vector2(0.111, 0.884), Vector2(0.065, 1.023), Vector2(0, 1.043)
	]), Finish.STEEL, 32)
	base = Transform3D.IDENTITY
	plate(Vector3(0, 1.064, 0.123), Vector3(0.626, 0.325, 0.261), 0.096, Finish.GOLD)
	plate(Vector3(0, 1.061, 0.261), Vector3(0.516, 0.169, 0.055), 0.052, Finish.BLUED)
	jewel(Vector3(0, 1.063, 0.28), 0.127, Finish.RUBY)
	pass


## The two cams close across the pin. Half-diamonds at their tips become
## a single faceted stone when the stops touch on the centre line.
func cam() -> void:
	teeth(16, 0.326, 0.152, 0.002, 0.17, Finish.BRONZE)
	ring(Vector3(0, 0, 0.103), 0.055, 0.281, 0.113, Finish.GOLD)
	ring(Vector3(0, 0, 0.168), 0.062, 0.224, 0.05, Finish.BLUED)
	jewel(Vector3(0, 0, 0.183), 0.154, Finish.RUBY)
	pass


func tongue() -> void:
	var path := PackedVector2Array([
		Vector2(-0.27, -0.237), Vector2(0.27, -0.237), Vector2(0.47, -0.167),
		Vector2(0.587, -0.167), Vector2(CAM, -0.36), Vector2(CAM, 0.36),
		Vector2(0.587, 0.167), Vector2(0.47, 0.167), Vector2(0.27, 0.237), Vector2(-0.27, 0.237)
	])
	cut(path, 0.041, 0.139, 0.034, Finish.GOLD)
	plate(Vector3(0.447, 0, 0.111), Vector3(0.345, 0.12, 0.041), 0.04, Finish.ENAMEL)
	plate(Vector3(0.454, 0, 0.132), Vector3(0.264, 0.044, 0.023), 0.014, Finish.LUME)
	cut(PackedVector2Array([Vector2(CAM - 0.249, 0), Vector2(CAM, -0.258), Vector2(CAM, 0.258)]), 0.135, 0.077, 0.034, Finish.CRYSTAL)
	pass


## The inner race is carried up on the ends of the nine inner rails.
func track() -> void:
	ring(Vector3.ZERO, 1.403, 1.927, 0.179, Finish.BRONZE, 144)
	ring(Vector3(0, 0, 0.116), 1.426, 1.866, 0.099, Finish.BLUED, 144)
	ring(Vector3(0, 0, 0.163), 1.407, 1.502, 0.083, Finish.GOLD, 144)
	for i in range(9):
		var dir := Vector2.UP.rotated(i * Motion.ANGLE) * AXLE
		ring(Vector3(dir.x, dir.y, 0.19), 0.0, 0.089, 0.28, Finish.STEEL, 18)
	pass


func rotor() -> void:
	teeth(ROTOR_TEETH, RACE, 1.79, -0.063, 0.149, Finish.GOLD)
	ring(Vector3.ZERO, 1.389, 1.891, 0.127, Finish.BRONZE, 144)
	ring(Vector3(0, 0, 0.073), 1.462, 1.809, 0.061, Finish.ENAMEL, 144)
	ring(Vector3(0, 0, 0.093), 1.808, 1.888, 0.049, Finish.IVORY, 144)
	ring(Vector3(0, 0, 0.09), 1.374, 1.466, 0.067, Finish.GOLD, 144)
	for i in range(9):
		var a := i * Motion.ANGLE
		var u := Vector2.UP.rotated(a)
		var p := Vector3(u.x, u.y, 0.0) * AXLE
		plate(p + Vector3.BACK * 0.121, Vector3(0.29, 0.29, 0.083), 0.048, Finish.GOLD, a + PI * 0.25)
		jewel(p + Vector3.BACK * 0.184, 0.131, Finish.RUBY)
		for j in range(1, 10):
			var angle := a + j * Motion.ANGLE * 0.1
			var d := Vector2.UP.rotated(angle)
			var position := Vector3(d.x, d.y, 0) * AXLE
			plate(position + Vector3.BACK * 0.111, Vector3(0.031, 0.198 if j == 5 else 0.094, 0.046), 0.01, Finish.GOLD, angle)
	pass


## All blades share one spiral cut. Its opposite edge is an exact
## rotation of the first by one pitch, down to the point at the axle.
func blade_point(t: float, side: float) -> Vector2:
	var angle := 0.594 * (t - 1.0) + side * Motion.ANGLE * 0.5
	return Vector2.UP.rotated(angle) * (t * 1.765) - Vector2.UP * AXLE


func iris() -> void:
	var leaf := PackedVector2Array([blade_point(0, 0)])
	for i in range(1, 33):
		leaf.append(blade_point(i / 32.0, -1.0))
	for i in range(32, 0, -1):
		leaf.append(blade_point(i / 32.0, 1.0))
	cut(leaf, 0.0, 0.048, 0.013, Finish.BLUED)
	for stripe: float in [-0.84, 0.501]:
		var trace := PackedVector2Array()
		for i in range(4, 32):
			trace.append(blade_point(i / 32.0, stripe - 0.033))
		for i in range(31, 3, -1):
			trace.append(blade_point(i / 32.0, stripe + 0.033))
		cut(trace, 0.026, 0.009, 0.001, Finish.GOLD if stripe < 0.0 else Finish.JADE)
	var p := blade_point(0.643, -0.061)
	plate(Vector3(p.x, p.y, 0.037), Vector3(0.147, 0.147, 0.026), 0.033, Finish.GOLD, PI * 0.25)
	jewel(Vector3(p.x, p.y, 0.052), 0.067, Finish.JADE)
	pass


func bolt() -> void:
	plate(Vector3(0.0, 0, -0.084), Vector3(0.278, 1.574, 0.153), 0.067, Finish.BRONZE)
	plate(Vector3(0, 0.103, 0.016), Vector3(0.209, 1.308, 0.064), 0.058, Finish.GOLD)
	plate(Vector3(0, 0.079, 0.048), Vector3(0.083, 0.9, 0.048), 0.031, Finish.BLUED)
	plate(Vector3(0, 0.127, 0.082), Vector3(0.043, 0.806, 0.028), 0.014, Finish.LUME)
	jewel(Vector3(0, -0.544, 0.054), 0.157, Finish.JADE)
	plate(Vector3(0, 0.763, 0.07), Vector3(0.395, 0.326, 0.16), 0.072, Finish.GOLD)
	plate(Vector3(0, 0.753, 0.164), Vector3(0.308, 0.107, 0.063), 0.038, Finish.ENAMEL)
	# A narrow dog fits into every sixth tooth space. The wide shoulders
	# stop five thousandths of a pitch short of the two adjacent lands.
	cut(PackedVector2Array(DOG), -0.009, 0.102, 0.012, Finish.STEEL)
	pass


## Unit length along Z, with a steel rod, lacquered sleeve and turned
## collars. Both mounting centres are taken from the actual assemblies.
func strut() -> void:
	ring(Vector3(0, 0, 0.718), 0.0, 0.049, 0.564, Finish.STEEL, 16)
	ring(Vector3(0, 0, 0.262), 0.0, 0.086, 0.524, Finish.BRONZE, 16)
	ring(Vector3(0, 0, 0.259), 0.083, 0.089, 0.358, Finish.ENAMEL, 16)
	for z: float in [0.051, 0.14, 0.435, 0.505, 0.96]:
		ring(Vector3(0, 0, z), 0.042, 0.101, 0.066, Finish.GOLD, 16)
	pass


## Slot on the beam for the moving bolt. The arch passes over the body
## of the slider, leaving its narrow working face and jewel exposed.
func mortise() -> void:
	plate(Vector3(0, 0.416, 0.14), Vector3(0.519, 1.124, 0.226), 0.116, Finish.BRONZE)
	plate(Vector3(0, 0.414, 0.248), Vector3(0.34, 0.958, 0.062), 0.109, Finish.INK)
	for side: float in [-1.0, 1.0]:
		var x := side * 0.211
		plate(Vector3(x, 0.392, 0.353), Vector3(0.116, 1.061, 0.276), 0.033, Finish.GOLD)
		plate(Vector3(x, 0.379, 0.498), Vector3(0.063, 0.952, 0.021), 0.013, Finish.BLUED)
		for y: float in [0.003, 0.791]:
			screw(Vector3(x, y, 0.527), 0.051, y * 4.1 + side)
	plate(Vector3(0, 0.698, 0.574), Vector3(0.548, 0.165, 0.144), 0.07, Finish.GOLD)
	plate(Vector3(0, 0.698, 0.656), Vector3(0.387, 0.088, 0.043), 0.029, Finish.ENAMEL)
	pass


## A segmented cap over the graduated inner race. Its nine keys sit
## flush until the pressure pulse lifts them off the face of the dial.
func vent() -> void:
	var center := Vector2(0, AXLE)
	var edge := Motion.ANGLE * 0.5
	arc(center, 1.374, 1.903, -edge, edge, 0.0, 0.174, Finish.BRONZE, 36)
	arc(center, 1.427, 1.851, -edge + 0.009, edge - 0.009, 0.081, 0.071, Finish.BLUED, 32)
	arc(center, 1.391, 1.466, -edge, edge, 0.096, 0.053, Finish.IVORY, 32)
	arc(center, 1.826, 1.901, -edge, edge, 0.096, 0.053, Finish.GOLD, 32)
	for side: float in [-1.0, 1.0]:
		for j in range(5):
			var a := side * (0.124 + 0.045 * j)
			var p := center + Vector2.UP.rotated(a) * AXLE
			var length := 0.284 if j == 2 else (0.179 if j == 0 or j == 4 else 0.115)
			plate(Vector3(p.x, p.y, 0.122), Vector3(0.047, length, 0.048), 0.017, Finish.GOLD, a + 0.174 * side)
		var end := center + Vector2.UP.rotated(side * 0.321) * AXLE
		screw(Vector3(end.x, end.y, 0.118), 0.053, 0.56 * side)
	plate(Vector3(0, 0, 0.132), Vector3(0.312, 0.312, 0.126), 0.051, Finish.GOLD, PI * 0.25)
	ring(Vector3(0, 0, 0.199), 0.0, 0.175, 0.061, Finish.ENAMEL, 28)
	jewel(Vector3(0, 0, 0.236), 0.124, Finish.JADE)
	pass
