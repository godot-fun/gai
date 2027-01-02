extends ColorRect

## F6 plays one local cycle without opening an agent session. Space pauses
## the culture as well as the animation. R replays and L switches appearance.
const SESSION := -7781
const FINISH := 864
const LOOP := FINISH + 132

@onready var effect: TuringBloom = $TuringBloom

var original_theme := ThemeColor.current_theme
var elapsed := 0.0
var frame := 0
var paused := false
var generation := 0


func _ready() -> void:
	color = Colors.app_background
	resized.connect(redraw_paused, CONNECT_DEFERRED)
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			set_paused(not paused)
		KEY_R:
			replay()
		KEY_L:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.on_theme_changed()
			redraw_paused()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func set_paused(value: bool) -> void:
	paused = value
	effect.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	if paused:
		effect.chain.set_running(false)
	pass


func redraw_paused() -> void:
	if paused:
		effect.apply_field_state()
	pass


func replay() -> void:
	generation += 1
	frame = 0
	elapsed = 0.0
	set_paused(false)
	effect.on_agent_start(SESSION)
	effect.set_visual_visible(true, true)
	effect.on_turn_start(SESSION)
	pass


func _process(delta: float) -> void:
	if paused:
		return
	elapsed += minf(delta, 0.05)
	while frame < floori(elapsed * 60.0):
		frame += 1
		play(frame)
	pass


func play(tick: int) -> void:
	match tick:
		161:
			effect.on_tool_execution_start(SESSION, "a", ReadTool.NAME, {})
		202:
			effect.on_tool_execution_start(SESSION, "b", GrepTool.NAME, {})
		279:
			effect.on_tool_execution_end(SESSION, "a", ReadTool.NAME, AgentToolResult.ok(""))
		337:
			effect.on_tool_execution_end(SESSION, "b", GrepTool.NAME, AgentToolResult.ok(""))
		428:
			effect.on_turn_start(SESSION)
		485:
			effect.on_tool_execution_start(SESSION, "c", ReadTool.NAME, {})
		568:
			effect.on_tool_execution_end(SESSION, "c", ReadTool.NAME, AgentToolResult.error("Preview"))
		814:
			effect.on_message_complete(SESSION, null)
		FINISH:
			finish(generation)
		LOOP:
			replay()
	if tick % 4 != 0:
		return
	if tick < 144 or (tick >= 428 and tick < 484):
		effect.on_message_update(SESSION, "…", OpenAiClient.STREAM_KIND_REASONING)
	elif tick > 604 and tick < 814:
		effect.on_message_update(SESSION, "Bloom", OpenAiClient.STREAM_KIND_CONTENT)
	pass


func finish(run: int) -> void:
	await effect.on_agent_end(SESSION, "")
	# The application's settle timeout keeps ticking while this preview is
	# paused. Let the petal animation catch up before starting its final fade.
	while run == generation and effect.dissolve < 1.0:
		await get_tree().process_frame
	if run == generation:
		effect.set_visual_visible(false, true)
	pass
