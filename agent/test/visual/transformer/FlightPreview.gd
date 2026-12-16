extends Control

## Local stage for the camera. These bubbles are not attached to a session
## and contain no interactive history controls. Their labels use the same
## layout engine, anchor measurements and display scale as the real chat.
const TWILIGHT := preload("Twilight.gdshader")
const Route := TransformerController.Flight.FlightPath
const Flow := TransformerController.Flow
const L10N := "agent.transformer."
const AFTER := 25.66
const INTERVAL := 1.34
const OPEN_BOOK := 33.74
const CLOSE_BOOK := 36.58
const SECOND := 41.0
const FINALE := 46.78
const CUT := 48.28
const SEQUEL := [
	["情人", "怨遥夜，", "竟夕", "起相思。"],
	["We", " both", " lie", " awake."],
]

var room := ShaderMaterial.new()
var transcript := VBoxContainer.new()
var prompt: UserBubble
var response: AgentBubble
var effect: TransformerController
var words: Array
var index := 0
var following: Array
var cursor := 0
var reading := false
var consulted := false
var thought := 0
var waiting := false
var story_time := 0.0
var captions := false
var label := Label.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.shader = TWILIGHT
	room.set_shader_parameter("night", ThemeColor.is_dark_theme())
	var background := ColorRect.new()
	background.material = room
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(transcript)
	transcript.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transcript.sort_children.connect(arrange_cards)
	resized.connect(reframe)
	pass


func bubble(kind: String, title: String, text: String) -> BubbleContainer:
	var item := ChatEntry.new(kind, title, text)
	var card := ChatBubbleFactory.append(transcript, 0, item)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in card.find_children("*", "Control", true, false):
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		if child is BaseButton or child is MovingAccentBorder:
			child.hide()
	return card


func start(view: TransformerController, question: String, answer: Array, language: int) -> void:
	effect = view
	words = answer
	following = SEQUEL[language]
	prompt = bubble(ChatEntry.KIND_USER, I18n.t("agent.visuals.user"), question) as UserBubble
	response = bubble(ChatEntry.KIND_AGENT, I18n.t("common.agent"), "") as AgentBubble
	response.hide()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Fonts.medium())
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.016, 0.042, 0.9))
	label.add_theme_constant_override("outline_size", Margin.ma_1)
	label.z_index = 25
	add_child(label)
	reframe()
	pass


## Keep the reply width fixed as the rest of the verse is written.
func compose(card: BubbleContainer, body: MarkdownRichTextLabel, text: String, height: int, reply: bool) -> void:
	var accent := Color("ffc17f") if reply else Color("7ddfff")
	var background := Color("291f1e") if reply else Color("0f2038")
	if ThemeColor.is_light_theme():
		accent = accent.darkened(0.54)
		background = Colors.surface
	var inset := maxi(Margin.ma_4, roundi(height * 0.92))
	var lines := StyleBoxHelper.create_style_box_flat(Color(background, 0.79), ControlSize.radius_xxl, inset, roundi(inset * 0.68), Color(accent, 0.32), ControlSize.border_xs)
	lines.shadow_color = Color(accent, 0.049)
	lines.shadow_size = inset
	card.flash_panel().add_theme_stylebox_override("panel", lines)
	var width := body.get_theme_font("normal_font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	card.custom_minimum_size.x = minf(transcript.size.x, width + 2 * inset + Margin.ma_2)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if reply else Control.SIZE_SHRINK_END
	body.add_theme_font_size_override("normal_font_size", height)
	for title in card.find_children("*", "Label", true, false):
		title.add_theme_color_override("font_color", accent)
		title.add_theme_font_override("font", Fonts.medium())
		title.add_theme_font_size_override("font_size", maxi(Typography.label_large, roundi(height * 0.47)))
	pass


func reframe() -> void:
	if prompt == null:
		return
	var width := minf(size.x * 0.86, size.y * 1.33)
	var height := clampi(roundi(minf(size.y * 0.055, width / 15.0)), Typography.TITLE_MEDIUM, Typography.DISPLAY_LARGE * 2)
	transcript.position = Vector2((size.x - width) * 0.5, size.y * 0.272).round()
	transcript.size = Vector2(width, 0)
	transcript.add_theme_constant_override("separation", height)
	compose(prompt, prompt.markdown_label, prompt.chat_entry.body, height, false)
	compose(response, response.markdown_label, "".join(words), height, true)
	if effect.flight != null:
		effect.flight.frame(size)
	elif effect.drawing != null:
		var area := drawing_area()
		effect.drawing.frame(area.size, area.position, false)
		arrange_cards()
	label.position = Vector2(0, size.y * 0.054)
	label.size = Vector2(size.x, size.y * 0.07)
	label.add_theme_font_size_override("font_size", maxi(Typography.TITLE_MEDIUM, roundi(size.y * 0.026)))
	pass


## Once the letter touches the page, slide the two bubbles apart to give
## the second act the same free area that the app has below the transcript.
func drawing_area() -> Rect2:
	return Rect2(Vector2(0, size.y * 0.206), Vector2(size.x, size.y * 0.83))


func arrange_cards() -> void:
	if effect == null or effect.flow == null or not effect.flow.returned:
		return
	var f := smoothstep(0.22, 1.62, effect.flow.decoding)
	var left := -transcript.position + Vector2(size.x * 0.057, size.y * 0.05)
	var shrink := minf(0.69, size.x * 0.85 / maxf(1.0, prompt.size.x + response.size.x))
	var right := left + Vector2(size.x * 0.886 - prompt.size.x * shrink, 0)
	var first := Vector2(transcript.size.x - prompt.size.x, 0)
	var second := Vector2(0, prompt.size.y + transcript.get_theme_constant("separation"))
	prompt.scale = Vector2.ONE * lerpf(1.0, shrink, f)
	response.scale = prompt.scale
	prompt.position = first.lerp(right, f)
	response.position = second.lerp(left, f)
	pass


func write_chunk(text: String) -> void:
	effect.on_message_update(effect.flow.session, text, OpenAiClient.STREAM_KIND_CONTENT)
	response.chat_entry.body += text
	response.refresh(response.chat_entry)
	response.show()
	pass


func feed_chat(time: float) -> void:
	var id := effect.flow.session
	while index < words.size() and time >= AFTER + INTERVAL * (index - 1):
		write_chunk(words[index])
		index += 1
	if time >= OPEN_BOOK and not reading and not consulted:
		effect.on_message_complete(id, null)
		effect.on_tool_execution_start(id, "verse", "read_file", {})
		reading = true
	if time >= CLOSE_BOOK and reading:
		effect.on_tool_execution_end(id, "verse", "read_file", AgentToolResult.ok(""))
		effect.on_turn_start(id)
		reading = false
		consulted = true
	if time >= CLOSE_BOOK + 0.38 * thought and time < SECOND:
		effect.on_message_update(id, "·", OpenAiClient.STREAM_KIND_REASONING)
		thought += 1
	while cursor < following.size() and time >= SECOND + INTERVAL * cursor:
		var line_break := "\n" if cursor == 0 or cursor == 2 else ""
		write_chunk(line_break + following[cursor])
		cursor += 1
	if time >= FINALE and effect.flow.closing < 0.0:
		effect.on_message_complete(id, null)
		effect.close_drawing(1.16)
	pass


func advance(delta: float) -> void:
	var flow := effect.flow
	# The tool can run for as long as the viewer likes. Only the scripted
	# events wait, while the live projection and its clock keep advancing.
	if not waiting:
		story_time += delta
	if flow.returned:
		if not waiting:
			feed_chat(story_time)
		flow.advance(delta)
		return
	var path := effect.flight.path
	flow.advance_signals(delta)
	if flow.clock >= Route.WAIT and index == 0:
		write_chunk(words[0])
		index = 1
	path.advance(delta)
	if path.time >= Route.HOME:
		effect.flight.render(flow)
		effect.return_to_chat(drawing_area())
	pass


func present(hold: bool) -> void:
	var flow := effect.flow
	room.set_shader_parameter("elapsed", flow.clock)
	var update := SubViewport.UPDATE_ONCE if hold else SubViewport.UPDATE_WHEN_VISIBLE
	if flow.returned:
		arrange_cards()
		label.visible = false
		effect.drawing.expose(flow)
		effect.drawing.stage.render_target_update_mode = update
		return
	var camera := effect.flight
	var path := camera.path
	if not hold:
		effect.warm_drawing()
	camera.render(flow)
	label.visible = captions and path.time > 1.22 and path.time < 22.68
	label.modulate.a = smoothstep(1.22, 2.25, path.time) * (1.0 - smoothstep(21.72, 22.68, path.time))
	if label.visible:
		var chapter := path.chapter()
		label.text = "0%d    /    %s" % [chapter + 1, I18n.t(L10N + Flow.STEPS[chapter])]
	camera.stage.render_target_update_mode = update
	pass
