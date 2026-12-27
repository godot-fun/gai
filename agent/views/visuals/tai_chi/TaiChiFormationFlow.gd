class_name TaiChiFormationFlow
extends RefCounted

## Bends the three duality strokes into the outer ring and two eye circles,
## then resolves those construction paths into the complete taiji symbol.

const TRANSITION_SECONDS := 3.2
const TITLE := "易有太极，是生两仪"
const SUBTITLE := ["There is in the Changes the Great Primal Beginning.", "This generates the two primary forces."]
const CURVE_STEPS := 72
const DOT_RADIUS_RATIO := 0.105
const CONSTRUCTION_WIDTH := 2.0
const CONSTRUCTION_ALPHA := 0.62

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


func outer_progress() -> float:
	return smoothstep(0.0, 0.38, progress())


func upper_inner_progress() -> float:
	return smoothstep(0.34, 0.56, progress())


func lower_inner_progress() -> float:
	return smoothstep(0.48, 0.68, progress())


func divider_progress() -> float:
	return smoothstep(0.68, 0.86, progress())


func fill_progress() -> float:
	return smoothstep(0.86, 1.0, progress())


func previous_state_opacity() -> float:
	return 1.0 - smoothstep(0.0, 0.28, progress())


func symbol_radius(canvas_size: Vector2) -> float:
	return minf(canvas_size.x, canvas_size.y) * 0.285


func symbol_center(canvas_size: Vector2) -> Vector2:
	return canvas_size * 0.5 - Vector2(0.0, minf(42.0, canvas_size.y * 0.055))


func draw(canvas: Control, center: Vector2, available_width: float) -> void:
	if not active:
		return
	var reveal := progress()
	var radius := symbol_radius(canvas.size)
	var symbol_center_position := symbol_center(canvas.size)
	var source_half_width := minf(available_width * 0.38, 620.0)
	var source_gap := source_half_width * 0.13
	var row_gap := minf(105.0, canvas.size.y * 0.14)
	var source_yang_y := center.y - row_gap * 0.5
	var source_yin_y := center.y + row_gap * 0.5
	var fill_alpha := fill_progress()
	var construction_alpha := 1.0 - fill_alpha
	if construction_alpha > 0.0:
		draw_outer_morph(canvas, symbol_center_position, radius, source_half_width, source_yang_y, outer_progress(), construction_alpha)
		draw_inner_morph(canvas, symbol_center_position, radius, source_half_width, source_gap, source_yin_y, upper_inner_progress(), lower_inner_progress(), construction_alpha)
		draw_divider(canvas, symbol_center_position, radius, divider_progress(), construction_alpha)
	draw_caption(canvas, symbol_center_position + Vector2(0.0, radius + minf(82.0, canvas.size.y * 0.11)), reveal)
	pass


func draw_outer_morph(canvas: Control, center: Vector2, radius: float, half_width: float, source_y: float, reveal: float, alpha: float) -> void:
	var line_alpha := alpha * CONSTRUCTION_ALPHA
	if is_equal_approx(reveal, 1.0):
		TaiChiGlowDrawing.draw_circle(canvas, center, radius, CONSTRUCTION_WIDTH, line_alpha)
		return
	var points := PackedVector2Array()
	var bend := ease(reveal, -1.4)
	for index in range(CURVE_STEPS + 1):
		var ratio := float(index) / float(CURVE_STEPS)
		var source := Vector2(center.x + lerpf(-half_width, half_width, ratio), source_y)
		# Join the two ends at the bottom of the ring so the stroke's midpoint is
		# lifted upward first, forming an arch before it closes into a circle.
		var angle := PI * 0.5 + TAU * ratio
		var target := center + Vector2.from_angle(angle) * radius
		points.append(source.lerp(target, bend))
	draw_temper(canvas, points, radius, TaiChiEvolutionFlow.Lineage.metal(true), sin(reveal * PI) * alpha)
	TaiChiGlowDrawing.draw_polyline(canvas, points, CONSTRUCTION_WIDTH, line_alpha)
	pass


## Heat both edges of a bending line, keeping every thread on the moving
## construction path. The two tips leave sparks as they meet at the rim.
func draw_temper(canvas: Control, path: PackedVector2Array, radius: float, tint: Color, heat: float) -> void:
	if heat <= 0.001:
		return
	var pale := TaiChiGlowDrawing.rice_paper()
	var count := path.size() - 1
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var colors := PackedColorArray()
	var edge := PackedColorArray()
	var pen := maxf(1.0, radius * 0.0082)
	for j in count + 1:
		var u := float(j) / count
		var normal := path[maxi(0, j - 1)].direction_to(path[mini(count, j + 1)]).orthogonal()
		var flicker := 0.56 + 0.44 * sin(u * 23.4 - elapsed * 7.2)
		var wave := sin(u * 11.3 + elapsed * 4.7) * (0.61 + 0.32 * flicker)
		var spread := radius * (0.035 + 0.031 * flicker) * sin(u * PI)
		var offset := normal * spread
		left.append(path[j] - offset * (0.8 + 0.53 * wave))
		right.append(path[j] + offset * (0.8 - 0.53 * wave))
		colors.append(Color(tint, heat * (0.17 + 0.14 * flicker)))
		edge.append(Color(tint.lerp(pale, 0.43 * flicker), heat * (0.42 + 0.47 * flicker)))
		if j % 5 == 2:
			var spark := path[j] + offset * (1.03 + wave) * sin(u * 122.9 + elapsed * 3.0)
			TaiChiGlowDrawing.draw_bead(canvas, spark, pen * 0.76, Color(pale, heat * (0.46 + 0.5 * flicker)))
	canvas.draw_polyline_colors(path, colors, pen * 7.52, true)
	canvas.draw_polyline_colors(path, edge, pen * 2.16, true)
	canvas.draw_polyline_colors(left, edge, pen * 0.63, true)
	canvas.draw_polyline_colors(right, edge, pen * 0.63, true)
	for end: Vector2 in [path[0], path[-1]]:
		TaiChiGlowDrawing.draw_halo(canvas, end, radius * 0.27, Color(tint, heat * 0.97))
		TaiChiGlowDrawing.draw_star(canvas, end, pen * 1.64, heat)
	pass


func draw_inner_morph(canvas: Control, center: Vector2, radius: float, half_width: float, gap: float, source_y: float, upper_reveal: float, lower_reveal: float, alpha: float) -> void:
	for side in 2:
		var points := PackedVector2Array()
		var reveal := upper_reveal if side == 0 else lower_reveal
		var dot_center := center + Vector2(0.0, (-0.5 if side == 0 else 0.5) * radius)
		var eased_reveal := ease(reveal, -1.4)
		var source_start := -half_width if side == 0 else gap
		var source_end := -gap if side == 0 else half_width
		if reveal <= 0.0:
			TaiChiGlowDrawing.draw_line(canvas, Vector2(center.x + source_start, source_y), Vector2(center.x + source_end, source_y), CONSTRUCTION_WIDTH, alpha * CONSTRUCTION_ALPHA)
			continue
		var source_center := Vector2(center.x + (source_start + source_end) * 0.5, source_y)
		var source_radius_x := absf(source_end - source_start) * 0.5
		var target_radius := radius * DOT_RADIUS_RATIO
		var shape_center := source_center.lerp(dot_center, eased_reveal)
		var radius_x := lerpf(source_radius_x, target_radius, eased_reveal)
		var radius_y := target_radius * eased_reveal
		# A zero-height ellipse is the original horizontal segment traced in both
		# directions. Raising its vertical radius opens it into a circle without any
		# point crossing another point, avoiding the knot created by line-to-circle
		# point interpolation.
		for index in range(CURVE_STEPS + 1):
			var ratio := float(index) / float(CURVE_STEPS)
			var angle := TAU * ratio
			points.append(shape_center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
		draw_temper(canvas, points, radius, TaiChiEvolutionFlow.Lineage.metal(false), sin(PI * reveal) * alpha)
		TaiChiGlowDrawing.draw_polyline(canvas, points, 1.6, alpha * CONSTRUCTION_ALPHA)
		var focus := smoothstep(0.35, 0.92, eased_reveal) * alpha
		var angle := elapsed * 4.2 + side * PI
		var spark := shape_center + Vector2.from_angle(angle) * Vector2(radius_x, radius_y)
		TaiChiGlowDrawing.draw_star(canvas, spark, maxf(1.0, radius * 0.01), focus)
	pass


func draw_divider(canvas: Control, center: Vector2, radius: float, reveal: float, alpha: float) -> void:
	if reveal <= 0.0:
		return
	var upper_points := PackedVector2Array()
	var lower_points := PackedVector2Array()
	var upper_center := center - Vector2(0.0, radius * 0.5)
	var lower_center := center + Vector2(0.0, radius * 0.5)
	var upper_reveal := minf(reveal * 2.0, 1.0)
	var lower_reveal := clampf(reveal * 2.0 - 1.0, 0.0, 1.0)
	var upper_steps := maxi(2, int(ceil(float(CURVE_STEPS / 2) * upper_reveal)))
	for index in range(upper_steps + 1):
		var ratio := upper_reveal * float(index) / upper_steps
		var upper_angle := -PI * 0.5 + PI * ratio
		upper_points.append(upper_center + Vector2.from_angle(upper_angle) * radius * 0.5)
	var line_alpha := alpha * CONSTRUCTION_ALPHA
	if lower_reveal <= 0.0:
		TaiChiGlowDrawing.draw_glint(canvas, upper_points[-1], 2.2, alpha)
	draw_temper(canvas, upper_points, radius, TaiChiEvolutionFlow.Lineage.metal(false), alpha * sin(PI * upper_reveal * 0.83))
	TaiChiGlowDrawing.draw_polyline(canvas, upper_points, CONSTRUCTION_WIDTH, line_alpha)
	if lower_reveal > 0.0:
		var lower_steps := maxi(2, int(ceil(float(CURVE_STEPS / 2) * lower_reveal)))
		for index in range(lower_steps + 1):
			var ratio := lower_reveal * float(index) / lower_steps
			var lower_angle := -PI * 0.5 - PI * ratio
			lower_points.append(lower_center + Vector2.from_angle(lower_angle) * radius * 0.5)
		TaiChiGlowDrawing.draw_glint(canvas, lower_points[-1], 2.2, alpha * (1.0 - smoothstep(0.9, 1.0, lower_reveal)))
		draw_temper(canvas, lower_points, radius, TaiChiEvolutionFlow.Lineage.metal(true), alpha * sin(PI * lower_reveal * 0.83))
		TaiChiGlowDrawing.draw_polyline(canvas, lower_points, CONSTRUCTION_WIDTH, line_alpha)
	pass


static func draw_caption(canvas: Control, pos: Vector2, reveal: float, opacity: float = 1.0) -> void:
	var title_reveal := smoothstep(0.62, 1.0, reveal)
	if title_reveal <= 0.0:
		return
	var font := Fonts.light()
	var font_size := clampi(int(minf(canvas.size.y * 0.046, canvas.size.x * 0.092)), 14, 46)
	var glyph_width := font.get_string_size("极", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var gap := glyph_width * 1.06
	var middle := (float(TITLE.length()) - 1.0) * 0.5
	for index in TITLE.length():
		var outward := absf(float(index) - middle) / middle
		var local := smoothstep(outward * 0.18, 0.76 + outward * 0.18, title_reveal)
		if local <= 0.0:
			continue
		var glyph := TITLE.substr(index, 1)
		var glyph_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var target_x := (float(index) - middle) * gap
		var baseline := pos + Vector2(target_x * lerpf(0.8, 1.0, ease(local, -1.5)) - glyph_size.x * 0.5, glyph_size.y * 0.34)
		TaiChiGlowDrawing.draw_text(canvas, font, baseline, glyph, font_size, local * 0.82 * opacity)
	TaiChiGlowDrawing.draw_subtitle(canvas, SUBTITLE, pos + Vector2.DOWN * font_size * 1.08,
		clampi(int(canvas.size.y * 0.014), 10, 15), title_reveal * 0.68 * opacity, canvas.size.x * 0.94)
	pass
