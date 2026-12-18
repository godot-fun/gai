extends RefCounted

const GOLDEN_ANGLE := 2.3999632297


static func add(points: Array, point: Vector3, weight: float) -> void:
	points.append({"point": point, "weight": weight})
	pass


## An extended donor star, a small white dwarf, a gas stream through the
## inner Lagrange point and a tightly wound accretion disc.
static func binary() -> Array:
	var points: Array = []
	for i in range(1400):
		var x := 2.0 * (i + 0.5) / 1400.0 - 1.0
		var r := sqrt(1.0 - x * x)
		var a := GOLDEN_ANGLE * i
		var neck := pow(maxf(x, 0.0), 6.0)
		var p := Vector3(-0.59 + 0.47 * x + 0.16 * neck, 0.45 * r * sin(a), 0.41 * r * cos(a))
		add(points, p, 0.85 + 0.31 * cos(a * 4.0))
	for i in range(360):
		var y := 2.0 * (i + 0.5) / 360.0 - 1.0
		var r := sqrt(1.0 - y * y)
		var a := GOLDEN_ANGLE * i
		add(points, Vector3(0.59, 0, 0) + 0.165 * Vector3(r * cos(a), y, r * sin(a)), 1.0)
	for strand in range(8):
		for i in range(155):
			var t := float(i) / 154.0
			var s := float(strand) / 7.0
			var a := PI + TAU * (0.154 * t + 1.75 * t * t) + s * t * 0.87
			var r := 0.57 - t * 0.38 + 0.067 * sin(PI * t) * s
			var p := Vector3(0.59 + r * cos(a), r * sin(a) * 0.74, r * sin(a) * 0.43 + 0.054 * (s - 0.5))
			add(points, p, 1.04 - 0.29 * t)
	return points


## An isometric city block with roof outlines, recessed floors and streams
## of traffic on the illuminated avenues.
static func city() -> Array:
	var points: Array = []
	for row in range(3):
		for column in range(5):
			var building := 5 * row + column
			var origin := Vector3(0.42 * (column - 2), -0.57, 0.41 * (row - 1))
			var half_width := 0.118 + 0.027 * cos(building * 2.9)
			var height := 0.26 + 0.67 * pow(0.5 + 0.5 * sin(63.71 * building), 1.5) + 0.20 * (1.0 - absf(origin.x))
			if building == 7:
				height = 1.53
			elif row == 2:
				height *= 0.64
			for edge in range(4):
				var a := PI * (0.25 + 0.5 * edge)
				var corner := Vector3(cos(a), 0.0, sin(a)) * half_width * 1.414
				var next := Vector3(-corner.z, 0.0, corner.x)
				for j in range(24):
					var t := float(j) / 23.0
					add(points, origin + corner + Vector3.UP * t * height, 1.06)
				for j in range(10):
					add(points, origin + corner.lerp(next, float(j) / 10.0) + Vector3.UP * height, 1.47)
				for j in range(11):
					var t := 0.1 + 0.073 * j
					add(points, origin + corner.lerp(next, 0.31 + 0.31 * (j % 2)) + Vector3.UP * height * t, 0.96)
	for line in range(6):
		for j in range(50):
			add(points, Vector3(-1.08 + 2.16 * j / 49.0, -0.57, 0.205 * (line - 2.5)), 0.87)
	return points


## Sweep the neck back through the bulb, then turn its lip inwards.
## A half turn exchanges the two sides of the surface along the join.
static func klein() -> Array:
	var points: Array = []
	for band in range(15):
		var v := TAU * band / 15.0
		for i in range(200):
			var t := float(i) / 200.0
			var center := Vector2.ZERO
			var normal := Vector2.RIGHT
			var r := 0.148
			if t < 0.33:
				var s := t / 0.33
				center = Vector2(-0.29, -0.57 + 1.11 * s)
				r += 0.404 * pow(0.5 + 0.5 * cos(PI * s), 1.65)
			elif t < 0.58:
				var a := PI * (t - 0.33) / 0.25
				normal = Vector2(cos(a), -sin(a))
				center = Vector2(0.075, 0.54) - normal * 0.365
			elif t < 0.9:
				var s := (t - 0.58) / 0.32
				var x := 0.44 - 0.73 * smoothstep(0.0, 1.0, s)
				center = Vector2(x, 0.54 - 1.11 * s)
				normal = Vector2(-1.11, 4.38 * s * (1.0 - s)).normalized()
			else:
				var a := PI * (t - 0.9) / 0.1
				normal = Vector2(-1, 0)
				r += 0.202 * (1.0 - cos(a))
				center = Vector2(-0.29, -0.57 - 0.202 * sin(a))
			var xy := center + normal * r * cos(v)
			add(points, Vector3(xy.x, xy.y, r * sin(v)), 1.16 if band % 3 == 0 else 0.71)
	return points


static func dunes() -> Array:
	var points: Array = []
	for row in range(30):
		for i in range(100):
			var x := 2.57 * (i / 99.0 - 0.5)
			var z := 1.76 * (row / 29.0 - 0.5)
			var crest := sin(3.8 * x + 1.8 * z) + 0.36 * cos(7.0 * z - 2.8 * x)
			add(points, Vector3(x, 0.27 * crest, z), 0.93 + 0.18 * crest)
	return points


## Hexagonal prisms grow along individual axes. Edges are sampled more
## densely than facets to keep the silhouettes clear at small scales.
static func crystal() -> Array:
	var points: Array = []
	for k in range(5):
		var a := [0.0, 0.28, 2.82, 0.05, 3.24][k] as float
		var ring := [0.0, 0.62, 0.72, 1.0, 0.97][k] as float
		var root := Vector3(0.49 * ring * cos(a), -0.77 + 0.05 * sin(a), 0.32 * ring * sin(a) + 0.08 * k)
		var axis := Vector3(ring * cos(a) * 0.74, 1.0, ring * sin(a) * 0.74).normalized()
		var length := 1.74 - 0.96 * ring + 0.08 * cos(4.0 * a)
		var width := 0.224 - 0.084 * ring
		var basis := Basis(Quaternion(Vector3.UP, axis))
		for face in range(6):
			var u := a + TAU * face / 6.0
			var edge := Vector3(cos(u), 0, sin(u)) * width
			var next := edge.rotated(Vector3.UP, -TAU / 6.0)
			for i in range(100):
				var t := float(i % 64) / 63.0
				var h := length * t
				var p := edge * minf(1.0, (1.0 - t) * 4.3)
				var light := 0.85 + 0.39 * t
				if i >= 64:
					var s := float((i - 64) % 18) / 17.0
					p = edge.lerp(next, s)
					h = length * (0.77 if i < 82 else 0.13 + 0.52 * fposmod(i * 0.618, 1.0))
					light = 1.15 if i < 82 else 0.42
				add(points, root + basis * (p + Vector3.UP * h), light)
	return points
