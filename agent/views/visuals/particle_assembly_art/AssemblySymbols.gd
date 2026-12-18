extends RefCounted

## Geometry in normalized local space. Index ranges separate the moving
## parts of an instrument. Each symbol has exactly 3000 driver particles.
const GOLD := 2.3999632297


static func build_search() -> Array:
	var points: Array = []
	var center := Vector3(-0.16, 0.12, 0.0)
	for ring in range(3):
		var radius := 0.538 + ring * 0.027
		var origin := center + Vector3.BACK * (0.045 - ring * 0.046)
		append_ellipse(points, origin, radius, radius, 400, 1.06)
	for rail in range(3):
		var offset := Vector3.ONE * 0.033 * (rail - 1)
		append_line(points, Vector3(0.245, -0.29, 0.0) + offset, Vector3(0.867, -0.912, 0.0) + offset, 180, 1.23)
	for meridian in range(4):
		var axis := Basis(Vector3.UP, PI * meridian / 4.0)
		for i in range(135):
			var angle := TAU * i / 135.0
			var sphere := axis * Vector3(cos(angle), sin(angle), 0.0)
			points.append(point(center + sphere * 0.415, 0.78))
	for latitude in range(-1, 2):
		var y := latitude * 0.225
		var r := sqrt(0.415 * 0.415 - y * y)
		for i in range(120):
			var angle := TAU * i / 120.0
			points.append(point(center + Vector3(cos(angle) * r, y, sin(angle) * r), 0.82))
	for route in range(4):
		for i in range(90):
			var t := float(i) / 89.0
			var a := -1.4 + route * 1.46 + 1.25 * t
			var p := Vector3(sin(a), 0.43 * sin(a * 2.2) + 0.19 * t, cos(a)).normalized()
			points.append(point(center + p * (0.415 + 0.084 * sin(PI * t)), 0.7))
	return points


static func build_document() -> Array:
	var points: Array = []
	var border: Array[Vector3] = [
		Vector3(-0.61, -0.82, 0.0), Vector3(-0.61, 0.82, 0.0), Vector3(0.27, 0.82, 0.0),
		Vector3(0.63, 0.46, 0.0), Vector3(0.63, -0.82, 0.0),
	]
	for layer in range(3):
		var offset := Vector3(-0.086, 0.067, -0.187) * layer
		for edge in range(5):
			var a := border[edge] + offset
			var b := border[(edge + 1) % 5] + offset
			append_line(points, a, b, 200 if layer == 0 else 80, 1.13 if layer == 0 else 0.66)
	var fold := Vector3(0.27, 0.46, 0.11)
	append_line(points, border[2], fold, 100, 1.1)
	append_line(points, fold, border[3], 100, 1.1)
	for row in range(5):
		var y := 0.28 - row * 0.207
		var width := 0.33 if row == 0 else (0.73 - 0.16 * (row % 2))
		append_line(points, Vector3(-0.409, y, 0.031), Vector3(-0.409 + width, y, 0.031), 200, 1.08 if row == 0 else 0.88)
	return points


static func build_terminal() -> Array:
	var points: Array = []
	for layer in range(2):
		var z := 0.34 - 0.76 * layer
		var face: Array[Vector3] = [Vector3(-0.68, 0.64, z), Vector3(0.68, 0.64, z), Vector3(0.68, -0.64, z), Vector3(-0.68, -0.64, z)]
		for edge in range(4):
			append_line(points, face[edge], face[(edge + 1) % 4], 170 if layer == 0 else 110, 1.08 if layer == 0 else 0.71)
			if layer == 0:
				append_line(points, face[edge], face[edge] - Vector3.BACK * 0.76, 90, 0.86)
	append_line(points, Vector3(-0.68, 0.41, 0.34), Vector3(0.68, 0.41, 0.34), 160, 0.82)
	for x in range(3):
		append_ellipse(points, Vector3(-0.546 + x * 0.123, 0.53, 0.34), 0.029, 0.029, 40, 1.05)
	append_line(points, Vector3(-0.448, 0.192, 0.38), Vector3(-0.076, -0.092, 0.38), 240, 1.27)
	append_line(points, Vector3(-0.076, -0.092, 0.38), Vector3(-0.448, -0.376, 0.38), 240, 1.27)
	append_line(points, Vector3(-0.028, -0.376, 0.38), Vector3(0.443, -0.376, 0.38), 180, 1.31)
	for side: int in [-1, 1]:
		for row in range(4):
			var y := 0.31 - 0.19 * row
			append_line(points, Vector3(side * 0.68, y, -0.31), Vector3(side * 0.68, y, 0.24 - 0.15 * (row % 2)), 73 - row % 2, 0.78)
	return points


## A trunk, two forks, a merge and a second level of child commits.
static func build_branch() -> Array:
	var points: Array = []
	var tips: Array[Vector3] = [
		Vector3(0.0, -0.88, 0.0), Vector3(0.0, -0.39, 0.0), Vector3(0.0, 0.21, 0.0), Vector3(0.0, 0.86, 0.0),
		Vector3(-0.61, 0.035, 0.17), Vector3(-0.61, 0.62, 0.17), Vector3(0.54, 0.39, 0.14), Vector3(0.88, 0.72, 0.08),
	]
	for edge: Array in [[0, 1], [1, 2], [2, 3], [1, 4], [4, 5], [2, 6], [6, 7], [6, 3]]:
		var a := tips[edge[0]]
		var b := tips[edge[1]]
		for i in range(245):
			var t := 0.069 + 0.862 * i / 244.0
			var p := a.bezier_interpolate(a + Vector3.UP * 0.24, b - Vector3.UP * 0.207, b, t)
			points.append(point(p, 0.97))
	for center in tips:
		append_ellipse(points, center, 0.083, 0.083, 90, 1.26)
		append_ellipse(points, center, 0.031, 0.031, 40, 1.07)
	return points


static func build_complete() -> Array:
	var points: Array = []
	for i in range(4):
		var offset := Vector3(-0.015 * i, 0.015 * i, 0.024 * i)
		append_line(points, Vector3(-0.69, -0.01, 0.0) + offset, Vector3(-0.21, -0.48, 0.0) + offset, 170, 1.21)
		append_line(points, Vector3(-0.21, -0.48, 0.0) + offset, Vector3(0.71, 0.48, 0.0) + offset, 280, 1.21)
	for ring in range(2):
		var r := 0.934 + 0.058 * ring
		append_ellipse(points, Vector3.ZERO, r, r, 600, 0.99 if ring == 0 else 0.72)
	return points


static func build_error() -> Array:
	var points: Array = []
	for segment in range(8):
		var a := 0.22 + TAU * segment / 8.0
		append_arc(points, Vector3.ZERO, 0.84, 0.84, a, a + 0.717, 200, 1.04)
	append_line(points, Vector3(-0.39, 0.39, 0.0), Vector3(0.39, -0.39, 0.0), 550, 1.31)
	append_line(points, Vector3(0.39, 0.39, 0.0), Vector3(-0.39, -0.39, 0.0), 550, 1.31)
	for chip in range(12):
		var a := chip * GOLD
		var p := Vector3(cos(a), sin(a), 0.15 * sin(a * 1.7))
		append_line(points, p * 0.89, p * (0.939 + 0.08 * sin(5.0 * a)), 25, 0.89)
	return points


static func build_gear() -> Array:
	var points: Array = []
	for gear in range(3):
		var origin := [Vector3(-0.316, 0.0, 0.0), Vector3(0.556, 0.405, 0.0), Vector3(0.48, -0.508, 0.0)][gear] as Vector3
		var radius := 0.586 if gear == 0 else 0.366
		var teeth := 13 if gear == 0 else 8
		var count := 900 if gear == 0 else 450
		for i in range(count):
			var a := TAU * i / count
			var tooth := clampf(cos(a * teeth + gear * 0.47) * 2.76, -1.0, 1.0)
			var r := radius * (1.0 + 0.121 * tooth)
			points.append(point(origin + Vector3(cos(a) * r, sin(a) * r, 0.0), 1.13))
		append_ellipse(points, origin, radius * 0.387, radius * 0.387, 200 if gear == 0 else 100, 1.1)
		for spoke in range(5):
			var a := TAU * spoke / 5.0
			var arm := radius * Vector3(cos(a), sin(a), 0.0)
			append_line(points, origin + arm * 0.42, origin + arm * 0.88, 80 if gear == 0 else 40, 0.84)
	return points


## The sweep is a curved meridian. Contacts sit on the surface of its dome.
static func build_radar() -> Array:
	var points: Array = []
	for ring in range(4):
		var r := 0.235 + 0.21 * ring
		var z := sqrt(maxf(0.0, 0.856 * 0.856 - r * r))
		append_ellipse(points, Vector3.BACK * z, r, r, 300, 0.76 if ring < 3 else 1.16)
	for meridian in range(4):
		var axis := Basis(Vector3.BACK, PI * meridian / 4.0)
		for i in range(150):
			var a := PI * i / 149.0
			points.append(point(axis * Vector3(cos(a), 0.0, sin(a)) * 0.856, 0.52))
	for beam in range(3):
		var axis := Basis(Vector3.BACK, 0.15 * beam)
		for i in range(200):
			var a := 0.5 * PI * i / 199.0
			points.append(point(axis * Vector3(cos(a), 0.0, sin(a)) * 0.861, 1.25 - 0.32 * beam))
	for blip in range(6):
		var a := GOLD * blip
		var r := 0.34 + 0.077 * blip
		var target := Vector3(r * cos(a), r * sin(a), sqrt(0.856 * 0.856 - r * r))
		append_ellipse(points, target, 0.043, 0.043, 60, 1.21)
		append_ellipse(points, target, 0.021, 0.021, 40, 1.02)
	return points


## A luminous sun, ridges at three depths and a foreground reflection.
static func build_image() -> Array:
	var points: Array = []
	var frame: Array[Vector3] = [Vector3(-0.95, 0.71, 0.0), Vector3(0.95, 0.71, 0.0), Vector3(0.95, -0.71, 0.0), Vector3(-0.95, -0.71, 0.0)]
	for i in range(4):
		append_line(points, frame[i], frame[(i + 1) % 4], 250, 0.97)
	append_ellipse(points, Vector3(0.456, 0.346, -0.118), 0.161, 0.161, 200, 1.27)
	for i in range(120):
		var a := GOLD * i
		var r := 0.146 * sqrt(i / 120.0)
		points.append(point(Vector3(0.456 + r * cos(a), 0.346 + r * sin(a), -0.12), 1.08))
	for ridge in range(3):
		for i in range(480):
			var x := i / 479.0 * 1.70 - 0.85
			var y := 0.344 - 0.19 * ridge - 0.76 * absf(x + 0.39 - 0.32 * ridge)
			y = maxf(y, -0.197 - 0.094 * ridge + 0.109 * cos(9.7 * x + ridge))
			y += 0.048 * sin(x * 19.0 + ridge) + 0.018 * cos(x * 57.0 + 0.34 * ridge)
			points.append(point(Vector3(x, y, 0.11 * ridge), 0.86 + 0.14 * ridge))
	for i in range(240):
		var t := float(i) / 239.0
		points.append(point(Vector3(0.32 + 0.27 * sin(t * 51.0), -0.421 - 0.18 * t, 0.11), 0.68))
	return points


## Curved glass, elliptical end caps, two beds of sand and free fall.
static func build_hourglass() -> Array:
	var points: Array = []
	for side: float in [-1.0, 1.0]:
		for i in range(300):
			var a := TAU * i / 300.0
			points.append(point(Vector3(0.503 * cos(a), side * 0.756, 0.503 * sin(a)), 1.24))
		for rail in range(6):
			var a := TAU * rail / 6.0
			for i in range(100):
				var t := i / 99.0
				var r := 0.019 + 0.452 * smoothstep(-0.08, 0.89, t)
				points.append(point(Vector3(cos(a) * r, side * t * 0.747, sin(a) * r), 0.86))
	for side: float in [-1.0, 1.0]:
		for i in range(480):
			var a := GOLD * i
			var t := sqrt(i / 480.0)
			var r := 0.384 * t
			var y := 0.54 if side > 0.0 else - 0.406 - r * 0.713
			points.append(point(Vector3(cos(a) * r, y, sin(a) * r), 1.14))
	for i in range(240):
		points.append(point(Vector3(0.0, i / 240.0, 0.0), 0.68))
	return points


static func build_memory() -> Array:
	var points: Array = []
	for tier in range(3):
		for ring in range(3):
			var radius := 0.69 - 0.097 * ring
			for i in range(260):
				var a := TAU * i / 260.0
				var p := Vector3(radius * cos(a), 0.472 * (1 - tier) - 0.032 * ring, radius * sin(a))
				points.append(point(p, 1.15 if ring == 0 else 0.63))
		for sector in range(5):
			var a := TAU * sector / 5.0
			for i in range(44):
				var s := i / 43.0
				var r := 0.414 + s * 0.21
				var p := Vector3(cos(a) * r, 0.472 * (1 - tier) + 0.11 * sin(s * PI), sin(a) * r)
				points.append(point(p, 1.18))
	return points


static func append_line(points: Array, from: Vector3, to: Vector3, count: int, weight: float) -> void:
	for index in range(count):
		points.append(point(from.lerp(to, float(index) / maxf(1.0, float(count - 1))), weight))
	pass


## Closed ring in the XY plane. Radii differ so one helper covers circles and flattened ellipses.
static func append_ellipse(points: Array, center: Vector3, radius_x: float, radius_y: float, count: int, weight: float) -> void:
	for index in range(count):
		var angle := TAU * float(index) / float(count)
		points.append(point(center + Vector3(cos(angle) * radius_x, sin(angle) * radius_y, 0.0), weight))
	pass


## Open ring segment. Radar dials use it to leave the gap that separates them from the SEARCH lens.
static func append_arc(points: Array, center: Vector3, radius_x: float, radius_y: float, from_angle: float, to_angle: float, count: int, weight: float) -> void:
	for index in range(count):
		var angle := lerpf(from_angle, to_angle, float(index) / maxf(1.0, float(count - 1)))
		points.append(point(center + Vector3(cos(angle) * radius_x, sin(angle) * radius_y, 0.0), weight))
	pass


static func point(pos: Vector3, weight: float) -> Dictionary:
	return {"point": pos, "weight": weight}
