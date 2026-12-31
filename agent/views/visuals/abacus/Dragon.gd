extends RefCounted

## The two guardians share one sculpture. +X points to the nose, the spine
## runs down -X. UV2.x binds each vertex to a distance along that spine.
## UV2.y carries secondary motion from the roots to the tips of the whiskers.
enum Part { HIDE, GOLD, IVORY, INK, EYE, MANE, GUM, SCALE, GEM, LIMB, SCUTE }
const LENGTH := 14.0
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
		leg(side, 2.84, false)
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


func oval(center: Vector3, radii: Vector3, part: Part, tilt: float = 0.0, sides: int = 16) -> void:
	var axes := Basis(Vector3.BACK, tilt)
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
	oval(Vector3(0.88, 0.088, 0), Vector3(0.17, 0.12, 0.243), Part.GOLD)
	oval(Vector3(0.045, 0.386, 0), Vector3(0.122, 0.064, 0.11), Part.GEM, -0.17)
	# The jaw, tongue and lower teeth share a pivot near the cheek.
	movement = -1.0
	sweep([Vector3(-0.18, -0.12, 0), Vector3(0.14, -0.218, 0), Vector3(0.62, -0.306, 0), Vector3(0.85, -0.30, 0), Vector3(0.96, -0.26, 0)],
			[0.125, 0.115, 0.075, 0.081, 0.016], Part.GOLD, 1.9)
	sweep([Vector3(0.02, -0.11, 0), Vector3(0.28, -0.20, 0), Vector3(0.61, -0.245, 0), Vector3(0.79, -0.17, 0)],
			[0.068, 0.073, 0.054, 0.005], Part.GUM, 1.9)
	for i in range(5):
		var shift := float(i - 2) * 0.035
		sweep([Vector3(0.77, -0.346, shift), Vector3(0.73 + shift, -0.55, shift), Vector3(0.49, -0.70 - shift, shift), Vector3(0.305 + shift, -0.654 - shift, shift), Vector3(0.18, -0.768 + shift, shift)],
				[0.03, 0.048, 0.036, 0.017, 0.001], Part.MANE, 0.64, 0.0, 8)
	movement = 0.0
	pass


func face(s: float) -> void:
	joint = 0.0
	# Malar ridge, slanted eye socket and a raised, bifurcating brow.
	oval(Vector3(0.01, -0.048, s * 0.298), Vector3(0.299, 0.228, 0.125), Part.HIDE, 0.12)
	movement = -3.0
	oval(Vector3(0.18, 0.085, s * 0.349), Vector3(0.16, 0.119, 0.067), Part.INK, -0.28)
	oval(Vector3(0.202, 0.069, s * 0.396), Vector3(0.106, 0.074, 0.052), Part.EYE, -0.31, 24)
	oval(Vector3(0.234, 0.056, s * 0.445), Vector3(0.011, 0.056, 0.009), Part.INK, -0.19)
	oval(Vector3(0.259, 0.083, s * 0.452), Vector3.ONE * 0.013, Part.IVORY)
	movement = 0.0
	sweep([Vector3(0.46, 0.078, s * 0.18), Vector3(0.292, 0.107, s * 0.373), Vector3(0.084, 0.209, s * 0.392), Vector3(-0.162, 0.244, s * 0.405), Vector3(-0.429, 0.429, s * 0.48)],
			[0.027, 0.059, 0.095, 0.053, 0.002], Part.GOLD, 1.0)
	sweep([Vector3(0.31, 0.024, s * 0.36), Vector3(0.17, -0.04, s * 0.412), Vector3(0.01, 0.016, s * 0.428), Vector3(-0.28, 0.08, s * 0.476)],
			[0.009, 0.022, 0.031, 0.003], Part.GOLD)
	oval(Vector3(0.908, 0.096, s * 0.197), Vector3(0.127, 0.091, 0.058), Part.GOLD, -0.16)
	oval(Vector3(0.945, 0.121, s * 0.24), Vector3(0.061, 0.039, 0.015), Part.INK, -0.52)
	sweep([Vector3(-0.10, -0.015, s * 0.427), Vector3(0.178, -0.138, s * 0.352), Vector3(0.394, -0.069, s * 0.212), Vector3(0.716, -0.088, s * 0.158), Vector3(0.992, -0.037, s * 0.14)],
			[0.009, 0.049, 0.034, 0.042, 0.023], Part.GOLD, 1.32)
	# Two pairs of long canines and the smaller points between them.
	for i in range(6):
		var x := 0.338 + 0.109 * i
		var long_tooth := i == 0 or i == 5
		var length := 0.186 if long_tooth else 0.084
		var z := s * (0.188 - i * 0.009)
		sweep([Vector3(x, -0.07, z), Vector3(x + 0.005, -0.138, z), Vector3(x - 0.052, -0.103 - length, z)],
				[0.043, 0.034 if long_tooth else 0.024, 0.001], Part.IVORY, 1.0, 0, 8, 3)
		movement = -1.0
		sweep([Vector3(x, -0.293, z), Vector3(x + 0.016, -0.221, z), Vector3(x - 0.013, -0.163 if i != 4 else -0.104, z)],
				[0.038, 0.021, 0.001], Part.IVORY, 0.82, 0, 10, 4)
		movement = 0.0
	pass


func antler(s: float) -> void:
	var root := Vector3(-0.174, 0.276, 0.232 * s)
	sweep([root, Vector3(-0.349, 0.614, 0.367*s), Vector3(-0.694, 0.733, 0.458*s), Vector3(-1.035, 0.924, 0.484*s), Vector3(-1.219, 1.183, 0.52*s)],
			[0.123, 0.083, 0.062, 0.043, 0.002], Part.GOLD, 1.0, 0, 16, 6)
	sweep([Vector3(-0.47, 0.65, 0.401*s), Vector3(-0.589, 0.805, 0.41*s), Vector3(-0.55, 1.056, 0.45*s), Vector3(-0.603, 1.21, 0.466*s)],
			[0.067, 0.047, 0.024, 0.002], Part.GOLD)
	sweep([Vector3(-0.844, 0.788, 0.473*s), Vector3(-1.12, 0.833, 0.53*s), Vector3(-1.546, 0.93, 0.59*s)],
			[0.054, 0.034, 0.002], Part.GOLD)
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
		sweep(arc, [0.032, 0.079, 0.062, 0.035, 0.002], Part.MANE, 0.82, 0.55, 10)
		for k in range(4):
			arc[k].z += s * 0.048
		sweep(arc, [0.004, 0.017, 0.012, 0.009, 0.001], Part.GOLD, 0.65, 0.55, 6)
	for i in range(6):
		var start := Vector3(-0.038 - 0.16 * i, 0.31, s * 0.084)
		var arch := 0.41 + 0.09 * sin(i * 5.0)
		sweep([start, start + Vector3(-0.14, 0.21, s * 0.046), start + Vector3(-0.52, arch, s * 0.149), start + Vector3(-0.87, arch - 0.08, s * 0.18), start + Vector3(-1.2, arch + 0.034, s * 0.28)],
				[0.072, 0.124, 0.094, 0.048, 0.002], Part.MANE if i % 2 else Part.GOLD, 0.54, 0.71, 10)
	pass


func whiskers(s: float) -> void:
	var base := Vector3(0.837, 0.011, 0.226*s)
	var height := 0.69 + 0.078 * s
	sweep([base, Vector3(0.775, 0.188, s * 0.468), Vector3(0.357, height * 0.53, s * 0.597), Vector3(-0.35, height - 0.128, s * 0.733), Vector3(-1.08, height - 0.055, s * 0.612), Vector3(-1.805, height * 0.68, s * 0.446), Vector3(-2.07, height + 0.225, s * 0.23)],
			[0.038, 0.029, 0.022, 0.018, 0.014, 0.009, 0.001], Part.GOLD, 1.0, 1.0, 8, 9)
	sweep([base, Vector3(1.053, 0.053, s * 0.36), Vector3(1.22, -0.114, s * 0.418), Vector3(1.128, -0.442, s * 0.501), Vector3(0.65, -0.836, s * 0.612), Vector3(0.525, -1.156, s * 0.472), Vector3(0.788, -1.325, s * 0.385)],
			[0.032, 0.027, 0.023, 0.019, 0.014, 0.007, 0.001], Part.GOLD, 1.0, 1.0, 8, 9)
	pass


func leg(s: float, distance: float, rear: bool) -> void:
	joint = distance + (0.37 if rear else 0.435) * s
	movement = -2.0
	var socket := Vector3(-joint, -0.038, s * 0.208)
	var elbow := socket + Vector3(0.24 if rear else -0.31, -0.37, s * 0.19)
	var paw := socket + Vector3((-0.14 if rear else 0.18) - 0.12 * s, -0.76 + 0.066 * s, s * 0.34)
	var wrist := elbow.lerp(paw, 0.83)
	var muscle := socket.lerp(elbow, 0.36) + Vector3(0.058, -0.047, 0.033 * s)
	# The upper arm and forearm share a ring of weighted vertices at the elbow.
	forearm = -1.0
	sweep([socket, muscle, elbow, elbow.lerp(paw, 0.34), wrist, paw],
			[0.143, 0.185, 0.121, 0.118, 0.072, 0.106], Part.LIMB, 0.94, 0, 14)
	forearm = 0.0
	oval(muscle, Vector3(0.155, 0.205, 0.16), Part.LIMB, -0.41 if rear else 0.53)
	forearm = 1.0
	oval(wrist, Vector3(0.113, 0.081, 0.108), Part.GOLD, -0.63 if rear else 0.63)
	oval(wrist + Vector3(0, 0, s * 0.096), Vector3.ONE * 0.039, Part.GEM)
	oval(paw, Vector3(0.135, 0.107, 0.092), Part.HIDE, 0.33)
	for i in range(4):
		digit = i + 1
		var spread := float(i) - 1.5
		var axis := Vector3.RIGHT.rotated(Vector3.BACK, -1.38 + spread * 0.64)
		var knuckle := paw + axis * 0.176 + Vector3(0, 0, 0.051 * s)
		var tip := knuckle + axis * 0.097 + Vector3(-0.039 * spread, -0.057, -0.016 * s)
		sweep([paw, knuckle, tip], [0.056, 0.046, 0.028], Part.LIMB, 1.0, 0, 9)
		oval(knuckle, Vector3.ONE * 0.052, Part.GOLD, 0.0, 10)
		sweep([tip, tip + axis * 0.068 - Vector3(0.005 * spread, 0.008, 0.042 * s), tip + axis * 0.083 - Vector3(0.076 * spread, 0.042, 0.169 * s)],
				[0.042, 0.031, 0.001], Part.IVORY, 0.86, 0, 9)
	forearm = 0.0
	digit = 0
	for i in range(3):
		var shift := float(i - 1) * 0.082
		sweep([elbow, elbow + Vector3(-0.18, shift, 0.088 * s), elbow + Vector3(-0.32, shift * 1.4, 0.064 * s), elbow + Vector3(-0.52 - shift, shift * 2.1 + 0.088, s * 0.03)],
				[0.072, 0.061, 0.037, 0.002], Part.MANE if i != 1 else Part.GOLD, 0.63, 0.0, 9)
	movement = 0.0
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
		var height := 1.0 + 0.22 * sin(i * 2.2)
		sweep([base, base + Vector3(-0.27, 0.33, 0.0) * r, base + Vector3(-0.54, 0.62, 0.0) * r, base + Vector3(-1.28, height, 0.0) * r],
				[0.44 * r, 0.38 * r, 0.23 * r, 0.001], Part.GOLD, 0.46, 0.0, 8, 3)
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
	const STEPS := 5
	const SLICES := 6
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
					var normal := radial + across * (0.62 * s * crown)
					normal.x = 0.42 * cos(2.38 * u) * (r / 0.32)
					vertex(Vector3(-d, 0, 0) + radial * r * (1.0 + lift), normal, Vector2(u, s), Part.SCUTE)
				if i > 0:
					stitch(first - SLICES - 1, SLICES)
	pass
