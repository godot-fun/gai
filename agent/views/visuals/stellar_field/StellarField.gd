class_name StellarField
extends VisualEffect

## STELLAR FIELD — a GPU particle universe over the app.
##
## Godot port of the WebGL piece `space/god-mode`: a GPU particle universe that assembles out
## of a big bang, spins up, collapses into a black hole and detonates, then re-forms as a new
## shape. Particles never touch the CPU: every position, colour and glow is computed in the
## vertex shader from an INSTANCE_ID hash, and [StellarFieldDirector] only pushes scalars.
##
## Every layer except the lens is additive, so the universe floats over the interface instead
## of replacing it: buttons, text and the chat stay visible while the stars are in front.
##
## Layers, bottom to top:
##   1. deep-space light (distant stars, dust lanes)      — sf_backdrop.gdshader (additive)
##   2. universe stars and nebula gas (the ten forms)   — sf_particle.gdshader (additive)
##   3. foreground out-of-focus dust motes                — sf_particle.gdshader layer 3
##   4. cinema light (bloom, ring, shockwave, flare)       — sf_light.gdshader (additive)
##   5. gravitational lens and event horizon              — sf_lens.gdshader (masked)
##
## The lens is the only pass that reads the frame, and it composites back only inside a soft
## disk around the horizon, so the rest of the interface is never touched.

## Light and ink variants per layer. Additive light is invisible on white chat, so the light theme
## swaps in the `_ink` shaders: same bodies, same uniforms, mix blending, and the brightness the
## additive pass would have summed is spent as alpha over a dark palette ([VisualColor] ink band).
const PARTICLE_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_particle.gdshader")
const PARTICLE_INK_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_particle_ink.gdshader")
const SKY_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_backdrop.gdshader")
const SKY_INK_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_backdrop_ink.gdshader")
const LIGHT_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_light.gdshader")
const LIGHT_INK_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_light_ink.gdshader")
const LENS_SHADER: Shader = preload("res://agent/views/visuals/stellar_field/sf_lens.gdshader")

const STAR_COUNT_DESKTOP := 42000
const STAR_COUNT_MOBILE := 12000
const GAS_COUNT_DESKTOP := 4200
const GAS_COUNT_MOBILE := 2200
const MOTE_COUNT_DESKTOP := 120
const MOTE_COUNT_MOBILE := 70
const POINTER_RADIUS_RATIO := 0.24

var director := StellarFieldDirector.new()
var sky: ColorRect
var light: ColorRect
var lens: ColorRect
var star_layer: MultiMeshInstance2D
var gas_layer: MultiMeshInstance2D
var mote_layer: MultiMeshInstance2D
var sky_material: ShaderMaterial
var light_material: ShaderMaterial
var lens_material: ShaderMaterial
var particle_materials: Array[ShaderMaterial] = []
var pointer := Vector2.ZERO
var pointer_strength := 0.0
var last_pointer := Vector2.ZERO
var pointer_primed := false


func _ready() -> void:
	super()
	build_layers()
	AgentEvents.events.theme_changed.connect(on_theme_changed)
	resized.connect(on_resized_frame)
	on_resized_frame()
	pass


## Light chat gets ink instead of light. `sf_particle_body.gdshaderinc` and friends branch on the
## `SF_INK` define, so both themes share one implementation per layer.
static func uses_ink() -> bool:
	return not ThemeColor.is_dark_theme()


func particle_shader() -> Shader:
	return PARTICLE_INK_SHADER if uses_ink() else PARTICLE_SHADER


func sky_shader() -> Shader:
	return SKY_INK_SHADER if uses_ink() else SKY_SHADER


func light_shader() -> Shader:
	return LIGHT_INK_SHADER if uses_ink() else LIGHT_SHADER


## Swapping the shader on the existing materials keeps the instanced layers alive: the multimeshes
## are never rebuilt, so a theme switch costs two shader binds per material.
func on_theme_changed() -> void:
	apply_theme()
	pass


func apply_theme() -> void:
	sky_material.shader = sky_shader()
	light_material.shader = light_shader()
	for particle_material_item in particle_materials:
		particle_material_item.shader = particle_shader()
	push_uniforms()
	pass


func fade_in_seconds() -> float:
	return 0.8


func fade_out_seconds() -> float:
	return 0.6


func _process(delta: float) -> void:
	if not visible:
		return
	update_pointer(delta)
	director.viewport = size
	director.update(minf(delta, 0.05))
	push_uniforms()
	pass


func update_pointer(delta: float) -> void:
	var mouse := get_global_mouse_position()
	if not pointer_primed:
		last_pointer = mouse
		pointer_primed = true
	var speed := (mouse - last_pointer).length()
	last_pointer = mouse
	pointer = mouse
	pointer_strength = maxf(pointer_strength - delta * 1.1, minf(speed * 0.05, 1.0))
	pass


## ---------------------------------------------------------------- layers

func build_layers() -> void:
	sky_material = ShaderMaterial.new()
	sky_material.shader = sky_shader()
	sky = make_surface("Sky", sky_material)
	light_material = ShaderMaterial.new()
	light_material.shader = light_shader()

	var counts := particle_counts()
	star_layer = make_particle_layer(int(counts["stars"]), 1)
	gas_layer = make_particle_layer(int(counts["gas"]), 2)
	mote_layer = make_particle_layer(int(counts["motes"]), 3)

	light = make_surface("Light", light_material)
	lens_material = ShaderMaterial.new()
	lens_material.shader = LENS_SHADER
	lens = make_surface("Lens", lens_material)
	pass


func make_surface(node_name: String, base_material: ShaderMaterial) -> ColorRect:
	var surface := ColorRect.new()
	surface.name = node_name
	surface.color = Color(1.0, 1.0, 1.0)
	surface.material = base_material
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(surface)
	return surface


func particle_counts() -> Dictionary:
	if OS.has_feature("mobile"):
		return {"stars": STAR_COUNT_MOBILE, "gas": GAS_COUNT_MOBILE, "motes": MOTE_COUNT_MOBILE}
	return {"stars": STAR_COUNT_DESKTOP, "gas": GAS_COUNT_DESKTOP, "motes": MOTE_COUNT_DESKTOP}


func make_particle_layer(instance_count: int, layer: int) -> MultiMeshInstance2D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = false
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = maxi(instance_count, 1)
	for index in range(multimesh.instance_count):
		multimesh.set_instance_transform_2d(index, Transform2D.IDENTITY)
	var base_material := ShaderMaterial.new()
	base_material.shader = particle_shader()
	base_material.set_shader_parameter("layer", layer)
	particle_materials.append(base_material)
	var instance := MultiMeshInstance2D.new()
	instance.multimesh = multimesh
	instance.material = base_material
	instance.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(instance)
	return instance


func on_resized_frame() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	director.viewport = size
	push_uniforms()
	pass


## ---------------------------------------------------------------- uniforms

func push_uniforms() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	var frame := size
	var center := frame * 0.5 + director.screen_shift() * frame + director.shake
	var focal_px := director.focal(frame.y)
	var fade := modulate.a

	for particle_material_item in particle_materials:
		particle_material_item.set_shader_parameter("resolution", frame)
		particle_material_item.set_shader_parameter("cam_pos", director.cam_pos)
		particle_material_item.set_shader_parameter("cam_right", director.cam_right)
		particle_material_item.set_shader_parameter("cam_up", director.cam_up)
		particle_material_item.set_shader_parameter("cam_forward", director.cam_forward)
		particle_material_item.set_shader_parameter("center", center)
		particle_material_item.set_shader_parameter("focal", focal_px)
		particle_material_item.set_shader_parameter("time", director.time)
		particle_material_item.set_shader_parameter("seed", director.form_seed)
		particle_material_item.set_shader_parameter("fade", fade)
		particle_material_item.set_shader_parameter("form_weights", director.form_weights)
		particle_material_item.set_shader_parameter("morph_energy", director.morph_energy)
		particle_material_item.set_shader_parameter("spin", director.spin)
		particle_material_item.set_shader_parameter("collapse", director.collapse)
		particle_material_item.set_shader_parameter("blast", director.blast)
		particle_material_item.set_shader_parameter("turbulence", director.turbulence)
		particle_material_item.set_shader_parameter("energy", director.energy)
		particle_material_item.set_shader_parameter("exposure", director.exposure)
		particle_material_item.set_shader_parameter("pointer", pointer)
		particle_material_item.set_shader_parameter("pointer_strength", pointer_strength)
		particle_material_item.set_shader_parameter("pointer_radius", frame.y * POINTER_RADIUS_RATIO)

	sky_material.set_shader_parameter("resolution", frame)
	sky_material.set_shader_parameter("cam_right", director.cam_right)
	sky_material.set_shader_parameter("cam_up", director.cam_up)
	sky_material.set_shader_parameter("cam_forward", director.cam_forward)
	sky_material.set_shader_parameter("center", center)
	sky_material.set_shader_parameter("focal", focal_px)
	sky_material.set_shader_parameter("time", director.time)
	sky_material.set_shader_parameter("seed", director.form_seed)
	sky_material.set_shader_parameter("fade", fade)
	sky_material.set_shader_parameter("energy", director.energy)
	sky_material.set_shader_parameter("collapse", director.collapse)
	sky_material.set_shader_parameter("exposure", director.exposure)
	sky_material.set_shader_parameter("shake", director.shake)

	# The singularity form is a black hole in its own right, so the lens follows it too.
	var horizon := maxf(director.collapse, director.form_weights[StellarFieldDirector.Form.SINGULARITY] * 0.9)
	var hole := director.project_origin(frame * 0.5 + director.screen_shift() * frame)
	light_material.set_shader_parameter("resolution", frame)
	light_material.set_shader_parameter("hole_center", hole / frame)
	light_material.set_shader_parameter("hole_radius", director.hole_radius_pixels() / frame.y)
	light_material.set_shader_parameter("hole_strength", clampf(horizon, 0.0, 1.0))
	light_material.set_shader_parameter("ring_boost", clampf(horizon * 0.9 + director.flash * 0.4, 0.0, 1.6))
	light_material.set_shader_parameter("shock_radius", director.shock_radius())
	light_material.set_shader_parameter("shock_strength", director.shock_strength())
	light_material.set_shader_parameter("flare", clampf(horizon * 1.1 + director.flash * 0.9, 0.0, 1.6))
	light_material.set_shader_parameter("exposure", director.exposure)
	light_material.set_shader_parameter("flash", director.flash)
	light_material.set_shader_parameter("time", director.time)
	light_material.set_shader_parameter("fade", fade)

	lens_material.set_shader_parameter("resolution", frame)
	lens_material.set_shader_parameter("hole_center", hole / frame)
	lens_material.set_shader_parameter("hole_radius", director.hole_radius_pixels() / frame.y)
	lens_material.set_shader_parameter("hole_strength", clampf(horizon, 0.0, 1.0))
	lens_material.set_shader_parameter("pointer", pointer / frame)
	lens_material.set_shader_parameter("pointer_strength", pointer_strength)
	lens_material.set_shader_parameter("fade", fade)
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	push_uniforms()
	pass


## ---------------------------------------------------------------- agent events

func on_agent_start(_session_id: int) -> void:
	director.begin_run()
	pointer_primed = false
	push_uniforms()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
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


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	director.on_tool_start(tool_name)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, agent_tool_result: AgentToolResult) -> void:
	director.on_tool_end(agent_tool_result.is_error)
	pass
