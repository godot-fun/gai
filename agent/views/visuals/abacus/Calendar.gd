extends Node2D

## Engrave the 24 solar terms once. The entire ring follows the inner scale
## of the star chart without rebuilding 48 glyph draw commands every frame.
const TERMS := "立春雨水惊蛰春分清明谷雨立夏小满芒种夏至小暑大暑立秋处暑白露秋分寒露霜降立冬小雪大雪冬至小寒大寒"
const GRID := 256.0


func align(center: Vector2, unit: float, phase: float, ending: float, ink: Color, winding: float) -> void:
	position = center
	rotation = phase * 0.058 + winding
	var reveal := smoothstep(0.0, 1.27, phase)
	scale = Vector2.ONE * (unit / GRID) * (0.58 + 0.42 * reveal + 0.13 * ending)
	modulate = Color(ink, (1.0 - ending) * reveal * 0.69 * smoothstep(36.0, 67.0, unit))
	pass


func _draw() -> void:
	var font := Fonts.regular()
	for index in range(24):
		var angle := TAU * (float(index) + 0.5) / 24.0
		var center := Vector2.UP.rotated(angle) * (4.2 * GRID)
		draw_set_transform(center, angle)
		draw_string(font, Vector2(-80.0, 14.0), TERMS.substr(index * 2, 2), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 43)
	pass
