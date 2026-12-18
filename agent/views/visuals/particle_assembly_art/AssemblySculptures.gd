extends RefCounted

## The order of samples matters. Adjacent points trace filaments and edges,
## so the GPU can move a light along a path without a simulation buffer.
const COUNT := 3000
const GOLDEN_ANGLE := 2.3999632297


static func sample_point(pos: Vector3, weight: float) -> Dictionary:
	return {"point": pos, "weight": weight}


static func galaxy() -> Array:
	var points: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xCE1E571A
	for index in range(COUNT):
		var r := 0.018 + pow(rng.randf(), 1.12) * 1.08
		var arm := TAU * float(index % 3) / 3.0
		var angle := arm - log(r + 0.08) * 2.8 + rng.randfn() * (0.09 + 0.025 / r)
		var z := clampf(rng.randfn(), -2.5, 2.5) * (0.028 + 0.09 * exp(-7.0 * r))
		var pos := Vector3(r * cos(angle), r * sin(angle), z)
		points.append(sample_point(pos, 0.63 + 0.55 * r))
	return points


## Ten longitudinal threads. One full turn across the strip reverses
## the transverse coordinate. Traverse twice to close each thread.
static func mobius() -> Array:
	var points: Array = []
	for strand in range(10):
		var width := (float(strand) + 0.5) * 0.031
		for index in range(300):
			var t := TAU * 2.0 * (float(index) + float(strand) * 0.31) / 300.0
			var r := 0.73 + width * cos(t * 0.5)
			var pos := Vector3(r * cos(t), r * sin(t), width * sin(t * 0.5))
			points.append(sample_point(pos, 1.26 if strand in [2, 9] else 0.87))
	return points


## Cortex, cerebellum, brainstem, and ten branching tracts on each side.
## Equal sample counts on each hemisphere give the shader stable addresses
## for propagation from thalamus to cortical synapses.
static func brain() -> Array:
	var points: Array = []
	for side: float in [-1.0, 1.0]:
		for fold in range(12):
			for i in range(80):
				var t := float(i) / 79.0
				var u := float(fold) / 11.0
				var phase := side * 0.47 + u * 4.6
				var gyri := sin(25.1 * t + phase + 1.14 * sin(t * 14.0 - phase))
				var sulci := cos(46.0 * t - 1.46 * phase + sin(23.0 * t))
				var lobe := 1.0 - 0.18 * exp(-pow(12.0 * (t - 0.25), 2.0))
				var width := (0.825 + 0.032 * gyri + 0.022 * sulci) * pow(sin(t * PI), 0.44) * lobe
				var curve := u + (0.068 * gyri + 0.036 * sulci) * sin(u * PI)
				var x := 0.063 + 0.159 * pow(absf(2.0 * t - 1.0), 5.0) + width * curve
				var y := -0.496 + 1.315 * t + 0.035 * sin(18.0 * u + 7.0 * t) + 0.021 * sin(26.0 * u - 32.0 * t)
				var z := 0.35 * pow(maxf(sin(u * PI) * sin(t * PI), 0.0), 0.54)
				z += 0.048 * sin(42.0 * t + u * 29.0) + 0.044 * gyri
				var weight := 1.29 if fold in [0, 11] else (1.06 if fold % 2 == 1 else 0.68)
				points.append(sample_point(Vector3(side * x, y, z), weight))
		for ring in range(6):
			for i in range(25):
				var a := TAU * i / 25.0
				var r := 0.269 - 0.027 * ring
				var pos := Vector3(side * (0.31 + r * cos(a)), -0.39 - 0.047 * ring + 0.051 * cos(a), -0.185 + 0.16 * sin(a))
				points.append(sample_point(pos, 0.81))
		for strand in range(3):
			for i in range(30):
				var t := float(i) / 29.0
				var width := 0.138 - 0.093 * t + 0.014 * sin(5.2 * t)
				points.append(sample_point(Vector3(side * width * (strand + 1) / 3.0, -0.25 - 0.68 * t, 0.09 - 0.18 * t), 0.91))
		for branch in range(10):
			var a := 0.28 * branch - 0.74
			var node := Vector3(0.113 + 0.542 * cos(a), 0.013 + 0.627 * sin(a), 0.28 + 0.13 * cos(a))
			var hub := Vector3(0.062, -0.228, 0.064)
			var fork := hub.lerp(node, 0.60) + Vector3(0.056, 0.073, 0.156)
			for i in range(30):
				var t := float(i) / 29.0
				var pos := hub.bezier_interpolate(Vector3(0.025, 0.091, 0.22), fork, node, t)
				if i > 18 and i % 2 == 1:
					var s := float(i - 18) / 11.0
					pos += Vector3(-0.092 * sin(a), 0.134 * cos(a), 0.009) * s
				pos.x *= side
				points.append(sample_point(pos, 1.67 if i > 27 else 0.83))
	return points


## Cubic margins of the forewing and hindwing. Radial veins fan from
## the thorax. A few denser loops carry the eyespots and marginal scales.
static func wing_margin(upper: bool, t: float) -> Vector2:
	var a := Vector2(0.28, 0.04)
	if upper:
		if t < 0.5:
			return a.bezier_interpolate(Vector2(0.66, -0.08), Vector2(0.98, 0.21), Vector2(1.04, 0.81), t * 2.0)
		return Vector2(1.04, 0.81).bezier_interpolate(Vector2(0.78, 0.84), Vector2(0.22, 0.54), Vector2(0.056, 0.12), 2.0 * t - 1.0)
	var rim := a.bezier_interpolate(Vector2(1.02, 0.13), Vector2(0.69, -1.18), Vector2(0.09, -0.55), t)
	rim.y -= 0.026 * sin(PI * 14.0 * t) + 0.22 * exp(-pow((t - 0.75) * 19.0, 2.0))
	return rim


static func butterfly() -> Array:
	var points: Array = []
	for side: float in [-1.0, 1.0]:
		for upper: bool in [true, false]:
			for index in range(700):
				var t := fmod(float(index) * 0.61803399, 1.0)
				var r := 0.13 + 0.87 * sqrt((float(index) + 0.5) / 350.0)
				if index >= 350:
					r = 1.0 if index % 2 == 0 else 0.87
				elif index % 3 != 0:
					t = roundf(t * 9.0) / 9.0
				var xy := wing_margin(upper, t) * r
				var weight := 0.92 if index < 350 else 1.15
				if index >= 610:
					var center := Vector2(0.69, 0.39) if upper else Vector2(0.38, -0.36)
					xy = center + Vector2.from_angle(t * TAU) * (0.086 if index % 3 == 0 else 0.057)
					weight = 1.44
				var pos := Vector3(side * (0.025 + xy.x), xy.y, 0.072 * sin(PI * r))
				points.append(sample_point(pos, weight))
		for index in range(100):
			var u := float(index) / 99.0
			var x := 0.024 * sin(u * PI) + 0.16 * smoothstep(0.72, 1.0, u)
			points.append(sample_point(Vector3(side * x, u * 0.99 - 0.46, 0.08), 1.15))
	return points


static func lorenz_velocity(p: Vector3) -> Vector3:
	return Vector3(10.0 * (p.y - p.x), p.x * (28.0 - p.z) - p.y, p.x * p.y - 8.0 * p.z / 3.0)


## Midpoint integration of the Lorenz system, skipping the initial transient.
static func lorenz() -> Array:
	var points: Array = []
	var p := Vector3(1.0, 0.6, 0.4)
	for index in range(COUNT + 1200):
		p += lorenz_velocity(p + lorenz_velocity(p) * 0.004) * 0.008
		if index >= 1200:
			points.append(sample_point(Vector3(p.x * 0.052, (p.z - 25.0) * 0.04, p.y * 0.023), 0.94))
	return points


## Disk coordinates stay in the orbital plane until lensing in the vertex shader.
static func black_hole() -> Array:
	var points: Array = []
	for ring in range(15):
		for index in range(200):
			var angle := TAU * float(index) / 200.0 + float(ring) * GOLDEN_ANGLE
			var r := 0.37 + pow(float(ring) / 14.0, 1.55) * 0.75
			var pos := Vector3(cos(angle) * r, sin(angle) * r, 0.008 * sin(angle * 5.0 + ring))
			points.append(sample_point(pos, 1.08 - 0.033 * float(ring)))
	return points


## Store the cube's XYZ coordinates. The fourth coordinate is reconstructed
## from the edge and sample indices in the shader before the 4D projection.
static func tesseract() -> Array:
	var points: Array = []
	for axis in range(4):
		for corner in range(16):
			if corner & (1 << axis):
				continue
			var a := Vector3(1 if corner & 1 else - 1, 1 if corner & 2 else - 1, 1 if corner & 4 else - 1)
			for index in range(96):
				var pos := a
				if axis < 3:
					pos[axis] = float(index) / 47.5 - 1.0
				points.append(sample_point(pos, 1.36 if index % 95 == 0 else 0.92))
	return points


## Three interleaved crowns of cupped petals with a phyllotactic center.
static func flower() -> Array:
	var points: Array = []
	for petal in range(24):
		var layer := floorf(float(petal) / 8.0)
		var axis := float(petal) * TAU / 8.0 + 0.38 * layer
		for index in range(115):
			var t := TAU * float(index) / 115.0
			var u := 0.5 - 0.5 * cos(t)
			var r := (0.219 + 0.82 * u) * (1.0 - 0.227 * layer)
			var width := 0.218 * sin(t) * (1.0 - layer * 0.21)
			var z := 0.14 * layer + 0.13 * sin(PI * u) + 0.11 * cos(t * 2.0)
			var xy := Vector2(r, width).rotated(axis)
			points.append(sample_point(Vector3(xy.x, xy.y, z), 0.83 + u * 0.4))
	for index in range(240):
		var xy := Vector2.from_angle(float(index) * GOLDEN_ANGLE) * sqrt(float(index)) * 0.013
		points.append(sample_point(Vector3(xy.x, xy.y, 0.36), 0.52))
	return points
