class_name TaiChiBaguaFlow
extends RefCounted

## Pulls the eight trigrams out of the completed hierarchy and settles them into
## a circular compass. Each trigram leaves the row from left to right.

const TRANSITION_SECONDS := 5.8
## Two control points per trigram, expressed in short-side units. Give the
## departing row separate lanes so 兑/离 and 坎/艮 do not cross one another.
const FLIGHT_CURVES := [
	Vector4(-0.290, -0.460, -0.135, -0.380),
	Vector4(-0.215, -0.170, -0.435, -0.375),
	Vector4(-0.200, -0.100, -0.330, -0.220),
	Vector4(-0.170, 0.000, -0.265, -0.055),
	Vector4(0.075, -0.275, 0.145, -0.320),
	Vector4(0.165, -0.285, 0.220, -0.185),
	Vector4(0.250, -0.050, 0.215, -0.090),
	Vector4(0.345, 0.100, 0.260, 0.120),
]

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


func hierarchy_opacity() -> float:
	# Only the supporting hierarchy fades. The trigrams and taiji are redrawn by
	# this flow at their current positions, so their motion remains continuous.
	return 1.0 - smoothstep(0.0, 0.28, progress())


func trigram_progress(index: int) -> float:
	# Small start offsets preserve the original row's left-to-right reading order.
	var start := 0.04 + float(index) * 0.035
	return smoothstep(start, start + 0.48, progress())


func frame_progress() -> float:
	return smoothstep(0.58, 0.92, progress())


func taiji_progress() -> float:
	return smoothstep(0.12, 0.62, progress())


func taiji_center(canvas_size: Vector2, evolution: TaiChiEvolutionFlow) -> Vector2:
	# Begin at the exact final position of the hierarchy phase, then move the same
	# shader-backed taiji into the compass center—no replacement image is created.
	return evolution.symbol_center(canvas_size).lerp(canvas_size * 0.5, ease(taiji_progress(), -1.35))


func taiji_radius(canvas_size: Vector2, evolution: TaiChiEvolutionFlow) -> float:
	var source_radius := evolution.symbol_radius(canvas_size)
	var target_radius := minf(canvas_size.x, canvas_size.y) * 0.155
	return lerpf(source_radius, target_radius, ease(taiji_progress(), -1.35))


func draw(canvas: Control, evolution: TaiChiEvolutionFlow) -> void:
	if not active:
		return
	var center := canvas.size * 0.5
	var short_side := minf(canvas.size.x, canvas.size.y)
	var orbit_radius := short_side * TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO
	for index in TaiChiHexagramCatalog.TRIGRAM_COUNT:
		draw_moving_trigram(canvas, evolution, center, orbit_radius, index)
	draw_frame(canvas, center, short_side)
	pass


func draw_moving_trigram(canvas: Control, evolution: TaiChiEvolutionFlow, center: Vector2, orbit_radius: float, index: int) -> void:
	var local := trigram_progress(index)
	var short_side := minf(canvas.size.x, canvas.size.y)
	var scale := TaiChiHexagramCatalog.orbit_scale(short_side)
	var area := evolution.content_area(canvas.size)
	# Source geometry intentionally matches TaiChiEvolutionFlow.draw_symbol_row.
	# At local == 0 the handoff is pixel-aligned; at local == 1 it is radial.
	var source := Vector2(area.position.x + (float(index) + 0.5) * area.size.x / float(TaiChiHexagramCatalog.TRIGRAM_COUNT), evolution.row_y(canvas.size, 3))
	var angle := TaiChiHexagramCatalog.compass_angle_from_trigram(index)
	var target := center + Vector2.from_angle(angle) * orbit_radius
	var position := flight_position(canvas.size, source, target, index, local)
	if local > 0.0 and local < 1.0:
		var wake := PackedVector2Array()
		var shades := PackedColorArray()
		var intensity := sin(PI * local)
		for sample in 21:
			var u := float(sample) / 20.0
			var past := maxf(0.0, local - 0.28 * u)
			wake.append(flight_position(canvas.size, source, target, index, past))
			shades.append(TaiChiGlowDrawing.outer_ring_color(0.63 * intensity * (1.0 - u)))
		canvas.draw_polyline_colors(wake, shades, 1.35, true)
		TaiChiGlowDrawing.draw_star(canvas, wake[4], clampf(short_side * 0.0024, 0.9, 3.0), intensity * 0.8)
	var turn := angle + PI * 0.5
	if turn > PI:
		turn -= TAU
	var rotation := turn * local
	var clearance := 1.0 - 0.25 * sin(PI * local)
	var source_width := evolution.symbol_width(canvas.size)
	var target_width := TaiChiHexagramCatalog.orbit_trigram_width(short_side)
	var width := lerpf(source_width, target_width, local) * clearance
	var line_gap := lerpf(7.0, TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_GAP * scale, local) * clearance
	var line_width := lerpf(3.0, TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_WIDTH * scale, local) * clearance
	var alpha := lerpf(TaiChiTrigramDrawing.SOURCE_ALPHA, TaiChiTrigramDrawing.BASE_ALPHA, local)
	draw_trigram(canvas, position, rotation, TaiChiHexagramCatalog.TRIGRAM_VALUES[index], width, line_gap, line_width, alpha)
	var offset := lerpf(evolution.name_offset(canvas.size), TaiChiHexagramCatalog.fitted_label_gap(short_side), local)
	var moving_name_position := position + Vector2.UP.rotated(rotation) * offset
	var target_font_size := TaiChiHexagramCatalog.orbit_label_font_size(short_side)
	var font_size := int(round(lerpf(float(evolution.name_size(canvas.size)), float(target_font_size), local)))
	TaiChiGlowDrawing.draw_light_centered_text(canvas, TaiChiHexagramCatalog.TRIGRAM_NAMES[index], moving_name_position, font_size,
		lerpf(0.76, TaiChiTrigramDrawing.LABEL_BASE_ALPHA, local) * (1.0 - 0.7 * sin(PI * local)))
	pass


static func flight_position(canvas_size: Vector2, source: Vector2, target: Vector2, index: int, local: float) -> Vector2:
	var side := minf(canvas_size.x, canvas_size.y)
	var curve: Vector4 = FLIGHT_CURVES[index]
	var depart := Vector2(canvas_size.x * 0.5, source.y) + Vector2(curve.x, curve.y + TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO) * side
	var approach := canvas_size * 0.5 + Vector2(curve.z, curve.w) * side
	return source.bezier_interpolate(depart, approach, target, local)


func draw_trigram(canvas: Control, center: Vector2, rotation: float, value: int, width: float, line_gap: float, line_width: float, alpha: float) -> void:
	TaiChiTrigramDrawing.draw_symbol(canvas, center, value, 3, width, line_gap, line_width,
		alpha, rotation)
	pass


## Keep the compass, its moving graduations and the fixed bearings continuous
## from the last construction stroke through the first hexagram split.
func draw_frame(canvas: Control, center: Vector2, short_side: float, rotation: float = 0.0, detail: float = 1.0, panorama: float = 0.0) -> void:
	var reveal := frame_progress()
	if reveal <= 0.0:
		return
	var start := -PI * 0.5
	var end := start + TAU * reveal
	var inner := TaiChiHexagramCatalog.hexagram_inner_ring_radius(short_side)
	var outer := TaiChiHexagramCatalog.hexagram_outer_ring_radius(short_side)
	var core := short_side * 0.214
	var ring_alpha := reveal * (1.0 - 0.5 * panorama)
	canvas.draw_arc(center, inner, start, end, 192, TaiChiGlowDrawing.inner_ring_color(ring_alpha * 0.26), 1.2, true)
	canvas.draw_arc(center, outer, start, end, 192, TaiChiGlowDrawing.outer_ring_color(ring_alpha * 0.54), 1.0, true)
	canvas.draw_arc(center, core, start, end, 144, TaiChiGlowDrawing.inner_ring_color(reveal * 0.25 * (1.0 - panorama)), 1.0, true)
	if detail <= 0.0:
		return
	draw_lunar_marks(canvas, center, outer + short_side * 0.015, reveal, detail, rotation)
	TaiChiGlowDrawing.draw_glint(canvas, center + Vector2.from_angle(end) * outer, 2.0, sin(PI * reveal))
	for tick in TaiChiHexagramCatalog.HEXAGRAM_COUNT:
		var phase := float(tick) / TaiChiHexagramCatalog.HEXAGRAM_COUNT
		var alpha := smoothstep(phase, phase + 1.0 / TaiChiHexagramCatalog.HEXAGRAM_COUNT, reveal) * detail
		if alpha <= 0.0:
			break
		var angle := start + TAU * phase
		var direction := Vector2.from_angle(angle + rotation)
		var major := tick % 8 == 0
		var length := (outer - inner) * (0.68 if major else 0.24)
		canvas.draw_line(center + direction * (outer - length), center + direction * outer,
			TaiChiGlowDrawing.outer_ring_color(alpha * (0.85 if major else 0.38)), 1.2, true)
		if not major:
			continue
		var axis := Vector2.from_angle(angle + PI / 8.0)
		var diamond := center + axis * short_side * 0.34
		var radial := axis * short_side * 0.011
		var tangent := radial.orthogonal() * 0.46
		var color := TaiChiGlowDrawing.outer_ring_color(alpha * 0.68)
		canvas.draw_colored_polygon(PackedVector2Array([diamond - radial, diamond + tangent, diamond + radial, diamond - tangent]), color)
		canvas.draw_line(center + axis * core, diamond - radial * 2.0, Color(color, alpha * 0.14), 1.0, true)
		canvas.draw_line(diamond + radial * 2.0, center + axis * inner, Color(color, alpha * 0.14), 1.0, true)
		canvas.draw_arc(center, core + short_side * 0.012, angle - 0.31, angle + 0.31, 32, Color(color, alpha * 0.38), 1.2, true)
	pass


## Four groups of seven pearl markers counter-rotate around the sixty-four ticks.
func draw_lunar_marks(canvas: Control, center: Vector2, radius: float, reveal: float, detail: float, rotation: float) -> void:
	if radius < 172.0:
		return
	var step := TAU / 28.0
	for index in 28:
		var t := float(index) / 28.0
		var alpha := detail * smoothstep(t, t + 1.0 / 28.0, reveal)
		if alpha <= 0.0:
			break
		var angle := -PI * 0.5 + index * step - rotation * 0.43
		var pos := center + Vector2.from_angle(angle) * radius
		var major := index % 7 == 0
		var color := TaiChiGlowDrawing.outer_ring_color(alpha * (0.88 if major else 0.51))
		canvas.draw_circle(pos, 2.3 if major else 1.25, color, true, -1.0, true)
		if major:
			canvas.draw_circle(pos, 4.7, Color(color, alpha * 0.45), false, 1.0, true)
		canvas.draw_arc(center, radius, angle + 0.023, angle + step - 0.023, 10, Color(color, alpha * 0.17), 1.0, true)
	pass
