extends ColorRect

## Play the real overlay without a session, credentials or saved settings.
## Space pauses, Right skips ahead, R reshuffles, L switches paper and sky.
## B visits a bridge, C revisits a form, W finds the whale above the sea.
## T and F play a synthetic tool result. Enter closes the cycle. Escape exits.
const Score := NeuralAurora.AuroraScore
const SHOWCASE_SEED := 10158

var effect: NeuralAurora
var ending := false
var once := false
var stop_cycle := 1


func _ready() -> void:
	I18nHelper.init_i18n()
	var args := OS.get_cmdline_user_args()
	once = "--once" in args
	set_light("--light" in args)
	replay()
	effect.score.begin(SHOWCASE_SEED)
	if "--encounters" in args:
		seek(Score.Form.AURORA)
	elif "--whale" in args:
		seek(Score.Form.HORIZON, Score.Visitor.WHALE)
	stop_cycle = effect.score.cycle + 1
	pass


func replay() -> void:
	if effect != null:
		effect.queue_free()
	effect = NeuralAurora.new()
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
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
	# One partial deck plus a full rotation of the host's guests.
	var limit := 1
	if form >= 0:
		var cycles: int = Score.ENCOUNTERS[form].size() if visitor >= 0 else 1
		limit = Score.Form.size() * (1 + cycles)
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
