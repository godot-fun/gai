class_name TaiChiDualityFlow
extends RefCounted

## Splits the opening stroke into the unbroken yang line and broken yin line.

const Brush := preload("res://agent/views/visuals/tai_chi/TaiChiBrush.gd")
const TRANSITION_SECONDS := 2.2
const BOTTOM_TITLE := "一阴一阳之谓道"

var elapsed: float = 0.0
var active: bool = false
var brush := Brush.new()


func reset() -> void:
	elapsed = 0.0
	active = false
	pass


func begin() -> void:
	active = true
	elapsed = 0.0
	pass


func advance(delta: float) -> bool:
	if not active or elapsed >= TRANSITION_SECONDS:
		return false
	elapsed = minf(TRANSITION_SECONDS, elapsed + delta)
	return true


func progress() -> float:
	return smoothstep(0.0, 1.0, clampf(elapsed / TRANSITION_SECONDS, 0.0, 1.0))


func title_opacity() -> float:
	return 1.0 - smoothstep(0.0, 0.42, progress())


func draw(canvas: Control, center: Vector2, available_width: float) -> void:
	if not active:
		return
	var reveal := progress()
	var half_width := minf(available_width * 0.38, 620.0)
	var origin_y := center.y + minf(132.0, canvas.size.y * 0.17)
	var row_gap := minf(105.0, canvas.size.y * 0.14)
	var yang_y := lerpf(origin_y, center.y - row_gap * 0.5, reveal)
	var yin_y := lerpf(origin_y, center.y + row_gap * 0.5, reveal)
	var line_alpha := 0.62
	TaiChiGlowDrawing.draw_current(canvas, Vector2(center.x, yin_y), half_width, TaiChiOpeningFlow.REVEAL_SECONDS + elapsed, (1.0 - smoothstep(0.0, 0.64, reveal)))
	TaiChiGlowDrawing.draw_line(canvas, Vector2(center.x - half_width, yang_y),
		Vector2(center.x + half_width, yang_y), 2.0, line_alpha)
	line_alpha *= smoothstep(0.0, 3.0, yin_y - yang_y)
	var gap_half := half_width * 0.13 * ease(reveal, -1.5)
	TaiChiGlowDrawing.draw_line(canvas, Vector2(center.x - half_width, yin_y),
		Vector2(center.x - gap_half, yin_y), 2.0, line_alpha)
	TaiChiGlowDrawing.draw_line(canvas, Vector2(center.x + gap_half, yin_y),
		Vector2(center.x + half_width, yin_y), 2.0, line_alpha)
	draw_labels(canvas, center, half_width, yang_y, yin_y, reveal)
	draw_bottom_title(canvas, center, row_gap, reveal, 1.0)
	pass


func draw_labels(canvas: Control, center: Vector2, half_width: float, yang_y: float, yin_y: float, reveal: float, opacity: float = 1.0) -> void:
	brush.wet_strokes.clear()
	var label_alpha := smoothstep(0.37, 0.60, reveal) * opacity
	if label_alpha <= 0.0:
		return
	var latin_font := Fonts.medium()
	var side := minf(canvas.size.y * 0.084, canvas.size.x * 0.082)
	var latin_size := clampi(int(minf(canvas.size.y * 0.025, canvas.size.x * 0.026)), 8, 24)
	var left_x := center.x - half_width - minf(105.0, canvas.size.x * 0.07)
	var right_x := center.x + half_width + minf(92.0, canvas.size.x * 0.06)
	var sun := TaiChiGlowDrawing.gold().lerp(TaiChiGlowDrawing.rice_paper(), 0.42)
	var moon := Color("a8efff") if ThemeColor.is_dark_theme() else Color("104460")
	var origin := Vector2(left_x, yang_y) - Vector2.ONE * side * 0.5
	brush.draw_glyph(canvas, Brush.YANG, origin, side, smoothstep(0.38, 0.82, reveal), Color(sun, label_alpha))
	origin.y += yin_y - yang_y
	brush.draw_glyph(canvas, Brush.YIN, origin, side, smoothstep(0.47, 0.93, reveal), Color(moon, label_alpha))
	var width := latin_font.get_string_size("Y A N G", HORIZONTAL_ALIGNMENT_LEFT, -1, latin_size).x
	if right_x + width * 0.54 < canvas.size.x:
		TaiChiGlowDrawing.draw_centered_text(canvas, latin_font, "Y A N G", Vector2(right_x, yang_y), latin_size, label_alpha * 0.95, sun)
		TaiChiGlowDrawing.draw_centered_text(canvas, latin_font, "Y I N", Vector2(right_x, yin_y), latin_size, label_alpha * 0.95, moon)
	pass


## On a square or narrow canvas keep the last character below the
## descending moon. The shader uses the same baseline for its ink wash.
static func title_offset(view: Vector2, row_gap: float) -> float:
	var narrow := 1.0 - smoothstep(1.03, 1.47, view.x / view.y)
	return row_gap * 1.72 + narrow * minf(view.y, view.x) * 0.078


func draw_bottom_title(canvas: Control, center: Vector2, row_gap: float, reveal: float, opacity: float = 1.0) -> void:
	var font := Fonts.light()
	var font_size := clampi(int(minf(canvas.size.y * 0.058, canvas.size.x * 0.064)), 11, 56)
	var glyph_width := font.get_string_size("道", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var final_gap := glyph_width * 1.08
	var title_y := center.y + title_offset(canvas.size, row_gap)
	var middle := (float(BOTTOM_TITLE.length()) - 1.0) * 0.5
	for index in BOTTOM_TITLE.length():
		var outward_index := absf(float(index) - middle) / middle
		var local_progress := smoothstep(outward_index * 0.2, 0.72 + outward_index * 0.2, reveal)
		if local_progress <= 0.0:
			continue
		var final_x := (float(index) - middle) * final_gap
		var glyph_position := Vector2(center.x + final_x * lerpf(0.76, 1.0, ease(local_progress, -1.5)), title_y)
		var glyph := BOTTOM_TITLE.substr(index, 1)
		var glyph_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline := glyph_position + Vector2(-glyph_size.x * 0.5, glyph_size.y * 0.34)
		TaiChiGlowDrawing.draw_text(canvas, font, baseline, glyph, font_size, local_progress * opacity * 0.95)
	pass
