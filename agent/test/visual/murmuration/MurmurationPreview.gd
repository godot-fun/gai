extends ColorRect

## F6 plays a run with local events. Move the pointer through the flock, T switches
## paper, L toggles a long tool call and P toggles parallel calls. Space pauses,
## period steps, S slows time, Enter completes, F fails and R replays. Esc exits.
## No chat sessions are created and the theme change is never saved.

enum Demo { RESPONSE, LONG_CALL, PARALLEL }
const TOOLS := ["grep", "shell", "read_file", "web_search", "change_file", "create_folder", "save", "view"]

@onready var effect: Murmuration = $Murmuration
var original_theme := ThemeColor.current_theme
var paused := false
var slow := false
var demo := Demo.RESPONSE


func _ready() -> void:
	color = Colors.app_background
	effect.set_process(false)
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func replay() -> void:
	paused = false
	effect.rng.seed = 1034
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.set_visual_visible(true, false)
	effect.modulate.a = 0.0
	pass


func _process(delta: float) -> void:
	if not paused:
		step_preview(minf(delta, 0.1) * (0.25 if slow else 1.0), get_local_mouse_position())
	pass


func step_preview(delta: float, cursor: Vector2) -> void:
	if effect.leaving:
		if effect.exit_time >= Murmuration.EXIT_SECONDS + 0.45:
			replay()
			return
	else:
		var start := effect.flight.clock
		var end := start + delta
		effect.modulate.a = minf(1.0, end / effect.fade_in_seconds())
		if demo == Demo.PARALLEL:
			replay_parallel(start, end)
		elif demo == Demo.LONG_CALL:
			if start < 0.52 and end >= 0.52:
				effect.on_tool_execution_start(1, "long", "execute_command", {})
			if start < 29.45 and end >= 29.45:
				effect.on_tool_execution_end(1, "long", "execute_command", AgentToolResult.ok("done"))
			if end > 29.45 and floori(start * 12.0) != floori(end * 12.0):
				effect.on_message_update(1, "result", OpenAiClient.STREAM_KIND_CONTENT)
		else:
			replay_events(start, end)
		if end >= (19.6 if demo == Demo.PARALLEL else 34.0):
			effect.begin_departure("")
	effect.advance_animation(delta, cursor)
	pass


func replay_parallel(start: float, end: float) -> void:
	for i in TOOLS.size():
		var joined := 0.60 + 1.51 * i
		var released := 13.18 + 0.69 * i
		if start < joined and end >= joined:
			effect.on_tool_execution_start(1, str(i), TOOLS[i], {})
		if start < released and end >= released:
			var result := AgentToolResult.error("failed") if i == 2 else AgentToolResult.ok("done")
			effect.on_tool_execution_end(1, str(i), TOOLS[i], result)
	pass


func replay_events(start: float, end: float) -> void:
	if floori(start * 12.0) != floori(end * 12.0):
		if end > 0.55 and end < 6.4:
			effect.on_message_update(1, "following the turn", OpenAiClient.STREAM_KIND_REASONING)
		elif (end > 11.1 and end < 15.3) or end > 21.3:
			effect.on_message_update(1, "answer stream", OpenAiClient.STREAM_KIND_CONTENT)
	if start < 7.65 and end >= 7.65:
		effect.on_tool_execution_start(1, "first", "grep", {})
	if start < 10.65 and end >= 10.65:
		effect.on_tool_execution_end(1, "first", "grep", AgentToolResult.ok("done"))
	if start < 15.8 and end >= 15.8:
		effect.on_turn_start(1)
		effect.on_tool_execution_start(1, "second", "shell", {})
	if start < 16.65 and end >= 16.65:
		effect.on_tool_execution_start(2, "second", "read", {})
	if start < 19.8 and end >= 19.8:
		effect.on_tool_execution_end(2, "second", "read", AgentToolResult.error("failed"))
	if start < 21.0 and end >= 21.0:
		effect.on_tool_execution_end(1, "second", "shell", AgentToolResult.ok("done"))
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0, get_local_mouse_position())
		KEY_S:
			slow = not slow
		KEY_L:
			demo = Demo.RESPONSE if demo == Demo.LONG_CALL else Demo.LONG_CALL
			replay()
		KEY_P:
			demo = Demo.RESPONSE if demo == Demo.PARALLEL else Demo.PARALLEL
			replay()
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.on_theme_changed()
		KEY_ENTER, KEY_F:
			if not effect.leaving:
				effect.begin_departure("failed" if event.keycode == KEY_F else "")
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
