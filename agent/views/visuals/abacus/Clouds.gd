extends Node2D

## Pairs of long tapered strokes in the upper corners of the scroll. Bake
## the line work once in local coordinates, then drift the whole cloud.
const GRID := 192.0
var side := 1.0


func align(bounds: Vector2, unit: float, phase: float, cursor: Vector2, ink: Color, closing: float) -> void:
	var t := phase * 0.29 + side * 0.92
	var reach := clampf(bounds.x / (unit * 19.8), 0.71, 1.28)
	var height := 1.01 + 0.13 * side + 0.14 * cos(t)
	var offset := 2.88 * reach + 0.51 * sin(t * 0.91)
	position = Vector2(bounds.x * 0.5 + side * (bounds.x * 0.5 - offset * unit), height * unit)
	position += cursor * unit * 0.18
	scale = Vector2(-side, 0.87 + 0.076 * sin(t)) * (unit * reach / GRID)
	var alpha := (1.0 - closing) * smoothstep(0.0, 1.63, phase)
	modulate = Color(ink, alpha * (0.28 + 0.064 * sin(t)) * smoothstep(24.0, 66.0, unit))
	pass


func stroke(points: Array[Vector2], width: float, opacity: float) -> void:
	var path := PackedVector2Array()
	var colors := PackedColorArray()
	var last := points.size() - 1
	for i in range(last):
		for j in range(10):
			var f := float(j) / 10.0
			var point := points[i].cubic_interpolate(points[i + 1], points[maxi(0, i - 1)], points[mini(last, i + 2)], f)
			var u := (float(i) + f) / last
			var pressure := smoothstep(0.0, 0.104, u) * (1.0 - smoothstep(0.86, 1.0, u))
			path.append(point * GRID)
			colors.append(Color(Color.WHITE, opacity * pressure))
	draw_polyline_colors(path, colors, width * GRID, true)
	pass


func _draw() -> void:
	stroke([Vector2(-4.22, -0.51), Vector2(-3.28, -0.59), Vector2(-2.63, -0.43),
			Vector2(-2.11, 0.03), Vector2(-1.68, 0.17), Vector2(-1.13, 0.11),
			Vector2(-0.77, -0.09), Vector2(-0.53, -0.51), Vector2(-0.12, -0.72),
			Vector2(0.41, -0.65), Vector2(0.71, -0.35), Vector2(0.68, -0.017),
			Vector2(0.36, 0.215), Vector2(-0.026, 0.186), Vector2(-0.204, -0.041),
			Vector2(-0.113, -0.26), Vector2(0.142, -0.33), Vector2(0.31, -0.21),
			Vector2(0.235, -0.08), Vector2(0.091, -0.105)], 0.017, 1.0)
	stroke([Vector2(-3.79, -0.44), Vector2(-3.16, -0.49), Vector2(-2.68, -0.35),
			Vector2(-2.15, 0.11), Vector2(-1.68, 0.26), Vector2(-1.01, 0.155),
			Vector2(-0.71, -0.042), Vector2(-0.47, -0.45), Vector2(-0.069, -0.629),
			Vector2(0.39, -0.57), Vector2(0.62, -0.282), Vector2(0.48, 0.035),
			Vector2(0.17, 0.127), Vector2(-0.108, -0.035)], 0.009, 0.9)
	stroke([Vector2(0.22, 0.247), Vector2(0.73, -0.047), Vector2(0.98, -0.22),
			Vector2(1.34, -0.14), Vector2(1.49, 0.152), Vector2(1.29, 0.387),
			Vector2(0.981, 0.36), Vector2(0.91, 0.16), Vector2(1.073, 0.056),
			Vector2(1.21, 0.143), Vector2(1.115, 0.211)], 0.014, 1.0)
	stroke([Vector2(-0.59, 0.25), Vector2(-0.77, 0.12), Vector2(-0.95, 0.26),
			Vector2(-0.83, 0.474), Vector2(-0.51, 0.507), Vector2(-0.356, 0.284),
			Vector2(-0.628, -0.009), Vector2(-1.037, -0.014), Vector2(-1.309, 0.26),
			Vector2(-1.91, 0.487), Vector2(-2.73, 0.31), Vector2(-3.61, -0.18)], 0.014, 0.86)
	stroke([Vector2(-3.94, 0.17), Vector2(-3.04, 0.43), Vector2(-1.91, 0.614),
			Vector2(-1.48, 0.601), Vector2(-0.59, 0.66), Vector2(0.216, 0.40),
			Vector2(0.84, 0.458), Vector2(1.62, 0.486), Vector2(2.56, 0.063),
			Vector2(3.36, -0.168), Vector2(4.81, -0.071)], 0.021, 1.0)
	stroke([Vector2(-2.72, 0.61), Vector2(-1.83, 0.692), Vector2(-0.474, 0.783),
			Vector2(0.255, 0.543), Vector2(0.973, 0.62), Vector2(1.62, 0.579),
			Vector2(2.561, 0.16), Vector2(3.72, -0.062)], 0.009, 0.9)
	stroke([Vector2(1.963, 0.097), Vector2(2.13, -0.059), Vector2(2.047, -0.314),
			Vector2(1.78, -0.414), Vector2(1.51, -0.3), Vector2(1.57, 0.03),
			Vector2(1.94, 0.159), Vector2(2.73, -0.158), Vector2(3.48, -0.303),
			Vector2(4.48, -0.253)], 0.013, 0.79)
	pass
