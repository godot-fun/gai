extends ColorRect

## F6 replays a local conversation. Only the visual receives these events.
const SESSION := -17403
const QUESTION := "如果把一块屏幕放进它自己里面，会看到什么？"
const EXAMPLE := """## 镜中回廊

试着找到最外层的这句话。每走进一层，它都会缩小一点，转过一个角度。

```gdscript
func mirror(point: Vector2) -> Vector2:
    return point.rotated(0.4) * 0.74
```"""
const REPLY := "看到那道光了吗？它沿着玻璃向里跑，碰到最小的那扇窗，又折回到我们面前。现在，让所有的窗一起收拢。"

@onready var effect: RecursiveRealityCollapse = $Mirrors
@onready var scroll: ScrollContainer = $Scroll
@onready var messages: VBoxContainer = $Scroll/Messages
@onready var keys: Label = $Keys

var entry := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "")
var original_theme := ThemeColor.current_theme
var original_locale := TranslationServer.get_locale()
var translation: Translation
var elapsed := 0.0
var tick := 0
var paused := false
var bare := false


func _ready() -> void:
	if not TranslationServer.has_translation_for_locale(I18n.ZH, true):
		translation = I18n.create_translation(LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[I18n.ZH].locale_path))
		TranslationServer.add_translation(translation)
	TranslationServer.set_locale(I18n.ZH)
	DisplayScale.apply_ui_scale()
	messages.add_theme_constant_override("separation", Margin.ma_3)
	keys.add_theme_font_override("font", Fonts.medium())
	keys.add_theme_font_size_override("font_size", Typography.label_large)
	keys.add_theme_constant_override("outline_size", ControlSize.border_md)
	resized.connect(layout)
	layout()
	replay()
	pass


func _exit_tree() -> void:
	if translation != null:
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original_locale)
	if ThemeColor.current_theme != original_theme:
		use_theme(original_theme)
	pass


func layout() -> void:
	var pad := maxf(Margin.ma_4, minf(size.x * 0.04, size.y * 0.07))
	scroll.offset_left = pad
	scroll.offset_top = pad
	scroll.offset_right = -maxf(pad, minf(size.x * 0.56, size.x - Typography.body_large * 30.0))
	keys.offset_top = -maxf(Margin.ma_12, keys.get_minimum_size().y + Margin.ma_4)
	scroll.offset_bottom = keys.offset_top - Margin.ma_2
	pass


func use_theme(value: ThemeColor.ThemeEnum) -> void:
	ThemeColor.current_theme = value
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_change_ready.emit()
	pass


func rebuild() -> void:
	color = Colors.app_background
	keys.add_theme_color_override("font_color", Colors.secondary_text)
	keys.add_theme_color_override("font_outline_color", Colors.app_background)
	ScrollBarStyle.apply(scroll.get_v_scroll_bar())
	effect.on_theme_changed()
	for child in messages.get_children():
		child.free()
	var question := ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, QUESTION))
	# This isolated sample has no session history or input to restore.
	var delete_button := question.find_child("DeleteFromHereButton", true, false) as Button
	if delete_button != null:
		delete_button.hide()
	ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, EXAMPLE))
	if not entry.body.is_empty():
		ChatBubbleFactory.append(messages, SESSION, entry)
	pass


func replay() -> void:
	paused = false
	effect.process_mode = Node.PROCESS_MODE_INHERIT
	effect.set_visual_visible(false, false)
	elapsed = 0.0
	tick = 0
	entry.body = ""
	rebuild()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and bare:
		bare = false
		effect.modulate.a = 1.0
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	if event.keycode == KEY_B:
		bare = event.pressed
		effect.modulate.a = 0.0 if bare else 1.0
	if not event.pressed:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
			effect.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
		KEY_R:
			replay()
		KEY_L:
			use_theme(ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK)
			rebuild()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func _process(delta: float) -> void:
	if paused:
		return
	elapsed += delta
	while tick < floori(60.0 * elapsed + 0.000001):
		tick += 1
		play_frame(tick)
	pass


func play_frame(frame: int) -> void:
	match frame:
		24:
			effect.on_agent_start(SESSION)
			effect.set_visual_visible(true, false)
			effect.modulate.a = 0.0 if bare else 1.0
			effect.on_turn_start(SESSION)
		100:
			effect.on_tool_execution_start(SESSION, "lens", ReadTool.NAME, {})
		206:
			effect.on_tool_execution_end(SESSION, "lens", ReadTool.NAME, AgentToolResult.ok(""))
		238:
			effect.on_turn_start(SESSION)
		520:
			effect.on_message_complete(SESSION, null)
		573:
			effect.begin_collapse(1.0)
		690:
			replay()
	if frame >= 662 and frame < 690:
		messages.get_child(-1).modulate.a = 1.0 - smoothstep(662.0, 689.0, frame)
	if frame >= 32 and frame < 100 and frame % 4 == 0:
		effect.on_message_update(SESSION, "…", OpenAiClient.STREAM_KIND_REASONING)
	if frame >= 252 and frame < 520 and frame % 4 == 0 and entry.body.length() < REPLY.length():
		var chunk := REPLY.substr(entry.body.length(), 1)
		effect.on_message_update(SESSION, chunk, OpenAiClient.STREAM_KIND_CONTENT)
		entry.body += chunk
		if entry.body.length() == 1:
			ChatBubbleFactory.append(messages, SESSION, entry)
		else:
			(messages.get_child(-1) as BubbleContainer).refresh(entry)
	pass
