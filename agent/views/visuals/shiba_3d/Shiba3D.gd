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
const DISPLAY_EDGE := 576
const SUPERSAMPLING := 2
const EXPRESSION_SECONDS := 1.5
const HOVER_SECONDS := 0.38

var director := Director.new()
var motion := director.motion
var actor: Actor
var accents: Accents
var letter: Letter
var bubble: Bubble
var shade: ShaderMaterial
var home_x := 0.0
var travel := 0.0
var patrol := 0.0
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
	var shadow := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.22, 3.08)
	shadow.mesh = plane
	shade = ShaderMaterial.new()
	shade.shader = preload("Shadow.gdshader")
	shadow.material_override = shade
	stage.add_child(shadow)
	stage.add_child(actor)
	letter = Letter.new()
	actor.rig.add_child(letter)
	accents = Accents.new(actor.rig)
	stage.add_child(accents)
	actor.rotation.y = Motion.VIEW_YAW
	set_process(false)
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if should_show:
		var inset := Margin.ma_4
		var edge := maxi(0, floori(minf(size.x, size.y)) - 2 * inset)
		if not preview:
			edge = mini(edge, DISPLAY_EDGE)
		screen.size = Vector2.ONE * edge
		bubble.size = screen.size
		screen.position = ((size - screen.size) * 0.5).round()
		if not preview:
			screen.position.x = size.x - edge - inset
		camera.h_offset = 0.0
		home_x = screen.position.x
		travel = minf(edge*0.55, home_x - inset)
		if travel < edge*0.25:
			travel = 0.0
		patrol = 0.0
		motion.patrol = patrol
		patrol_rate = 0.0
		screen.visible = edge >= 80
		# Draw the geometry at the requested resolution with the same supersampling as before.
		stage.size = Vector2i.ONE * clampi(edge * SUPERSAMPLING, 2, 1536)
		set_process(screen.visible)
	elif animated:
		fade_tween.tween_callback(set_process.bind(false))
	else:
		set_process(false)
	pass


func _process(delta: float) -> void:
	if is_visible_in_tree():
		observe_pointer(screen.get_local_mouse_position(), delta)
		advance_animation(delta)
	pass


## A dwell over the projected head asks for progress. Never consume
## the mouse event or interrupt the Agent's action to show it.
func observe_pointer(point: Vector2, delta: float) -> void:
	if not (director.running or (preview and actor.idle.automatic)) or screen.size.x <= 0.0:
		return
	# Use canvas coordinates to tell real pointer motion from the dog
	# simply patrolling underneath an unattended cursor.
	var cursor := point + screen.position
	if not last_cursor.is_finite():
		last_cursor = cursor
	elif cursor.distance_squared_to(last_cursor) >= 1.0:
		cursor_idle = 0.0
		last_cursor = cursor
	cursor_idle += delta
	var offset := (point/screen.size - face)/Vector2(0.26, 0.21)
	# The projected head moves as the dog wakes. Retain an established
	# hover across that lift without enlarging the initial hit area.
	var radius := 1.2 if hover > 0.0 else 1.0
	var near := cursor_idle < 2.4 and offset.length_squared() <= radius*radius and motion.neutral.attentive == 0.0
	var previous := hover
	hover = hover + delta if near else 0.0
	if director.running and previous < HOVER_SECONDS and hover >= HOVER_SECONDS:
		report_until = elapsed + 1.5
	motion.eye_attention = move_toward(motion.eye_attention, 1.0 if near else 0.0, 12.0*delta)
	motion.attention = move_toward(motion.attention, smoothstep(0.08, HOVER_SECONDS, hover), 4.0*delta)
	if near:
		motion.pointer = motion.pointer.lerp(offset.limit_length(), 1.0 - exp(-36.0*delta))
	motion.neck_pointer = motion.neck_pointer.lerp(motion.pointer, 1.0 - exp(-9.0*delta))
	pass


func advance_animation(delta: float) -> void:
	elapsed += delta
	var target := 1.0 if elapsed < expression_until else 0.0
	smug = move_toward(smug, target, 3.5 * delta)
	director.advance(delta, advance_patrol(delta))
	if actor != null:
		actor.idle.advance(delta, motion, smug)
		actor.pose(elapsed, smug, motion.frame, delta)
		letter.present(motion, actor.head.transform)
		face = camera.unproject_position(actor.head.global_position)/Vector2(stage.size)
		bubble.present(director, elapsed, face, elapsed < report_until)
		accents.advance(motion, actor.head, camera)
		shade.set_shader_parameter("airborne", clampf(motion.frame.lift/Motion.JUMP_HEIGHT, 0.0, 1.0))
	pass


## Patrol distance is in canvas pixels. Share the same path in camera
## units with the leg solver, including the remainder of a braking step.
func advance_patrol(delta: float) -> float:
	motion.travel = 0.0
	motion.coast = 0.0
	var requested := 0.0
	if motion.action in [Action.WALK, Action.RUN]:
		requested = Motion.RUN_RATE if motion.action == Action.RUN else Motion.WALK_RATE
	if travel <= 0.0 or screen == null or (requested == 0.0 and patrol_rate == 0.0):
		return -Motion.SIDE_YAW
	var previous := patrol_rate
	patrol_rate = move_toward(patrol_rate, requested, Motion.PATROL_ACCEL*delta)
	patrol = fposmod(patrol + delta*0.5*(previous + patrol_rate), TAU)
	motion.patrol = patrol
	motion.travel = travel*camera.size/screen.size.x
	if requested == 0.0:
		var remaining := patrol_rate*patrol_rate/(2.0*Motion.PATROL_ACCEL)
		motion.coast = 0.5*motion.travel*(cos(patrol + remaining) - cos(patrol))
	# Keep the canvas rect integral. Restore the subpixel part in the
	# orthographic projection before supersampling the surface.
	var origin := Vector2(home_x - travel*(0.5 - 0.5*cos(patrol)), screen.position.y)
	screen.position = origin.round()
	camera.h_offset = (screen.position.x - origin.x)*camera.size/screen.size.x
	return Motion.route_heading(patrol)


## Let the reaction settle even if no subsequent turn arrives.
func play_expression() -> void:
	expression_until = elapsed + EXPRESSION_SECONDS
	pass


func on_agent_start(_session_id: int) -> void:
	expression_until = 0.0
	smug = 0.0
	hover = 0.0
	report_until = 0.0
	last_cursor = Vector2.INF
	cursor_idle = INF
	motion.attention = 0.0
	motion.eye_attention = 0.0
	motion.pointer = Vector2.ZERO
	motion.neck_pointer = Vector2.ZERO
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
	var seconds := director.finish(message, session_id)
	if is_inside_tree() and is_visible_in_tree() and is_processing():
		await get_tree().create_timer(seconds).timeout
	pass
