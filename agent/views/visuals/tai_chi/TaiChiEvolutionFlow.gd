class_name TaiChiEvolutionFlow
extends RefCounted

## Expands the completed taiji into four generations. Rows rise from the taiji,
## while every row reveals its symbols in reading order from left to right.

## The deliberately long duration gives every generation enough time to travel
## from outside the viewport and settle before the next generation takes focus.
const TRANSITION_SECONDS := 14.4
const ROW_COUNT := 4
const ROW_TOP_RATIO := 0.16
const CONTENT_LEFT_RATIO := 0.25
const CONTENT_WIDTH_RATIO := 0.5
const ROW_LABEL_X_RATIO := 0.2
const SYMBOL_WIDTH := 54.0
# Values are stored top line first because [draw_line_symbol] lays lines out from
# top to bottom. This produces 乾 ☰ through 坤 ☷ in the displayed name order.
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
	# Rows overlap slightly, but their starts remain bottom-to-top: 太极、两仪、四象、八卦.
	var start := 0.26 + float(row_from_bottom) * 0.15
	return smoothstep(start, minf(start + 0.18, 1.0), progress())


func shrink_progress() -> float:
	# Shrinking finishes before movement begins so the large completed taiji does
	# not sweep across the whole screen at full size.
	return smoothstep(0.0, 0.18, progress())


func final_caption_progress() -> float:
	return smoothstep(0.34, 0.42, progress())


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


func draw(canvas: Control, opacity: float = 1.0, draw_trigrams: bool = true) -> void:
	if not active:
		return
	draw_departing_caption(canvas)
	draw_branches(canvas, opacity)
	draw_taiji_row(canvas, row_progress(0) * opacity)
	draw_symbol_row(canvas, "两仪", DUALITY_NAMES, DUALITY_VALUES, 1,
		row_y(canvas.size, 1), row_progress(1), opacity)
	draw_symbol_row(canvas, "四象", FOUR_IMAGE_NAMES, FOUR_IMAGE_VALUES, 2,
		row_y(canvas.size, 2), row_progress(2), opacity)
	if draw_trigrams:
		# The bagua phase passes false and takes ownership of these same trigrams,
		# allowing them to move continuously into the circle without a cross-fade.
		draw_symbol_row(canvas, "八卦", TaiChiHexagramCatalog.TRIGRAM_NAMES, TaiChiHexagramCatalog.TRIGRAM_VALUES, 3,
			row_y(canvas.size, 3), row_progress(3), opacity)
	pass


## Each pair shares a parent. Grow the links as the children land, independently
## of the flight progress so fading out never sends a settled symbol back up.
func draw_branches(canvas: Control, opacity: float) -> void:
	if opacity <= 0.0 or canvas.size.y < 520.0:
		return
	var area := content_area(canvas.size)
	for row in range(1, ROW_COUNT):
		var count := 1 << row
		var cell := area.size.x / count
		var y := row_y(canvas.size, row)
		for index in count:
			var local := item_progress(row_progress(row), index, count)
			var reveal := smoothstep(0.74, 1.0, local)
			if reveal <= 0.0:
				continue
			var child_x := area.position.x + (index + 0.5) * cell
			var parent_x := child_x + (0.5 if index % 2 == 0 else -0.5) * cell
			var parent := Vector2(parent_x, row_y(canvas.size, row - 1))
			var child := Vector2(child_x, y)
			var start := parent - Vector2.DOWN * (name_offset(canvas.size) + name_size(canvas.size) * 0.82)
			if row == 1:
				start = parent.move_toward(child, symbol_radius(canvas.size) * 1.14)
			var finish := child + Vector2.DOWN * (row * 3.0 + 4.0)
			if start.y <= finish.y:
				continue
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			var pulse := fposmod(elapsed * 0.88 - row + 1.0, 3.0)
			var ink := TaiChiGlowDrawing.inner_ring_color(1.0)
			var gold := TaiChiGlowDrawing.gold()
			for sample in 21:
				var t := reveal * float(sample) / 20.0
				points.append(branch_point(start, finish, t))
				var light := smoothstep(0.0, 0.39, 0.39 - absf(t - pulse))
				colors.append(Color(ink.lerp(gold, light), (0.42 + light * 0.51) * opacity * reveal))
			canvas.draw_polyline_colors(points, colors, 1.25, true)
			if pulse < reveal:
				var alpha := sin(pulse * PI) * opacity * reveal
				TaiChiGlowDrawing.draw_star(canvas, branch_point(start, finish, pulse), 1.64, alpha * 0.82)
	pass


static func branch_point(start: Vector2, finish: Vector2, t: float) -> Vector2:
	return Vector2(lerpf(start.x, finish.x, t), lerpf(start.y, finish.y, smoothstep(0.0, 1.0, t)))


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
	return minf(SYMBOL_WIDTH, content_area(canvas_size).size.x * 0.082)


func name_offset(canvas_size: Vector2) -> float:
	return minf(34.0, canvas_size.y * 0.048)


func name_size(canvas_size: Vector2) -> int:
	return clampi(int(minf(canvas_size.y * 0.026, canvas_size.x * 0.042)), 9, 23)


func draw_taiji_row(canvas: Control, reveal: float) -> void:
	if reveal <= 0.0:
		return
	draw_row_label(canvas, "太极", row_y(canvas.size, 0), reveal)
	draw_final_caption(canvas, reveal * final_caption_progress())
	pass


func draw_final_caption(canvas: Control, reveal: float) -> void:
	if reveal <= 0.0:
		return
	var center := symbol_center(canvas.size)
	var radius := symbol_radius(canvas.size)
	var chinese_position := center + Vector2(0.0, radius + clampf(canvas.size.y * 0.04, 16.0, 38.0))
	TaiChiGlowDrawing.draw_light_centered_text(canvas, "两仪生四象，四象生八卦", chinese_position,
		clampi(int(minf(canvas.size.y * 0.024, canvas.size.x * 0.08)), 12, 26), reveal * 0.82)
	TaiChiGlowDrawing.draw_subtitle(canvas,
		["The two primary forces generate the four images.", "The four images generate the eight trigrams."],
		chinese_position + Vector2.DOWN * clampf(canvas.size.y * 0.035, 20.0, 34.0),
		clampi(int(canvas.size.y * 0.014), 10, 15), reveal * 0.68, canvas.size.x * 0.94)
	pass


func draw_symbol_row(canvas: Control, title: String, names: Array, values: Array, line_count: int, y: float, reveal: float, opacity: float) -> void:
	if reveal <= 0.0 or opacity <= 0.0:
		return
	draw_row_label(canvas, title, y, reveal * opacity)
	var area := content_area(canvas.size)
	var item_count := values.size()
	var cell_width := area.size.x / float(item_count)
	for index in item_count:
		var local := item_progress(reveal, index, item_count)
		if local <= 0.0:
			continue
		var target_center := Vector2(area.position.x + (float(index) + 0.5) * cell_width, y)
		var center := flying_position(canvas.size, target_center, local, index, item_count)
		var scale := lerpf(0.38, 1.0, ease(local, -1.8))
		draw_flight_trail(canvas, target_center, local, index, item_count)
		draw_line_symbol(canvas, center, values[index], line_count, symbol_width(canvas.size) * scale, local * opacity)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, names[index], center + Vector2(0.0, -name_offset(canvas.size) * scale),
			maxi(8, int(round(name_size(canvas.size) * scale))), local * 0.76 * opacity)
	pass


func content_area(canvas_size: Vector2) -> Rect2:
	return Rect2(canvas_size.x * CONTENT_LEFT_RATIO, 0.0,
		canvas_size.x * CONTENT_WIDTH_RATIO, canvas_size.y)


func item_progress(reveal: float, index: int, count: int) -> float:
	# Stagger each item across 70% of its row window. The remaining 30% is the
	# individual flight duration, preserving a clear left-to-right launch order.
	var start := float(index) / float(count) * 0.7
	return smoothstep(start, minf(start + 0.3, 1.0), reveal)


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
	for step in 14:
		var t := float(step) / 13.0
		points.append(flying_position(canvas.size, target, maxf(0.0, local - 0.12 * t), index, count))
		colors.append(TaiChiGlowDrawing.inner_ring_color(strength * (1.0 - t) * 0.55))
	canvas.draw_polyline_colors(points, colors, 1.4, true)
	TaiChiGlowDrawing.draw_glint(canvas, points[0], 1.7, strength)
	pass


func draw_row_label(canvas: Control, text: String, y: float, reveal: float) -> void:
	var font_size := clampi(int(minf(canvas.size.y * 0.034, canvas.size.x * 0.044)), 10, 34)
	var x := canvas.size.x * ROW_LABEL_X_RATIO
	TaiChiGlowDrawing.draw_light_centered_text(canvas, text, Vector2(x, y), font_size, reveal * 0.84)
	pass


func draw_line_symbol(canvas: Control, center: Vector2, value: int, line_count: int, width: float, reveal: float) -> void:
	var line_gap := 7.0 if line_count == 3 else 5.0
	TaiChiTrigramDrawing.draw_symbol(canvas, center, value, line_count, width, line_gap, 3.0,
		reveal * TaiChiTrigramDrawing.SOURCE_ALPHA)
	pass
