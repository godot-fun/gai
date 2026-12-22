extends ColorRect

## F6 plays the actual overlay with synthetic AgentEvents. The full recital
## visits all four leaves. 1–4 focus on a season, R restores the recital,
## T toggles the palette, Space seals the scroll, Escape exits.
## Preview timings are shorter than the automatic passages in long chats.

const InkPage := InkLandscape.InkPage
const TURN_SECONDS := 4.8
const TOOLS := ["read", "search"]
const TURNS_PER_PAGE := 3

var effect: InkLandscape
var original_theme := ThemeColor.current_theme
var solo := -1
var turn := 0
var origin := 0.0
var previous := 0.0


func _ready() -> void:
	set_paper(ThemeColor.ThemeEnum.LIGHT)
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func set_paper(theme_id: ThemeColor.ThemeEnum) -> void:
	ThemeColor.current_theme = theme_id
	ThemeColor.refresh_derived_colors()
	color = Colors.app_background
	if is_instance_valid(effect):
		effect.on_theme_changed()
	pass


func replay() -> void:
	if is_instance_valid(effect):
		effect.queue_free()
	turn = 0
	origin = 0.0
	previous = 0.0
	effect = InkLandscape.new()
	effect.start_season = InkPage.SPRING if solo < 0 else solo
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, true)
	effect.on_turn_start(1)
	pass


func focus_season(index: int) -> void:
	solo = index
	if effect.completing or (effect.scroll.visible and effect.scroll.season == index and effect.departing == null and not effect.loading_page):
		replay()
		return
	effect.on_session_detached(1)
	turn = 0
	origin = effect.elapsed
	previous = 0.0
	effect.open_season(index)
	effect.on_turn_start(1)
	pass


func _process(_delta: float) -> void:
	if effect.completing:
		if effect.exit_alpha <= 0.0:
			replay()
		return
	var now := effect.elapsed - origin - turn * TURN_SECONDS
	var step := turn % TURNS_PER_PAGE
	if previous < 0.28 and now >= 0.28:
		effect.on_message_update(1, "山静如太古，日长如小年。", OpenAiClient.STREAM_KIND_REASONING)
	if previous < 1.45 and now >= 1.45:
		effect.on_message_update(1, "行到水穷处，坐看云起时。", OpenAiClient.STREAM_KIND_CONTENT)
	if previous < 2.84 and now >= 2.84:
		effect.on_message_complete(1, null)
		if step < TOOLS.size():
			effect.on_tool_execution_start(1, str(turn), TOOLS[step], {})
	if previous < 4.03 and now >= 4.03 and step < TOOLS.size():
		effect.on_tool_execution_end(1, str(turn), TOOLS[step], AgentToolResult.ok("ok"))
	previous = now
	if now >= TURN_SECONDS:
		effect.on_turn_end(1)
		turn += 1
		previous = 0.0
		if turn % TURNS_PER_PAGE == 0:
			if solo >= 0 or turn >= TURNS_PER_PAGE * InkPage.PLATES.size():
				effect.on_agent_end(1, "")
				return
			effect.open_season(floori(float(turn) / TURNS_PER_PAGE))
		effect.on_turn_start(1)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			focus_season(event.keycode - KEY_1)
		KEY_T:
			set_paper(ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK)
		KEY_SPACE:
			if not effect.completing:
				effect.on_agent_end(1, "")
		KEY_R:
			solo = -1
			replay()
		KEY_ESCAPE:
			exit_preview()
	pass


func exit_preview() -> void:
	set_process(false)
	set_process_unhandled_key_input(false)
	# The framework stops its resource loader as soon as shutdown starts.
	# Finish a pending leaf first, even if Escape coincides with a replay.
	while effect.loading_page:
		await get_tree().process_frame
	gdf.shutdown()
	pass
