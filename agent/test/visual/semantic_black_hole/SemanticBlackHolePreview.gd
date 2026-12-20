extends ColorRect

## F6 replays a run without opening a chat or calling a tool. Space pauses,
## period advances one frame, R replays, T switches theme and F ends with an error.
const FINISH_AT := 13.5
const REPLAY_AT := FINISH_AT + SemanticBlackHole.COMPLETE_SECONDS + 0.2

var effect := SemanticBlackHole.new()
var elapsed := 0.0
var paused := false


func _ready() -> void:
	var locale := I18n.ZH if I18n.get_locale().begins_with(I18n.ZH) else I18n.EN
	if not TranslationServer.has_translation_for_locale(locale, true):
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[locale].locale_path)
		TranslationServer.add_translation(I18n.create_translation(data))
	TranslationServer.set_locale(locale)
	DisplayScale.apply_ui_scale()
	color = Colors.app_background
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.field.resized.connect(refresh_preview)
	replay()
	pass


func replay() -> void:
	elapsed = 0.0
	effect.reset_motion()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_chat_entry_add(1, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "光为什么能绕过黑洞？"))
	effect.advance_motion(0.0)
	pass


func _process(delta: float) -> void:
	if not paused:
		step_preview(delta)
	pass


func refresh_preview() -> void:
	if effect.field.is_visible_in_tree():
		effect.field.stage.render_target_update_mode = SubViewport.UPDATE_ONCE if paused else SubViewport.UPDATE_ALWAYS
	pass


func step_preview(delta: float) -> void:
	var previous := elapsed
	elapsed += delta
	if previous < 0.72 and elapsed >= 0.72:
		effect.on_message_update(1, "Light", OpenAiClient.STREAM_KIND_REASONING)
	if previous < 3.5 and elapsed >= 3.5:
		effect.on_message_complete(1, null)
		effect.on_tool_execution_start(1, "search", WebSearchTool.NAME, {})
	if previous < 4.78 and elapsed >= 4.78:
		effect.on_tool_execution_end(1, "search", WebSearchTool.NAME, AgentToolResult.ok("Done"))
	if previous < 6.98 and elapsed >= 6.98:
		effect.on_tool_execution_start(1, "read", ReadTool.NAME, {})
	if previous < 7.82 and elapsed >= 7.82:
		effect.on_tool_execution_end(1, "read", ReadTool.NAME, AgentToolResult.error("Unavailable"))
	if previous < 8.91 and elapsed >= 8.91:
		effect.on_turn_end(1)
		effect.on_turn_start(1)
		effect.on_chat_entry_add(1, ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "Orbit"))
		effect.on_message_update(1, "Gravity", OpenAiClient.STREAM_KIND_REASONING)
	if elapsed >= 9.86 and elapsed < 13.25 and floori(previous * 10.0) != floori(elapsed * 10.0):
		effect.on_message_update(1, "光", OpenAiClient.STREAM_KIND_CONTENT)
	if previous < FINISH_AT and elapsed >= FINISH_AT:
		effect.on_message_complete(1, null)
		effect.on_turn_end(1)
		effect.on_agent_end(1, "")
	effect.advance_motion(delta)
	effect.modulate.a = smoothstep(0.0, effect.fade_in_seconds(), elapsed)
	if elapsed >= REPLAY_AT and effect.completion >= 1.0:
		replay()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0)
		KEY_R:
			replay()
			paused = false
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.on_theme_changed()
		KEY_F:
			if elapsed < FINISH_AT:
				elapsed = FINISH_AT
				effect.on_agent_end(1, "Unavailable")
				paused = false
		KEY_ESCAPE:
			gdf.shutdown()
	refresh_preview()
	pass
