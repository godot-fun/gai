extends ColorRect

## F6 plays a synthetic run without a workspace session or live tool calls.
## Space pauses, left/right step one frame, L switches themes, R replays.
const TICK := 1.0 / 60.0
const FRAMES := 900
const SESSION := 1
const END_FRAME := 795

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
		KEY_LEFT, KEY_RIGHT:
			seek_frame(frame + (1 if event.keycode == KEY_RIGHT else -1))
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


## Rebuild the phosphor history when stepping back so the same events
## produce the same stored voltages, including the tail of a trigger.
func seek_frame(index: int) -> void:
	var target := posmod(index, FRAMES)
	if target < frame or (target == frame and elapsed > 0.0):
		restart()
	paused = true
	while frame < target:
		play_frame(TICK - elapsed)
		elapsed = 0.0
		frame += 1
	scope.apply_shader_state(TICK)
	pass


## Events stay on the 60 Hz timeline. Advance the beam on every display
## frame, splitting at event boundaries so packets are never duplicated.
func _process(delta: float) -> void:
	if paused:
		return
	var remaining := minf(delta, 0.1)
	while remaining > 0.000000001:
		var step := minf(remaining, TICK - elapsed)
		play_frame(step)
		remaining -= step
		elapsed += step
		if elapsed >= TICK - 0.000000001:
			elapsed = 0.0
			frame += 1
			if frame == FRAMES:
				restart()
	scope.apply_shader_state(delta)
	pass


func play_frame(delta: float = TICK) -> void:
	if elapsed == 0.0:
		play_events()
	scope.step_scope_field(delta)
	var time := frame * TICK + elapsed + delta
	var enter := time / scope.fade_in_seconds()
	var leave := maxf(0.0, time - (END_FRAME + 1) * TICK - PhosphorScope.CLOSE_SECONDS) / scope.fade_out_seconds()
	scope.modulate.a = minf(1.0, enter) * (1.0 - minf(1.0, leave))
	pass


func play_events() -> void:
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
		END_FRAME:
			scope.on_agent_end(SESSION, "")
	if ((frame >= 25 and frame < 175) or (frame >= 460 and frame < 550)) and frame % 5 == 0:
		scope.on_message_update(SESSION, "Following the signal", OpenAiClient.STREAM_KIND_REASONING)
	if ((frame >= 185 and frame < 307) or (frame >= 615 and frame < 778)) and frame % 4 == 0:
		scope.on_message_update(SESSION, "...", OpenAiClient.STREAM_KIND_CONTENT)
	pass
