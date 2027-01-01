extends ColorRect

## F6 plays the gallery without creating a session. Move the pointer to
## look around, click the water for a ripple or the eclipse to call the
## whales. D dives or surfaces, L changes theme, Enter sends the letter,
## Space pauses, R restarts and Esc exits.
const TICK := 1.0 / 60.0
const PERIOD := 1680
const SEND := 1524

@onready var corridor: EndlessCorridor = $EndlessCorridor

var initial_theme := ThemeColor.current_theme
var elapsed := 0.0
var frame := 0
var westward := false


func _ready() -> void:
	color = Colors.app_background
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func replay() -> void:
	elapsed = 0.0
	frame = 0
	westward = false
	get_tree().paused = false
	corridor.set_visual_visible(false, false)
	corridor.on_agent_start(1)
	corridor.set_visual_visible(true, true)
	pass


func send_letter() -> void:
	if corridor.finishing:
		return
	get_tree().paused = false
	frame = SEND
	corridor.on_agent_end(1, "")
	corridor.set_visual_visible(false, true)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			get_tree().paused = not get_tree().paused
		KEY_L:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK if ThemeColor.is_light_theme() else ThemeColor.ThemeEnum.LIGHT
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			corridor.on_theme_changed()
		KEY_R:
			replay()
		KEY_D:
			get_tree().paused = false
			corridor.toggle_dive()
		KEY_ENTER, KEY_KP_ENTER:
			send_letter()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	# Give a manually summoned return crossing its full performance.
	if westward != corridor.westward and corridor.passage >= 0.0 and not corridor.finishing:
		westward = corridor.westward
		frame = 0
	elapsed += minf(delta, 0.1)
	while elapsed >= TICK:
		elapsed -= TICK
		frame += 1
		if frame % 5 == 0:
			if frame < 210:
				corridor.on_message_update(1, "Looking ahead", OpenAiClient.STREAM_KIND_REASONING)
			elif (frame > 456 and frame < 725) or (frame > 890 and frame < 990) or (frame > 1280 and frame < 1490):
				corridor.on_message_update(1, "Across the water", OpenAiClient.STREAM_KIND_CONTENT)
		match frame:
			210, 725:
				corridor.on_message_complete(1, null)
			258, 755:
				corridor.on_tool_execution_start(1, "light", "read", {})
			430:
				corridor.on_tool_execution_end(1, "light", "read", AgentToolResult.ok("ok"))
			812:
				corridor.on_tool_execution_end(1, "light", "read", AgentToolResult.error("preview"))
			SEND:
				send_letter()
		# Enter underwater allows time for the surfacing shot as well.
		if frame >= PERIOD and not corridor.visible:
			replay()
	pass
