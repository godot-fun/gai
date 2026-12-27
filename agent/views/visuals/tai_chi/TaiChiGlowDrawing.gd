class_name TaiChiGlowDrawing
extends RefCounted

## Shared luminous drawing style for Tai Chi typography and symbolic strokes.
## The foreground remains neutral while the active theme color is reserved for
## a restrained two-layer halo.

const TEXT_NEAR_GLOW_ALPHA := 0.11
const TEXT_FAR_GLOW_ALPHA := 0.045
const LINE_NEAR_GLOW_ALPHA := 0.11
const LINE_FAR_GLOW_ALPHA := 0.04
const INNER_RING_FOREGROUND_MIX := 0.28
const JUSTIFICATION := TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND


## Share the same radial falloff across all lanterns, stars and moving tips.
## A textured quad stays smooth at 4K without tessellating nested discs.
static var halo_texture: GradientTexture2D
static var bead_texture: GradientTexture2D


static func radial_texture(gradient: Gradient, resolution: int = 192) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.width = resolution
	texture.height = resolution
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.gradient = gradient
	return texture


static func draw_halo(canvas: Control, pos: Vector2, radius: float, tint: Color) -> void:
	if tint.a <= 0.0 or radius <= 0.0:
		return
	if halo_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(Color.WHITE, 0.0))
		for i in range(1, 16):
			var u := i / 16.0
			gradient.add_point(u, Color(Color.WHITE, pow(1.0 - u, 2.6)))
		halo_texture = radial_texture(gradient)
	var half_extent := Vector2.ONE * radius
	canvas.draw_texture_rect(halo_texture, Rect2(pos - half_extent, half_extent * 2.0), false, tint)
	pass


## Tiny lights have a softer edge than the large painted circles. A single
## quad per point avoids rebuilding antialiased polygons for every droplet.
static func draw_bead(canvas: Control, pos: Vector2, radius: float, tint: Color) -> void:
	if tint.a <= 0.0 or radius <= 0.0:
		return
	if bead_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color.WHITE)
		gradient.set_color(1, Color(Color.WHITE, 0.0))
		gradient.add_point(0.58, Color.WHITE)
		bead_texture = radial_texture(gradient, 32)
	var extent := Vector2.ONE * (radius * 1.27)
	canvas.draw_texture_rect(bead_texture, Rect2(pos - extent, extent * 2.0), false, tint)
	pass


static func outer_ring_color(alpha: float) -> Color:
	return Color(gold(), alpha)


static func inner_ring_color(alpha: float) -> Color:
	var color := ThemeColor.accent_theme_color().lerp(rice_paper(), INNER_RING_FOREGROUND_MIX)
	return Color(color, alpha)


static func draw_text(canvas: Control, font: Font, baseline: Vector2, text: String, font_size: int, alpha: float, foreground: Color = rice_paper()) -> void:
	var near_width := clampi(int(round(float(font_size) * 0.09)), 2, 7)
	var far_width := clampi(int(round(float(font_size) * 0.17)), 4, 13)
	# Rasterize enlarged outlines and type at display density. Keep the number
	# of font atlas variants bounded while resizing a window between displays.
	var density := minf(3.0, ceilf(canvas.scale.x)) if canvas.scale.x > 1.0 else 0.0
	canvas.draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size,
		far_width, ThemeColor.alpha_theme_color(alpha * TEXT_FAR_GLOW_ALPHA),
		JUSTIFICATION, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, density)
	canvas.draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size,
		near_width, ThemeColor.alpha_theme_color(alpha * TEXT_NEAR_GLOW_ALPHA),
		JUSTIFICATION, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, density)
	canvas.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size,
		Color(foreground, alpha), JUSTIFICATION, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, density)
	pass


static func draw_centered_text(canvas: Control, font: Font, text: String, pos: Vector2, font_size: int, alpha: float, foreground: Color = rice_paper()) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := pos + Vector2(-text_size.x * 0.5, text_size.y * 0.34)
	draw_text(canvas, font, baseline, text, font_size, alpha, foreground)
	pass


static func draw_light_centered_text(canvas: Control, text: String, pos: Vector2, font_size: int, alpha: float) -> void:
	if alpha <= 0.0:
		return
	draw_centered_text(canvas, Fonts.light(), text, pos, font_size, alpha)
	pass


static func draw_line(canvas: Control, start: Vector2, finish: Vector2, line_width: float, alpha: float) -> void:
	canvas.draw_line(start, finish, ThemeColor.alpha_theme_color(alpha * LINE_FAR_GLOW_ALPHA),
		line_width * 5.0, true)
	canvas.draw_line(start, finish, ThemeColor.alpha_theme_color(alpha * LINE_NEAR_GLOW_ALPHA),
		line_width * 2.8, true)
	canvas.draw_line(start, finish, Color(rice_paper(), alpha), line_width, true)
	pass


static func draw_tapered_line(canvas: Control, start: Vector2, finish: Vector2, start_width: float, finish_width: float, alpha: float) -> void:
	var direction := start.direction_to(finish)
	if direction.is_zero_approx():
		return
	var normal := direction.rotated(PI * 0.5)
	draw_tapered_layer(canvas, start, finish, normal, start_width * 5.0, finish_width * 5.0,
		ThemeColor.alpha_theme_color(alpha * LINE_FAR_GLOW_ALPHA))
	draw_tapered_layer(canvas, start, finish, normal, start_width * 2.8, finish_width * 2.8,
		ThemeColor.alpha_theme_color(alpha * LINE_NEAR_GLOW_ALPHA))
	draw_tapered_layer(canvas, start, finish, normal, start_width, finish_width,
		Color(Colors.primary_text, alpha))
	pass


static func draw_tapered_layer(canvas: Control, start: Vector2, finish: Vector2, normal: Vector2, start_width: float, finish_width: float, color: Color) -> void:
	var points := PackedVector2Array([
		start + normal * start_width * 0.5,
		finish + normal * finish_width * 0.5,
		finish - normal * finish_width * 0.5,
		start - normal * start_width * 0.5,
	])
	canvas.draw_colored_polygon(points, color)
	pass


static func draw_polyline(canvas: Control, points: PackedVector2Array, line_width: float, alpha: float) -> void:
	canvas.draw_polyline(points, ThemeColor.alpha_theme_color(alpha * LINE_FAR_GLOW_ALPHA),
		line_width * 5.0, true)
	canvas.draw_polyline(points, ThemeColor.alpha_theme_color(alpha * LINE_NEAR_GLOW_ALPHA),
		line_width * 2.8, true)
	canvas.draw_polyline(points, Color(Colors.primary_text, alpha), line_width, true)
	pass


static func draw_circle(canvas: Control, center: Vector2, radius: float, line_width: float, alpha: float) -> void:
	canvas.draw_circle(center, radius, ThemeColor.alpha_theme_color(alpha * LINE_FAR_GLOW_ALPHA),
		false, line_width * 5.0, true)
	canvas.draw_circle(center, radius, ThemeColor.alpha_theme_color(alpha * LINE_NEAR_GLOW_ALPHA),
		false, line_width * 2.8, true)
	canvas.draw_circle(center, radius, Color(Colors.primary_text, alpha), false, line_width, true)
	pass


## Soft pin of light at a moving brush tip or a compass bearing.
static func draw_glint(canvas: Control, pos: Vector2, radius: float, alpha: float) -> void:
	if alpha <= 0.0:
		return
	draw_halo(canvas, pos, radius * 9.0, inner_ring_color(alpha * 0.34))
	canvas.draw_circle(pos, radius, Color(Colors.primary_text, alpha), true, -1.0, true)
	pass


## A single wave splits into two currents, then recedes as the lines settle.
static func draw_current(canvas: Control, center: Vector2, half_width: float, time: float, strength: float) -> void:
	if strength <= 0.0 or half_width < 1.0:
		return
	var amplitude := minf(canvas.size.y * 0.067, half_width * 0.18) * strength
	var tint := inner_ring_color(1.0)
	for strand in 12:
		var layer := float(strand) / 11.0
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for sample in 65:
			var u := float(sample) / 32.0 - 1.0
			var envelope := 1.0 - u * u
			var wave := sin(u * 6.0 + layer * 3.4 - time * 1.9) + 0.34 * sin(u * 12.0 + time + layer)
			points.append(center + Vector2(half_width * u, amplitude * envelope * wave * (layer - 0.5) * 1.7))
			colors.append(Color(tint, strength * envelope * (0.19 if strand % 5 == 0 else 0.065)))
		canvas.draw_polyline_colors(points, colors, 1.0, true)
	for index in 64:
		var phase := fposmod(float(index) * 0.618 + time * 0.12, 1.0)
		var u := phase * (-1.0 if index % 2 == 0 else 1.0)
		var height := sin(index * 17.4 + time * 0.7) * (1.0 + 0.55 * cos(index * 2.7))
		var pos := center + Vector2(u * half_width, amplitude * height)
		canvas.draw_circle(pos, 0.7 + 0.5 * cos(index * 3.6), Color(tint, strength * sin(phase * PI) * 0.64), true, -1.0, true)
	for side in [-1.0, 1.0]:
		draw_glint(canvas, center + Vector2(side * half_width, 0.0), 2.3, strength)
	pass


## Wrap subtitles at sentence boundaries, keeping the block inside its available space.
static func draw_subtitle(canvas: Control, sentences: PackedStringArray, pos: Vector2, font_size: int, alpha: float, max_width: float) -> void:
	if alpha <= 0.0:
		return
	var font := Fonts.medium()
	var full_text := " ".join(sentences)
	if font.get_string_size(full_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		sentences = PackedStringArray([full_text])
	var spacing := font_size * 1.45
	if pos.y + spacing * (sentences.size() - 0.35) > canvas.size.y:
		return
	for sentence in sentences:
		if font.get_string_size(sentence, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
			return
	for index in sentences.size():
		draw_centered_text(canvas, font, sentences[index], pos + Vector2.DOWN * spacing * index, font_size, alpha, Colors.secondary_text)
	pass


static func rice_paper() -> Color:
	return Colors.primary_text.lerp(Color("fff0cf"), 0.73) if ThemeColor.is_dark_theme() else Color("18353a")


static func gold() -> Color:
	return Color("f4c982") if ThemeColor.is_dark_theme() else Color("916129")


## The opening seal joins 乾 and 坤. The closing seal carries the actual six lines.
static func draw_seal(canvas: Control, center: Vector2, width: float, alpha: float, value: int = 7) -> void:
	if alpha <= 0.0 or width < 8.0:
		return
	var cinnabar := Color("d9533b") if ThemeColor.is_dark_theme() else Color("b63622")
	var edge := width * 0.5
	var corners := PackedVector2Array()
	for point: Vector2 in [Vector2(-0.96, -0.93), Vector2(1.0, -1.0), Vector2(0.97, 0.93), Vector2(-1.0, 1.0), Vector2(-0.96, -0.93)]:
		corners.append(center + point * edge)
	canvas.draw_polyline(corners, Color(cinnabar, alpha), maxf(1.0, width * 0.064), true)
	for row in 6:
		var y := (row - 2.5) * width * 0.123
		var left := center + Vector2(-width * 0.32, y)
		var right := center + Vector2(width * 0.32, y - width * 0.018)
		if (value & (1 << row)) != 0:
			canvas.draw_line(left, right, Color(cinnabar, alpha), width * 0.075, true)
		else:
			canvas.draw_line(left, left.lerp(right, 0.4), Color(cinnabar, alpha), width * 0.075, true)
			canvas.draw_line(left.lerp(right, 0.6), right, Color(cinnabar, alpha), width * 0.075, true)
	pass


static func draw_star(canvas: Control, pos: Vector2, radius: float, alpha: float) -> void:
	var tint := gold()
	draw_halo(canvas, pos, radius * 7.3, Color(tint, alpha * 0.49))
	for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]:
		var ray := axis * radius * 3.7
		canvas.draw_line(pos - ray, pos + ray, Color(tint, alpha * 0.53), 1.0, true)
	canvas.draw_circle(pos, radius, Color(rice_paper(), alpha), true, -1.0, true)
	pass
