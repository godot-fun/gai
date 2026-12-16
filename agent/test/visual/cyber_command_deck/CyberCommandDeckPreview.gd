extends ColorRect

## F6 runs synthetic events only. S switches between tools and pure streaming.
## C toggles a standalone orbit shot with the same sphere and particle shaders.
## Space pauses, R restarts, T switches theme, L changes language, Escape exits.
## F and X preview the error and stop sequences. No preferences are saved.
const SKY := preload("flyby.gdshader")
const TOOLS := ["read", "web_search", "bash", "edit", "grep", "browser_observe", "list_dir", "write"]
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
		data.free()
	TranslationServer.set_locale(locale)
	effect.queue_redraw()
	pass


func replay() -> void:
	run += 1
	previous = 0.0
	paused = false
	closing = false
	material = sky if cinematic else null
	if cinematic:
		effect.spin = -2.13
		effect.flow = 0.0
	effect.set_process(true)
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
	var pull := smoothstep(1.6, 9.8, time)
	var size_px := minf(size.x, size.y)
	var center := size * 0.5 + Vector2(0.36 - 0.044 * time, 0.41) * size_px * (1.0 - pull)
	var radius := size_px * (0.84 - 0.46 * pull - 0.027 * smoothstep(0.0, 12.0, time))
	effect.projection.orbit_frame = Rect2(center - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius)
	sky.set_shader_parameter(&"elapsed", time)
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
			effect.on_tool_execution_start(run, str(i), TOOLS[i], {})
		if previous < RETURNS[i] and now >= RETURNS[i]:
			var result := AgentToolResult.error("error") if i == 3 else AgentToolResult.ok("ok")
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
