extends RefCounted

## The two guardians share one sculpture. +X points to the nose, the spine
## runs down -X. UV2.x binds each vertex to a distance along that spine.
## UV2.y carries secondary motion from the roots to the tips of the whiskers.
enum Part { HIDE, GOLD, IVORY, INK, EYE, MANE, GUM, SCALE, GEM, LIMB, SCUTE, ENAMEL, NOSTRIL, THROAT, HORN, TALON, ARMOUR, FIN }
const EYE := Vector3(0.316, 0.092, 0.401)
const LENGTH := 14.0
const FORELEG := 2.84
const OFFSET := 0.435
const SOCKET := Vector3(0.0, -0.038, -0.208)
const FAN: Array[float] = [-0.877, -0.259, 0.37, 1.423]
const REACH: Array[float] = [0.91, 1.087, 1.0, 0.76]
const FINGERS := 4
const RINGS := 32
const SECTIONS := 192

var positions := PackedVector3Array()
var normals := PackedVector3Array()
var coords := PackedVector2Array()
var joints := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var joint := 0.0
var movement := 0.0
var forearm := 0.0
var digit := 0


## Pure geometry, safe to prepare in a worker while the beads enter.
func carve() -> Array:
	skull()
	trunk()
	plates()
	for side: float in [-1.0, 1.0]:
		face(side)
		antler(side)
		mane(side)
		whiskers(side)
		leg(side, FORELEG, false)
		leg(side, 7.41, true)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_TEX_UV2] = joints
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func vertex(point: Vector3, normal: Vector3, uv: Vector2, part: Part) -> void:
	positions.append(point)
	normals.append(normal.normalized())
	coords.append(uv)
	var bend := smoothstep(0.31, 0.51, uv.x) if forearm < 0.0 else forearm
	colors.append(Color(float(part) / 255.0, bend, float(digit) / 255.0))
	var bind := clampf(-point.x, 0.0, LENGTH) if joint < 0.0 else joint
	joints.append(Vector2(bind, movement))
	pass


func stitch(first: int, count: int) -> void:
	for i in range(count):
		var a := first + i
		var b := a + count + 1
		indices.append(a)
		indices.append(b)
		indices.append(b + 1)
		indices.append(a)
		indices.append(b + 1)
		indices.append(a + 1)
	pass


func oval(center: Vector3, radii: Vector3, part: Part, tilt: float = 0.0, sides: int = 16, yaw: float = 0.0) -> void:
	var axes := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt)
	var rings := sides / 2
	for i in range(rings + 1):
		var phi := PI * (float(i) / rings - 0.5)
		var first := positions.size()
		for j in range(sides + 1):
			var theta := TAU * float(j) / sides
			var n := Vector3(sin(phi), cos(phi) * cos(theta), cos(phi) * sin(theta))
			vertex(center + axes * (n * radii), axes * (n / radii), Vector2(float(i) / rings, float(j) / sides), part)
		if i > 0:
			stitch(first - sides - 1, sides)
	pass


## Sweep an elliptical cross-section along a Catmull-Rom spline. Transport
## the section's normal down the spine to keep long, flat manes from twisting.
func sweep(points: Array[Vector3], radii: Array[float], part: Part, thickness: float = 1.0, flutter: float = 0.0, sides: int = 12, steps: int = 4) -> void:
	var end := points.size() - 1
	var count := steps * end
	var path := PackedVector3Array()
	var sizes := PackedFloat32Array()
	for i in range(count + 1):
		var k := mini(end - 1, i / steps)
		var a := maxi(0, k - 1)
		var b := mini(end, k + 2)
		var u := float(i) / steps - k
		path.append(points[k].cubic_interpolate(points[k + 1], points[a], points[b], u))
		sizes.append(maxf(0.001, cubic_interpolate(radii[k], radii[k + 1], radii[a], radii[b], u)))
	var depth := Vector3.BACK
	var root_motion := movement
	for i in range(count + 1):
		var u := float(i) / count
		var a := maxi(0, i - 1)
		var b := mini(count, i + 1)
		var tangent := path[b] - path[a]
		var slope := (sizes[b] - sizes[a]) / maxf(tangent.length(), 0.0001)
		tangent = tangent.normalized()
		if absf(depth.dot(tangent)) > 0.999:
			depth = Vector3.UP
		var width := depth.cross(tangent).normalized()
		depth = tangent.cross(width)
		var first := positions.size()
		movement = root_motion + u * u * flutter
		for j in range(sides + 1):
			var arc := Vector2.from_angle(TAU * float(j) / sides)
			var offset := width * arc.x + depth * (arc.y * thickness)
			var normal := width * arc.x + depth * (arc.y / thickness) - slope * tangent
			vertex(path[i] + sizes[i] * offset, normal, Vector2(u, float(j) / sides), part)
		if i > 0:
			stitch(first - sides - 1, sides)
	movement = root_motion
	pass


func skull() -> void:
	joint = 0.0
	# Forehead, bridge of the nose and the upturned muzzle.
	sweep([Vector3(-0.54, 0, 0), Vector3(-0.24, 0.045, 0), Vector3(0.10, 0.048, 0), Vector3(0.34, 0.022, 0), Vector3(0.66, -0.014, 0), Vector3(0.9, 0.025, 0), Vector3(1.04, 0.018, 0)],
			[0.22, 0.389, 0.355, 0.216, 0.151, 0.175, 0.018], Part.HIDE, 1.13, 0, 28, 6)
	oval(Vector3(0.879, 0.074, 0), Vector3(0.171, 0.103, 0.212), Part.ENAMEL, -0.14, 32)
	oval(Vector3(0.181, 0.37, 0), Vector3(0.147, 0.068, 0.117), Part.GOLD, -0.57, 36)
	oval(Vector3(0.229, 0.406, 0), Vector3(0.112, 0.063, 0.075), Part.GEM, -0.71, 40)
	sweep([Vector3(0.106, 0.401, 0), Vector3(0.26, 0.31, 0), Vector3(0.427, 0.199, 0), Vector3(0.602, 0.164, 0), Vector3(0.803, 0.159, 0)],
			[0.003, 0.039, 0.059, 0.034, 0.001], Part.ENAMEL, 1.28, 0.0, 28, 7)
	# Behind the canines the dark palate stays fixed to the maxilla.
	oval(Vector3(0.184, -0.172, 0), Vector3(0.112, 0.164, 0.221), Part.THROAT, -0.37, 28)
	sweep([Vector3(0.191, -0.124, 0), Vector3(0.385, -0.09, 0), Vector3(0.698, -0.087, 0), Vector3(0.903, -0.082, 0)],
			[0.108, 0.096, 0.083, 0.067], Part.THROAT, 1.84, 0.0, 24, 6)
	# The jaw, tongue and lower teeth share a pivot near the cheek.
	movement = -1.0
	sweep([Vector3(-0.18, -0.12, 0), Vector3(0.14, -0.218, 0), Vector3(0.62, -0.306, 0), Vector3(0.85, -0.30, 0), Vector3(0.96, -0.26, 0)],
			[0.125, 0.115, 0.084, 0.093, 0.046], Part.GOLD, 2.0, 0.0, 24, 6)
	oval(Vector3(0.897, -0.296, 0), Vector3(0.11, 0.068, 0.19), Part.GOLD, 0.21, 24)
	sweep([Vector3(0.02, -0.11, 0), Vector3(0.28, -0.20, 0), Vector3(0.61, -0.245, 0), Vector3(0.79, -0.17, 0)],
			[0.068, 0.066, 0.049, 0.004], Part.GUM, 1.62, 0.0, 22, 6)
	for i in range(5):
		var shift := float(i - 2) * 0.035
		sweep([Vector3(0.77, -0.346, shift), Vector3(0.73 + shift, -0.55, shift), Vector3(0.49, -0.70 - shift, shift), Vector3(0.305 + shift, -0.654 - shift, shift), Vector3(0.18, -0.768 + shift, shift)],
				[0.03, 0.048, 0.036, 0.017, 0.001], Part.MANE, 0.64, 0.0, 8)
	movement = 0.0
	pass


func face(s: float) -> void:
	joint = 0.0
	# The eye socket faces both the side and the front of the head.
	# The raised lip of the socket sits underneath two sweeping brows.
	oval(Vector3(0.012, -0.056, s * 0.297), Vector3(0.298, 0.23, 0.138), Part.HIDE, 0.12, 28)
	movement = -3.0
	oval(Vector3(0.266, 0.095, s * 0.361), Vector3(0.195, 0.136, 0.101), Part.INK, -0.33, 32, s * 0.82)
	oval(EYE * Vector3(1.0, 1.0, s), Vector3(0.151, 0.104, 0.09), Part.EYE, -0.32, 40, s * 0.82)
	movement = 0.0
	sweep([Vector3(0.456, 0.053, s * 0.18), Vector3(0.41, 0.129, s * 0.308), Vector3(0.278, 0.22, s * 0.442), Vector3(0.069, 0.272, s * 0.50), Vector3(-0.244, 0.398, s * 0.581), Vector3(-0.511, 0.602, s * 0.657)],
			[0.034, 0.062, 0.086, 0.062, 0.035, 0.002], Part.GOLD, 1.0, 0, 26, 10)
	sweep([Vector3(0.448, 0.104, s * 0.18), Vector3(0.325, 0.217, s * 0.313), Vector3(0.208, 0.276, s * 0.406), Vector3(0.049, 0.33, s * 0.497), Vector3(-0.176, 0.539, s * 0.516)],
			[0.009, 0.027, 0.042, 0.03, 0.001], Part.ENAMEL, 0.64, 0, 14, 6)
	sweep([Vector3(0.403, 0.02, s * 0.277), Vector3(0.336, -0.037, s * 0.365), Vector3(0.196, -0.021, s * 0.46), Vector3(0.036, 0.064, s * 0.511), Vector3(-0.228, 0.159, s * 0.665)],
			[0.013, 0.031, 0.029, 0.033, 0.002], Part.GOLD, 0.88, 0, 14, 6)
	regalia(s)
	muzzle(s)
	# Two pairs of long canines and the smaller points between them.
	for i in range(6):
		var x := 0.338 + 0.109 * i
		var long_tooth := i == 0 or i == 5
		var length := 0.207 if long_tooth else 0.087
		var z := s * (0.178 - i * 0.008)
		sweep([Vector3(x, -0.07, z), Vector3(x + 0.005, -0.138, z), Vector3(x - 0.052, -0.103 - length, z)],
				[0.043, 0.034 if long_tooth else 0.024, 0.001], Part.IVORY, 1.0, 0, 16, 6)
		movement = -1.0
		sweep([Vector3(x, -0.29, z), Vector3(x + 0.021, -0.22, z * 0.963), Vector3(x - 0.031, -0.158 if i != 4 else -0.078, z * 0.85)],
				[0.042, 0.029, 0.001], Part.IVORY, 0.97, 0, 14, 6)
		movement = 0.0
	pass


## A ridge of overlapping metal leaves extends from the forehead gem
## down the bridge. The outer lobes continue past the cheeks into the mane.
func regalia(s: float) -> void:
	# A tapered setting leaves the stone exposed on the frontal charge.
	sweep([Vector3(0.073, 0.423, 0.004*s), Vector3(0.16, 0.421, 0.088*s), Vector3(0.271, 0.368, 0.096*s), Vector3(0.369, 0.305, 0.048*s), Vector3(0.547, 0.211, 0.002*s)],
			[0.003, 0.019, 0.018, 0.014, 0.002], Part.GOLD, 0.91, 0, 14, 7)
	sweep([Vector3(0.293, 0.357, 0.021*s), Vector3(0.398, 0.281, 0.070*s), Vector3(0.517, 0.218, 0.057*s), Vector3(0.746, 0.171, 0.003*s)],
			[0.002, 0.015, 0.011, 0.001], Part.GOLD, 0.92, 0, 12, 6)
	sweep([Vector3(-0.286, 0.31, s * 0.202), Vector3(-0.048, 0.396, s * 0.158), Vector3(0.148, 0.376, s * 0.127), Vector3(0.286, 0.282, s * 0.072), Vector3(0.459, 0.236, s * 0.024)],
			[0.009, 0.034, 0.026, 0.016, 0.002], Part.GOLD, 0.66)
	for i in range(4):
		var z := float(i) / 3.0
		var ridge: Array[Vector3] = [
			Vector3(0.29 + 0.39*z, 0.256 - 0.109*z, 0.01*s),
			Vector3(0.256 + 0.372*z, 0.247 - 0.116*z, 0.098*s),
			Vector3(0.179 + 0.422*z, 0.279 - 0.185*z, (0.233 - 0.055*z)*s),
			Vector3(0.024 + 0.52*z, 0.34 - 0.269*z, (0.336 - 0.155*z)*s)]
		if i == 0:
			var temple: Array[Vector3] = [
				Vector3(0.212, 0.413, 0.055*s), Vector3(0.217, 0.337, 0.136*s),
				Vector3(0.149, 0.299, 0.234*s), Vector3(0.038, 0.288, 0.32*s),
				Vector3(-0.106, 0.357, 0.289*s), Vector3(-0.159, 0.314, 0.227*s)]
			sweep(temple, [0.001, 0.027, 0.024, 0.032, 0.026, 0.002], Part.ENAMEL, 0.72, 0.0, 16, 8)
			for k in range(1, 5):
				temple[k].y += 0.019
				temple[k].z += 0.012*s
			sweep(temple, [0.001, 0.011, 0.012, 0.016, 0.011, 0.002], Part.GOLD, 0.81, 0.0, 14, 8)
		else:
			sweep(ridge, [0.003, 0.021, 0.018, 0.001], Part.GOLD, 0.7, 0.0, 16, 8)
		var edge := -0.061 - 0.058*i
		var leaf: Array[Vector3] = [
			Vector3(0.189, edge + 0.034, s*0.331), Vector3(0.062, edge, s*0.421),
			Vector3(-0.087, edge + 0.065, s*(0.577 - 0.017*i)), Vector3(-0.34, edge * 1.74 + 0.11, s*(0.87 - 0.027*i))]
		sweep(leaf, [0.018, 0.064, 0.052, 0.002], Part.ENAMEL, 0.76, 0.17, 12, 5)
		for j in range(1, 3):
			leaf[j].x += 0.044
			leaf[j].z += 0.029 * s
		sweep(leaf, [0.003, 0.019, 0.01, 0.001], Part.GOLD, 0.79, 0.17, 10, 5)
	pass


func muzzle(s: float) -> void:
	oval(Vector3(0.916, 0.079, s * 0.169), Vector3(0.142, 0.097, 0.096), Part.GOLD, -0.24, 32, s * 0.7)
	oval(Vector3(0.996, 0.111, s * 0.216), Vector3(0.051, 0.039, 0.03), Part.NOSTRIL, -0.41, 32, s * 1.06)
	sweep([Vector3(1.039, 0.099, s * 0.171), Vector3(1.016, 0.155, s * 0.202), Vector3(0.942, 0.169, s * 0.242), Vector3(0.837, 0.068, s * 0.27), Vector3(0.744, 0.021, s * 0.232)],
			[0.008, 0.022, 0.024, 0.017, 0.001], Part.GOLD, 1.0, 0.0, 12, 7)
	sweep([Vector3(0.107, -0.107, s * 0.305), Vector3(0.355, -0.092, s * 0.171), Vector3(0.672, -0.105, s * 0.146), Vector3(0.921, -0.095, s * 0.137), Vector3(1.012, -0.048, 0)],
			[0.042, 0.056, 0.042, 0.028, 0.011], Part.THROAT)
	sweep([Vector3(-0.10, -0.015, s * 0.427), Vector3(0.178, -0.138, s * 0.352), Vector3(0.394, -0.069, s * 0.212), Vector3(0.716, -0.088, s * 0.177), Vector3(0.956, -0.047, s * 0.138), Vector3(1.041, 0.012, 0.0)],
			[0.009, 0.049, 0.041, 0.049, 0.038, 0.021], Part.GOLD, 1.17, 0, 20, 6)
	movement = -1.0
	sweep([Vector3(0.092, -0.178, s * 0.18), Vector3(0.353, -0.24, s * 0.171), Vector3(0.695, -0.256, s * 0.142), Vector3(0.926, -0.246, s * 0.137)],
			[0.067, 0.056, 0.043, 0.03], Part.THROAT)
	sweep([Vector3(0.154, -0.23, s * 0.189), Vector3(0.383, -0.258, s * 0.201), Vector3(0.723, -0.279, s * 0.171), Vector3(0.948, -0.252, s * 0.139), Vector3(0.985, -0.252, 0.0)],
			[0.008, 0.029, 0.028, 0.022, 0.012], Part.GOLD, 1.06, 0.0, 14, 6)
	movement = 0.0
	pass


func antler(s: float) -> void:
	var root := Vector3(-0.174, 0.276, 0.232 * s)
	sweep([root, Vector3(-0.349, 0.614, 0.367*s), Vector3(-0.694, 0.733, 0.458*s), Vector3(-1.035, 0.924, 0.484*s), Vector3(-1.219, 1.183, 0.52*s)],
			[0.123, 0.083, 0.062, 0.043, 0.002], Part.HORN, 1.0, 0, 32, 12)
	sweep([Vector3(-0.47, 0.65, 0.401*s), Vector3(-0.589, 0.805, 0.41*s), Vector3(-0.55, 1.056, 0.45*s), Vector3(-0.603, 1.21, 0.466*s)],
			[0.067, 0.047, 0.024, 0.002], Part.HORN, 1.0, 0, 20, 9)
	sweep([Vector3(-0.844, 0.788, 0.473*s), Vector3(-1.12, 0.833, 0.53*s), Vector3(-1.546, 0.93, 0.59*s)],
			[0.054, 0.034, 0.002], Part.HORN, 1.0, 0, 16, 8)
	sweep([Vector3(-0.321, 0.184, 0.308*s), Vector3(-0.654, 0.299, 0.523*s), Vector3(-0.891, 0.551, 0.642*s)],
			[0.049, 0.141, 0.001], Part.HIDE, 0.53)
	sweep([Vector3(-0.32, 0.16, 0.338*s), Vector3(-0.654, 0.274, 0.593*s), Vector3(-0.849, 0.516, 0.647*s)],
			[0.021, 0.065, 0.002], Part.GOLD, 0.41)
	pass


func mane(s: float) -> void:
	# Swept blades at the cheeks graduate into a fan below the jaw.
	for i in range(10):
		var f := float(i) / 9.0
		var start := Vector3(-0.12 + 0.23 * f, 0.205 - 0.43 * f, s * 0.355)
		var bend := 0.452 - 0.989 * f
		var tip := -1.59 + 0.68 * f + 0.18 * sin(i * 2.4)
		var arc: Array[Vector3] = [start, Vector3(-0.34, bend * 0.69, s * 0.49),
				Vector3(-0.62, bend, s * (0.52 + 0.08 * sin(i * 2.6))),
				Vector3(tip * 0.77, bend * 1.25 - 0.04, s * 0.41), Vector3(tip, bend * 1.8 + 0.162, s * 0.45)]
		sweep(arc, [0.032, 0.079, 0.062, 0.035, 0.002], Part.MANE, 0.82, 0.55, 14, 8)
		for k in range(4):
			arc[k].z += s * 0.048
		sweep(arc, [0.004, 0.017, 0.012, 0.009, 0.001], Part.GOLD, 0.65, 0.55, 10, 8)
	for i in range(6):
		var start := Vector3(-0.038 - 0.16 * i, 0.31, s * 0.084)
		var arch := 0.41 + 0.09 * sin(i * 5.0)
		sweep([start, start + Vector3(-0.14, 0.21, s * 0.046), start + Vector3(-0.52, arch, s * 0.149), start + Vector3(-0.87, arch - 0.08, s * 0.18), start + Vector3(-1.2, arch + 0.034, s * 0.28)],
				[0.072, 0.124, 0.094, 0.048, 0.002], Part.MANE if i % 2 else Part.GOLD, 0.54, 0.71, 16, 8)
	pass


func whiskers(s: float) -> void:
	var base := Vector3(0.837, 0.011, 0.226*s)
	var height := 0.69 + 0.078 * s
	sweep([base, Vector3(0.775, 0.188, s * 0.468), Vector3(0.357, height * 0.53, s * 0.597), Vector3(-0.35, height - 0.128, s * 0.733), Vector3(-1.08, height - 0.055, s * 0.612), Vector3(-1.805, height * 0.68, s * 0.446), Vector3(-2.07, height + 0.225, s * 0.23)],
			[0.038, 0.029, 0.022, 0.018, 0.014, 0.009, 0.001], Part.GOLD, 1.0, 1.0, 16, 18)
	sweep([base, Vector3(1.053, 0.053, s * 0.36), Vector3(1.22, -0.114, s * 0.418), Vector3(1.128, -0.442, s * 0.501), Vector3(0.65, -0.836, s * 0.612), Vector3(0.525, -1.156, s * 0.472), Vector3(0.788, -1.325, s * 0.385)],
			[0.032, 0.027, 0.023, 0.019, 0.014, 0.007, 0.001], Part.GOLD, 1.0, 1.0, 16, 18)
	pass


func leg(s: float, distance: float, rear: bool) -> void:
	joint = distance + (0.37 if rear else OFFSET) * s
	movement = -2.0
	var socket := Vector3(-joint, -0.038, s * 0.208)
	var elbow := socket + Vector3(0.24 if rear else -0.31, -0.37, s * 0.19)
	var paw := socket + Vector3((-0.14 if rear else 0.18) - 0.12 * s, -0.76 + 0.066 * s, s * 0.34)
	var wrist := elbow.lerp(paw, 0.83)
	var muscle := socket.lerp(elbow, 0.36) + Vector3(0.058, -0.047, 0.033 * s)
	# The upper arm and forearm share a ring of weighted vertices at the elbow.
	forearm = -1.0
	sweep([socket, muscle, elbow, elbow.lerp(paw, 0.34), wrist, paw],
			[0.139, 0.171, 0.117, 0.102, 0.072, 0.106], Part.LIMB, 0.94, 0, 20, 7)
	forearm = 0.0
	oval(muscle, Vector3(0.143, 0.176, 0.15), Part.LIMB, -0.41 if rear else 0.53)
	limb_scales(socket, elbow, muscle - socket.lerp(elbow, 0.36))
	forearm = 1.0
	oval(wrist, Vector3(0.113, 0.081, 0.108), Part.GOLD, -0.63 if rear else 0.63)
	oval(wrist + Vector3(0, 0, s * 0.096), Vector3.ONE * 0.039, Part.GEM)
	oval(elbow, Vector3(0.134, 0.143, 0.131), Part.ARMOUR, -0.32, 24)
	limb_scales(elbow, paw)
	if rear:
		oval(paw, Vector3(0.135, 0.107, 0.092), Part.HIDE, 0.33, 24)
		hind_claws(paw, s)
	else:
		movement = -2.375
		forepaw(paw, s)
		movement = -2.0
	forearm = 0.0
	digit = 0
	for i in range(3):
		var shift := float(i - 1) * 0.082
		sweep([elbow, elbow + Vector3(-0.18, shift, 0.088 * s), elbow + Vector3(-0.32, shift * 1.4, 0.064 * s), elbow + Vector3(-0.52 - shift, shift * 2.1 + 0.088, s * 0.03)],
				[0.072, 0.061, 0.037, 0.002], Part.MANE if i != 1 else Part.GOLD, 0.63, 0.0, 9)
	movement = 0.0
	pass


## Anchor each row to one bone. The upper scales follow the bulge of
## the muscle, the lower scales narrow into the wrist.
func limb_scales(root: Vector3, end: Vector3, swell: Vector3 = Vector3.ZERO) -> void:
	const ROWS := 7
	const SIDES := 8
	const STAGES := 7
	const SLICES := 10
	var axis := (end - root).normalized()
	var shoulder := not swell.is_zero_approx()
	var width := Vector3.BACK.cross(axis).normalized()
	var outer := axis.cross(width)
	for band in range(ROWS):
		for j in range(SIDES):
			var angle := (j + 0.5 * (band % 2)) * TAU / SIDES
			for k in range(STAGES + 1):
				var u := float(k) / STAGES
				var first := positions.size()
				var lift := sin(u * 2.048)
				for q in range(SLICES + 1):
					var v := 2.0 * q / SLICES - 1.0
					var phi := angle + v * (1.083 * PI / SIDES)
					var radial := width * cos(phi) + outer * sin(phi)
					var tangent := -width * sin(phi) + outer * cos(phi)
					var d := 0.011 + (band + u * (1.58 - 0.67 * v * v)) * (0.123 if shoulder else 0.105)
					var r := 0.126 - 0.052 * smoothstep(0.21, 0.81, d)
					r += (0.031 - 0.014 * v * v) * lift
					var p := root.lerp(end, d)
					if shoulder:
						var rise := sin(PI * smoothstep(0.0, 0.828, d))
						p += swell * rise
						r = 0.151 + 0.042 * rise - 0.024 * d + (0.043 - 0.021 * v * v) * lift
					p += r * radial
					var n := radial + 0.53 * v * lift * tangent - axis * (0.4 * cos(2.048 * u))
					vertex(p, n, Vector2(u, v), Part.SCUTE)
				if k > 0:
					stitch(first - SLICES - 1, SLICES)
	pass


func hind_claws(paw: Vector3, s: float) -> void:
	for i in range(FINGERS):
		digit = i + 1
		var spread := float(i) - 1.5
		var axis := Vector3.RIGHT.rotated(Vector3.BACK, -1.38 + spread * 0.64)
		var knuckle := paw + axis * 0.176 + Vector3(0, 0, 0.051 * s)
		var tip := knuckle + axis * 0.097 + Vector3(-0.039 * spread, -0.057, -0.016 * s)
		sweep([paw, knuckle, tip], [0.056, 0.046, 0.028], Part.LIMB, 1.0, 0, 18, 7)
		oval(knuckle, Vector3.ONE * 0.052, Part.ARMOUR, 0.0, 20)
		oval(tip, Vector3.ONE * 0.044, Part.GOLD, 0.0, 20)
		sweep([tip, tip + axis * 0.068 - Vector3(0.005 * spread, 0.008, 0.042 * s), tip + axis * 0.083 - Vector3(0.076 * spread, 0.042, 0.169 * s)],
				[0.042, 0.031, 0.001], Part.TALON, 0.86, 0, 20, 8)
	pass


## The three long fingers spread across the wrist. A shorter opposing
## digit hooks in from the side. The lens uses the very same nail tips.
static func finger_axis(i: int) -> Vector3:
	var angle := FAN[i]
	return Vector3(sin(angle), -cos(angle), 0.0)


static func finger_length(i: int) -> float:
	return REACH[i]


static func blade(i: int, s: float) -> PackedVector3Array:
	var finger := finger_axis(i)
	var l := finger_length(i)
	var spread := float(i) - 1.0
	var lateral := Vector3(-spread, 0.0, 0.0)
	var root := finger * (0.299 * l) + Vector3(0, 0, -0.011 * s)
	var tip := Vector3(0.0, 0.0, s)
	var curve := PackedVector3Array([root,
			root + 0.082 * l * finger + 0.023 * tip,
			root + 0.151 * l * finger + 0.098 * tip + 0.01 * lateral,
			root + 0.174 * l * finger + 0.214 * tip + 0.047 * lateral,
			root + 0.117 * l * finger + 0.342 * tip + 0.092 * lateral])
	if i == 3:
		curve[3] += Vector3(0.007, -0.048, -0.04*s)
		curve[4] += Vector3(0.035, -0.054, -0.082*s)
	return curve


## Overlapping rings at the carpus, scutes on each phalanx and a
## continuous, tapered hook. Distal motion pivots about the palm.
func forepaw(paw: Vector3, s: float) -> void:
	oval(paw, Vector3(0.164, 0.136, 0.101), Part.LIMB, 0.13, 28)
	var pad := paw + Vector3(-0.014, 0.009, 0.082 * s)
	oval(pad, Vector3(0.113, 0.102, 0.049), Part.ENAMEL, -0.12, 28)
	for i in range(6):
		var a := TAU * i / 6.0
		var q := Vector3(cos(a), sin(a), 0.0)
		var ridge := pad + q * 0.092
		oval(ridge, Vector3(0.056, 0.038, 0.036), Part.ARMOUR, a - 0.31, 18)
		oval(ridge + q * 0.021, Vector3(0.031, 0.039, 0.039), Part.GOLD, a - 0.31, 18)
	oval(pad + Vector3(0, 0, s*0.035), Vector3(0.078, 0.074, 0.033), Part.GOLD, -0.13, 24)
	oval(pad + Vector3(0, 0, s*0.061), Vector3(0.058, 0.056, 0.027), Part.GEM, -0.13, 26)
	oval(paw + Vector3(-0.029, 0.018, -0.064*s), Vector3(0.132, 0.111, 0.074), Part.ARMOUR, 0.31, 24)
	oval(paw + Vector3(-0.019, 0.035, -0.113*s), Vector3(0.079, 0.072, 0.038), Part.GOLD, 0.31, 24)
	oval(paw + Vector3(-0.017, 0.037, -0.141*s), Vector3(0.052, 0.058, 0.027), Part.GEM, 0.31, 24)
	for i in range(FINGERS):
		digit = i + 1
		var axis := finger_axis(i)
		var length := finger_length(i)
		var knuckle := paw + axis * 0.167 * length - Vector3(0, 0, 0.052 * s)
		var nail := blade(i, s)
		var root := paw + nail[0]
		var heel := paw + axis * 0.092 - Vector3(0, 0, 0.013 * s)
		sweep([paw, heel, knuckle, knuckle.lerp(root, 0.56), root],
				[0.071, 0.082, 0.072, 0.053, 0.065], Part.LIMB, 0.91, 0, 20, 7)
		var angle := atan2(axis.y, axis.x)
		for j in range(3):
			var q := knuckle.lerp(root, 0.41 * j)
			var r := 0.078 - 0.005 * j
			oval(q, Vector3(0.057, r, 0.927 * r), Part.ARMOUR, angle, 20)
			oval(q + 0.024 * axis, Vector3(0.029, r, 0.955*r), Part.GOLD, angle, 20)
		var curve: Array[Vector3] = []
		for p: Vector3 in nail:
			curve.append(paw + p)
		sweep(curve, [0.057, 0.055, 0.041, 0.023, 0.0008], Part.TALON, 0.87, 0.0, 26, 10)
	digit = 0
	pass


static func girth(d: float) -> float:
	var swell := 0.304 + 0.038 * sin(d * 1.25) + 0.048 * exp(-d * 1.42)
	return swell * (1.0 - 0.97 * smoothstep(6.0, LENGTH, d))


func trunk() -> void:
	joint = -1.0
	for i in range(SECTIONS + 1):
		var d := float(i) / SECTIONS * LENGTH
		var radius := girth(d)
		var first := positions.size()
		for j in range(RINGS + 1):
			var v := float(j) / RINGS
			var normal := Vector3(0, cos(TAU * v), -sin(TAU * v))
			vertex(Vector3(-d, 0, 0) + radius * normal, normal, Vector2(d, v), Part.SCALE)
		if i > 0:
			stitch(first - RINGS - 1, RINGS)
	# Scalloped dorsal crest and two fine lateral ridges.
	for i in range(54):
		var d := 0.56 + 0.23 * i
		var r := girth(d)
		var base := Vector3(-d, r * 0.82, 0.0)
		var height := 1.06 + 0.178 * sin(i * 2.2) + 0.087 * cos(i * 0.94)
		var fin: Array[Vector3] = [base, base + Vector3(-0.26, 0.31, 0.0) * r,
				base + Vector3(-0.522, 0.61, 0.0) * r, base + Vector3(-0.98, height * 0.84, 0.0) * r,
				base + Vector3(-1.486, height, 0.0) * r]
		sweep(fin, [0.424 * r, 0.387 * r, 0.28 * r, 0.119 * r, 0.001], Part.FIN, 0.413, 0.0, 20, 7)
	for s: float in [-1.0, 1.0]:
		var line: Array[Vector3] = []
		var profile: Array[float] = []
		for i in range(48):
			var d := LENGTH * float(i) / 47.0
			line.append(Vector3(-d, -girth(d) * 0.48, s * girth(d) * 0.866))
			profile.append(girth(d) * 0.058)
		sweep(line, profile, Part.GOLD, 1.0, 0.0, 6, 3)
	for i in range(19):
		var angle := TAU * i / 19.0
		var axis := Vector3(0.0, cos(angle), sin(angle))
		var root := Vector3(-12.1, 0, 0)
		var length := 1.94 + 0.46 * cos(2.49 * i)
		sweep([root, root + Vector3.LEFT * 0.53 + axis * 0.154, root + Vector3.LEFT * 0.96 + axis * 0.27, root + Vector3.LEFT * 1.36 + axis * 0.28, root + Vector3.LEFT * length + axis * 0.42 + Vector3.UP * 0.13],
				[0.042, 0.081, 0.094, 0.042, 0.001], Part.GOLD if i % 3 == 1 else Part.MANE, 0.44, 0.79, 8)
	pass


## Each scale is a cambered plate with a rounded, overhanging rear edge.
## Bind each vertex separately so scales follow the spine even at tight bends.
func plates() -> void:
	joint = -1.0
	const ROWS := 14
	const COLUMNS := 61
	const STEPS := 10
	const SLICES := 14
	const PITCH := 0.192
	const WIDTH := PI * 1.10 / ROWS
	for row in range(ROWS):
		var theta := TAU * row / ROWS
		if cos(theta) < -0.71:
			continue
		for col in range(COLUMNS):
			var start := 0.18 + (col + 0.5 * (row % 2)) * PITCH
			for i in range(STEPS + 1):
				var u := float(i) / STEPS
				var crown := sin(2.38 * u)
				var first := positions.size()
				for j in range(SLICES + 1):
					var s := 2.0 * j / SLICES - 1.0
					var phi := theta + WIDTH * s
					var radial := Vector3(0, cos(phi), -sin(phi))
					var across := Vector3(0, -sin(phi), -cos(phi))
					var d := start + u * PITCH * (1.36 - 0.58 * s * s)
					var r := girth(d)
					var lift := (0.138 - 0.10 * s * s) * crown - 0.013
					lift += 0.017 * (1.0 - s * s) * exp(-pow((u - 0.876) * 18.0, 2.0))
					var normal := radial + across * (0.62 * s * crown)
					normal.x = 0.42 * cos(2.38 * u) * (r / 0.32) - 0.24 * smoothstep(0.842, 1.0, u)
					vertex(Vector3(-d, 0, 0) + radial * r * (1.0 + lift), normal, Vector2(u, s), Part.SCUTE)
				if i > 0:
					stitch(first - SLICES - 1, SLICES)
	pass
