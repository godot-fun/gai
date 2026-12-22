extends ColorRect

## A silent gallery for the actual overlay. The two recitals send simulated
## agent events. Single paintings play their full timelines without tool birds.
const InkPage := InkLandscape.InkPage
const InkPrint := preload("InkPrint.gd")
const PICKS := [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL,
	KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6,
]
const VISIONS := [KEY_F7, KEY_F8, KEY_F9, KEY_F10]
const VISIT := [InkPage.ISLE, InkPage.PLUM, InkPage.MOON_RIVER, InkPage.ISLE]
const TURN_SECONDS := 4.8
const TOOLS := ["read", "search"]
const TURNS_PER_PAGE := 4

var effect: InkLandscape
var original_theme := ThemeColor.current_theme
var original_title := ""
var solo := -1
var turn := 0
var previous := 0.0
var paused := false
var rendering := false
var saving := false
var echo_route := false
var long_scroll := false
var vision := InkPage.Vision.NONE
var simulated := true
var calendar := InkPage.Almanac.new()
var dialog: FileDialog
var artwork: Image


func _ready() -> void:
	original_title = get_window().title
	set_paper(ThemeColor.ThemeEnum.LIGHT)
	replay()
	pass


func _exit_tree() -> void:
	get_window().title = original_title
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


func caption() -> void:
	var title := "江山入墨"
	if solo >= 0:
		title = InkPage.name_for(solo, vision, calendar.term, long_scroll)
	elif echo_route:
		title = "山河相應"
	else:
		title = "行旅十八景"
	var cycle := roundi(calendar.light_fraction() * 100.0)
	get_window().title = "%s  ·  %s  ·  月面 %d%%" % [title, InkPage.Almanac.TERMS[calendar.term], cycle]
	pass


func replay() -> void:
	paused = false
	if is_instance_valid(effect):
		effect.queue_free()
	turn = 0
	previous = 0.0
	effect = InkLandscape.new()
	effect.almanac = calendar
	effect.auto_turn = false
	effect.echo_route = echo_route
	effect.long_scroll = long_scroll
	effect.allow_visions = false
	effect.forced_vision = vision
	effect.start_season = InkPage.SPRING if solo < 0 else solo
	effect.day_length = TURN_SECONDS * TURNS_PER_PAGE if solo < 0 else 0.0
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, true)
	effect.on_turn_start(1)
	caption()
	pass


func focus_season(index: int) -> void:
	set_paused(false)
	solo = index
	var restart := long_scroll or vision != InkPage.Vision.NONE
	long_scroll = false
	vision = InkPage.Vision.NONE
	if restart or effect.completing or (effect.scroll.visible and effect.scroll.season == index and effect.departing == null and not effect.loading_page):
		replay()
		return
	effect.on_session_detached(1)
	turn = 0
	previous = 0.0
	effect.day_length = 0.0
	effect.open_season(index)
	effect.on_turn_start(1)
	caption()
	pass


func set_paused(value: bool) -> void:
	paused = value and not effect.completing and effect.scroll.visible
	effect.set_process(not paused)
	pass


func _process(_delta: float) -> void:
	if not paused:
		advance_recital()
	pass


func advance_recital() -> void:
	if effect.completing:
		if effect.exit_alpha <= 0.0:
			replay()
		return
	if not effect.scroll.visible or effect.loading_page:
		return
	if solo >= 0:
		if effect.scroll.season == solo and effect.departing == null and effect.scroll.age >= effect.scroll.day_length:
			set_paused(false)
			effect.on_agent_end(1, "")
		return
	var now := effect.elapsed - turn * TURN_SECONDS
	var step := turn % TURNS_PER_PAGE
	if simulated:
		simulate_turn(now, step)
	previous = now
	if now >= TURN_SECONDS:
		effect.on_turn_end(1)
		turn += 1
		previous = 0.0
		if turn >= TURNS_PER_PAGE * InkPage.PLATES.size():
			set_paused(false)
			effect.on_agent_end(1, "")
			return
		if turn % TURNS_PER_PAGE == 0:
			effect.open_season(effect.next_painting(effect.scroll.season))
		effect.on_turn_start(1)
	pass


func simulate_turn(now: float, step: int) -> void:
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
	pass


func set_recital(rhyme: bool) -> void:
	solo = -1
	echo_route = rhyme
	long_scroll = false
	vision = InkPage.Vision.NONE
	replay()
	pass


## Seek without stepping hundreds of rendered frames. Wait for any
## neighbouring textures that have just moved into the camera.
func seek(direction: int) -> void:
	if solo < 0 or effect.completing or effect.loading_page or effect.departing != null:
		return
	var sheet := effect.scroll
	var amount := 20.0 if long_scroll else 5.0
	var target := clampf(sheet.age + amount * direction, 0.0, sheet.day_length - 0.11)
	var delta := target - sheet.age
	effect.elapsed = maxf(0.0, effect.elapsed + delta)
	effect.current = maxf(0.0, effect.current + delta)
	effect.wind = maxf(0.0, effect.wind + delta)
	effect.spread = minf(InkLandscape.OPEN_SECONDS, target)
	sheet.age = target
	effect._process(0.0)
	while is_instance_valid(sheet) and sheet.panorama != null and sheet.panorama.loading:
		await get_tree().process_frame
	if is_instance_valid(sheet) and sheet == effect.scroll:
		effect._process(0.0)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or rendering:
		return
	var pick := PICKS.find(event.keycode)
	if pick >= 0:
		focus_season(pick)
		return
	var rarity := VISIONS.find(event.keycode)
	if rarity >= 0:
		long_scroll = false
		vision = (rarity + 1) as InkPage.Vision
		solo = VISIT[rarity]
		if vision == InkPage.Vision.STARS:
			set_paper(ThemeColor.ThemeEnum.DARK)
		replay()
		return
	match event.keycode:
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			var step := -1 if event.keycode == KEY_BRACKETLEFT else 1
			focus_season(posmod(effect.requested_season + step, InkPage.PLATES.size()))
		KEY_V:
			long_scroll = true
			vision = InkPage.Vision.NONE
			solo = InkPage.JADE
			replay()
		KEY_Q, KEY_E:
			calendar.set_term(calendar.term + (-1 if event.keycode == KEY_Q else 1))
			solo = InkPage.OBSERVATIONS[calendar.term]
			long_scroll = false
			vision = InkPage.Vision.NONE
			replay()
		KEY_M:
			if not ThemeColor.is_dark_theme():
				set_paper(ThemeColor.ThemeEnum.DARK)
			calendar.phase = fposmod((floorf(calendar.phase * 8.0 + 0.001) + 1.0) / 8.0, 1.0)
			effect.scroll.update_almanac()
			if effect.departing != null:
				effect.departing.update_almanac()
			caption()
		KEY_A:
			calendar.sample(Time.get_unix_time_from_system())
			replay()
		KEY_LEFT, KEY_RIGHT:
			seek(1 if event.keycode == KEY_RIGHT else -1)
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
		KEY_R, KEY_Y:
			set_recital(event.keycode == KEY_Y)
		KEY_C:
			simulated = not simulated
			if not simulated:
				effect.on_session_detached(1)
		KEY_ESCAPE:
			exit_preview()
	pass


## Render the selected page on a new, empty canvas. A file is created only
## after the user has chosen its destination in the system save dialog.
func save_print() -> void:
	if rendering or saving or artwork != null or not effect.scroll.visible:
		return
	rendering = true
	var page := effect.departing if effect.departing != null and effect.scroll.passage_front(effect.passage) < 0.5 else effect.scroll
	var title := page.heading()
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
	while effect.loading_page or rendering or saving or (effect.scroll.panorama != null and effect.scroll.panorama.loading):
		await get_tree().process_frame
	gdf.shutdown()
	pass
