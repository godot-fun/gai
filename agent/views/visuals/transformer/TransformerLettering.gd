extends Node2D

## Typeset last, outside the light pass. The same anchors are used for all
## token centres, shader endpoints, and non-blocking pointer inspection.
const Flow := preload("TransformerFlow.gd")
const Imprint := preload("TransformerImprint.gd")
const L10N := "agent.transformer."
const STEP_PITCH := 156.0
const STEPS_Y := 823.0

var flow: Flow
var px := 1.0
var zoom := 1.0
var guided := false
var captions := false
var comparing := false
var hovered_step := -1
var opening_size := 1.0
var widths := PackedFloat32Array()
var sites := PackedVector4Array()
var weights := PackedVector4Array()
var cyan: Color
var amber: Color
var foreground: Color
var quiet: Color
var heads: Array[Color] = []
var hit_boxes: Array[Rect2] = []


func sync_palette() -> void:
	cyan = VisualColor.appearance_color(Color("62e4ff"))
	amber = VisualColor.appearance_color(Color("ffc576"))
	foreground = Colors.primary_text
	quiet = foreground.lerp(Colors.app_background, 0.37)
	heads = [
		VisualColor.appearance_color(Color("43deb9")),
		VisualColor.appearance_color(Color("a280ff")),
		VisualColor.appearance_color(Color("ffb574")),
	]
	queue_redraw()
	pass


func render(value: Flow, points: PackedVector4Array, strength: PackedVector4Array) -> void:
	flow = value
	sites = points
	weights = strength
	queue_redraw()
	pass


func hit_test(point: Vector2) -> int:
	for i in hit_boxes.size():
		if hit_boxes[i].has_point(point):
			return i
	return -1


func chapter_at(point: Vector2) -> int:
	if not guided or not captions or flow == null or flow.closing >= 0.0:
		return -1
	if point.y < STEPS_Y - 22.0 or point.y > STEPS_Y + 55.0:
		return -1
	var index := floori((point.x - 800.0) / (STEP_PITCH * sqrt(zoom)) + 3.0)
	if comparing and index == Flow.STEPS.size() - 1:
		return -1
	return index if index >= 0 and index < Flow.STEPS.size() else -1


func write(at: Vector2, text: String, font: Font, height: float, color: Color, maximum: float = 1500.0) -> Rect2:
	var font_px := maxi(1, roundi(height * px))
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	if width > maximum * px:
		font_px = maxi(1, floori(font_px * maximum * px / width))
		width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	if color.a > 0.004:
		var baseline := 0.5 * (font.get_ascent(font_px) - font.get_descent(font_px))
		var pen := (at * px + Vector2(-0.5 * width, baseline)).round()
		var halo := Color(Colors.app_background, 0.82 * color.a)
		draw_string_outline(font, pen, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, maxi(1, roundi(3.0 * px)), halo)
		draw_string(font, pen, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, color)
	var span := Vector2(width, font.get_height(font_px)) / px
	return Rect2(at - span * 0.5, span)


func _draw() -> void:
	if flow == null:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE / px)
	var fade := 1.0 - smoothstep(0.0, 0.45, flow.closing)
	if not flow.returned or flow.session != 0:
		draw_pieces(fade)
	draw_tools(fade)
	if captions and guided:
		draw_steps(fade)
	pass


## While the particles carry the large glyphs, leave a small, quiet copy of
## their positions behind. The query can still be inspected without captions.
func draw_pieces(fade: float) -> void:
	var t := flow.opening
	var rise := smoothstep(1.38, 2.72, t)
	var fold := smoothstep(5.2, 6.79, t)
	var seq := flow.sequence
	var count := seq.pieces.size()
	var guided_step := guided and captions
	hit_boxes.resize(count)
	var height := lerpf(Typography.DISPLAY_MEDIUM * opening_size, Typography.HEADLINE_LARGE, rise)
	height = lerpf(height, Typography.TITLE_LARGE * sqrt(zoom), fold)
	var gap := minf(202.0, 1100.0 / maxi(1, count - 1))
	var bars := smoothstep(3.2, 4.05, t) * (1.0 - smoothstep(5.1, 5.9, t))
	var peak := Vector3.ZERO
	if bars > 0.0:
		for i in seq.query + 1:
			peak = peak.max(Vector3(weights[i].x, weights[i].y, weights[i].z))
	var watching := flow.hover >= 0
	for i in count:
		var site := sites[i]
		var pos := Vector2(site.x, site.y)
		var span := lerpf(widths[i] * opening_size + 1.0, gap, rise)
		span = lerpf(span, minf(86.0, gap - 7.0), fold)
		var piece := Imprint.shorten(seq.pieces[i], clampi(floori(span / (10.0 * sqrt(zoom))), 4, 10))
		var weight := weights[i]
		var power := sqrt(maxf(weight.x, maxf(weight.y, weight.z)))
		var active := i == seq.query
		var lit := (0.77 if guided_step or watching or comparing else 0.32) + 0.20*power
		var hue := foreground.lerp(cyan, 0.36 + 0.49 * power)
		if site.w > 0.0 or (active and (watching or comparing)):
			hue = amber
			lit = 1.0 if active else 0.72
		if i > seq.query:
			lit = 0.13
		var alpha := fade * site.z * smoothstep(1.48, 2.29, t) * lerpf(1.0, lit, maxf(fold, float(watching)))
		var bearing := Vector2.ZERO
		if piece in ["，", "：", "；", "。", "！", "？", "、"]:
			bearing.x = height * 0.23
		var area := write(pos + bearing, piece, Fonts.medium(), height, Color(hue, alpha), span)
		hit_boxes[i] = area.grow(2 * Margin.STEP)
		if active and watching:
			var p := (pos + Vector2(0, -height * 0.96)) * px
			draw_circle(p, px * 2.6, Color(amber, alpha), true, -1.0, true)
		if guided_step or watching:
			var marker := pos + Vector2(0, 39)
			var opacity := fade * site.z * smoothstep(0.81, 1.54, t) * (1.0 - fold)
			if opacity > 0.004:
				write(marker, "%02d" % (i + 1), Fonts.code(), Typography.TITLE_SMALL * zoom, Color(quiet, opacity))
			if bars > 0.0 and i <= seq.query:
				draw_weights(marker, weight, peak, alpha * bars)
	if seq.truncated and rise > 0.0 and fold < 1.0:
		var tail := sites[count - 1]
		write(Vector2(tail.x + 79, tail.y), "…", Fonts.medium(), Typography.HEADLINE_SMALL, Color(quiet, fade * rise * (1.0 - fold)))
	pass


## Each row has one common scale across the sequence. Masked positions get
## no bars at all, so following an earlier query shows the causal boundary.
func draw_weights(marker: Vector2, weight: Vector4, peak: Vector3, alpha: float) -> void:
	var span := 52.0 * px
	for head in Flow.Sequence.HEADS:
		var a := (marker + Vector2(-26.0, 22.0 + head * 6.5)) * px
		var extent := Vector2(span, 0.0)
		var fraction := weight[head] / maxf(0.001, peak[head])
		draw_line(a, a + extent, VisualColor.stroke(quiet, alpha * 0.15), px, true)
		draw_line(a, a + extent * fraction, Color(heads[head], alpha * 0.94), 2.2 * px, true)
	pass


func draw_tools(alpha: float) -> void:
	for slot in Flow.TOOL_SLOTS:
		var tool := flow.tools[slot]
		if tool == null:
			continue
		var tone := amber
		var caption := ToolVisualDisplay.RUNNING
		if tool.resolved >= 0.0:
			tone = Colors.error if tool.failed else Colors.success
			caption = ToolVisualDisplay.FAILED if tool.failed else ToolVisualDisplay.COMPLETE
		var p: Vector2 = Flow.TOOL_SITES[slot]
		var color := Color(tone, flow.tool_motion[slot].x * alpha)
		var start := -0.5 * PI if tool.resolved >= 0.0 else tool.age * 2.7
		var arc := TAU if tool.resolved >= 0.0 else 0.73 * TAU
		draw_arc(p * px, 18.0 * px, start, start + arc, 48, color, 1.65 * px, true)
		if tool.resolved < 0.0:
			draw_arc(p * px, 25.0 * px, -start, PI - start, 36, Color(cyan, 0.86*color.a), 1.38 * px, true)
		var text := I18n.t(caption)
		if not tool.label.is_empty() and tool.session == flow.session:
			text += " · " + Imprint.shorten(tool.label, 16)
		write(p + Vector2(0, 65), text, Fonts.medium(), Typography.BODY_LARGE * zoom, color, 280.0)
	pass


func draw_steps(alpha: float) -> void:
	var step := flow.step()
	var opacity := smoothstep(0.1, 0.68, flow.clock) * alpha
	var note := I18n.t(L10N + Flow.STEPS[step] + "_note")
	if comparing and step > 2:
		note = I18n.t(L10N + "compare_note")
	if flow.hover >= 0:
		var piece := Imprint.shorten(flow.sequence.pieces[flow.hover], 10)
		note = I18n.t(L10N + "inspect_note").replace("{token}", piece)
	var title := I18n.t("agent.toolbar.visual_transformer").to_upper()
	var label := " ".join(title.split("")) + "    /    " + I18n.t(L10N + "diagram")
	write(Vector2(800, 38), label, Fonts.code(), Typography.TITLE_SMALL * zoom, Color(quiet, opacity))
	write(Vector2(800, 79), note, Fonts.medium(), Typography.TITLE_LARGE * zoom, Color(foreground, 0.94 * opacity), 1440.0)
	var pitch := STEP_PITCH * sqrt(zoom)
	var left := 800.0 - pitch * 2.5
	for i in Flow.STEPS.size():
		var p := Vector2(left + i * pitch, STEPS_Y)
		var tint := amber if i == step else (cyan if i < step else quiet)
		var a := opacity if i <= step else opacity * 0.68
		if comparing and i == Flow.STEPS.size() - 1:
			a = opacity * 0.27
		var knob := 5.0 if i == step else 2.6
		if i == hovered_step:
			tint = foreground
			a = opacity
			draw_arc(p * px, 14.0 * px, 0.0, TAU, 32, Color(tint, a * 0.72), px, true)
		if i != Flow.STEPS.size() - 1:
			draw_line((p + Vector2(13, 0)) * px, (p + Vector2(pitch - 13, 0)) * px, Color(tint, a * 0.32), px, true)
		draw_circle(p * px, knob * px, Color(tint, a), true, -1.0, true)
		if i == step:
			draw_arc(p * px, 10.0 * px, 0.0, TAU, 32, Color(tint, a * 0.59), px, true)
		write(p + Vector2(0, 31), I18n.t(L10N + Flow.STEPS[i]), Fonts.medium(), Typography.BODY_LARGE * zoom, Color(tint, a))
	pass
