extends ColorRect

## F6 runs a local conversation with real chat bubbles and simulated events.
## Hold B to see the live frame without the screen pass.
const SESSION := -84260
const EXAMPLE := """## 让横轴代表时间

想象一排琴键从左向右依次落下。最左边先动，中间晚 0.4 秒，最右边晚 0.8 秒。把这些动作连起来，就能看到一道波。

```gdscript
func sample_time(x: float, now: float) -> float:
    return now - 0.8 * clampf(x, 0.0, 1.0)
```

在相位编织里，每一列读取不同时刻的位移，再用它移动当前画面。"""
const REPLY := "留意上面那段代码。新字出现时，代码框的两条长边交替起伏。波峰穿过屏幕后，文字和边框会一起回到原位。"
const STREAM_START := 186
const STEP := 4

@onready var effect: PhaseWeave = $PhaseWeave
@onready var scroll: ScrollContainer = $Scroll
@onready var margin: MarginContainer = $Scroll/Margin
@onready var messages: VBoxContainer = $Scroll/Margin/Messages
@onready var shortcuts: Label = $Shortcuts
var original_theme := ThemeColor.current_theme
var original_locale := TranslationServer.get_locale()
var translation: Translation
var reply := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "")
var elapsed := 0.0
var tick := 0
var generation := 0


func _ready() -> void:
	if not TranslationServer.has_translation_for_locale(I18n.ZH, true):
		translation = I18n.create_translation(LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[I18n.ZH].locale_path))
		TranslationServer.add_translation(translation)
	TranslationServer.set_locale(I18n.ZH)
	DisplayScale.apply_ui_scale()
	theme = Theme.new()
	theme.default_font = Fonts.regular()
	theme.default_font_size = Typography.body_medium
	messages.add_theme_constant_override("separation", Margin.ma_3)
	margin.add_theme_constant_override("margin_top", Margin.ma_6)
	margin.add_theme_constant_override("margin_bottom", Margin.ma_5)
	resized.connect(layout)
	scroll.get_v_scroll_bar().changed.connect(follow_reply)
	layout()
	replay()
	pass


func _exit_tree() -> void:
	if translation != null:
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original_locale)
	if ThemeColor.current_theme != original_theme:
		preview_theme(original_theme)
	get_tree().paused = false
	pass


## Refresh cached panel and syntax colors without saving a preference.
func preview_theme(value: ThemeColor.ThemeEnum) -> void:
	ThemeColor.current_theme = value
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_change_ready.emit()
	pass


func layout() -> void:
	var edge := maxi(Margin.ma_4, roundi((size.x - 66.0 * Typography.body_large) * 0.5))
	margin.add_theme_constant_override("margin_left", edge)
	margin.add_theme_constant_override("margin_right", edge)
	var gap := "\n" if size.x < Typography.body_medium * 36 else "　　"
	shortcuts.text = "空格 暂停或继续　　R 重播　　L 深浅色" + gap + "按住 B 看原画面　　Esc 退出"
	shortcuts.offset_top = -maxi(Margin.ma_12, shortcuts.get_minimum_size().y + Margin.ma_3)
	scroll.offset_bottom = shortcuts.offset_top
	pass


func follow_reply() -> void:
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	pass


func rebuild() -> void:
	color = Colors.app_background
	ScrollBarStyle.apply(scroll.get_v_scroll_bar())
	shortcuts.add_theme_color_override("font_color", Colors.secondary_text)
	effect.on_theme_changed()
	for child in messages.get_children():
		child.free()
	ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "屏幕上的直线，为什么会像琴弦一样起伏？"))
	ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, EXAMPLE))
	ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "能用正在输入的这段对话演示一下吗？"))
	if not reply.body.is_empty():
		ChatBubbleFactory.append(messages, SESSION, reply)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	if event.keycode == KEY_B:
		effect.screen_rect.self_modulate.a = 0.0 if event.pressed else 1.0
	if not event.pressed:
		return
	match event.keycode:
		KEY_SPACE:
			get_tree().paused = not get_tree().paused
		KEY_R:
			replay()
		KEY_L:
			preview_theme(ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK)
			rebuild()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func replay() -> void:
	generation += 1
	get_tree().paused = false
	effect.set_visual_visible(false, false)
	reply.body = ""
	tick = 0
	elapsed = 0.0
	rebuild()
	pass


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	elapsed += minf(delta, 0.1)
	while elapsed >= 1.0 / 60.0:
		elapsed -= 1.0 / 60.0
		tick += 1
		play(tick)
	pass


func play(frame: int) -> void:
	match frame:
		24:
			effect.on_agent_start(SESSION)
			effect.set_visual_visible(true, true)
			effect.on_turn_start(SESSION)
		86:
			effect.on_tool_execution_start(SESSION, "sample", "read", {})
		171:
			effect.on_tool_execution_end(SESSION, "sample", "read", AgentToolResult.ok("ok"))
	var progress := frame - STREAM_START
	var length := REPLY.length() * STEP
	if progress >= 0 and progress < length and progress % STEP == 0:
		var chunk := REPLY.substr(reply.body.length(), 1)
		effect.on_message_update(SESSION, chunk, OpenAiClient.STREAM_KIND_CONTENT)
		reply.body += chunk
		if progress == 0:
			ChatBubbleFactory.append(messages, SESSION, reply)
		else:
			(messages.get_child(-1) as BubbleContainer).refresh(reply)
	elif progress == length:
		effect.on_message_complete(SESSION, null)
	elif progress == length + 22:
		finish(generation)
	elif progress == length + 140:
		replay()
	pass


func finish(run: int) -> void:
	await effect.on_agent_end(SESSION, "")
	if run == generation:
		effect.set_visual_visible(false, true)
	pass
