class_name Shiba3D
extends VisualEffect

const Actor := preload("ShibaActor.gd")
const Accents := preload("ShibaAccents.gd")
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Director := preload("ShibaDirector.gd")
const DISPLAY_EDGE := 576
const SUPERSAMPLING := 2
const EXPRESSION_SECONDS := 1.5

var director := Director.new()
var motion := director.motion
var actor: Actor
var accents: Accents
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
		advance_animation(delta)
	pass


func advance_animation(delta: float) -> void:
	elapsed += delta
	var target := 1.0 if elapsed < expression_until else 0.0
	smug = move_toward(smug, target, 3.5 * delta)
	director.advance(delta, advance_patrol(delta))
	if actor != null:
		actor.pose(elapsed, smug, motion.frame)
		accents.advance(motion)
		shade.set_shader_parameter("airborne", clampf(motion.frame.lift/0.58, 0.0, 1.0))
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
	director.start()
	pass


func on_turn_start(_session_id: int) -> void:
	expression_until = 0.0
	director.activity(Action.THINK)
	pass


func on_turn_end(_session_id: int) -> void:
	director.activity(Action.SIT)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if not chunk.is_empty():
		director.activity(Action.THINK if stream_kind == OpenAiClient.STREAM_KIND_REASONING else Action.SPEAK)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	director.activity(Action.SIT)
	if director.jobs.is_empty():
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


func on_agent_end(_session_id: int, error_message: String) -> void:
	var message := error_message.strip_edges().to_lower()
	if not message.is_empty():
		expression_until = 0.0
	var seconds := director.finish(message)
	if is_inside_tree() and is_visible_in_tree() and is_processing():
		await get_tree().create_timer(seconds).timeout
	pass
