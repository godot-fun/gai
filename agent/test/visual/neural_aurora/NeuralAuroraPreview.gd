extends ColorRect

## Play the real overlay without a session, credentials or saved settings.
## Space pauses, arrows step, R reshuffles, Home restores the showcase, L changes theme.
## M, J and K enter the late train, crystal and butterfly flock through their real arrivals.
## Page Up/Down jump by an hour. End advances to 24 hours on the same route.
## B freezes a bridge, D seeks a door, E a memory, C a return, W a whale.
## T and F play a synthetic tool result. Enter closes the cycle. Escape exits.
const Score := NeuralAurora.AuroraScore
const SHOWCASE_SEED := 10158
const HOUR := 3600.0

var effect: NeuralAurora
var run_seed := SHOWCASE_SEED
var ending := false
var once := false
var stop_cycle := 1


func _ready() -> void:
	I18nHelper.init_i18n()
	var args := OS.get_cmdline_user_args()
	once = "--once" in args
	set_light("--light" in args)
	replay(SHOWCASE_SEED)
	if "--train" in args:
		seek_premiere(Score.Form.TRAIN)
	elif "--fractal" in args:
		seek_premiere(Score.Form.FRACTAL)
	elif "--flock" in args:
		seek_premiere(Score.Form.MURMURATION)
	elif "--day" in args:
		seek_time(24.0 * HOUR)
		refresh_frame()
	elif "--encounters" in args:
		seek(Score.Form.AURORA)
	elif "--whale" in args:
		seek(Score.Form.HORIZON, Score.Visitor.WHALE)
	stop_cycle = effect.score.cycle + 1
	pass


func replay(seed_value: int = -1) -> void:
	run_seed = Time.get_ticks_usec() if seed_value < 0 else seed_value
	if effect != null:
		effect.hide()
		effect.queue_free()
	effect = NeuralAurora.new()
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.score.begin(run_seed)
	effect.on_turn_start(1)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_REASONING)
	effect.set_visual_visible(true, true)
	pass


func set_light(light: bool) -> void:
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if light else ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	color = Colors.app_background
	if effect != null:
		effect.on_theme_changed()
		refresh_frame()
	pass


func refresh_frame() -> void:
	effect.set_shader_parameters()
	if effect.is_processing():
		effect.field.update_rendering()
	else:
		effect.field.stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func _process(_delta: float) -> void:
	if not once or ending:
		return
	var score := effect.score
	if score.cycle >= stop_cycle and int(score.current.x) == Score.Form.AURORA and score.hold <= 0.96:
		finish()
	pass


## Seeking takes the same path as normal playback. While paused, stop at the
## midpoint so the visitor is already in view. During playback show its arrival.
func seek(form: int = -1, visitor: int = -1) -> void:
	var score := effect.score
	# A guest may have just appeared with a different host, deferring its visit.
	var limit := Score.MEMORY if visitor >= 0 else 2 * Score.Form.size()
	for step in limit:
		effect.advance_flow(score.hold + score.duration)
		if form >= 0 and int(score.current.x) != form:
			continue
		if visitor < 0 or score.visitor == visitor:
			break
	if not effect.is_processing():
		effect.advance_flow(score.hold * 0.5)
	refresh_frame()
	pass


## Rebuild the same random stream, including past images and the pending shot.
func previous() -> void:
	var target := maxi(0, effect.score.serial - 1)
	var playing := effect.is_processing()
	replay(run_seed)
	effect.set_process(playing)
	for step in target:
		effect.advance_flow(effect.score.hold + effect.score.duration)
	if not playing:
		effect.advance_flow(0.5 * effect.score.hold)
	refresh_frame()
	pass


## Only the score needs to traverse the skipped shots. The GPU draws the target.
func seek_time(seconds: float) -> void:
	var target := maxf(0.0, seconds)
	if target < effect.age:
		var playing := effect.is_processing()
		replay(run_seed)
		effect.set_process(playing)
	effect.advance_flow(target - effect.age)
	pass


func seek_premiere(form: int) -> void:
	seek_time(Score.PREMIERES[form])
	var score := effect.score
	# If a transition was already underway at the gate, finish it first.
	if score.next_shot.form != form:
		effect.advance_flow(score.hold + score.duration)
	effect.advance_flow(score.hold)
	if not effect.is_processing():
		effect.advance_flow(score.duration + score.next_shot.hold * 0.5)
	refresh_frame()
	pass


func seek_window(door: bool) -> void:
	var score := effect.score
	for step in Score.MEMORY:
		effect.advance_flow(score.hold + score.duration)
		if door and score.passage != Score.Passage.DUST:
			effect.advance_flow(score.hold + (0.0 if effect.is_processing() else 0.5 * score.duration))
			break
		if not door and score.recollection != null:
			if not effect.is_processing():
				effect.advance_flow(0.5 * score.hold)
			break
	refresh_frame()
	pass


func seek_bridge() -> void:
	effect.set_process(false)
	var score := effect.score
	if score.transition >= 0.49999:
		effect.advance_flow(score.hold + score.duration)
	effect.advance_flow(score.hold + score.duration * 0.5)
	refresh_frame()
	pass


func finish() -> void:
	ending = true
	effect.set_process(true)
	refresh_frame()
	await effect.on_agent_end(1, "")
	if once:
		gdf.shutdown()
		return
	replay()
	ending = false
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if event is not InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	if key == KEY_ESCAPE:
		gdf.shutdown()
		return
	if ending:
		return
	match key:
		KEY_SPACE:
			effect.set_process(not effect.is_processing())
			refresh_frame()
		KEY_RIGHT:
			seek()
		KEY_LEFT:
			previous()
		KEY_HOME:
			replay(SHOWCASE_SEED)
			stop_cycle = 1
		KEY_PAGEUP, KEY_PAGEDOWN:
			seek_time(effect.age + (HOUR if key == KEY_PAGEDOWN else -HOUR))
			refresh_frame()
		KEY_END:
			seek_time(24.0 * HOUR)
			refresh_frame()
		KEY_M:
			seek_premiere(Score.Form.TRAIN)
		KEY_J:
			seek_premiere(Score.Form.FRACTAL)
		KEY_K:
			seek_premiere(Score.Form.MURMURATION)
		KEY_D, KEY_E:
			seek_window(key == KEY_D)
		KEY_C:
			seek(int(effect.score.current.x))
		KEY_W:
			seek(Score.Form.HORIZON, Score.Visitor.WHALE)
		KEY_B:
			seek_bridge()
		KEY_R:
			replay()
			stop_cycle = 1
		KEY_L:
			set_light(not ThemeColor.is_light_theme())
		KEY_T, KEY_F:
			effect.set_process(true)
			refresh_frame()
			var failed := key == KEY_F
			var tool := ReadTool.NAME if failed else WebSearchTool.NAME
			var result := AgentToolResult.error("preview") if failed else AgentToolResult.ok("")
			effect.on_tool_execution_start(1, tool, tool, {})
			effect.on_tool_execution_end(1, tool, tool, result)
		KEY_ENTER:
			finish()
	pass
