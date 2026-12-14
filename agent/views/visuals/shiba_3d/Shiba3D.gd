class_name Shiba3D
extends VisualEffect

const Actor := preload("ShibaActor.gd")
const Idle := Actor.Idle
const Accents := preload("ShibaAccents.gd")
const Letter := preload("ShibaLetter.gd")
const Bubble := preload("ShibaBubble.gd")
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Director := preload("ShibaDirector.gd")
const Companion := preload("ShibaCompanion.gd")
const DISPLAY_EDGE := 576
const SUPERSAMPLING := 2
const EXPRESSION_SECONDS := 1.5
const HOVER_SECONDS := 0.38
const LOOK_AWAY_SECONDS := 2.4

var director := Director.new()
var motion := director.motion
var companion := Companion.new()
var actor: Actor
var accents: Accents
var letter: Letter
var bubble: Bubble
var display_edge := 0
var patrol_size := Vector2i.ZERO
var travel := 0.0
var patrol_rate := 0.0
var camera: Camera3D
var stage: SubViewport
var screen: TextureRect
var preview := false
var elapsed := 0.0
var smug := 0.0
var expression_until := 0.0
var face := Vector2(0.45, 0.42)
var hover := 0.0
var report_until := 0.0
var last_cursor := Vector2.INF
var cursor_idle := INF
var nearby := false
var app_active := true
var dwell_origin := Vector2.INF
var dwell_time := 0.0


func _ready() -> void:
	super._ready()
	actor = Actor.new()
	stage = SubViewport.new()
	screen = TextureRect.new()
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture = stage.get_texture()
	var sticker := ShaderMaterial.new()
	sticker.shader = preload("Sticker.gdshader")
	screen.material = sticker
	add_child(screen)
	bubble = Bubble.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bubble)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.74
	stage.add_child(camera)
	camera.position = Vector3(0, 2.6, 8)
	camera.look_at(Vector3(0, 1.36, 0))
	stage.add_child(actor)
	letter = Letter.new()
	actor.rig.add_child(letter)
	accents = Accents.new(actor.rig)
	stage.add_child(accents)
	actor.rotation.y = Motion.VIEW_YAW
	set_process(false)
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	# A queued run can interrupt the previous farewell while still on screen.
	var continuing := visible and director.running
	super.set_visual_visible(should_show, animated)
	reset_pointer()
	if should_show:
		display_edge = maxi(0, floori(minf(size.x, size.y)) - 2 * Margin.ma_4)
		if not preview:
			display_edge = mini(display_edge, DISPLAY_EDGE)
		fit_patrol(not continuing)
		stage.size = Vector2i.ONE * clampi(display_edge * SUPERSAMPLING, 2, 1536)
		set_process(screen.visible)
	elif animated:
		fade_tween.tween_callback(set_process.bind(false))
	else:
		set_process(false)
	pass


func _process(delta: float) -> void:
	if is_visible_in_tree():
		# Let selecting text, dragging a file and orbiting in the preview
		# pass without accidentally petting the dog.
		var available := app_active and Input.get_mouse_button_mask() == 0 and not get_viewport().gui_is_dragging()
		observe_pointer(screen.get_local_mouse_position() if available else Vector2.INF, delta)
		advance_animation(delta)
	pass


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		app_active = what == NOTIFICATION_APPLICATION_FOCUS_IN
	if what in [NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		last_cursor = Vector2.INF
		cursor_idle = INF
		nearby = false
		companion.clear_trace()
	pass


func reset_pointer(settle: bool = false) -> void:
	hover = 0.0
	dwell_time = 0.0
	dwell_origin = Vector2.INF
	report_until = 0.0
	last_cursor = Vector2.INF
	cursor_idle = INF
	nearby = false
	motion.interacting = false
	motion.attention = 0.0
	motion.eye_attention = 0.0
	motion.pointer = Vector2.ZERO
	motion.neck_pointer = Vector2.ZERO
	if settle:
		companion.warmth = 0.0
		companion.withdrawing = true
		companion.clear_trace()
	else:
		companion = Companion.new()
	pass


## Sample the pointer without consuming the chat's mouse events. The
## gesture recognizer works in fractions of the displayed square.
func observe_pointer(point: Vector2, delta: float) -> void:
	var rehearsing := preview and actor.idle.automatic and director.ending == Action.SIT
	if not (director.running or rehearsing) or not screen.visible or screen.size.x <= 0.0:
		return
	# Use canvas coordinates to tell real pointer motion from the dog
	# simply patrolling underneath an unattended cursor.
	var cursor := point + screen.position
	var shift := Vector2.ZERO
	if not cursor.is_finite() or not last_cursor.is_finite():
		last_cursor = cursor
		cursor_idle = INF
	elif cursor.distance_squared_to(last_cursor) >= 1.0:
		cursor_idle = 0.0
		shift = (cursor-last_cursor)/screen.size.x
		last_cursor = cursor
	cursor_idle += delta
	var uv := point/screen.size.x
	var offset := (uv - face)/Vector2(0.26, 0.21)
	var near := follow_pointer(offset, delta)
	if cursor_idle < LOOK_AWAY_SECONDS:
		if cursor_idle >= HOVER_SECONDS:
			companion.end_stroke()
		companion.observe(delta, uv, shift, uv-face if near else Vector2.INF, actor, camera, motion)
	else:
		companion.clear_trace()
	if director.running:
		update_progress_hover(near, offset, not shift.is_zero_approx(), delta)
	pass


func follow_pointer(offset: Vector2, delta: float) -> bool:
	# The projected head moves as the dog wakes. Retain an established
	# hover across that lift without enlarging the initial hit area.
	var radius := 1.2 if hover > 0.0 else 1.0
	# A still hand loses the dog's gaze, but it hasn't actually left.
	nearby = offset.length_squared() <= radius*radius
	var near := cursor_idle < LOOK_AWAY_SECONDS and nearby and motion.neutral.attentive == 0.0
	hover = hover + delta if near else 0.0
	# A passing pointer can catch the eyes before the head turns.
	var approaching := cursor_idle < 0.32 and motion.action in [Action.SIT, Action.THINK] and motion.neutral.attentive == 0.0
	var glance := 0.66*(1.0-smoothstep(1.0, 1.68, offset.length())) if approaching else 0.0
	motion.eye_attention = move_toward(motion.eye_attention, 1.0 if near else glance, 12.0*delta)
	var waking := motion.action == Action.SLEEP and motion.interacting
	var focus := 1.0 if waking else smoothstep(0.08, HOVER_SECONDS, hover)
	motion.attention = move_toward(motion.attention, focus, 4.0*delta)
	if near or glance > 0.0:
		motion.pointer = motion.pointer.lerp(offset.limit_length(), 1.0 - exp(-36.0*delta))
	motion.neck_pointer = motion.neck_pointer.lerp(motion.pointer, 1.0 - exp(-9.0*delta))
	return near


## A deliberate rub should not open the progress bubble halfway through.
## Measure stillness relative to the head so a moving dog can be followed.
func update_progress_hover(near: bool, offset: Vector2, moved: bool, delta: float) -> void:
	if companion.reply != Companion.Reply.NONE:
		report_until = 0.0
		dwell_time = HOVER_SECONDS
		dwell_origin = offset
		return
	if not near or (moved and offset.distance_to(dwell_origin) > 0.105):
		dwell_origin = offset
		dwell_time = 0.0
	if near and dwell_time < HOVER_SECONDS:
		dwell_time += delta
		if dwell_time >= HOVER_SECONDS:
			report_until = elapsed + 1.5
	pass


func advance_animation(delta: float) -> void:
	elapsed += delta
	companion.advance(delta, motion, nearby)
	motion.interacting = companion.reply != Companion.Reply.NONE and not companion.withdrawing
	if motion.interacting:
		expression_until = 0.0
	var target := 1.0 if elapsed < expression_until else 0.0
	smug = move_toward(smug, target, 3.5 * delta)
	director.advance(delta, advance_patrol(delta))
	if actor != null:
		actor.idle.advance(delta, motion, smug)
		actor.pose(elapsed, smug, companion.compose(motion), delta)
		letter.present(motion, actor.head.transform)
		face = camera.unproject_position(actor.head.global_position)/Vector2(stage.size)
		bubble.present(director, elapsed, face, elapsed < report_until)
		accents.advance(motion, actor.head, camera, companion)
	pass


## Keep the 3D render target fixed for the run. The horizontal limits
## follow the available canvas, with room for the whole sticker at each end.
func fit_patrol(reset: bool) -> void:
	patrol_size = Vector2i(size)
	var available := (patrol_size - Vector2i.ONE*(2*Margin.ma_4)).maxi(0)
	var edge := mini(display_edge, mini(available.x, available.y))
	screen.visible = edge >= 80
	screen.size = Vector2.ONE*edge
	bubble.size = screen.size
	screen.position.y = roundf((size.y - edge)*0.5)
	travel = available.x - edge
	var previous := motion.half_route()
	motion.travel = travel*camera.size/maxi(edge, 1)
	if reset:
		motion.patrol = 0.5*motion.half_route() if preview else 0.0
		motion.start_patrol = motion.patrol
	else:
		var ratio := motion.half_route()/previous
		motion.patrol *= ratio
		motion.start_patrol *= ratio
	if reset or travel <= 0.0:
		patrol_rate = 0.0
	place_on_route(motion.route(motion.patrol).x)
	pass


## Keep the canvas rect integral. Restore the subpixel part in the
## orthographic projection before supersampling the surface.
func place_on_route(offset: float) -> void:
	var pixels := screen.size.x/camera.size
	var x := Margin.ma_4 + clampf(travel + offset*pixels, 0.0, travel)
	screen.position.x = roundf(x)
	camera.h_offset = (screen.position.x - x)/pixels if pixels > 0.0 else 0.0
	pass


func advance_patrol(delta: float) -> float:
	motion.coast = 0.0
	if screen == null:
		return -Motion.SIDE_YAW
	if Vector2i(size) != patrol_size:
		fit_patrol(false)
	var requested := 0.0
	if motion.action in [Action.WALK, Action.RUN]:
		requested = Motion.RUN_RATE if motion.action == Action.RUN else Motion.WALK_RATE
	if travel <= 0.0:
		motion.travel = 0.0
		return -Motion.SIDE_YAW
	if requested == 0.0 and patrol_rate == 0.0:
		return -Motion.SIDE_YAW
	var previous := patrol_rate
	patrol_rate = move_toward(patrol_rate, requested, Motion.PATROL_ACCEL*delta)
	# Only the accelerating part of this frame uses the average speed.
	var ramp := absf(patrol_rate - previous)/Motion.PATROL_ACCEL
	var step := delta*patrol_rate + 0.5*ramp*(previous - patrol_rate)
	motion.patrol = fposmod(motion.patrol + step, 2.0*motion.half_route())
	var point := motion.route(motion.patrol)
	if requested == 0.0:
		var remaining := patrol_rate*patrol_rate/(2.0*Motion.PATROL_ACCEL)
		motion.coast = motion.route(motion.patrol + remaining).x - point.x
	place_on_route(point.x)
	return point.y


## Let the reaction settle even if no subsequent turn arrives.
func play_expression() -> void:
	expression_until = elapsed + EXPRESSION_SECONDS
	pass


func on_agent_start(_session_id: int) -> void:
	expression_until = 0.0
	smug = 0.0
	reset_pointer()
	director.start()
	pass


func on_session_queue_changed(session_id: int) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session != null:
		director.queue_changed(session_id, session.pending_messages.size())
	pass


func on_turn_start(session_id: int) -> void:
	expression_until = 0.0
	if not director.pending.has(session_id) and RuntimeManager.is_running(session_id):
		on_session_queue_changed(session_id)
	director.turn_start()
	pass


func on_turn_end(_session_id: int) -> void:
	director.activity(Action.SIT)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	director.message(chunk, stream_kind == OpenAiClient.STREAM_KIND_REASONING)
	pass


func on_chat_entry_add(session_id: int, entry: ChatEntry) -> void:
	if director.running and entry.kind == ChatEntry.KIND_GIT_DIFF:
		# GitDiffManager emits one line per file. Keep just the count.
		director.diffs[session_id] = entry.body.split(FileUtils.NEWLINE_LF, false).size()
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	director.activity(Action.SIT)
	if director.jobs.is_empty() and director.response_left <= 0.0:
		play_expression()
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	expression_until = 0.0
	director.begin_tool(session_id, tool_call_id, tool_name)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	director.end_tool(session_id, tool_call_id, result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	director.detach(session_id)
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	var message := error_message.strip_edges().to_lower()
	# A final message can complete on the same frame as the celebration.
	expression_until = 0.0
	reset_pointer(true)
	var seconds := director.finish(message, session_id)
	if is_inside_tree() and is_visible_in_tree() and is_processing():
		await get_tree().create_timer(seconds).timeout
	pass
