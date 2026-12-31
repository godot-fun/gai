extends Node2D

## A small level register on the gimbal. It keeps the full decimal
## reading left-to-right while the individual digits turn with the dial.
const GRID := 160.0
const SIZE := 49
const BRASS := Color("dba156")
const PEARL := Color("ffe9ae")
const JADE := Color("9cf7df")
var count := ""
var pending := ""


func align(center: Vector2, unit: float, amount: int, preview: int, visibility: float) -> void:
	position = center
	scale = Vector2.ONE * maxf(unit, 33.0) / GRID
	modulate.a = visibility
	visible = visibility > 0.0 and (amount > 0 or preview > amount)
	if not visible:
		return
	var number := grouped(amount)
	var hint := "+" + grouped(preview - amount) if preview > amount else ""
	if count != number or pending != hint:
		count = number
		pending = hint
		queue_redraw()
	pass


static func grouped(amount: int) -> String:
	var digits := str(amount)
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return digits


func _draw() -> void:
	var font := Fonts.semibold()
	var font_size := 44 if count.length() > 9 else SIZE
	var half := 0.5 * font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var edge := maxf(31.0, half + 14.0)
	var ends := PackedVector2Array([Vector2(-edge - 26, 0), Vector2(-edge, -32), Vector2(edge, -32),
			Vector2(edge + 26, 0), Vector2(edge, 32), Vector2(-edge, 32)])
	draw_colored_polygon(ends, Color("061820f2"))
	draw_rect(Rect2(-edge, -25, 2.0 * edge, 22), Color("20535c4a"))
	ends.append(ends[0])
	draw_polyline(ends, BRASS, 3.5, true)
	draw_line(Vector2(-edge, -26), Vector2(edge, -26), Color("a98049"), 1.7, true)
	draw_line(Vector2(-edge, 27), Vector2(edge, 27), Color("936a3d"), 1.4, true)
	for sign_x: float in [-1.0, 1.0]:
		var cap := Vector2(sign_x * (edge + 5), 0)
		draw_circle(cap, 7, BRASS, true, -1.0, true)
		draw_circle(cap, 4.8, Color("00b29f"), true, -1.0, true)
	draw_string(font, Vector2(-half, font_size * 0.36), count, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PEARL)
	if not pending.is_empty():
		var width := font.get_string_size(pending, HORIZONTAL_ALIGNMENT_LEFT, -1, 37).x
		var origin := Vector2(-width * 0.5, 70)
		draw_string_outline(font, origin, pending, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, 10, Color("02151eef"))
		draw_string(font, origin, pending, HORIZONTAL_ALIGNMENT_LEFT, -1, 37, JADE)
	pass
