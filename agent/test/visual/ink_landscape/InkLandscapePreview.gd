extends ColorRect

## F6 plays the actual overlay with synthetic AgentEvents. The full recital
## visits twelve paintings. Number row selects a scene. T toggles the palette,
## P pauses and period steps a frame. R resumes the tour. S prints a 4K
## painting from a separate canvas. Space stamps the page and
## closes a leaf, Escape exits. These controls belong only to the preview.

const InkPage := InkLandscape.InkPage
const InkPrint := preload("InkPrint.gd")
const PICKS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL]
const SOLO_TURNS := 7
const TURN_SECONDS := 4.8
const TOOLS := ["read", "search"]
const TURNS_PER_PAGE := 3

var effect: InkLandscape
var original_theme := ThemeColor.current_theme
var solo := -1
var turn := 0
var origin := 0.0
var previous := 0.0
var paused := false
var rendering := false
var saving := false
var dialog: FileDialog
var artwork: Image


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
	paused = false
	if is_instance_valid(effect):
		effect.queue_free()
	turn = 0
	origin = 0.0
	previous = 0.0
	effect = InkLandscape.new()
	effect.start_season = InkPage.SPRING if solo < 0 else solo
	effect.day_length = TURN_SECONDS * (TURNS_PER_PAGE if solo < 0 else SOLO_TURNS)
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, true)
	effect.on_turn_start(1)
	pass


func focus_season(index: int) -> void:
	set_paused(false)
	solo = index
	if effect.completing or (effect.scroll.visible and effect.scroll.season == index and effect.departing == null and not effect.loading_page):
		replay()
		return
	effect.on_session_detached(1)
	turn = 0
	origin = effect.elapsed
	previous = 0.0
	effect.day_length = TURN_SECONDS * SOLO_TURNS
	effect.open_season(index)
	effect.on_turn_start(1)
	pass


func set_paused(value: bool) -> void:
	paused = value and not effect.completing and effect.scroll.visible
	effect.set_process(not paused)
	pass


func _process(_delta: float) -> void:
	if paused:
		return
	advance_recital()
	pass


func advance_recital() -> void:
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
		var length := SOLO_TURNS if solo >= 0 else TURNS_PER_PAGE * InkPage.PLATES.size()
		if turn >= length:
			set_paused(false)
			effect.on_agent_end(1, "")
			return
		if solo < 0 and turn % TURNS_PER_PAGE == 0:
			effect.open_season(floori(float(turn) / TURNS_PER_PAGE))
		effect.on_turn_start(1)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or rendering:
		return
	var pick := PICKS.find(event.keycode)
	if pick >= 0:
		focus_season(pick)
		return
	match event.keycode:
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			var step := -1 if event.keycode == KEY_BRACKETLEFT else 1
			focus_season(posmod(effect.requested_season + step, InkPage.PLATES.size()))
		KEY_S:
			save_print()
		KEY_P:
			set_paused(not paused)
		KEY_PERIOD:
			if paused:
				effect._process(1.0 / 60.0)
				advance_recital()
		KEY_T:
			set_paper(ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK)
		KEY_SPACE:
			set_paused(false)
			if not effect.completing:
				effect.on_agent_end(1, "")
		KEY_R:
			solo = -1
			replay()
		KEY_ESCAPE:
			exit_preview()
	pass


## Render the selected page on a new, empty canvas. A file is created only
## after the user has chosen its destination in the system save dialog.
func save_print() -> void:
	if rendering or saving or artwork != null or not effect.scroll.visible:
		return
	rendering = true
	var page := effect.departing if effect.departing != null and effect.passage < 0.5 else effect.scroll
	var title: String = InkPage.NAMES[page.season]
	var studio := InkPrint.new()
	add_child(studio)
	artwork = await studio.develop(effect, InkPrint.print_size(size))
	studio.queue_free()
	rendering = false
	if artwork == null:
		Log.error("Unable to render painting [{}]", title)
		return
	if dialog == null:
		dialog = FileDialog.new()
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		dialog.use_native_dialog = true
		dialog.add_filter("*.png", "PNG")
		dialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
		dialog.file_selected.connect(on_save_selected)
		dialog.canceled.connect(on_save_cancelled)
		add_child(dialog)
	dialog.title = title
	dialog.current_file = title + ".png"
	dialog.popup_centered_ratio(0.68)
	pass


func on_save_cancelled() -> void:
	artwork = null
	pass


func on_save_selected(path: String) -> void:
	saving = true
	var result := await InkPrint.write_png(artwork, path)
	saving = false
	artwork = null
	if result != OK:
		Alert.alert(error_string(result), Colors.error)
	pass


func exit_preview() -> void:
	set_process(false)
	set_process_unhandled_key_input(false)
	# The framework stops its resource loader as soon as shutdown starts.
	# Finish a pending leaf first, even if Escape coincides with a replay.
	while effect.loading_page or rendering or saving:
		await get_tree().process_frame
	gdf.shutdown()
	pass
