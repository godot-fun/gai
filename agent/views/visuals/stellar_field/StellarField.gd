class_name StellarField
extends VisualEffect

## A particle universe behind the live page. An isolated color target lets the lens bend and
## bloom the stars without moving a single glyph. The director owns all animation clocks.

const PLANET_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_planet.gdshader")
const VOLUME_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_volume.gdshader")
const PARTICLE_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_particle.gdshader")
const PARTICLE_INK_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_particle_ink.gdshader")
const SKY_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_backdrop.gdshader")
const SKY_INK_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_backdrop_ink.gdshader")
const LIGHT_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_light.gdshader")
const LIGHT_INK_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_light_ink.gdshader")
const LENS_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_lens.gdshader")

const STAR_COUNT_DESKTOP := 56000
const STAR_COUNT_MOBILE := 16000
const GAS_COUNT_DESKTOP := 4600
const GAS_COUNT_MOBILE := 1600
const MOTE_COUNT_DESKTOP := 96
const MOTE_COUNT_MOBILE := 46
const TRAIL_COUNT := 40
const TRAIL_SEGMENTS := 192
const POINTER_RADIUS_RATIO := 0.17
const PIXEL_BUDGET_DESKTOP := 3840.0 * 2160.0
const PIXEL_BUDGET_MOBILE := 1280.0 * 800.0

# Spend more samples along the view ray than across the soft gas layer.
# Individual stars and the analytic dust filaments still use the full field.
const VOLUME_BUDGET_DESKTOP := 960.0 * 540.0
const VOLUME_BUDGET_MOBILE := 336.0 * 189.0
const VOLUME_STEPS_DESKTOP := 48
const VOLUME_STEPS_MOBILE := 24

static var noise_cube: ImageTexture3D

var director := StellarFieldDirector.new()
var volume: SubViewport
var volume_material := ShaderMaterial.new()
var volume_active := false
var field: SubViewport
var sky_material := ShaderMaterial.new()
var light_material := ShaderMaterial.new()
var lens_material := ShaderMaterial.new()
var particle_materials: Array[ShaderMaterial] = []
var world_materials: Array[ShaderMaterial] = [sky_material]
var optics_materials: Array[ShaderMaterial] = [light_material, lens_material]
var planet_material := ShaderMaterial.new()
var planet_layer: MultiMeshInstance2D
var star_layer: MultiMeshInstance2D
var gas_layer: MultiMeshInstance2D
var mote_layer: MultiMeshInstance2D
var trail_layer: MultiMeshInstance2D
var pointer := Vector2.ZERO
var pointer_strength := 0.0
var pointer_primed := false
var session_tools: Dictionary[int, Dictionary] = {}


func _ready() -> void:
	super()
	build_layers()
	visibility_changed.connect(on_visibility_changed)
	on_resized()
	pass


func on_visibility_changed() -> void:
	var active := is_visible_in_tree() and size.x >= 2.0 and size.y >= 2.0
	field.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	volume.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active and volume_active else SubViewport.UPDATE_DISABLED
	pass


func on_resized() -> void:
	if field == null:
		return
	on_visibility_changed()
	if size.x < 2.0 or size.y < 2.0:
		return
	pointer_primed = false
	director.viewport = size
	var pixels := size * get_global_transform_with_canvas().get_scale().abs()
	var budget := PIXEL_BUDGET_MOBILE if uses_mobile_budget() else PIXEL_BUDGET_DESKTOP
	var scale_factor := minf(1.0, sqrt(budget / maxf(pixels.x * pixels.y, 1.0)))
	field.size = Vector2i((pixels * scale_factor).round()).maxi(2)
	var volume_budget := VOLUME_BUDGET_MOBILE if uses_mobile_budget() else VOLUME_BUDGET_DESKTOP
	var volume_scale := minf(0.72, sqrt(volume_budget / float(field.size.x * field.size.y)))
	volume.size = Vector2i((Vector2(field.size) * volume_scale).round()).maxi(2)
	update_resolution()
	push_uniforms()
	pass


func uses_mobile_budget() -> bool:
	return OS.has_feature("mobile")


static func uses_ink() -> bool:
	return not ThemeColor.is_dark_theme()


func particle_shader() -> Shader:
	return PARTICLE_INK_SHADER if uses_ink() else PARTICLE_SHADER


func sky_shader() -> Shader:
	return SKY_INK_SHADER if uses_ink() else SKY_SHADER


func light_shader() -> Shader:
	return LIGHT_INK_SHADER if uses_ink() else LIGHT_SHADER


func on_theme_changed() -> void:
	apply_theme()
	pass


## All instanced materials share a shader. Reassert the layer after a variant switch.
func apply_theme() -> void:
	sky_material.shader = sky_shader()
	light_material.shader = light_shader()
	light_material.set_shader_parameter("noise_cube", get_noise_cube())
	sky_material.set_shader_parameter("volume_texture", volume.get_texture())
	lens_material.set_shader_parameter("ink", uses_ink())
	planet_material.set_shader_parameter("ink", uses_ink())
	for index in particle_materials.size():
		var particle_material := particle_materials[index]
		particle_material.shader = particle_shader()
		particle_material.set_shader_parameter("layer", index + 1)
		particle_material.set_shader_parameter("volume_texture", volume.get_texture())
	# Fewer stars on a small device still carry the same total light.
	var stars := star_layer.material as ShaderMaterial
	var gas := gas_layer.material as ShaderMaterial
	stars.set_shader_parameter("density_gain", float(STAR_COUNT_DESKTOP) / star_layer.multimesh.instance_count)
	gas.set_shader_parameter("density_gain", float(GAS_COUNT_DESKTOP) / gas_layer.multimesh.instance_count)
	var trails := trail_layer.material as ShaderMaterial
	trails.set_shader_parameter("segments", float(TRAIL_SEGMENTS))
	update_resolution()
	push_uniforms()
	pass


func fade_in_seconds() -> float:
	return 0.65


func fade_out_seconds() -> float:
	return 0.6


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		return
	advance_animation(minf(delta, 0.1))
	pass


## The standalone preview can advance the same frame at a fixed step.
func advance_animation(delta: float) -> void:
	update_pointer(get_local_mouse_position(), delta)
	director.update(delta)
	push_uniforms()
	pass


## Speed is measured in short sides per second, independent of DPI and frame rate.
func update_pointer(mouse: Vector2, delta: float) -> void:
	var speed := 0.0
	if pointer_primed and Rect2(Vector2.ZERO, size).has_point(mouse):
		speed = mouse.distance_to(pointer) / maxf(minf(size.x, size.y) * delta, 0.01)
	pointer_primed = true
	pointer = mouse
	var target := smoothstep(0.035, 1.2, speed)
	var response := 14.0 if target > pointer_strength else 3.8
	pointer_strength = lerpf(pointer_strength, target, 1.0 - exp(-response * delta))
	pass


## A small tiled scalar field supplies hardware-filtered 3D noise. All instances
## share the same texture. The run seed chooses different parts of the volume.
static func get_noise_cube() -> ImageTexture3D:
	if noise_cube != null:
		return noise_cube
	const SIDE := 48
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5F171A
	var planes: Array[Image] = []
	var data := PackedInt32Array()
	data.resize(SIDE * SIDE / 4)
	for plane in SIDE:
		for index in data.size():
			data[index] = rng.randi()
		planes.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, data.to_byte_array()))
	noise_cube = ImageTexture3D.new()
	noise_cube.create(Image.FORMAT_R8, SIDE, SIDE, SIDE, false, planes)
	return noise_cube


func make_viewport(node_name: String) -> SubViewport:
	var target := SubViewport.new()
	target.name = node_name
	target.disable_3d = true
	target.gui_disable_input = true
	target.transparent_bg = true
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return target


func build_layers() -> void:
	field = make_viewport("Starlight")
	add_child(field)
	volume = make_viewport("InterstellarGas")
	field.add_child(volume)
	volume_material.shader = VOLUME_SHADER
	volume_material.set_shader_parameter("noise_cube", get_noise_cube())
	volume_material.set_shader_parameter("steps", VOLUME_STEPS_MOBILE if uses_mobile_budget() else VOLUME_STEPS_DESKTOP)
	volume.add_child(make_surface("Volume", volume_material))
	field.add_child(make_surface("Sky", sky_material))

	var counts := particle_counts()
	star_layer = make_particle_layer(counts["stars"], "Stars")
	gas_layer = make_particle_layer(counts["gas"], "Gas")
	mote_layer = make_particle_layer(counts["motes"], "Motes")
	# One additional quad follows the leading star of each path.
	trail_layer = make_particle_layer(TRAIL_COUNT * (TRAIL_SEGMENTS + 1), "Trails")
	planet_material.shader = PLANET_SHADER
	planet_layer = make_batch(2, "Planets", planet_material)
	field.add_child(make_surface("Light", light_material))
	lens_material.shader = LENS_SHADER
	lens_material.set_shader_parameter("field_texture", field.get_texture())
	add_child(make_surface("Lens", lens_material))
	apply_theme()
	pass


func make_surface(node_name: String, base_material: ShaderMaterial) -> ColorRect:
	var surface := ColorRect.new()
	surface.name = node_name
	surface.material = base_material
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return surface


func particle_counts() -> Dictionary:
	if uses_mobile_budget():
		return {"stars": STAR_COUNT_MOBILE, "gas": GAS_COUNT_MOBILE, "motes": MOTE_COUNT_MOBILE}
	return {"stars": STAR_COUNT_DESKTOP, "gas": GAS_COUNT_DESKTOP, "motes": MOTE_COUNT_DESKTOP}


func make_particle_layer(instance_count: int, layer_name: String) -> MultiMeshInstance2D:
	var material_item := ShaderMaterial.new()
	particle_materials.append(material_item)
	world_materials.append(material_item)
	return make_batch(instance_count, layer_name, material_item)


func make_batch(instance_count: int, layer_name: String, base_material: ShaderMaterial) -> MultiMeshInstance2D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = instance_count
	var instance := MultiMeshInstance2D.new()
	instance.name = layer_name
	instance.multimesh = multimesh
	instance.material = base_material
	field.add_child(instance)
	return instance


func update_resolution() -> void:
	var frame := Vector2(field.size)
	# The vertex shader projects every quad directly into viewport pixels. Give
	# the renderer the corresponding bounds without uploading instance transforms.
	var bounds := AABB(Vector3.ZERO, Vector3(frame.x, frame.y, 1.0))
	for layer: MultiMeshInstance2D in [star_layer, gas_layer, mote_layer, trail_layer, planet_layer]:
		layer.multimesh.custom_aabb = bounds
	for world in world_materials:
		world.set_shader_parameter("resolution", frame)
	volume_material.set_shader_parameter("resolution", frame)
	for optics in optics_materials:
		optics.set_shader_parameter("resolution", frame)
	for particles in particle_materials:
		particles.set_shader_parameter("pointer_radius", minf(frame.x, frame.y) * POINTER_RADIUS_RATIO)
	pass


func push_uniforms() -> void:
	if field == null or size.x < 2.0 or size.y < 2.0:
		return
	var frame := Vector2(field.size)
	var center := (Vector2(0.5, 0.5) + director.screen_shift() + director.shake / size) * frame
	var focal_px := director.focal(frame.y)
	var pointer_uv := pointer / size
	var finale := director.finale()
	var pulse := director.stream_pulse()
	var target_form := director.form_target.find(1.0)
	var weave := director.morph_energy > 0.0 and director.blast_age > 3.44
	weave = weave and director.form_weights[StellarFieldDirector.Form.DUST] == 0.0
	update_trails(target_form, weave)
	update_volume(center, focal_px)
	update_planets(center, focal_px)

	for material_item in world_materials:
		update_camera_uniforms(material_item, center, focal_px)
		material_item.set_shader_parameter("seed", director.form_seed)
		material_item.set_shader_parameter("collapse", director.collapse)
		material_item.set_shader_parameter("blast_age", director.blast_age)
		material_item.set_shader_parameter("finale", finale)
		material_item.set_shader_parameter("energy", director.energy)
		material_item.set_shader_parameter("form_weights", director.form_weights)

	for particles in particle_materials:
		particles.set_shader_parameter("weave", weave)
		particles.set_shader_parameter("target_form", target_form)
		particles.set_shader_parameter("volume_active", volume_active)
		particles.set_shader_parameter("pulse", pulse)
		particles.set_shader_parameter("morph_energy", director.morph_energy)
		particles.set_shader_parameter("pointer", pointer_uv * frame)
		particles.set_shader_parameter("pointer_strength", pointer_strength)

	update_optics(center / frame, pointer_uv, focal_px / frame.y, finale)
	pass


func update_camera_uniforms(material_item: ShaderMaterial, center: Vector2, focal_px: float) -> void:
	material_item.set_shader_parameter("time", director.time)
	material_item.set_shader_parameter("spin", director.spin)
	material_item.set_shader_parameter("cam_pos", director.cam_pos)
	material_item.set_shader_parameter("cam_right", director.cam_right)
	material_item.set_shader_parameter("cam_up", director.cam_up)
	material_item.set_shader_parameter("cam_forward", director.cam_forward)
	material_item.set_shader_parameter("center", center)
	material_item.set_shader_parameter("focal", focal_px)
	pass


## Trace gas at reduced resolution only while a cloud, a disk or an ejecta shell is visible.
func update_volume(center: Vector2, focal_px: float) -> void:
	var weights := director.form_weights
	var settled := (1.0 - smoothstep(0.12, 0.78, director.collapse)) * smoothstep(2.1, 3.25, director.blast_age)
	var cloud := Vector2(weights[StellarFieldDirector.Form.GALAXY], weights[StellarFieldDirector.Form.NEBULA]) * settled
	var shell := smoothstep(0.08, 0.38, director.blast_age) * (1.0 - smoothstep(1.5, 2.98, director.blast_age))
	var birth := weights[StellarFieldDirector.Form.DUST] * smoothstep(0.06, 0.63, director.time)
	var amounts := Vector4(cloud.x, cloud.y, shell, birth)
	var active := amounts.length_squared() > 0.00001 and director.finale() < 0.99
	if active != volume_active:
		volume_active = active
		on_visibility_changed()
	sky_material.set_shader_parameter("volume_active", active)
	if active:
		update_camera_uniforms(volume_material, center, focal_px)
		volume_material.set_shader_parameter("seed", director.form_seed)
		volume_material.set_shader_parameter("blast_age", director.blast_age)
		volume_material.set_shader_parameter("amounts", amounts)
	pass


func update_planets(center: Vector2, focal_px: float) -> void:
	var orbit := smoothstep(0.81, 1.0, director.form_weights[StellarFieldDirector.Form.RING])
	orbit *= (1.0 - smoothstep(0.0, 0.36, director.collapse)) * smoothstep(2.54, 3.38, director.blast_age)
	planet_layer.visible = orbit > 0.001
	if planet_layer.visible:
		planet_material.set_shader_parameter("presence", orbit)
		update_camera_uniforms(planet_material, center, focal_px)
	pass


func update_trails(target_form: int, weave: bool) -> void:
	# Each path belongs to one form. Let its leading edge slide out of the shell
	# before the rest of the stars arrive. At detonation the disk releases it.
	var trail_gain := smoothstep(0.68, 1.0, director.form_weights[target_form])
	var transfer := weave and director.morph_energy > 0.25
	if weave:
		# Fade the old rails into individual trajectories and back onto the new rails.
		trail_gain = smoothstep(0.25, 0.62, director.morph_energy) if transfer else 1.0 - smoothstep(0.0, 0.25, director.morph_energy)
	trail_gain *= smoothstep(1.29, 2.19, director.blast_age) * (1.0 - smoothstep(0.16, 0.83, director.finale()))
	trail_layer.visible = trail_gain > 0.001
	if trail_layer.visible:
		var trails := trail_layer.material as ShaderMaterial
		trails.set_shader_parameter("transfer", transfer)
		trails.set_shader_parameter("trail_gain", trail_gain)
	pass


func update_optics(center_uv: Vector2, pointer_uv: Vector2, focal_uv: float, finale: float) -> void:
	var horizon := director.horizon()
	var radius := director.hole_radius_pixels() / size.y * (1.0 - finale * 0.98)
	var shock_radius := director.shock_radius()
	var shock_strength := director.shock_strength()
	var inclination := clampf(director.cam_pos.normalized().y, 0.105, 0.39)
	for optics in optics_materials:
		optics.set_shader_parameter("hole_center", center_uv)
		optics.set_shader_parameter("hole_radius", radius)
		optics.set_shader_parameter("hole_strength", horizon)
		optics.set_shader_parameter("time", director.time)
		optics.set_shader_parameter("roll", director.roll)
		optics.set_shader_parameter("inclination", inclination)
		optics.set_shader_parameter("shock_radius", shock_radius)
		optics.set_shader_parameter("shock_strength", shock_strength)
		optics.set_shader_parameter("finale", finale)

	light_material.set_shader_parameter("form_weights", director.form_weights)
	light_material.set_shader_parameter("unit", focal_uv / director.cam_pos.length())
	light_material.set_shader_parameter("collapse", director.collapse)
	light_material.set_shader_parameter("blast_age", director.blast_age)
	light_material.set_shader_parameter("flash", director.flash)

	lens_material.set_shader_parameter("pointer", pointer_uv)
	lens_material.set_shader_parameter("pointer_strength", pointer_strength)
	lens_material.set_shader_parameter("exposure", director.exposure)
	lens_material.set_shader_parameter("fade", modulate.a)
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	push_uniforms()
	pass


## ---------------------------------------------------------------- agent events

func on_agent_start(_session_id: int) -> void:
	session_tools.clear()
	director.begin_run()
	pointer_primed = false
	pointer_strength = 0.0
	push_uniforms()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	session_tools.clear()
	director.finish(error_message)
	push_uniforms()
	if is_inside_tree():
		await get_tree().create_timer(StellarFieldDirector.end_animation_seconds()).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	director.on_turn_start()
	pass


func on_turn_end(_session_id: int) -> void:
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	director.on_message_update(chunk.length(), stream_kind == OpenAiClient.STREAM_KIND_REASONING)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	director.on_message_complete()
	pass


## Two sessions may use the same call ID. Only the matching end releases its orbit.
func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if director.active_tools == 0:
		session_tools.clear()
	var calls: Dictionary = session_tools.get_or_add(session_id, {})
	if calls.has(tool_call_id):
		return
	calls[tool_call_id] = true
	director.on_tool_start(tool_name)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, agent_tool_result: AgentToolResult) -> void:
	if not session_tools.has(session_id) or not session_tools[session_id].erase(tool_call_id):
		return
	if session_tools[session_id].is_empty():
		session_tools.erase(session_id)
	director.on_tool_end(agent_tool_result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	if not session_tools.has(session_id):
		return
	for _call_id in session_tools[session_id]:
		director.on_tool_end(false)
	session_tools.erase(session_id)
	pass
