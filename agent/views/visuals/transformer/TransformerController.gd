class_name TransformerController
extends VisualEffect

## A single continuous projection for the shared overlay. Swapping the flow
## also retires any completion that the previous run was still playing.
const Flight := preload("flight/FlightWorld.gd")
const Flow := preload("TransformerFlow.gd")
const Drawing := preload("TransformerCanvas.gd")
static var complete_animation_on_agent_end := false

var flight: Flight
var flow: Flow
var drawing: Drawing
var transcript: VBoxContainer


func _ready() -> void:
	super._ready()
	set_process(false)
	set_process_input(false)
	AgentEvents.events.session_selected.connect(on_session_selected)
	pass


func reset_flow(session_id: int, prompt: String) -> void:
	remove_flight()
	transcript = null
	flow = Flow.new()
	flow.start(session_id, prompt)
	set_process(true)
	pass


func begin_prompt(session_id: int, prompt: String) -> void:
	reset_flow(session_id, prompt)
	open_drawing(projection_area())
	pass


func prepare_drawing() -> void:
	if drawing == null:
		drawing = Drawing.new()
		drawing.setup(self)
		AgentEvents.events.theme_changed.connect(drawing.sync_palette)
		AgentEvents.events.theme_color_changed.connect(drawing.sync_palette)
	pass


func warm_drawing() -> void:
	if not flight.can_warm_canvas():
		return
	prepare_drawing()
	drawing.warm_next()
	pass


func open_drawing(area: Rect2, source: Vector2 = Vector2.INF, protect: bool = true) -> void:
	prepare_drawing()
	drawing.sheet.show()
	drawing.lettering.guided = false
	drawing.lettering.comparing = false
	drawing.frame(area.size, area.position, protect)
	drawing.expose(flow)
	if flow.returned and protect:
		drawing.space.margin = composer_margin()
	drawing.place_source(source)
	pass


## Measure the actual free strip, including UI scale and the window clip.
## This stays outside the editor, the send button and the transcript.
func composer_margin() -> Rect2:
	var app := get_parent().owner as Agent
	if app == null or not app.is_node_ready() or not app.input_wrap.is_visible_in_tree():
		return Rect2()
	var local := get_global_transform_with_canvas().affine_inverse()
	var input := app.input_wrap
	var field := local * input.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, input.size)
	var panel := app.chat_area_panel
	var outer := local * panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, panel.size)
	var origin := Vector2(field.end.x, field.position.y)
	var room := Rect2(origin, (outer.end - origin).max(Vector2.ZERO))
	return room.intersection(Rect2(Vector2.ZERO, size))


func on_agent_start(session_id: int) -> void:
	var app := get_parent().owner as Agent
	var list: VBoxContainer
	if app != null and app.is_node_ready():
		# A background run must not put its text over another conversation.
		if not AgentSessionManager.is_active(session_id):
			resume_chat(0)
			return
		list = app.agent_chat_view.chat_list_cache.get_list(session_id)
	var prompt := ChatEntryCursor.latest_entry_text(session_id, 0, ChatEntry.KIND_USER)
	begin_flight(session_id, prompt, list, complete_animation_on_agent_end)
	pass


## The standalone preview uses the same camera as a live request, without
## creating a session, loading a model or writing the conversation to disk.
func begin_flight(session_id: int, prompt: String, messages: VBoxContainer = null, film: bool = false) -> void:
	reset_flow(session_id, Flow.Sequence.departure_window(prompt))
	if drawing != null:
		drawing.stop()
		drawing.sheet.hide()
	flight = Flight.new()
	add_child(flight)
	transcript = messages
	flight.anchors.bind(messages)
	flight.setup(flow, size, film)
	AgentEvents.events.theme_changed.connect(flight.sync_palette)
	AgentEvents.events.theme_color_changed.connect(flight.sync_palette)
	flight.render(flow)
	set_process_input(not film)
	pass


func remove_flight() -> void:
	set_process_input(false)
	if flight != null:
		flight.stop()
		flight.queue_free()
		flight = null
	pass


## Retire the perspective scene, keeping this run's clock, context, active
## tools and public deltas. Only a real session stop will close the drawing.
func return_to_chat(area: Rect2 = Rect2()) -> void:
	if flight == null:
		return
	if flight.path.winding_down:
		dismiss()
		return
	var landed := flight.path.time >= Flight.FlightPath.HOME
	var source := flight.hero * flight.target_size if landed else Vector2.INF
	var delivered := landed and not flight.path.result.is_empty()
	remove_flight()
	flow.return_to_chat(delivered)
	open_drawing(area if area.has_area() else projection_area(), source, not area.has_area())
	pass


## With simultaneous runs the overlay only sees one agent_start. Switching
## conversations resumes the field without replaying a camera move. Never
## project another conversation's text over a background-only run.
func resume_chat(session_id: int) -> void:
	var prompt := ""
	if session_id != 0:
		prompt = ChatEntryCursor.latest_entry_text(session_id, 0, ChatEntry.KIND_USER)
	reset_flow(session_id, Flow.Sequence.departure_window(prompt))
	var app := get_parent().owner as Agent
	if session_id != 0 and app != null and app.is_node_ready():
		transcript = app.agent_chat_view.chat_list_cache.get_list(session_id)
	flow.return_to_chat()
	open_drawing(projection_area())
	pass


func dismiss() -> void:
	transcript = null
	remove_flight()
	if drawing != null:
		drawing.stop()
		drawing.sheet.hide()
	set_process(false)
	flow = null
	pass


func on_session_selected(current: int, previous: int) -> void:
	if current == previous or flow == null or (flight != null and flight.path.film):
		return
	if not RuntimeManager.has_running_sessions():
		dismiss()
	elif RuntimeManager.is_running(current):
		resume_chat(current)
	elif flow.session != 0:
		resume_chat(0)
	pass


## Let a user get straight back to work. Dismiss the movie before processing
## a click on the page underneath. A key used for typing can still reach chat.
func _input(event: InputEvent) -> void:
	if flight == null or not flight.active or not is_visible_in_tree() or not event.is_pressed():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		var covered := flight.path.time > Flight.FlightPath.TAKEOFF and flight.path.time < Flight.FlightPath.HOME
		var cancel := event is InputEventKey and (event as InputEventKey).keycode == KEY_ESCAPE
		if cancel or (covered and not event is InputEventKey):
			get_viewport().set_input_as_handled()
		return_to_chat()
	pass


## The overlay fills the window, but the conversation lies between the
## sidebar and composer. Take one measurement when the projection opens.
func projection_area() -> Rect2:
	var area := Rect2(Vector2.ZERO, size)
	var app := get_parent().owner as Agent
	if app == null or not app.is_node_ready():
		return area
	var local := get_global_transform_with_canvas().affine_inverse()
	var panel := app.chat_area_panel
	var rect := local * panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, panel.size)
	if app.input_wrap.is_visible_in_tree():
		var top := local * app.input_wrap.get_global_transform_with_canvas().origin
		if top.y > rect.position.y:
			rect.end.y = minf(rect.end.y, top.y)
	var clipped := area.intersection(rect)
	if not clipped.has_area():
		return area
	# Let the prompt and first line of the reply keep some headroom.
	var headroom := minf(clipped.size.y * 0.114, 6.0 * Typography.body_large)
	return clipped.grow_side(SIDE_TOP, -headroom)


func _process(delta: float) -> void:
	if flow == null or not is_visible_in_tree():
		return
	var dt := minf(delta, 0.1)
	if flight != null:
		if not flight.active:
			return
		dt = flight.path.frame_delta(delta)
		var point := get_local_mouse_position()
		var aim := Vector2.ZERO
		if Rect2(Vector2.ZERO, flight.target_size).has_point(point):
			aim = 2.0 * point / flight.target_size - Vector2.ONE
		flow.pointer = flow.pointer.lerp(aim.limit_length(), 1.0 - exp(-dt * 3.5))
		flow.advance_signals(dt)
		flight.path.advance(dt)
		warm_drawing()
		flight.render(flow)
		if flight.path.time >= Flight.FlightPath.HOME and not flight.path.winding_down:
			return_to_chat()
		elif flight.path.time >= Flight.FlightPath.END:
			dismiss()
		return
	if flow.returned and flow.closing < 0.0:
		drawing.space.advance(self, drawing.framed_area, transcript, flow.decoding, dt)
	drawing.track(flow, get_local_mouse_position(), dt)
	flow.advance(dt)
	drawing.expose(flow)
	pass


func on_turn_start(session_id: int) -> void:
	if flow != null and flow.returned and session_id != flow.session and AgentSessionManager.is_active(session_id):
		resume_chat(session_id)
	if flow != null:
		flow.next_turn(session_id)
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if flow != null:
		flow.receive(session_id, chunk, stream_kind)
		if flight != null and flight.active and session_id == flow.session and stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
			flight.path.receive(chunk)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	if flow != null:
		flow.finished = 1.0
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if flow != null:
		flow.begin_tool(session_id, tool_call_id, tool_name if session_id == flow.session else "")
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if flow != null:
		flow.end_tool(session_id, tool_call_id, result != null and result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	if flow == null:
		return
	if session_id != flow.session:
		flow.detach(session_id)
	elif RuntimeManager.has_running_sessions():
		var current := AgentSessionManager.active_session_id
		resume_chat(current if RuntimeManager.is_running(current) else 0)
	else:
		dismiss()
	pass


## Only at the end of the run, send the last spark to the most recent
## visible output. Resolve it afresh because tools can add new bubbles.
func close_drawing(duration: float) -> void:
	if flow.returned and drawing != null:
		var target := Vector2.INF
		if is_instance_valid(transcript) and not flow.answer.is_empty():
			var anchors := Flight.ChatAnchors.new()
			anchors.bind(transcript)
			var piece := Flight.FlightPath.pick(flow.answer, true)
			var point := anchors.locate(self, piece, true, true)
			if point.z > 0.0:
				target = Vector2(point.x, point.y) * size
		drawing.place_source(target)
	flow.close(duration, not complete_animation_on_agent_end)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var ending := flow
	if ending == null:
		return
	if not error_message.is_empty():
		dismiss()
		return
	if flight != null:
		var camera := flight
		if is_visible_in_tree() and camera.active:
			camera.path.winding_down = true
			while flow == ending and flight == camera and camera.active and is_visible_in_tree() and is_processing():
				await get_tree().process_frame
		if flow == ending:
			remove_flight()
	elif is_visible_in_tree():
		var duration := 2.1 if complete_animation_on_agent_end else 0.86
		close_drawing(duration)
		while flow == ending and ending.closing < 1.0 and is_visible_in_tree() and is_processing():
			await get_tree().process_frame
	if flow == ending:
		transcript = null
		set_process(false)
		if drawing != null:
			drawing.stop()
		flow = null
	pass


func fade_out_seconds() -> float:
	return 0.26
