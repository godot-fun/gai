extends RefCounted

## Each branch carries an existing set of lines while a new stroke falls
## into the remaining place. The pair of children differ only at the top.


static func metal(yang: bool) -> Color:
	if ThemeColor.is_dark_theme():
		return Color("ffbe56") if yang else Color("59dcfc")
	return Color("b43f0f") if yang else Color("036689")


## Depart from the parent on a tangent and turn up into the child.
static func branch_point(parent: Vector2, child: Vector2, u: float) -> Vector2:
	var difference := child - parent
	var a := parent + difference * Vector2(0.36, 0.04)
	var b := child - difference * Vector2(0.09, 0.79)
	return parent.bezier_interpolate(a, b, child, u)


static func draw_branch(canvas: Control, parent: Vector2, target: Vector2, row: int, index: int,
		local: float, time: float, alpha: float) -> void:
	var reach := smoothstep(0.0, 0.84, local)
	var span := target - parent
	var direction := 1.0 if index % 2 == 0 else -1.0
	var width := minf(absf(span.y) * 0.17, absf(span.x) * 0.135)
	var ink := metal(index % 2 == 0)
	var shine := TaiChiGlowDrawing.rice_paper()
	var height := minf(canvas.size.x, canvas.size.y)
	var stroke := maxf(0.9, height * 0.00167)
	var pulse := fposmod(time * 0.77 - row + 1.0, 3.0)
	var speed := sin(local * PI)
	var normal := span.orthogonal().normalized() * width
	# All filaments share the same Bézier spine, envelope and moving flash.
	# Sample fewer points on the short upper forks without changing their ends.
	var steps := 27 - 4 * row
	var spine := PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var outer_left := PackedVector2Array()
	var outer_right := PackedVector2Array()
	var beam_colors := PackedColorArray()
	var edge_colors := PackedColorArray()
	var mist := PackedColorArray()
	for j in steps + 1:
		var ratio := float(j) / steps
		var u := reach * ratio
		var pos := branch_point(parent, target, u)
		var curl := u * (1.0 - u) * (2.9 + 0.77 * sin(11.05 * u - time * 2.0 + row))
		var wave := 7.7 * u + time * 1.66
		var offset := normal * curl
		var amp := 0.34 * direction
		spine.append(pos)
		left.append(pos - offset * (0.66 + amp * sin(wave - 1.4)))
		right.append(pos + offset * (0.66 + amp * sin(wave + 1.4)))
		if row == 1:
			outer_left.append(pos - offset * 2.0 * (0.66 + amp * sin(wave - 2.8)))
			outer_right.append(pos + offset * 2.0 * (0.66 + amp * sin(wave + 2.8)))
		var beam := maxf(0.0, 1.0 - absf(u - pulse) * 5.1)
		var flash := maxf(beam * beam, speed * ratio * ratio * ratio)
		var start := smoothstep(0.0, 0.086, u) if row == 1 else smoothstep(0.116, 0.40, u)
		var opacity := alpha * (0.78 + flash * 0.22) * start
		var tint := ink.lerp(shine, flash * 0.85)
		beam_colors.append(Color(tint, opacity))
		edge_colors.append(Color(tint, opacity * 0.46))
		mist.append(Color(tint, opacity * 0.17))
	canvas.draw_polyline_colors(spine, mist, stroke * 5.3, true)
	canvas.draw_polyline_colors(spine, beam_colors, stroke, true)
	canvas.draw_polyline_colors(left, edge_colors, stroke * 0.61, true)
	canvas.draw_polyline_colors(right, edge_colors, stroke * 0.61, true)
	if row == 1:
		canvas.draw_polyline_colors(outer_left, mist, stroke * 0.59, true)
		canvas.draw_polyline_colors(outer_right, mist, stroke * 0.59, true)
	if pulse < reach:
		var glint := branch_point(parent, target, pulse)
		TaiChiGlowDrawing.draw_star(canvas, glint, maxf(1.0, height * 0.0026), sin(PI * pulse) * alpha)
	if speed > 0.004:
		var pos := branch_point(parent, target, reach)
		TaiChiGlowDrawing.draw_halo(canvas, pos, height * 0.057, Color(ink, alpha * speed * 0.71))
		TaiChiGlowDrawing.draw_star(canvas, pos, maxf(1.7, height * 0.0036), alpha * speed)
	pass


## The seals keep their shallow jade bevel in flight. One radial alpha
## profile is shared by every size and both ink palettes.
static var enamel: GradientTexture2D


static func draw_enamel(canvas: Control, point: Vector2, radius: float, dye: Color, phase: float, opacity: float) -> void:
	var dark := ThemeColor.is_dark_theme()
	var shade := Color("061323") if dark else Color("fff9ea")
	canvas.draw_circle(point, radius, Color(shade.lerp(dye, 0.044), opacity * 0.94), true, -1.0, true)
	if radius < 10.0:
		return
	if enamel == null:
		var face := Gradient.new()
		face.offsets = PackedFloat32Array([0.0, 0.56, 0.76, 0.817, 0.86, 0.94, 0.983, 1.0])
		face.colors = PackedColorArray([Color(Color.WHITE, 0.015), Color(Color.WHITE, 0.048), Color(Color.WHITE, 0.16),
			Color(Color.WHITE, 0.31), Color(Color.WHITE, 0.12), Color(Color.WHITE, 0.023),
			Color(Color.WHITE, 0.41), Color(Color.WHITE, 0.0)])
		enamel = TaiChiGlowDrawing.radial_texture(face)
	var extent := Vector2.ONE * radius
	canvas.draw_texture_rect(enamel, Rect2(point - extent, extent * 2.0), false, Color(dye, opacity))
	var angle := -2.32 + 0.31 * sin(phase)
	var spot := point + Vector2.from_angle(angle) * radius * 0.76
	var highlight := dye.lerp(TaiChiGlowDrawing.rice_paper(), 0.58)
	TaiChiGlowDrawing.draw_halo(canvas, spot, radius * 0.65, Color(highlight, opacity * 0.51))
	canvas.draw_arc(point, radius * 0.817, angle - 0.38, angle + 0.39, 17, Color(highlight, opacity * 0.73), maxf(0.75, radius * 0.026), true)
	pass


## Each seal has a different number of pins, matching its line count.
## The two halves of the circle echo the intact or divided top stroke.
static func draw_socket(canvas: Control, point: Vector2, radius: float, row: int, value: int,
		landed: float, time: float, alpha: float) -> void:
	if landed <= 0.0 or radius < 3.2:
		return
	var gold := metal((value & 1) == 1)
	var pearl := TaiChiGlowDrawing.rice_paper()
	var excite := sin(PI * landed)
	var strength := alpha * landed
	var r := radius * (0.65 + 0.35 * landed)
	TaiChiGlowDrawing.draw_halo(canvas, point, r * 2.55, Color(gold, strength * (0.48 + 0.42 * excite)))
	var stroke := maxf(0.9, r * 0.035)
	var theta := PI * (1.0 - landed)
	var phase := time * 0.95 + float(value)
	draw_enamel(canvas, point, r, gold, phase, strength)
	draw_rim(canvas, point, r, row, gold, phase, theta, strength)
	if excite > 0.005:
		var ring := r * (1.0 + 1.43 * landed)
		canvas.draw_arc(point, ring, -PI, PI, 64, Color(gold, alpha * excite * 0.74), stroke, true)
		for i in 12:
			var pos := point + Vector2.from_angle(i * TAU / 12.0) * (ring + r * 0.34 * sin(i * 8.71))
			TaiChiGlowDrawing.draw_bead(canvas, pos, stroke, Color(pearl, alpha * excite))
	pass


static func draw_rim(canvas: Control, point: Vector2, r: float, row: int, gold: Color,
		phase: float, theta: float, strength: float) -> void:
	var stroke := maxf(0.9, r * 0.035)
	var pearl := TaiChiGlowDrawing.rice_paper()
	for part in 2:
		var angle := theta + PI * part
		var line := Color(gold.lerp(pearl, 0.25 * (1.0 + sin(phase + angle))), strength * 0.72)
		# Inscription space above each seal, widest for the two-glyph names.
		if part == 0:
			canvas.draw_arc(point, r, angle + 0.15, angle + PI - 0.15, 24, line, stroke, true)
			if r >= 11.0:
				canvas.draw_arc(point, r * 1.12, angle + 0.57, angle + PI - 0.57, 18, Color(gold, strength * 0.39), stroke * 0.76, true)
		else:
			var cut := 0.92 if row == 2 else 0.54
			canvas.draw_arc(point, r, angle + 0.15, angle + PI * 0.5 - cut, 11, line, stroke, true)
			canvas.draw_arc(point, r, angle + PI * 0.5 + cut, angle + PI - 0.15, 11, line, stroke, true)
		if r < 11.0:
			continue
		for dot in row:
			var axis := Vector2.from_angle(angle + (dot - (row - 1.0) * 0.5) * 0.21)
			TaiChiGlowDrawing.draw_bead(canvas, point + axis * r * 1.13, stroke * 1.35, Color(gold, strength))
	pass


static func draw_birth_line(canvas: Control, point: Vector2, width: float, weight: float, bit: int,
		reveal: float, alpha: float) -> void:
	if reveal <= 0.0:
		return
	var half := width * 0.5
	# Draw a completed yang in one stroke. Two antialiased end caps
	# at the center leave a fine join at high display density.
	if bit == 1 and reveal >= 1.0:
		var extent := Vector2.RIGHT * half
		TaiChiTrigramDrawing.draw_segment(canvas, point - extent, point + extent, alpha, weight)
		return
	var gap := maxf(2.0, width * 0.16) if bit == 0 else 0.0
	for direction: float in [-1.0, 1.0]:
		var start := point + Vector2.RIGHT * (direction * gap)
		var end := point + Vector2.RIGHT * (direction * lerpf(gap, half, reveal))
		TaiChiTrigramDrawing.draw_segment(canvas, start, end, alpha, weight)
		if reveal < 0.99:
			TaiChiGlowDrawing.draw_glint(canvas, end, weight * 0.85, alpha * sin(reveal * PI))
	pass
