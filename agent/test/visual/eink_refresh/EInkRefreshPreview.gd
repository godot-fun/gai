extends ColorRect

## F6 plays a synthetic conversation through the app's bubble renderer.
## Space pauses, L switches paper polarity, R replays and Escape exits.
const SESSION := -45029
const THOUGHT := "用图书馆的开放时间举个例子。"
const FIRST := "新字先反白，再一点点显出墨色。"
const SECOND := "把闭馆时间从 18:00 改到 20:00，没动的字留在原处，擦掉的备注会慢慢淡去。"
const LAST := "整页刷新时，所有像素里的墨水粒子都会重新排列。刚才黑白互换的那一瞬间，屏幕就在清除残影。"
const END := 762

@onready var panel: EInkRefresh = $EInkRefresh
@onready var scroll: ScrollContainer = $Scroll
@onready var padding: MarginContainer = $Scroll/Margin
@onready var rows: VBoxContainer = $Scroll/Margin/Messages
var initial_theme := ThemeColor.current_theme
var initial_locale := TranslationServer.get_locale()
var translation: Translation
var entries: Array[ChatEntry] = []
var elapsed := 0.0
var frame := 0
var run := 0


func _ready() -> void:
	# Use the same language as the sample conversation without saving a preference.
	if not TranslationServer.has_translation_for_locale(I18n.ZH, true):
		translation = I18n.create_translation(LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[I18n.ZH].locale_path))
		TranslationServer.add_translation(translation)
	TranslationServer.set_locale(I18n.ZH)
	DisplayScale.apply_ui_scale()
	theme = Theme.new()
	theme.default_font = Fonts.regular()
	theme.default_font_size = Typography.body_medium
	rows.add_theme_constant_override("separation", Margin.ma_3)
	padding.add_theme_constant_override("margin_top", Margin.ma_5)
	padding.add_theme_constant_override("margin_bottom", Margin.ma_5)
	resized.connect(layout)
	scroll.get_v_scroll_bar().changed.connect(follow_end)
	panel.glyphs.messages = rows
	layout()
	replay()
	pass


func _exit_tree() -> void:
	if translation != null:
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(initial_locale)
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func layout() -> void:
	var edge := maxi(Margin.ma_3, roundi(0.5 * (size.x - 54.0 * Typography.body_large)))
	padding.add_theme_constant_override("margin_left", edge)
	padding.add_theme_constant_override("margin_right", edge)
	pass


func follow_end() -> void:
	scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			get_tree().paused = not get_tree().paused
		KEY_R:
			replay()
		KEY_L:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			rebuild()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func rebuild() -> void:
	color = Colors.app_background
	ScrollBarStyle.apply(scroll.get_v_scroll_bar())
	for child in rows.get_children():
		child.free()
	for entry in entries:
		ChatBubbleFactory.append(rows, SESSION, entry)
	panel.on_theme_changed()
	pass


func append(kind: String, title: String, body: String = "") -> void:
	var entry := ChatEntry.new(kind, title, body)
	entries.append(entry)
	ChatBubbleFactory.append(rows, SESSION, entry)
	pass


func replace_line(body: String) -> void:
	entries[-1].body = body
	(rows.get_child(-1) as BubbleContainer).refresh(entries[-1])
	pass


func replay() -> void:
	frame = 0
	elapsed = 0.0
	run += 1
	get_tree().paused = false
	panel.set_visual_visible(false, false)
	entries.clear()
	rebuild()
	append(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "墨水屏翻页时为什么会闪一下？")
	append(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "屏幕会短暂反转黑白，让墨水粒子重新排列，清掉上一页留下的痕迹。")
	append(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "局部刷新和整页刷新有什么区别？")
	pass


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	elapsed += minf(delta, 0.1)
	while elapsed >= 1.0 / 60.0:
		elapsed -= 1.0 / 60.0
		if frame == END + 92:
			replay()
			return
		play(frame)
		frame += 1
	pass


func play(tick: int) -> void:
	match tick:
		30:
			panel.on_agent_start(SESSION)
			panel.set_visual_visible(true, true)
			panel.on_turn_start(SESSION)
		222:
			panel.on_message_complete(SESSION, null)
		229:
			panel.on_tool_execution_start(SESSION, "schedule", "read", {})
			append(ChatEntry.KIND_TOOL, "开放时间", "周六　09:00 — 18:00　　临时调整，详见公告")
		293:
			replace_line("周六　09:00 — 20:00")
		361:
			panel.on_tool_execution_end(SESSION, "schedule", "read", AgentToolResult.ok("20:00"))
		532:
			panel.on_message_complete(SESSION, null)
		562:
			panel.on_turn_start(SESSION)
		727:
			panel.on_message_complete(SESSION, null)
		END:
			finish(run)
	if tick % 6 == 0:
		stream(tick, 90, THOUGHT, 3, true)
		stream(tick, 132, FIRST, 1)
		stream(tick, 390, SECOND, 2)
		stream(tick, 630, LAST, 3)
	pass


func stream(tick: int, start: int, sentence: String, batch: int, thought: bool = false) -> void:
	var position := (tick - start) / 6 * batch
	if position < 0 or position >= sentence.length():
		return
	if position == 0:
		append(ChatEntry.KIND_THINKING if thought else ChatEntry.KIND_AGENT, ChatEntry.TITLE_THINKING if thought else ChatEntry.TITLE_AGENT)
	var chunk := sentence.substr(position, batch)
	panel.on_message_update(SESSION, chunk, OpenAiClient.STREAM_KIND_REASONING if thought else OpenAiClient.STREAM_KIND_CONTENT)
	replace_line(entries[-1].body + chunk)
	pass


func finish(generation: int) -> void:
	await panel.on_agent_end(SESSION, "")
	if generation == run:
		panel.set_visual_visible(false, true)
	pass
