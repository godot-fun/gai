extends RefCounted

## Local-space samples for feather motion, circling koi and branching trees.
const GOLD := 2.3999632297


static func add(points: Array, pos: Vector3, weight: float) -> void:
	points.append({"point": pos, "weight": weight})
	pass


static func phoenix() -> Array:
	var points: Array = []
	for side: float in [-1.0, 1.0]:
		for feather in range(18):
			var s := float(feather) / 17.0
			var root := Vector3(0.038 + 0.24 * s, 0.016 + 0.21 * sin(s * 2.15), 0.08)
			var tip := Vector3(0.36 + 0.83 * s, -0.36 + 1.18 * pow(s, 1.5), -0.23 + 0.25 * s)
			for i in range(50):
				var t := float(i) / 49.0
				var p := root.lerp(tip, t)
				p.y -= 0.20 * sin(PI * t) * (1.0 - s)
				p.x += 0.19 * sin(PI * t) + 0.007 * sin(GOLD * i) * sin(PI * t)
				p.x *= side
				p.z += 0.06 * sin(PI * t)
				add(points, p, 0.78 + 0.68 * t)
		for feather in range(7):
			var s := float(feather) / 6.0
			for i in range(57):
				var t := float(i) / 56.0
				var x := 0.027 + 0.44 * s * t + 0.083 * t * sin(t * 8.0 + s * 4.0)
				var y := 0.04 - t * (1.085 - 0.46 * s)
				add(points, Vector3(side * x, y, 0.10 * sin(t * 3.0 + s)), 1.24 - 0.53 * t)
		for i in range(133):
			var t := float(i) / 132.0
			var r := 0.112 * pow(sin(t * PI), 0.64) * (1.25 - 0.77 * t)
			var neck := 0.118 * smoothstep(0.65, 1.0, t)
			add(points, Vector3(side * r * cos(i * GOLD) + neck, -0.29 + 0.74 * t, r * sin(i * GOLD) + 0.13), 1.31)
		for i in range(36):
			var t := float(i) / 35.0
			var a := t * TAU
			add(points, Vector3(0.112 + 0.079 * cos(a), 0.442 + 0.052 * sin(a), 0.14 + side * 0.035), 1.32)
		for i in range(32):
			var t := float(i) / 31.0
			var crest := Vector3(0.093 - (0.21 + side * 0.09) * t, 0.47 + 0.106 * t + 0.031 * sin(5.8 * t), 0.15)
			var beak := Vector3(0.16 + 0.106 * t, 0.446 + side * 0.019 * (1.0 - t) - t * t * 0.046, 0.12)
			add(points, crest if i % 2 == 0 else beak, 1.49)
	return points


## Two curved bodies circle opposite sides of a shared pond.
static func koi() -> Array:
	var points: Array = []
	for fish in range(2):
		for i in range(1500):
			var t := float(i % 1100) / 1099.0
			var a := float(i) * GOLD
			var r := 0.214 * pow(sin(PI * t), 0.56) * (1.42 - t)
			var width := cos(a) * r
			var z := sin(a) * r
			var w := 0.93 + 0.26 * sin(14.0 * t + 3.0 * z)
			if i >= 1100 and i < 1350:
				var f := float(i - 1100) / 249.0
				t = 1.0 + 0.20 * f
				width = f * (0.16 * signf(sin(a)) + 0.055 * cos(a))
				z = 0.04 * sin(7.0 * f)
				w = 1.16
			elif i >= 1350:
				var f := float(i - 1350) / 149.0
				t = 0.26 + 0.21 * f
				width = signf(cos(a)) * (0.17 + f * 0.19)
				z = 0.046 * sin(a)
			var angle := PI * fish + t * 2.14
			var xy := Vector2.from_angle(angle) * (0.62 + width)
			add(points, Vector3(xy.x, xy.y, z), w)
	return points


static func tree() -> Array:
	var points: Array = []
	for vein in range(8):
		var angle := vein * PI / 4.0
		for i in range(46):
			var t := i / 45.0
			var r := 0.081 * pow(1.0 - t, 2.3) + 0.018
			var pos := Vector3(r * cos(angle + 1.93 * t) + 0.033 * sin(t * TAU), -0.815 + 0.562 * t, r * sin(angle + 1.93 * t))
			add(points, pos, 1.04)
	grow(points, Vector3(0, -0.738, 0), Vector3.UP, 0.421, 0, 9)
	for i in range(5):
		var a := TAU * float(i) / 5.0
		for j in range(45):
			var t := float(j) / 44.0
			add(points, Vector3(0.59 * cos(a) * t, -0.69 - 0.18 * sqrt(t) + 0.019 * sin(t * 11.0), sin(a) * t * 0.36), 1.0 - t * 0.48)
	return points


static func grow(points: Array, root: Vector3, direction: Vector3, length: float, level: int, seed: int) -> void:
	var count := maxi(8, int(length * 98.0))
	for i in range(count):
		var t := float(i) / float(count)
		var p := root + direction * length * t
		p.x += length * 0.072 * sin(t * PI) * sin(seed)
		add(points, p, 1.34 - level * 0.079)
	var tip := root + direction * length
	if level >= 6:
		for i in range(14):
			var a := GOLD * i + seed
			var leaf := Vector3(cos(a), sin(a) * 0.66, sin(2 * a)) * sqrt(i / 14.0)
			add(points, tip + leaf * 0.127, 1.48 if i % 4 == 0 else 0.95)
		return
	for side: int in [-1, 1]:
		var angle := side * (0.62 + 0.22 * sin(seed * 7.1 + level))
		var next := direction.rotated(Vector3.BACK, angle).rotated(Vector3.UP, 0.62 * sin(seed + side))
		next = (next + Vector3.UP * 0.16).normalized()
		grow(points, tip, next, length * (0.759 + 0.033 * cos(seed + side)), level + 1, seed * 2 + side)
	pass
