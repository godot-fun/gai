extends Control

## F6 to view a simulated 30-second run without an account or external calls.
## Space pauses, W holds incoming events, R replays, B toggles optics and T switches theme.
## 1, 2 and 3 end the current run with success, failure or a manual stop.
## Pass --once after -- to quit at the end of the sequence.
const PERIOD := 30.0
const ACTIONS := [2.1, 8.7, 10.2, 10.4, 11.1, 11.8, 15.65, 16.7, 17.76, 18.55, 19.24, 19.5, 26.68, 26.85, 27.43]

var elapsed := 0.0
var cue := 0
var next_token := 0.0
var stream := ""
var generation := 0
var optics := true
var hold_events := false
var rng := RandomNumberGenerator.new()
var background := ColorRect.new()
var effect: JarvisControl


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var args := OS.get_cmdline_user_args()
	set_light("--light" in args)
	optics = "--no-glow" not in args
	effect = JarvisControl.new()
	effect.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	replay()
	pass


func set_light(light: bool) -> void:
	# Keep the user's persisted theme unchanged in this isolated scene.
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if light else ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	background.color = Colors.app_background
	if is_instance_valid(effect):
		# Keep a paused frame still while comparing themes.
		effect.bloom.sync_appearance()
		effect.jarvis_orb.palette.sync_palette(effect.jarvis_orb.phase, 0.0)
	pass


func replay() -> void:
	generation += 1
	hold_events = false
	get_tree().paused = false
	elapsed = 0.0
	next_token = 0.0
	stream = ""
	cue = 0
	rng.seed = 77366
	effect.set_visual_visible(false, false)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, true)
	sync_lens()
	pass


func sync_lens() -> void:
	effect.bloom.composite.set_shader_parameter(&"exposure", 0.87 if optics else 0.0)
	effect.bloom.set_active(optics and effect.visible)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if event is not InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			get_tree().paused = not get_tree().paused
		KEY_W:
			if effect.visible and not OrbPhase.is_terminal(effect.jarvis_orb.phase):
				hold_events = not hold_events
		KEY_R:
			replay()
		KEY_B:
			optics = not optics
			sync_lens()
		KEY_T:
			set_light(ThemeColor.is_dark_theme())
		KEY_1:
			end_preview("")
		KEY_2:
			end_preview("Error")
		KEY_3:
			end_preview("Stop.")
		KEY_ESCAPE:
			get_tree().paused = false
			gdf.shutdown()
	pass


func _process(delta: float) -> void:
	if get_tree().paused or hold_events:
		return
	elapsed += delta
	while cue < ACTIONS.size() and elapsed >= ACTIONS[cue]:
		run_cue(cue)
		cue += 1
	if not stream.is_empty() and elapsed >= next_token:
		var cadence := 0.6 + 0.31 * cos(elapsed * 2.1) + 0.21 * sin(elapsed * 7.7)
		var length := maxi(1, roundi(rng.randf_range(29.0, 116.0) * cadence))
		effect.on_message_update(1, "流".repeat(length), stream)
		next_token = elapsed + rng.randf_range(0.052, 0.129)
	if elapsed >= PERIOD - 0.00001:
		if "--once" in OS.get_cmdline_user_args():
			set_process(false)
			gdf.shutdown(0 if not effect.visible else 1)
		else:
			replay()
	pass


func run_cue(index: int) -> void:
	match index:
		0:
			effect.on_turn_start(1)
			stream = OpenAiClient.STREAM_KIND_REASONING
		1, 11:
			stream = OpenAiClient.STREAM_KIND_CONTENT
		2, 12:
			stream = ""
			effect.on_message_complete(1, null)
		3, 4, 5:
			effect.on_tool_execution_start(1, str(index), "read", {} as Dictionary[String, Variant])
		6, 7, 8:
			var call_id := [4, 3, 5][index - 6] as int
			effect.on_tool_execution_end(1, str(call_id), "read", AgentToolResult.ok("done"))
		9, 13:
			effect.on_turn_end(1)
		10:
			effect.on_turn_start(1)
		14:
			finish(generation)
	pass


func end_preview(message: String) -> void:
	if not effect.visible or OrbPhase.is_terminal(effect.jarvis_orb.phase):
		return
	hold_events = false
	get_tree().paused = false
	cue = ACTIONS.size()
	elapsed = ACTIONS[-1]
	stream = ""
	finish(generation, message)
	pass


func finish(run: int, message: String = "") -> void:
	await effect.on_agent_end(1, message)
	if run == generation:
		effect.set_visual_visible(false, true)
	pass
