extends ColorRect

## F6 runs a local loop with no sessions or tool calls. Space pauses, L changes
## the light, T and E send normal and error waves, R restarts the mirage.
const SESSION := 1
const TICK := 1.0 / 60.0
const CYCLE := 960

@onready var mirage: HeatMirage = $HeatMirage
var initial_theme := ThemeColor.current_theme
var frame := 0
var accumulated := 0.0
var paused := false


func _ready() -> void:
	color = Colors.app_background
	restart()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func restart() -> void:
	frame = 0
	accumulated = 0.0
	paused = false
	mirage.set_visual_visible(false, false)
	mirage.on_agent_start(SESSION)
	mirage.set_visual_visible(true, true)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
			mirage.set_process(not paused)
			if mirage.fade_tween != null and mirage.fade_tween.is_valid():
				if paused:
					mirage.fade_tween.pause()
				else:
					mirage.fade_tween.play()
		KEY_L:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK if ThemeColor.is_light_theme() else ThemeColor.ThemeEnum.LIGHT
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			mirage.on_theme_changed()
		KEY_T:
			mirage.on_tool_execution_start(SESSION, "t", "grep", {})
		KEY_E:
			mirage.on_tool_execution_end(SESSION, "e", "write", AgentToolResult.error("preview"))
		KEY_R:
			restart()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func _process(delta: float) -> void:
	if paused:
		return
	accumulated += minf(0.1, delta)
	while accumulated >= TICK:
		accumulated -= TICK
		play_frame()
		frame = (frame + 1) % CYCLE
	pass


func play_frame() -> void:
	match frame:
		22, 490:
			mirage.on_turn_start(SESSION)
		228, 825:
			mirage.on_message_complete(SESSION, null)
		252:
			mirage.on_tool_execution_start(SESSION, "a", "read", {})
		410:
			mirage.on_tool_execution_end(SESSION, "a", "read", AgentToolResult.ok("ok"))
		457, 870:
			mirage.on_turn_end(SESSION)
		580:
			mirage.on_tool_execution_start(SESSION, "b", "write", {})
		616:
			mirage.on_tool_execution_end(SESSION, "b", "write", AgentToolResult.error("preview"))
	if ((frame >= 35 and frame < 145) or (frame >= 498 and frame < 575)) and frame % 5 == 0:
		mirage.on_message_update(SESSION, "Following the light", OpenAiClient.STREAM_KIND_REASONING)
	if ((frame >= 145 and frame < 224) or (frame >= 650 and frame < 820)) and frame % 4 == 0:
		mirage.on_message_update(SESSION, "Over the sand", OpenAiClient.STREAM_KIND_CONTENT)
	pass
