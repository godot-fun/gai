extends ColorRect

## F6 runs synthetic events only. S switches between tools and pure streaming.
## C toggles a standalone orbit shot with the same sphere and particle shaders.
## Space pauses, R restarts, T switches theme, L changes language, Escape exits.
## F and X preview the error and stop sequences. No preferences are saved.
const SKY := preload("flyby.gdshader")
const TOOLS := ["read", "web_search", "bash", "edit", "grep", "browser_observe", "list_dir", "write"]
# A fixed sample payload exercises the same summary path as real events.
const EXAMPLES: Array[Dictionary] = [
	{"path": "res://project.godot"}, {"query": "Godot shaders", "max_results": 8},
	{"command": "godot --headless"}, {"path": "res://shaders/atmosphere.gdshader"},
	{"glob": "*.gd", "pattern": "class_name"}, {"mode": "elements"},
	{"path": "res://agent/views/visuals/"}, {"path": "res://OrbitCamera.gd"},
]
const STARTS := [2.20, 2.52, 3.03, 3.38, 4.07, 4.45, 4.83, 5.27]
const RETURNS := [2.90, 4.57, 7.13, 5.03, 4.93, 6.70, 6.03, 6.52]

@onready var effect: CyberCommandDeck = $CyberCommandDeck
var run := 0
var stream_only := false
var cinematic := false
var sky := ShaderMaterial.new()
var paused := false
var closing := false
var previous := 0.0


func _ready() -> void:
	# Sample the film gate after the globe has advanced this frame.
	process_priority = effect.process_priority + 1
	sky.shader = SKY
	sky.set_shader_parameter(&"cloud_density", CyberCommandDeck.DeckProjection.CLOUDS)
	resized.connect(frame_camera)
	set_language(I18n.ZH if I18n.get_locale().begins_with(I18n.ZH) else I18n.EN)
	DisplayScale.apply_ui_scale()
	color = Colors.app_background
	replay()
	pass


func set_language(locale: String) -> void:
	if not TranslationServer.has_translation_for_locale(locale, true):
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[locale].locale_path)
		if data == null:
			return
		TranslationServer.add_translation(I18n.create_translation(data))
	TranslationServer.set_locale(locale)
	effect.queue_redraw()
	pass


func replay() -> void:
	run += 1
	previous = 0.0
	paused = false
	closing = false
	material = sky if cinematic else null
	effect.spin = -2.13 if cinematic else -1.95
	effect.flow = 0.0
	effect.radar_angle = 0.0
	effect.set_process(true)
	# An explicit replay starts a fresh shot, even halfway through a fade.
	effect.set_visual_visible(false, false)
	effect.on_agent_start(run)
	effect.set_visual_visible(true, true)
	effect.on_turn_start(run)
	frame_camera()
	pass


## Open just above the limb, then ease back until the whole orbit is in view.
## Use a screen-space radius, so even the closest view is rendered natively.
func frame_camera() -> void:
	if not cinematic:
		effect.projection.orbit_frame = Rect2()
		return
	var time := effect.elapsed
	var lift := smoothstep(-0.66, 3.96, time)
	var pull := smoothstep(2.02, 9.82, time)
	var settle := smoothstep(6.42, 11.38, time)
	var eclipse := smoothstep(0.0, 1.0, effect.scan_wave)
	var size_px := minf(size.x, size.y)
	var sweep := Vector2(0.09 + 0.36 * lift - 0.56 * pull, 1.14 - 0.69 * lift - 0.39 * pull)
	sweep.y -= 0.14 * sin(pull * PI)
	var center := size * 0.5 + sweep * size_px * (1.0 - settle)
	var radius := size_px * (1.38 - 0.51 * lift - 0.48 * pull - 0.039 * settle) * (1.0 - 0.235 * eclipse)
	effect.projection.orbit_frame = Rect2(center - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius)
	sky.set_shader_parameter(&"elapsed", time)
	sky.set_shader_parameter(&"eclipse", eclipse)
	sky.set_shader_parameter(&"light_theme", ThemeColor.is_light_theme())
	pass


func _process(_delta: float) -> void:
	if cinematic and not paused:
		frame_camera()
	if paused:
		return
	if closing:
		if not effect.visible:
			replay()
		return
	var now := effect.elapsed
	if stream_only:
		if now >= 0.36 and int(now * 12.0) != int(previous * 12.0):
			var kind := OpenAiClient.STREAM_KIND_REASONING if now < 5.4 else OpenAiClient.STREAM_KIND_CONTENT
			var chunk_size := 1 + roundi(24.0 * pow(sin(now * 3.0) * sin(now * 7.3), 2))
			effect.on_message_update(run, "·".repeat(chunk_size), kind)
	else:
		play_tools(now)
	previous = now
	if now >= 11.0:
		effect.on_message_complete(run, null)
		effect.on_turn_end(run)
		finish("")
	pass


func play_tools(now: float) -> void:
	if (previous < 4.0 and now >= 4.0) or (previous < 7.66 and now >= 7.66):
		effect.on_turn_end(run)
		effect.on_turn_start(run)
	if int(now * 12.0) != int(previous * 12.0):
		if (now >= 0.36 and now < 2.1) or (now >= 7.66 and now < 8.82):
			effect.on_message_update(run, "·", OpenAiClient.STREAM_KIND_REASONING)
		elif now >= 8.82:
			effect.on_message_update(run, "·", OpenAiClient.STREAM_KIND_CONTENT)
	for i in TOOLS.size():
		if previous < STARTS[i] and now >= STARTS[i]:
			var args: Dictionary[String, Variant] = {}
			args.assign(EXAMPLES[i])
			effect.on_tool_execution_start(run, str(i), TOOLS[i], args)
		if previous < RETURNS[i] and now >= RETURNS[i]:
			var result := AgentToolResult.ok("ok")
			if TOOLS[i] == EditTool.NAME:
				result = AgentToolResult.error("error", AgentToolResult.ui_file_details(EXAMPLES[i].path, "old string not found"))
			elif TOOLS[i] == WriteTool.NAME:
				result = AgentToolResult.ok("ok", AgentToolResult.ui_file_change_details(42, 6, EXAMPLES[i].path))
			effect.on_tool_execution_end(run, str(i), TOOLS[i], result)
	pass


func finish(error_message: String) -> void:
	if closing:
		return
	closing = true
	var ticket := run
	await effect.on_agent_end(run, error_message)
	if ticket == run:
		effect.set_visual_visible(false, true)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
			effect.set_process(not paused)
			if effect.fade_tween != null and effect.fade_tween.is_valid():
				if paused:
					effect.fade_tween.pause()
				else:
					effect.fade_tween.play()
		KEY_R:
			replay()
		KEY_C:
			cinematic = not cinematic
			replay()
		KEY_S:
			stream_only = not stream_only
			replay()
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			frame_camera()
			effect.queue_redraw()
		KEY_L:
			set_language(I18n.EN if TranslationServer.get_locale().begins_with(I18n.ZH) else I18n.ZH)
		KEY_F:
			finish("error")
		KEY_X:
			finish("Stop.")
		KEY_ESCAPE:
			gdf.shutdown()
	pass
