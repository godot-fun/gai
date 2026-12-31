extends ColorRect

## F6 plays a synthetic run without a workspace session or live tool calls.
## Space pauses the sweep, L switches themes, and R replays power-up.
const TICK := 1.0 / 60.0
const FRAMES := 900
const SESSION := 1

@onready var scope: PhosphorScope = $PhosphorScope
var initial_theme := ThemeColor.current_theme
var elapsed := 0.0
var frame := 0
var paused := false


func _ready() -> void:
	color = Colors.app_background
	restart()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_L:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK if ThemeColor.is_light_theme() else ThemeColor.ThemeEnum.LIGHT
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			scope.on_theme_changed()
		KEY_R:
			restart()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func restart() -> void:
	elapsed = 0.0
	frame = 0
	paused = false
	scope.set_visual_visible(false, false)
	scope.on_agent_start(SESSION)
	scope.set_visual_visible(true, false)
	scope.modulate.a = 0.0
	pass


func _process(delta: float) -> void:
	if paused:
		return
	elapsed += minf(delta, 0.1)
	while elapsed >= TICK:
		elapsed -= TICK
		play_frame()
		frame += 1
		if frame == FRAMES:
			restart()
	scope.apply_shader_state()
	pass


func play_frame() -> void:
	match frame:
		17, 450:
			scope.on_turn_start(SESSION)
		310, 780:
			scope.on_message_complete(SESSION, null)
		329:
			scope.on_tool_execution_start(SESSION, "a", "grep", {})
		423:
			scope.on_tool_execution_end(SESSION, "a", "grep", AgentToolResult.ok("ok"))
		439:
			scope.on_turn_end(SESSION)
		556:
			scope.on_tool_execution_start(SESSION, "b", "write", {})
		590:
			scope.on_tool_execution_end(SESSION, "b", "write", AgentToolResult.error("preview"))
		795:
			scope.on_agent_end(SESSION, "")
	if ((frame >= 25 and frame < 175) or (frame >= 460 and frame < 550)) and frame % 5 == 0:
		scope.on_message_update(SESSION, "Following the signal", OpenAiClient.STREAM_KIND_REASONING)
	if ((frame >= 185 and frame < 307) or (frame >= 615 and frame < 778)) and frame % 4 == 0:
		scope.on_message_update(SESSION, "...", OpenAiClient.STREAM_KIND_CONTENT)
	scope.step_scope_field(TICK)
	var enter := (frame + 1) * TICK / scope.fade_in_seconds()
	var leave := maxf(0.0, (frame - 795) * TICK - PhosphorScope.CLOSE_SECONDS) / scope.fade_out_seconds()
	scope.modulate.a = minf(1.0, enter) * (1.0 - minf(1.0, leave))
	pass
