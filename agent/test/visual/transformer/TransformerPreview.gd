extends ColorRect

## F6 follows a letter through the model. V toggles the overview.
## M compares two contexts with the same last word, position, camera and
## clock. H shows the optional guide.
## Space pauses, S slows, T switches theme, L language, G an example tool.
## Press 1–6 to inspect a chapter, 7 to watch the return to chat.
## 8 holds a running tool on the page. Press again to return its result.
## R restarts, Escape exits.
const Cinema := preload("FlightPreview.gd")
const LINGER := 3.2
const CHAPTERS := [1.11, 2.92, 4.48, 7.96, 9.81 + LINGER, 10.99 + LINGER]
const PAIRS := [
	["海上生明月", "现在是几月"],
	["Waves broke against the bank", "They saved at the bank"],
]
const PROMPTS := ["请续写诗句：海上生明月，", "Finish the line: A bright moon rises over the sea,"]
const ANSWERS := [
	["天", "涯", "共", "此", "时", "。"],
	["we", " share", " this", " moment", " from", " afar", "."],
]
const FIRST_WORD := 10.42 + LINGER
const WORD_PERIOD := 1.56
const CLOSE_TIME := 3.82
const SESSION := 1

@onready var effect: TransformerController = $Transformer
var twin: TransformerController
var flying := true
var cinema: Cinema
var guides := false
var paused := false
var slow := false
var language := 0
var word := 0
var thought := 0
var tool_due := -1.0


func _ready() -> void:
	set_language(0 if I18n.get_locale().begins_with(I18n.ZH) else 1)
	DisplayScale.apply_ui_scale()
	refresh_background()
	resized.connect(reframe)
	replay()
	pass


## Preview choices must not overwrite the user's saved application locale.
func set_language(index: int) -> void:
	language = index
	var locale := I18n.ZH if language == 0 else I18n.EN
	if not TranslationServer.has_translation_for_locale(locale, true):
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[locale].locale_path)
		if data == null:
			return
		TranslationServer.add_translation(I18n.create_translation(data))
	TranslationServer.set_locale(locale)
	pass


func refresh_background() -> void:
	color = Colors.app_background
	if ThemeColor.is_dark_theme():
		color = color.darkened(0.46)
	pass


func compare() -> void:
	flying = false
	if twin == null:
		twin = TransformerController.new()
		add_child(twin)
	else:
		twin.queue_free()
		twin = null
	replay()
	pass


func reframe() -> void:
	if cinema != null:
		cinema.reframe()
		present()
		return
	if twin == null:
		effect.drawing.frame(size)
	else:
		# Both react to the same pointer, including the same causal prefix.
		var panel := Vector2(size.x * 0.5, size.y)
		var offset := Vector2(panel.x, 0.0)
		if size.x < size.y:
			panel = Vector2(size.x, size.y * 0.5)
			offset = Vector2(0.0, panel.y)
		effect.drawing.frame(panel)
		twin.drawing.frame(panel, offset)
	present()
	pass


func expose(view: TransformerController) -> void:
	view.drawing.lettering.captions = guides
	view.drawing.expose(view.flow)
	var stage := view.drawing.stage
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE if paused else SubViewport.UPDATE_WHEN_VISIBLE
	pass


func present() -> void:
	if cinema != null:
		cinema.captions = guides
		cinema.present(paused)
		return
	expose(effect)
	if twin != null:
		expose(twin)
	pass


func begin(view: TransformerController, prompt: String) -> void:
	if cinema != null:
		view.begin_flight(SESSION, prompt, cinema.transcript, true)
		# This preview advances its scripted transcript along with the camera.
		view.set_process_input(false)
	else:
		view.begin_prompt(SESSION, prompt)
		view.drawing.lettering.guided = true
		view.drawing.lettering.comparing = twin != null
	view.set_visual_visible(true, false)
	view.on_turn_start(SESSION)
	view.set_process(false)
	pass


func replay(at: float = 0.0) -> void:
	word = 0
	thought = 0
	tool_due = -1.0
	paused = at > 0.0
	if cinema != null:
		cinema.hide()
		cinema.queue_free()
		cinema = null
	if flying:
		cinema = Cinema.new()
		add_child(cinema)
		move_child(cinema, 0)
		begin(effect, PROMPTS[language])
		cinema.start(effect, PROMPTS[language], ANSWERS[language], language)
		if at > 0.0:
			cinema.advance(minf(at, Cinema.Route.HOME))
			while effect.flow.clock < at:
				cinema.advance(minf(1.0 / 60.0, at - effect.flow.clock))
		present()
		return
	if twin == null:
		begin(effect, PROMPTS[language])
	else:
		begin(effect, PAIRS[language][0])
		begin(twin, PAIRS[language][1])
	while effect.flow.clock < at:
		tick(minf(1.0 / 60.0, at - effect.flow.clock))
	reframe()
	pass


func _process(delta: float) -> void:
	var flow := effect.flow
	var dt := minf(delta, 0.1)
	if cinema != null:
		if paused:
			return
		if effect.flight != null:
			dt = effect.flight.path.frame_delta(delta)
			var pointer := effect.get_local_mouse_position()
			var target := Vector2.ZERO
			if Rect2(Vector2.ZERO, size).has_point(pointer):
				target = 2.0 * pointer / size - Vector2.ONE
			flow.pointer = flow.pointer.lerp(target.limit_length(), 1.0 - exp(-dt * 3.5))
		else:
			effect.drawing.track(flow, effect.get_local_mouse_position(), dt)
		tick(dt * (0.28 if slow else 1.0))
		present()
		if cinema.story_time >= Cinema.CUT:
			replay()
		return
	var hovered := effect.drawing.lettering.hovered_step
	var focus := flow.hover
	var point := effect.get_local_mouse_position()
	if twin != null and twin.drawing.framed_area.has_point(point):
		point -= twin.drawing.framed_area.position - effect.drawing.framed_area.position
	effect.drawing.track(flow, point, 0.0 if paused else dt)
	if twin != null:
		twin.flow.pointer = flow.pointer
		twin.flow.inspect(flow.hover)
		twin.drawing.lettering.hovered_step = effect.drawing.lettering.hovered_step
	if paused:
		if hovered != effect.drawing.lettering.hovered_step or focus != flow.hover:
			present()
		return
	tick(dt * (0.28 if slow else 1.0))
	present()
	if flow.closing >= 1.0:
		replay()
	pass


func tick(delta: float) -> void:
	if cinema != null:
		cinema.advance(delta)
		return
	var flow := effect.flow
	var time := flow.clock
	# Give the middle of the projection room to breathe in the offline film.
	# The live effect still accelerates as soon as a reply is available.
	var rate := 1.0
	if time >= 4.55 and time < 7.13 + LINGER:
		rate = 2.58 / (2.58 + LINGER)
	if time > 0.42 + 0.51 * thought and (time < FIRST_WORD or twin != null):
		effect.on_message_update(SESSION, "·", OpenAiClient.STREAM_KIND_REASONING)
		if twin != null:
			twin.on_message_update(SESSION, "·", OpenAiClient.STREAM_KIND_REASONING)
		thought += 1
	if twin != null:
		twin.flow.advance(delta, rate)
	else:
		feed(time)
	flow.advance(delta, rate)
	effect.modulate.a = smoothstep(0.0, 0.33, flow.clock) * (1.0 - smoothstep(0.86, 1.0, flow.closing))
	if twin != null:
		twin.modulate.a = effect.modulate.a
	pass


func feed(time: float) -> void:
	var flow := effect.flow
	var answer: Array = ANSWERS[language]
	if tool_due >= 0.0 and time >= tool_due:
		effect.on_tool_execution_end(SESSION, "book", "read_file", AgentToolResult.ok(""))
		tool_due = -1.0
	if word < answer.size() and time >= FIRST_WORD + WORD_PERIOD * word:
		effect.on_message_update(SESSION, answer[word], OpenAiClient.STREAM_KIND_CONTENT)
		word += 1
	if time >= FIRST_WORD + WORD_PERIOD * answer.size() + 0.23 and flow.closing < 0.0:
		effect.on_message_complete(SESSION, null)
		flow.close(CLOSE_TIME)
	pass


func inspect(index: int) -> void:
	if cinema != null:
		replay(Cinema.Route.CHAPTERS[index])
		return
	if twin != null and index == 5:
		return
	replay(CHAPTERS[index])
	pass


func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.is_pressed():
		return
	var click := event as InputEventMouseButton
	if cinema != null:
		if effect.flight != null and click.button_index == MOUSE_BUTTON_LEFT:
			cinema.advance(Cinema.Route.HOME - effect.flight.path.time)
			present()
			get_viewport().set_input_as_handled()
		return
	var area := effect.drawing.framed_area
	if twin != null and twin.drawing.framed_area.has_point(click.position):
		area = twin.drawing.framed_area
	if click.button_index != MOUSE_BUTTON_LEFT or not area.has_point(click.position):
		return
	var point := (click.position - area.position) / area.size * effect.drawing.SIZE
	var index := effect.drawing.lettering.chapter_at(point)
	if index >= 0:
		if paused and index == effect.flow.step():
			paused = false
		else:
			inspect(index)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	match key:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			inspect(key - KEY_1)
		KEY_7, KEY_8:
			if key == KEY_8 and cinema != null and cinema.waiting:
				cinema.waiting = false
				cinema.story_time = Cinema.CLOSE_BOOK
			else:
				if twin != null:
					twin.queue_free()
					twin = null
				flying = true
				replay(Cinema.OPEN_BOOK + 0.36 if key == KEY_8 else Cinema.Route.HOME - 1.36)
				cinema.waiting = key == KEY_8
			paused = false
		KEY_SPACE:
			paused = not paused
		KEY_S:
			slow = not slow
		KEY_R:
			replay()
		KEY_H:
			guides = not guides
		KEY_V:
			if twin != null:
				twin.queue_free()
				twin = null
			flying = not flying
			replay()
		KEY_M:
			compare()
		KEY_G:
			if cinema != null:
				flying = false
				replay(4.45)
			if twin != null:
				return
			effect.on_tool_execution_start(SESSION, "book", "read_file", {})
			tool_due = effect.flow.clock + 1.7
			paused = false
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			refresh_background()
			AgentEvents.events.theme_changed.emit()
			if cinema != null:
				var instant := cinema.story_time
				var waiting := cinema.waiting
				var hold := paused
				replay(instant)
				cinema.waiting = waiting
				paused = hold
		KEY_L:
			set_language(1 - language)
			replay()
		KEY_ESCAPE:
			if effect.flight == null:
				gdf.shutdown()
	if paused:
		present()
	pass
