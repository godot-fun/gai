extends ColorRect

## F6 plays simulated events only. Space pauses, S toggles quarter speed, period steps
## one frame while paused. T swaps theme, R restarts and Escape exits.
const TOOLS := ["read", "grep", "bash", "web_search", "edit", "read_image", "exec_command", "write", "web_fetch", "audio_speech"]
const ARGUMENTS := [
	{"path": "project.godot"},
	{"pattern": "rendering_method"},
	{"cmd": "godot --version"},
	{"query": "Godot CanvasItem"},
	{"path": "StellarCore.gdshader"},
	{"path": "preview.png"},
	{"cmd": "godot --headless"},
	{"path": "report.md"},
	{"url": "https://docs.godotengine.org"},
	{"text": "Preview complete"},
]
const FIRST_CALL := 2.8
const CALL_INTERVAL := ToolConstellation.MIN_TOOL_PLAY_SECONDS + ToolConstellation.RESULT_HOLD_SECONDS

var summary_time := FIRST_CALL + CALL_INTERVAL * TOOLS.size()
var finish_time := summary_time + 2.0
var effect := ToolConstellation.new()
var clock := 0.0
var next_call := 0
var paused := false
var slow := false
var chinese := false


func _ready() -> void:
	var locale := I18n.ZH if I18n.get_locale().begins_with(I18n.ZH) else I18n.EN
	chinese = locale == I18n.ZH
	if not TranslationServer.has_translation_for_locale(locale, true):
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[locale].locale_path)
		TranslationServer.add_translation(I18n.create_translation(data))
		data.free()
	TranslationServer.set_locale(locale)
	color = Colors.app_background
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	replay()
	pass


func replay() -> void:
	clock = 0.0
	next_call = 0
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	var message := "正在检查渲染配置与着色器兼容性" if chinese else "Checking renderer and shader compatibility"
	effect.on_message_update(1, message, OpenAiClient.STREAM_KIND_REASONING)
	pass


func _process(delta: float) -> void:
	if not paused:
		step_preview(delta * 0.25 if slow else delta)
	pass


func step_preview(delta: float) -> void:
	var previous := clock
	clock += delta
	if next_call < TOOLS.size() and clock >= FIRST_CALL + next_call * CALL_INTERVAL:
		var tool: String = TOOLS[next_call]
		var args: Dictionary[String, Variant] = {}
		args.assign(ARGUMENTS[next_call])
		var id := "preview-%d" % next_call
		if next_call == 3:
			effect.on_turn_end(1)
			effect.on_turn_start(1)
		effect.on_tool_execution_start(1, id, tool, args)
		var result := AgentToolResult.error("Unavailable") if next_call == 2 else AgentToolResult.ok("Done")
		effect.on_tool_execution_end(1, id, tool, result)
		next_call += 1
	if previous < summary_time and clock >= summary_time:
		var message := "星图已经更新，渲染检查通过。" if chinese else "Star map updated. Rendering checks passed."
		effect.on_message_update(1, message, OpenAiClient.STREAM_KIND_CONTENT)
	if previous < finish_time and clock >= finish_time:
		effect.on_turn_end(1)
		effect.on_agent_end(1, "")
	effect.advance_animation(delta)
	if clock >= finish_time + ToolConstellation.COMPLETE_SECONDS + 0.45:
		replay()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_S:
			slow = not slow
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0)
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.queue_redraw()
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
