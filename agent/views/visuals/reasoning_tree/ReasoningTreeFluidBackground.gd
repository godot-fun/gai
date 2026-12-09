class_name ReasoningTreeFluidBackground
extends VisualEffect

## GPU fluid particles. One HDR texel stores each particle's position and velocity; a second,
## screen-space texture supplies a density gradient so particles separate without CPU neighbors.

const AGENT_SHADER: Shader = preload("res://agent/views/visuals/reasoning_tree/ReasoningTreeFluidAgent.gdshader")
const DENSITY_SHADER: Shader = preload("res://agent/views/visuals/reasoning_tree/ReasoningTreeFluidDensity.gdshader")
const DEPOSIT_SHADER: Shader = preload("res://agent/views/visuals/reasoning_tree/ReasoningTreeFluidDeposit.gdshader")
const PARTICLE_SHADER: Shader = preload("res://agent/views/visuals/reasoning_tree/ReasoningTreeFluidParticles.gdshader")
const PARTICLE_INK_SHADER: Shader = preload("res://agent/views/visuals/reasoning_tree/ReasoningTreeFluidParticlesInk.gdshader")
const PARTICLE_COUNT := 3500
const AGENT_SIDE := 64
const AGENT_PASS_KINDS: PackedInt32Array = [0, 1]
const DENSITY_PASS_KINDS: PackedInt32Array = [0, 1]
const DENSITY_DOWNSCALE := 4.0
const RESET_FRAMES := 2
const STREAM_TURBULENCE_GAIN := 0.02
const TURBULENCE_DECAY_PER_SECOND := 0.7
const END_SETTLE_MSEC := 500

var density_chain: SimulationChain
var agent_chain: SimulationChain
var deposit_mesh: MeshInstance2D
var particle_instances: MultiMeshInstance2D
var particle_material: ShaderMaterial
var reset_frames: int = 0
var burst_frames: int = 0
var pending_burst := Vector4.ZERO
var field_time: float = 0.0
var turbulence: float = 0.0
var touch_position := Vector2.ZERO
var touch_active: bool = false


func _ready() -> void:
	super._ready()
	create_simulation()
	create_particle_renderer()
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(on_viewport_size_changed)
	AgentEvents.events.theme_changed.connect(sync_palette)
	AgentEvents.events.theme_color_changed.connect(sync_palette)
	sync_palette()
	pass


func create_simulation() -> void:
	density_chain = SimulationChain.new()
	density_chain.name = "DensityChain"
	add_child(density_chain)
	density_chain.setup(DENSITY_SHADER, DENSITY_PASS_KINDS, density_field_size())
	agent_chain = SimulationChain.new()
	agent_chain.name = "AgentChain"
	agent_chain.setup(AGENT_SHADER, AGENT_PASS_KINDS, Vector2i(AGENT_SIDE, AGENT_SIDE))
	density_chain.viewports[0].add_child(agent_chain)
	agent_chain.set_param("density_tex", density_chain.get_texture())
	deposit_mesh = MeshInstance2D.new()
	deposit_mesh.name = "DensityDeposit"
	deposit_mesh.mesh = build_point_mesh(AGENT_SIDE)
	var deposit_material := ShaderMaterial.new()
	deposit_material.shader = DEPOSIT_SHADER
	deposit_material.set_shader_parameter("agent_tex", agent_chain.get_texture())
	deposit_mesh.material = deposit_material
	density_chain.viewports[0].add_child(deposit_mesh)
	sync_simulation_size()
	pass


func create_particle_renderer() -> void:
	var particle_mesh := QuadMesh.new()
	particle_mesh.size = Vector2(7.0, 7.0)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.mesh = particle_mesh
	multimesh.instance_count = PARTICLE_COUNT
	for index in range(PARTICLE_COUNT):
		multimesh.set_instance_transform_2d(index, Transform2D.IDENTITY)
	multimesh.custom_aabb = AABB(Vector3(-100.0, -100.0, -1.0), Vector3(10100.0, 10100.0, 2.0))
	particle_instances = MultiMeshInstance2D.new()
	particle_instances.name = "ParticleInstances"
	particle_instances.multimesh = multimesh
	particle_material = ShaderMaterial.new()
	particle_material.shader = PARTICLE_SHADER
	particle_material.set_shader_parameter("agent_tex", agent_chain.get_texture())
	particle_instances.material = particle_material
	add_child(particle_instances)
	pass


func on_agent_start(_session_id: int) -> void:
	field_time = 0.0
	turbulence = 0.0
	touch_active = false
	reset_frames = RESET_FRAMES
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	touch_active = false
	if is_inside_tree():
		await get_tree().create_timer(END_SETTLE_MSEC / 1000.0).timeout
	pass


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touch_position = screen_to_local(event.position)
		touch_active = event.pressed
	elif event is InputEventScreenDrag:
		touch_position = screen_to_local(event.position)
		touch_active = true
	pass


func screen_to_local(screen_position: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if not chunk.is_empty():
		turbulence = minf(turbulence + float(chunk.length()) * STREAM_TURBULENCE_GAIN, 1.0)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	set_burst(SimulationEffect.tool_anchor(tool_name), 0.55)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	set_burst(SimulationEffect.tool_anchor(tool_name), 1.0 if result.is_error else 0.7)
	pass


func set_burst(pos: Vector2, strength: float) -> void:
	pending_burst = Vector4(pos.x, pos.y, strength, 1.0)
	burst_frames = 2
	pass


func _process(delta: float) -> void:
	if density_chain == null or agent_chain == null:
		return
	var active := is_visible_in_tree()
	density_chain.set_running(active)
	agent_chain.set_running(active)
	if not active:
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	field_time += safe_delta
	turbulence = move_toward(turbulence, 0.0, TURBULENCE_DECAY_PER_SECOND * safe_delta)
	var viewport := view_size()
	var pointer := touch_position if touch_active else get_local_mouse_position()
	var top := minf(float(AgentLayout.toolbar_height), viewport.y * 0.25)
	var pointer_active := Rect2(Vector2(0.0, top), Vector2(viewport.x, viewport.y - top)).has_point(pointer)
	var pointer_mode := 1.0 if pointer_active and (touch_active or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) else (0.0 if pointer_active else -1.0)
	agent_chain.set_param("reset", reset_frames > 0)
	agent_chain.set_param("field_time", field_time)
	agent_chain.set_param("step_delta", safe_delta)
	agent_chain.set_param("viewport_size", viewport)
	agent_chain.set_param("toolbar_uv", top / maxf(viewport.y, 1.0))
	agent_chain.set_param("pointer", pointer / viewport)
	agent_chain.set_param("pointer_mode", pointer_mode)
	agent_chain.set_param("turbulence", turbulence)
	agent_chain.set_pass_param(0, "burst", pending_burst if burst_frames > 0 else Vector4.ZERO)
	density_chain.set_param("reset", reset_frames > 0)
	particle_material.set_shader_parameter("viewport_size", viewport)
	particle_material.set_shader_parameter("field_time", field_time)
	reset_frames = maxi(reset_frames - 1, 0)
	burst_frames = maxi(burst_frames - 1, 0)
	pass


func view_size() -> Vector2:
	return size if size.x > 1.0 and size.y > 1.0 else get_viewport().get_visible_rect().size


func density_field_size() -> Vector2i:
	var viewport := get_viewport().get_visible_rect().size if get_viewport() != null else Vector2(1280.0, 720.0)
	return Vector2i(maxi(16, ceili(viewport.x / DENSITY_DOWNSCALE)), maxi(16, ceili(viewport.y / DENSITY_DOWNSCALE)))


func on_viewport_size_changed() -> void:
	density_chain.resize(density_field_size())
	sync_simulation_size()
	reset_frames = RESET_FRAMES
	pass


func sync_simulation_size() -> void:
	var field_size := density_field_size()
	deposit_mesh.scale = Vector2(field_size)
	agent_chain.set_param("density_texel", Vector2.ONE / Vector2(field_size))
	pass


func sync_palette() -> void:
	if particle_material == null:
		return
	# Additive particles disappear against a white chat surface. Use the ink variant in the
	# light theme while keeping the luminous additive pass for dark surfaces.
	particle_material.shader = PARTICLE_SHADER if ThemeColor.is_dark_theme() else PARTICLE_INK_SHADER
	particle_material.set_shader_parameter("slow_color", VisualColor.appearance_color(Color("1e3c64")))
	particle_material.set_shader_parameter("middle_color", VisualColor.appearance_color(Color("00d9c0")))
	particle_material.set_shader_parameter("fast_color", VisualColor.appearance_color(Color("fff09a")))
	pass


static func build_point_mesh(side: int) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	vertices.resize(side * side)
	uvs.resize(side * side)
	for y in range(side):
		for x in range(side):
			var uv := Vector2((float(x) + 0.5) / float(side), (float(y) + 0.5) / float(side))
			vertices[y * side + x] = uv
			uvs[y * side + x] = uv
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	return mesh
