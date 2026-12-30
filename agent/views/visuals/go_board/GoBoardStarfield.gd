class_name GoBoardStarfield
extends Control

## Slow gold dust and jade sparks used behind [GoBoard]. Real 3D MultiMesh point sprites
## in a fully transparent SubViewport — sparse points only, never a full-surface wash.

const STAR_SHADER: Shader = preload("res://agent/views/visuals/go_board/GoBoardStar.gdshader")
const CYAN_COUNT := 2000
const MAGENTA_COUNT := 2000
const CYAN_SPREAD := 15.0
const MAGENTA_SPREAD := 20.0
const CYAN_POINT_SIZE := 0.036
const MAGENTA_POINT_SIZE := 0.025
const CAMERA_Z := 3.0
const CAMERA_FOV := 75.0
const CYAN_FOLLOW := 3.0
const MAGENTA_FOLLOW := 1.8
const CYAN_SPIN := 0.016
const MAGENTA_SPIN := 0.011
const MOUSE_TO_RAD := 0.00016
const BASE_CYAN := Color("ffcf75")
const BASE_MAGENTA := Color("79d9c9")


var container: SubViewportContainer
var viewport: SubViewport
var environment: Environment
var camera: Camera3D
var cyan_root: Node3D
var magenta_root: Node3D
var cyan_stars: MultiMeshInstance3D
var magenta_stars: MultiMeshInstance3D
var cyan_material: ShaderMaterial
var magenta_material: ShaderMaterial
var cyan_rotation := Vector3.ZERO
var magenta_rotation := Vector3.ZERO
var mouse_target := Vector2.ZERO
var elapsed: float = 0.0
var cyan: Color = BASE_CYAN
var magenta: Color = BASE_MAGENTA


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	show_behind_parent = true
	build_scene()
	sync_palette()
	visibility_changed.connect(on_visibility_changed)
	update_viewport_active()
	pass


func start_run() -> void:
	elapsed = 0.0
	cyan_rotation = Vector3.ZERO
	magenta_rotation = Vector3.ZERO
	mouse_target = Vector2.ZERO
	apply_layer_rotations()
	update_viewport_active()
	pass


func stop_run() -> void:
	update_viewport_active()
	pass


func on_visibility_changed() -> void:
	update_viewport_active()
	pass


func update_viewport_active() -> void:
	if viewport == null:
		return
	var active := is_visible_in_tree()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	# Disabled subviewports retain their render buffers until resized.
	container.stretch_shrink = 1 if active else 32
	pass


func build_scene() -> void:
	if container != null:
		return
	container = SubViewportContainer.new()
	container.name = "GoBoardStarfieldViewport"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)

	viewport = SubViewport.new()
	viewport.name = "GoBoardStarfieldScene"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	container.add_child(viewport)

	var world := WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	world.environment = environment
	viewport.add_child(world)

	camera = Camera3D.new()
	camera.fov = CAMERA_FOV
	camera.near = 0.1
	camera.far = 100.0
	camera.position = Vector3(0.0, 0.0, CAMERA_Z)
	viewport.add_child(camera)

	cyan_root = Node3D.new()
	cyan_root.name = "CyanCloud"
	viewport.add_child(cyan_root)
	magenta_root = Node3D.new()
	magenta_root.name = "MagentaCloud"
	viewport.add_child(magenta_root)

	cyan_material = make_star_material(BASE_CYAN, 0.8)
	magenta_material = make_star_material(BASE_MAGENTA, 0.5)
	cyan_stars = build_star_layer(cyan_root, "CyanStars", CYAN_COUNT, CYAN_SPREAD, CYAN_POINT_SIZE, cyan_material)
	magenta_stars = build_star_layer(magenta_root, "MagentaStars", MAGENTA_COUNT, MAGENTA_SPREAD, MAGENTA_POINT_SIZE, magenta_material)
	pass


func make_star_material(color: Color, alpha: float) -> ShaderMaterial:
	var base_material := ShaderMaterial.new()
	base_material.shader = STAR_SHADER
	base_material.render_priority = 1
	base_material.set_shader_parameter("star_color", Color(color, alpha))
	return base_material


func build_star_layer(parent: Node3D, layer_name: String, count: int, spread: float, point_size: float, base_material: ShaderMaterial) -> MultiMeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(point_size, point_size)

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = false
	multi.mesh = mesh
	multi.instance_count = count
	for index in range(count):
		var base_scale := randf_range(0.65, 1.35)
		multi.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * base_scale), random_particle(spread)))

	var instance := MultiMeshInstance3D.new()
	instance.name = layer_name
	instance.multimesh = multi
	instance.material_override = base_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func random_particle(spread: float) -> Vector3:
	return Vector3((randf() - 0.5) * spread, (randf() - 0.5) * spread, (randf() - 0.5) * spread)


func _process(delta: float) -> void:
	if not visible or not is_visible_in_tree():
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	elapsed += safe_delta
	update_mouse_targets()
	cyan_rotation.x = lerpf(cyan_rotation.x, mouse_target.y, 1.0 - exp(-CYAN_FOLLOW * safe_delta))
	cyan_rotation.y = lerpf(cyan_rotation.y, mouse_target.x, 1.0 - exp(-CYAN_FOLLOW * safe_delta))
	magenta_rotation.x = lerpf(magenta_rotation.x, mouse_target.y, 1.0 - exp(-MAGENTA_FOLLOW * safe_delta))
	magenta_rotation.y = lerpf(magenta_rotation.y, mouse_target.x, 1.0 - exp(-MAGENTA_FOLLOW * safe_delta))
	apply_layer_rotations()
	pass


func update_mouse_targets() -> void:
	if size.x < 1.0 or size.y < 1.0:
		mouse_target = Vector2.ZERO
		return
	var center := size * 0.5
	var mouse := get_local_mouse_position() - center
	mouse_target = mouse * MOUSE_TO_RAD
	pass


func apply_layer_rotations() -> void:
	if cyan_root != null:
		cyan_root.rotation = Vector3(cyan_rotation.x, cyan_rotation.y, elapsed * CYAN_SPIN)
	if magenta_root != null:
		magenta_root.rotation = Vector3(magenta_rotation.x, magenta_rotation.y, elapsed * MAGENTA_SPIN)
	pass


func sync_palette() -> void:
	var dark := ThemeColor.is_dark_theme()
	# Sparse points only: [VisualColor.glow] keeps light-theme ink readable without a wash.
	var cyan_star := VisualColor.glow(BASE_CYAN, 0.65 if dark else 0.26)
	var magenta_star := VisualColor.glow(BASE_MAGENTA, 0.38 if dark else 0.20, 0.0, 1.05, 1.45, 0.5)
	cyan = Color(cyan_star.r, cyan_star.g, cyan_star.b)
	magenta = Color(magenta_star.r, magenta_star.g, magenta_star.b)
	if cyan_material != null:
		cyan_material.set_shader_parameter("star_color", cyan_star)
		cyan_material.set_shader_parameter("core_boost", 1.8 if dark else 1.2)
		cyan_material.set_shader_parameter("halo_strength", 0.38 if dark else 0.28)
	if magenta_material != null:
		magenta_material.set_shader_parameter("star_color", magenta_star)
		magenta_material.set_shader_parameter("core_boost", 1.7 if dark else 1.15)
		magenta_material.set_shader_parameter("halo_strength", 0.4 if dark else 0.3)
	if environment != null:
		# Glow on light chat blooms into a foggy wash; keep it dark-theme only.
		environment.glow_enabled = dark
		environment.glow_intensity = 0.55 if dark else 0.0
		environment.glow_strength = 0.85 if dark else 0.0
		environment.glow_bloom = 0.08 if dark else 0.0
		environment.glow_hdr_threshold = 0.6
	apply_point_scale(1.0 if dark else 0.78)
	pass


func apply_point_scale(base_scale: float) -> void:
	if cyan_stars != null and cyan_stars.multimesh != null and cyan_stars.multimesh.mesh is QuadMesh:
		(cyan_stars.multimesh.mesh as QuadMesh).size = Vector2.ONE * CYAN_POINT_SIZE * base_scale
	if magenta_stars != null and magenta_stars.multimesh != null and magenta_stars.multimesh.mesh is QuadMesh:
		(magenta_stars.multimesh.mesh as QuadMesh).size = Vector2.ONE * MAGENTA_POINT_SIZE * base_scale
	pass
