class_name TaiChiEvolutionFlow
extends RefCounted

## A branch grows from each parent, carrying the existing lines to its two
## children. An incoming star inscribes one additional line at the top.
const Lineage := preload("res://agent/views/visuals/tai_chi/TaiChiLineage.gd")
const SPIN_SECONDS := 4.01
const ROW_CUES := [Vector2(2.93, 4.30), Vector2(SPIN_SECONDS, 6.72), Vector2(6.81, 9.61), Vector2(9.78, 12.96)]
const VERSES := ["太极生两仪", "两仪生四象", "四象生八卦"]
const SUBTITLES := ["The two primary forces emerge from the Great Ultimate.",
	"The two primary forces generate the four images.", "The four images generate the eight trigrams."]
const TRANSITION_SECONDS := 14.4
const ROW_COUNT := 4
const ROW_TOP_RATIO := 0.128
const CONTENT_LEFT_RATIO := 0.19
const CONTENT_WIDTH_RATIO := 0.62
const ROW_LABEL_X_RATIO := 0.129
const SYMBOL_WIDTH := 68.0
# The lowest bit is always drawn at the top. Adding a line shifts the parent left.
const DUALITY_NAMES := ["阳", "阴"]
const DUALITY_VALUES := [1, 0]
const FOUR_IMAGE_NAMES := ["太阳", "少阴", "少阳", "太阴"]
const FOUR_IMAGE_VALUES := [3, 2, 1, 0]

var elapsed: float = 0.0
var active: bool = false


func reset() -> void:
	elapsed = 0.0
	active = false
	pass


func begin() -> void:
	elapsed = 0.0
	active = true
	pass


func advance(delta: float) -> bool:
	if not active or elapsed >= TRANSITION_SECONDS:
		return false
	elapsed = minf(TRANSITION_SECONDS, elapsed + delta)
	return true


func progress() -> float:
	return smoothstep(0.0, 1.0, clampf(elapsed / TRANSITION_SECONDS, 0.0, 1.0))


func row_progress(row_from_bottom: int) -> float:
	var cue: Vector2 = ROW_CUES[row_from_bottom]
	return clampf(inverse_lerp(cue.x, cue.y, elapsed), 0.0, 1.0)


func shrink_progress() -> float:
	return smoothstep(0.39, 4.05, elapsed)


func final_caption_progress() -> float:
	return smoothstep(3.65, 4.41, elapsed)


func symbol_radius(canvas_size: Vector2) -> float:
	var source_radius := minf(canvas_size.x, canvas_size.y) * 0.285
	var target_radius := clampf(minf(canvas_size.x, canvas_size.y) * 0.058, 12.0, 54.0)
	return lerpf(source_radius, target_radius, ease(shrink_progress(), -1.5))


func symbol_center(canvas_size: Vector2) -> Vector2:
	# Shrinking never changes the established formation position. All hierarchy
	# geometry is anchored to this center instead of moving the taiji to a row.
	return canvas_size * 0.5 - Vector2(0.0, minf(42.0, canvas_size.y * 0.055))


func row_y(canvas_size: Vector2, row_from_bottom: int) -> float:
	var bottom := symbol_center(canvas_size).y
	var top := canvas_size.y * ROW_TOP_RATIO
	return lerpf(bottom, top, float(row_from_bottom) / float(ROW_COUNT - 1))


## Turn counterclockwise so the bright pearl is facing left when it
## lifts off. Complete the turn before the two branches are inked in.
static func jade_angle(time: float) -> float:
	return -TAU * smoothstep(0.0, SPIN_SECONDS, time)


## From their second mounting in the sky the two bodies descend into
## the very same sockets as the two branches. The moon follows the sun.
func descent(index: int) -> float:
	var local := item_progress(row_progress(1), index, 2)
	return smoothstep(0.02, 0.83, local)


func sky_position(view: Vector2, index: int) -> Vector2:
	var u := descent(index)
	var target := node_position(view, 1, index)
	var side := minf(view.x, view.y)
	var signum := -1.0 if index == 0 else 1.0
	var rise := smoothstep(2.41, 3.76, elapsed)
	var peak := view * Vector2(0.5 + 0.19 * signum, 0.165)
	var origin := symbol_center(view)
	var eye := (source_position(view, 1, index) - origin).rotated(jade_angle(elapsed))
	var start := (origin + eye).lerp(peak, rise)
	start.x += signum * side * 0.082 * sin(PI * rise)
	var bend := signum * side * 0.052 * sin(u * PI)
	return start.lerp(target, u) + Vector2.RIGHT * bend


func node_position(view: Vector2, row: int, index: int) -> Vector2:
	var area := content_area(view)
	return Vector2(area.position.x + (index + 0.5) * area.size.x / (1 << row), row_y(view, row))


func draw(canvas: Control, opacity: float = 1.0, draw_trigrams: bool = true) -> void:
	if not active:
		return
	draw_departing_caption(canvas)
	if opacity <= 0.0:
		return
	var root := smoothstep(0.0, 1.0, row_progress(0)) * opacity
	# Keep every flight behind all tablets, including parents of later rows.
	for row in range(1, ROW_COUNT):
		var count := 1 << row
		for i in count:
			var local := item_progress(row_progress(row), i, count)
			if local <= 0.0:
				break
			var target := node_position(canvas.size, row, i)
			var parent := source_position(canvas.size, row, i)
			Lineage.draw_branch(canvas, parent, target, row, i, local, elapsed, opacity)
			if row > 1:
				var top := target - Vector2.DOWN * line_gap(canvas.size) * 0.5 * (row - 1)
				draw_flight_trail(canvas, top, smoothstep(0.17, 0.81, local), i, count)
	draw_row_label(canvas, "太极", row_y(canvas.size, 0), root)
	draw_final_caption(canvas, opacity)
	draw_symbol_row(canvas, "两仪", DUALITY_NAMES, DUALITY_VALUES, 1, opacity)
	draw_symbol_row(canvas, "四象", FOUR_IMAGE_NAMES, FOUR_IMAGE_VALUES, 2, opacity)
	draw_symbol_row(canvas, "八卦", TaiChiHexagramCatalog.TRIGRAM_NAMES, TaiChiHexagramCatalog.TRIGRAM_VALUES, 3, opacity, draw_trigrams)
	pass


func draw_departing_caption(canvas: Control) -> void:
	# Continue the exact title layout from TaiChiFormationFlow and fade it away
	# without changing font sizes, which would rasterize new glyph sizes mid-animation.
	var shrink := shrink_progress()
	var opacity := 1.0 - smoothstep(0.0, 1.0, shrink)
	if opacity <= 0.0:
		return
	var source_radius := minf(canvas.size.x, canvas.size.y) * 0.285
	var symbol_origin := canvas.size * 0.5 - Vector2(0.0, minf(42.0, canvas.size.y * 0.055))
	var position := symbol_origin + Vector2(0.0, source_radius + minf(82.0, canvas.size.y * 0.11))
	TaiChiFormationFlow.draw_caption(canvas, position, 1.0, opacity)
	pass


func symbol_width(canvas_size: Vector2) -> float:
	return minf(SYMBOL_WIDTH, minf(canvas_size.y * 0.068, content_area(canvas_size).size.x * 0.076))


func socket_radius(view: Vector2, row: int) -> float:
	return minf(content_area(view).size.x / (1 << row) * 0.38, minf(view.x, view.y) * 0.0395)


func name_offset(canvas_size: Vector2) -> float:
	return minf(canvas_size.y * 0.058, maxf(17.0, minf(canvas_size.x, canvas_size.y) * 0.056))


func name_size(canvas_size: Vector2) -> int:
	return clampi(int(minf(canvas_size.y * 0.025, canvas_size.x * 0.035)), 8, 26)


func verse_index() -> int:
	return 2 if elapsed >= ROW_CUES[3].x else (1 if elapsed >= ROW_CUES[2].x else 0)


func verse_opacity() -> float:
	var index := verse_index()
	var amount := final_caption_progress()
	if index > 0:
		amount *= smoothstep(0.0, 0.35, elapsed - ROW_CUES[index + 1].x)
	if index < 2:
		amount *= smoothstep(0.0, 0.29, ROW_CUES[index + 2].x - elapsed)
	return amount


func draw_final_caption(canvas: Control, reveal: float) -> void:
	var amount := reveal * verse_opacity()
	if amount <= 0.0:
		return
	var index := verse_index()
	var side := minf(canvas.size.x, canvas.size.y)
	var font_size := clampi(int(side * 0.039), 13, 42)
	var at := symbol_center(canvas.size) + Vector2.DOWN * (symbol_radius(canvas.size) + maxf(17.0, canvas.size.y * 0.046))
	var glyph_gap := font_size * 1.16
	var title: String = VERSES[index]
	for i in title.length():
		var point := at + Vector2.RIGHT * ((i - 2) * glyph_gap)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, title[i], point, font_size, amount * 0.98)
	for direction: float in [-1.0, 1.0]:
		var axis := Vector2.RIGHT * direction
		var pin := at + axis * (glyph_gap * 3.16)
		var color := Lineage.metal(direction < 0.0)
		canvas.draw_line(pin, pin + axis * (glyph_gap * amount * 1.68), Color(color, amount * 0.78), 1.1, true)
		TaiChiGlowDrawing.draw_star(canvas, pin, maxf(1.0, side * 0.0025), amount)
	var subtitle := at + Vector2.DOWN * maxf(16.0, side * 0.039)
	TaiChiGlowDrawing.draw_subtitle(canvas, [SUBTITLES[index]], subtitle, clampi(int(side * 0.016), 10, 17), amount * 0.82, canvas.size.x * 0.90)
	pass


func line_gap(view: Vector2) -> float:
	return minf(view.x * 0.014, clampf(view.y * 0.009, 3.4, 9.0))


func line_width(view: Vector2) -> float:
	return maxf(1.2, line_gap(view) * 0.46)


## The first two branches emerge from the lower and upper pearls.
func source_position(view: Vector2, row: int, index: int) -> Vector2:
	var parent := node_position(view, row - 1, index >> 1)
	if row == 1:
		parent.y += symbol_radius(view) * (0.5 if index == 0 else -0.5)
	return parent


func draw_symbol_row(canvas: Control, title: String, names: Array, values: Array, row: int,
		opacity: float, show_symbols: bool = true) -> void:
	var reveal := row_progress(row)
	if reveal <= 0.0:
		return
	var view := canvas.size
	draw_row_label(canvas, title, row_y(view, row), smoothstep(0.03, 0.35, reveal) * opacity)
	if not show_symbols:
		return
	var width := symbol_width(view)
	var spacing := line_gap(view)
	var weight := line_width(view)
	var alpha := opacity * TaiChiTrigramDrawing.SOURCE_ALPHA
	var radius := socket_radius(view, row)
	for i in values.size():
		var local := item_progress(reveal, i, values.size())
		if local <= 0.0:
			continue
		var value: int = values[i]
		var target := node_position(view, row, i)
		var from := source_position(view, row, i)
		var landed := smoothstep(0.58, 1.0, local)
		var head := Lineage.branch_point(from, target, smoothstep(0.0, 0.84, local))
		Lineage.draw_socket(canvas, target, radius, row, value, landed, elapsed, opacity)
		# Since bit zero is the top line, every inherited stroke slides down
		# by half a spacing unit to make room for the new one.
		if row > 1:
			var pos := head + Vector2.DOWN * spacing * 0.5
			var carried := smoothstep(0.19, 0.79, local)
			TaiChiTrigramDrawing.draw_symbol(canvas, pos, value >> 1, row - 1, width * lerpf(0.28, 1.0, carried), spacing, weight, alpha * carried)
		var top := target - Vector2.DOWN * spacing * 0.5 * (row - 1)
		var birth := smoothstep(0.74, 0.94, local)
		Lineage.draw_birth_line(canvas, top, width, weight, value & 1, birth, alpha)
		var name_pos := target - Vector2.DOWN * name_offset(view)
		draw_name(canvas, names[i], name_pos, name_size(view), landed * opacity)
	pass


## Clear the small areas where a child branch passes behind the parent name.
static func draw_name(canvas: Control, name: String, pos: Vector2, font_size: int, opacity: float) -> void:
	if opacity <= 0.0:
		return
	var shadow := Color("050e19") if ThemeColor.is_dark_theme() else Color("fff8e9")
	for i in name.length():
		var point := pos + Vector2.RIGHT * (i - (name.length() - 1) * 0.5) * font_size
		TaiChiGlowDrawing.draw_halo(canvas, point, font_size * 1.72, Color(shadow, opacity * 0.94))
	TaiChiGlowDrawing.draw_centered_text(canvas, Fonts.medium(), name, pos, font_size, opacity * 0.98)
	pass


func content_area(canvas_size: Vector2) -> Rect2:
	return Rect2(canvas_size.x * CONTENT_LEFT_RATIO, 0.0,
		canvas_size.x * CONTENT_WIDTH_RATIO, canvas_size.y)


func item_progress(reveal: float, index: int, count: int) -> float:
	var spread := 0.26 if count == 2 else (0.49 if count == 4 else 0.65)
	var start := index * spread / (count - 1)
	return smoothstep(start, start + 1.0 - spread, reveal)


func flying_position(canvas_size: Vector2, target: Vector2, local: float, index: int, count: int) -> Vector2:
	# All symbols begin above the viewport. Their start x positions occupy a narrow
	# fan around the center, then alternating sine offsets create curved approaches
	# without changing the exact final target when local reaches 1.
	var spread := (float(index) - float(count - 1) * 0.5) / maxf(float(count - 1), 1.0)
	var start := Vector2(canvas_size.x * (0.5 + spread * 0.18), -70.0 - float(index % 3) * 28.0)
	var settle := ease(local, -1.65)
	var curve_direction := -1.0 if index % 2 == 0 else 1.0
	var curve := Vector2(curve_direction * sin(settle * PI) * minf(86.0, canvas_size.x * 0.045), 0.0)
	return start.lerp(target, settle) + curve


func draw_flight_trail(canvas: Control, target: Vector2, local: float, index: int, count: int) -> void:
	var strength := sin(local * PI)
	if strength <= 0.01:
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for step in 24:
		var t := float(step) / 23.0
		points.append(flying_position(canvas.size, target, maxf(0.0, local - 0.32 * t), index, count))
		colors.append(Color(Lineage.metal(index % 2 == 0), strength * (1.0 - t)))
	canvas.draw_polyline_colors(points, colors, 1.4, true)
	TaiChiGlowDrawing.draw_star(canvas, points[0], maxf(1.54, symbol_width(canvas.size) * 0.058), strength)
	pass


func draw_row_label(canvas: Control, text: String, y: float, reveal: float) -> void:
	var font_size := clampi(int(minf(canvas.size.y * 0.032, canvas.size.x * 0.041)), 10, 35)
	var x := canvas.size.x * ROW_LABEL_X_RATIO
	TaiChiGlowDrawing.draw_light_centered_text(canvas, text, Vector2(x, y), font_size, reveal * 0.93)
	pass
