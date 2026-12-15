class_name JarvisOrbCharOverlay
extends Control

## A short live excerpt travels out from the dial and stays legible beside the
## network. Reserve one lane per excerpt so text can never obscure the nucleus.
const LANES := [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)]
const INTERVAL := 0.47
const LIFETIME := 3.65
const MIN_SHORT_SIDE := 320.0

var display_color := Color.WHITE
var captions: Array[Caption] = []
var next_lane := 0
var cooldown := 0.0


class Caption:
	var label: Label
	var lane: Vector2
	var age := 0.0
	var anchor := Vector2.ZERO
	var elbow := Vector2.ZERO
	var tip := Vector2.ZERO
	var opacity := 0.0
	var point_size := 0
	var text_width := 0.0
	var tint := Color.TRANSPARENT
	var background := Color.TRANSPARENT
	var plate := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_sm)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func _process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	if captions.is_empty():
		return
	for i in range(captions.size() - 1, -1, -1):
		var caption := captions[i]
		caption.age += delta
		if caption.age >= LIFETIME:
			caption.label.queue_free()
			captions.remove_at(i)
		else:
			position_caption(caption)
	queue_redraw()
	pass


func can_accept_display_load() -> bool:
	return cooldown <= 0.0 and captions.size() < LANES.size() and minf(size.x, size.y) >= MIN_SHORT_SIDE


func enqueue_sentence(text: String) -> void:
	var excerpt := text.strip_edges().left(120).replace("\n", " ").replace("\r", " ").replace("\t", " ")
	if excerpt.length() < 2 or not can_accept_display_load():
		return
	var caption := Caption.new()
	caption.lane = LANES[next_lane]
	next_lane = (next_lane + 1) % LANES.size()
	cooldown = INTERVAL
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = excerpt
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if caption.lane.x < 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_override("font", Fonts.medium())
	label.add_theme_constant_override("outline_size", ControlSize.border_sm)
	caption.plate.set_expand_margin_all(Margin.ma_1)
	caption.plate.shadow_size = Margin.ma_2
	label.add_theme_stylebox_override("normal", caption.plate)
	add_child(label)
	caption.label = label
	captions.append(caption)
	position_caption(caption)
	pass


func position_caption(caption: Caption) -> void:
	var unit := minf(size.x, size.y)
	var label := caption.label
	label.visible = unit >= MIN_SHORT_SIDE
	if not label.visible:
		return
	var pixels := clampi(roundi(unit * 0.018), Typography.label_medium, Typography.headline_small)
	if caption.point_size != pixels:
		caption.point_size = pixels
		caption.text_width = Fonts.medium().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + Margin.ma_1
		label.add_theme_font_size_override("font_size", pixels)
	var t := caption.age / LIFETIME
	var entrance := smoothstep(0.0, 0.13, t)
	var fade := 1.0 - smoothstep(0.77, 1.0, t)
	var angle := lerpf(0.95, 0.46, smoothstep(1.0, 1.65, size.x / size.y)) + t * 0.08
	var normal := Vector2.from_angle(angle) * caption.lane
	var center := size * 0.5
	var direction := Vector2(caption.lane.x, 0.0)
	caption.anchor = center + normal * OrbVisualScale.projected_dial_radius(unit)
	caption.elbow = caption.anchor + normal * unit * 0.055 * entrance
	var limit := size.x * 0.5 - absf(caption.elbow.x - center.x) - unit * 0.035
	var width := minf(clampf(caption.text_width, 0.1 * unit, 0.36 * unit), limit)
	caption.tip = caption.elbow + direction * width * entrance
	caption.opacity = entrance * fade
	label.size = Vector2(width, label.get_minimum_size().y)
	var offset := Vector2(-width if direction.x < 0 else 0.0, -label.size.y - unit * 0.009)
	label.position = (caption.elbow + offset + direction * unit * 0.008).round()
	label.position.y = maxf(0.0, label.position.y)
	label.modulate.a = smoothstep(0.04, 0.17, t) * fade
	if caption.tint != display_color or caption.background != Colors.app_background:
		caption.tint = display_color
		caption.background = Colors.app_background
		caption.plate.bg_color = Color(caption.background, 0.974)
		caption.plate.shadow_color = Color(caption.background, 0.82)
		label.add_theme_color_override("font_color", display_color.lerp(Colors.primary_text, 0.44))
		label.add_theme_color_override("font_outline_color", Colors.app_background)
	pass


func _draw() -> void:
	var scale_px := maxf(0.85, minf(size.x, size.y) / 920.0)
	for caption in captions:
		if not caption.label.visible:
			continue
		var tint := Color(display_color, caption.opacity)
		draw_circle(caption.anchor, 3.0 * scale_px, tint, true, -1.0, true)
		draw_arc(caption.anchor, 6.0 * scale_px, 0.0, TAU, 24, tint * Color(1, 1, 1, 0.6), scale_px, true)
		draw_line(caption.anchor, caption.elbow, tint, scale_px, true)
		draw_line(caption.elbow, caption.tip, Color(tint, tint.a * 0.56), scale_px, true)
		draw_line(caption.tip, caption.tip.move_toward(caption.elbow, 16.0 * scale_px), tint, 2.5 * scale_px, true)
	pass


func reset() -> void:
	for caption in captions:
		caption.label.queue_free()
	captions.clear()
	next_lane = 0
	cooldown = 0.0
	queue_redraw()
	pass
