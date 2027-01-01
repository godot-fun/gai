class_name EndlessCorridor
extends VisualEffect

## A procession of arches over a reflecting pool. The camera travels through
## repeated bays in an isolated world. Only the final pass sees the live UI.
const Arcade := preload("Arcade.gd")
const MASONRY := preload("Masonry.gdshader")
const WATER := preload("EndlessCorridor.gdshader")
const BAYS := 13
const PIXEL_BUDGET := 2560.0 * 1440.0
const CRUISE := 0.52
const SIGNAL_SECONDS := 1.95

static var gallery_mesh: ArrayMesh
static var grain: ImageTexture

var hall: SubViewport
var camera: Camera3D
var masonry := ShaderMaterial.new()
var water := ShaderMaterial.new()
var surface: ColorRect
var calls: Dictionary[int, Dictionary] = {}
var aim := Vector2.ZERO
var pointer := Vector2.ZERO
var clock := 0.0
var travel := 0.0
var distance_along := 0.0
var speed := CRUISE
var thought := 0.0
var writing := 0.0
var lamps := 0.0
var wave := 1.0
var failed := false
var finishing := false
var stopping := false


func _ready() -> void:
	super._ready()
	hall = SubViewport.new()
	hall.name = "Gallery"
	hall.own_world_3d = true
	hall.gui_disable_input = true
	hall.transparent_bg = true
	hall.msaa_3d = Viewport.MSAA_4X
	hall.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(hall)
	camera = Camera3D.new()
	camera.far = Arcade.SPAN * BAYS
	hall.add_child(camera)
	masonry.shader = MASONRY
	water.shader = WATER
	build_gallery()
	surface = ColorRect.new()
	surface.name = "ReflectingPool"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.material = water
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	water.set_shader_parameter("gallery", hall.get_texture())
	masonry.set_shader_parameter("pier", Vector2(Arcade.WIDTH, Arcade.SPRING))
	water.set_shader_parameter("pool_width", Arcade.POOL)
	visibility_changed.connect(on_resized)
	on_theme_changed()
	on_resized()
	pass


func build_gallery() -> void:
	if gallery_mesh == null:
		gallery_mesh = Arcade.new().build()
	if grain == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.043
		noise.fractal_octaves = 4
		var image := noise.get_seamless_image(384, 384)
		image.generate_mipmaps()
		grain = ImageTexture.create_from_image(image)
	for material: ShaderMaterial in [masonry, water]:
		material.set_shader_parameter("grain", grain)
		material.set_shader_parameter("span", Arcade.SPAN)
		material.set_shader_parameter("lamp", Arcade.LAMP)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = gallery_mesh
	batch.instance_count = BAYS * 2
	for i in BAYS:
		var position_3d := Vector3.FORWARD * (Arcade.SPAN * i)
		batch.set_instance_transform(i * 2, Transform3D(Basis.IDENTITY, position_3d))
		batch.set_instance_transform(i * 2 + 1, Transform3D(Basis.FLIP_Y, position_3d))
	var arcade := MultiMeshInstance3D.new()
	arcade.multimesh = batch
	arcade.material_override = masonry
	arcade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(arcade)
	pass


func on_resized() -> void:
	if hall == null:
		return
	var live := is_visible_in_tree() and size.x >= 2.0 and size.y >= 2.0
	set_process(live)
	hall.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	if not live:
		hall.size = Vector2i(2, 2)
		return
	var extent := size * get_global_transform_with_canvas().get_scale().abs()
	var ratio := minf(1.0, sqrt(PIXEL_BUDGET / maxf(1.0, extent.x * extent.y)))
	hall.size = Vector2i((extent * ratio).round()).maxi(2)
	sync_view()
	pass


func on_theme_changed() -> void:
	water.set_shader_parameter("paper", Colors.app_background)
	for material: ShaderMaterial in [masonry, water]:
		material.set_shader_parameter("day", ThemeColor.is_light_theme())
	on_theme_color_changed()
	pass


func on_theme_color_changed() -> void:
	var color := VisualColor.neon_color(ThemeColor.accent_theme_color())
	for material: ShaderMaterial in [masonry, water]:
		material.set_shader_parameter("accent", color)
	pass


func fade_in_seconds() -> float:
	return 0.78


func fade_out_seconds() -> float:
	return 0.22 if stopping else 1.05


func on_agent_start(_session_id: int) -> void:
	calls.clear()
	finishing = false
	stopping = false
	if not visible:
		clock = 0.0
		travel = 0.65
		distance_along = travel
		speed = 1.28
		thought = 0.0
		writing = 0.0
		lamps = 0.0
		aim = Vector2.ZERO
		pointer = Vector2.ZERO
	signal_arches(false)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	calls.clear()
	finishing = true
	stopping = is_user_stop(error_message)
	if not stopping:
		signal_arches(StringUtils.is_not_blank(error_message))
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length(), 0.027, 0.08, 0.64)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		thought = combine_energy(thought, energy)
	else:
		writing = combine_energy(writing, energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	signal_arches(false)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not calls.has(session_id):
		calls[session_id] = {}
	calls[session_id][tool_call_id] = true
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if calls.has(session_id):
		calls[session_id].erase(tool_call_id)
		if calls[session_id].is_empty():
			calls.erase(session_id)
	signal_arches(result != null and result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	calls.erase(session_id)
	pass


func signal_arches(error: bool) -> void:
	wave = 0.0
	failed = error
	pass


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventMouseMotion:
		return
	var point := get_local_mouse_position()
	if Rect2(Vector2.ZERO, size).has_point(point):
		aim = (point / size - Vector2.ONE * 0.5) * 2.0
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		aim = Vector2.ZERO
	pass


func _process(delta: float) -> void:
	advance(minf(delta, 0.1))
	sync_view()
	pass


func advance(delta: float) -> void:
	clock += delta
	pointer = pointer.lerp(aim, 1.0 - exp(-delta * 2.4))
	lamps = lerpf(lamps, 0.0 if calls.is_empty() else 1.0, 1.0 - exp(-delta * 4.2))
	thought *= exp(-delta * 1.4)
	writing *= exp(-delta * 1.65)
	wave = minf(1.0, wave + delta / SIGNAL_SECONDS)
	var target := CRUISE + writing * 0.92 + thought * 0.28 + lamps * 0.4
	if finishing:
		target = 0.0
	speed = lerpf(speed, target, 1.0 - exp(-delta * 2.0))
	travel = fposmod(travel + speed * delta, Arcade.SPAN)
	distance_along = fposmod(distance_along + speed * delta, 100.0)
	pass


## A lens shift keeps the pillars vertical. The water shader reconstructs
## the same camera rays so that ripples stay on the pool as the eye moves.
func sync_view() -> void:
	var aspect := float(hall.size.x) / hall.size.y
	var focal := clampf(aspect * 0.68, 0.42, 0.85)
	var eye := Vector2(0.31 * sin(clock * 0.29) + pointer.x * 0.74, 1.64 + 0.075 * sin(clock * 0.53) - pointer.y * 0.23)
	var horizon := Vector2(0.525 + eye.x * 0.029, 0.61 - pointer.y * 0.036)
	camera.fov = rad_to_deg(2.0 * atan(0.5 / focal))
	camera.position = Vector3(eye.x, eye.y, -travel)
	water.set_shader_parameter("distance_along", distance_along)
	water.set_shader_parameter("lens", Vector4(eye.x, eye.y, focal, aspect))
	for material: ShaderMaterial in [masonry, water]:
		material.set_shader_parameter("horizon", horizon)
		material.set_shader_parameter("clock", clock)
		material.set_shader_parameter("travel", travel)
		material.set_shader_parameter("activity", Vector3(thought, writing, lamps))
		material.set_shader_parameter("signal_phase", wave)
		material.set_shader_parameter("fault", failed)
	pass
