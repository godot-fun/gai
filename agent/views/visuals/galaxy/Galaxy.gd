class_name Galaxy
extends VisualEffect

## GALAXY — the particle universe from `space/god-mode`, running behind the agent.
##
## Godot port of the WebGL piece: nineteen procedural forms (GALAXY, BLACK HOLE, DNA, NEBULA,
## SINGULARITY from the original, plus PULSAR, RINGS, WORMHOLE, SUPERNOVA, GLOBULAR_CLUSTER,
## COSMIC_WEB, COMET, GALAXY_MERGER, STELLAR_STREAM, HOURGLASS, CORONA, UMBRA, GAI, GAI_NAME)
## assembled from per-particle seeds, framed by a per-form camera shot and lit by
## a lens, a bloom pass and an anamorphic flare. **Every tool call advances the universe by one
## form**, and a morph always finishes before the next one starts, so a burst of fast tools
## never makes the swarm jump between shapes.
##
## What the port drops, on purpose:
##   * text — no title, telemetry, hint, chapter cards, form labels or reticle labels;
##   * audio — the synthesized WebAudio score is not ported;
##   * letterbox — no cinemascope bars, the frame keeps its full height;
##   * the global grade — an overlay on a live interface may add light but must not tint or
##     darken the app, so bloom/flare/grain are additive and the lens composites back only
##     inside the disk around the horizon.
##
## Layers, bottom to top:
##   1. deep space (dust gradient + far stars)            — galaxy_backdrop.gdshader  (additive)
##   2. the swarm (procedural forms)                      — galaxy_particle.gdshader   (additive)
##   3. foreground motes, always out of focus             — galaxy_motes.gdshader      (additive)
##   4. bloom, photon ring, shockwave, flare, grain       — galaxy_light.gdshader      (additive)
##   5. gravitational lens + event horizon                — galaxy_lens.gdshader       (masked)
##   6. form indicator, one mark per form (no text)        — GalaxyForms
##
## Additive light is invisible on white chat — adding light to white leaves white — so every
## additive layer has an `_ink` twin that compiles **the same body** with `blend_mix` and the
## `GALAXY_INK` define: the brightness the additive pass would have summed is spent as alpha over
## the dark palette in `galaxy_common.gdshaderinc`. [method apply_theme] swaps them on
## `AgentEvents.events.theme_changed`, so the same composition reads as light on a dark page and as ink on
## a white one.

const PARTICLE_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_particle.gdshader")
const PARTICLE_INK_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_particle_ink.gdshader")
const BACKDROP_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_backdrop.gdshader")
const BACKDROP_INK_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_backdrop_ink.gdshader")
const MOTE_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_motes.gdshader")
const MOTE_INK_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_motes_ink.gdshader")
const LIGHT_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_light.gdshader")
const LIGHT_INK_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_light_ink.gdshader")
const LENS_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_lens.gdshader")

const STAR_COUNT_DESKTOP := 65536
const STAR_COUNT_MOBILE := 20000
const MOTE_COUNT_DESKTOP := 14
const MOTE_COUNT_MOBILE := 10

## Reference particle count the original's alpha scale is normalized against (256²).
const ALPHA_REFERENCE_COUNT := 65536
const POINT_SIZE := 2.3

var universe := GalaxyUniverse.new()
var camera := GalaxyCamera.new()
var forms := GalaxyForms.new()

var backdrop: ColorRect
var star_layer: MultiMeshInstance2D
var light: ColorRect
var lens: ColorRect

var backdrop_material: ShaderMaterial
var particle_material: ShaderMaterial
var mote_material: ShaderMaterial
var light_material: ShaderMaterial
var lens_material: ShaderMaterial

var pointer := Vector2.ZERO
var pointer_strength := 0.0
var pointer_parallax := Vector2.ZERO
var last_pointer := Vector2.ZERO
var pointer_primed := false


func _ready() -> void:
	super()
	build_layers()
	AgentEvents.events.theme_changed.connect(on_theme_changed)
	apply_theme()
	pass


## Light chat gets ink instead of light. The `_ink` wrappers compile the same bodies as the
## additive shaders, so only `render_mode` and the palette differ and the two looks cannot drift.
static func uses_ink() -> bool:
	return not ThemeColor.is_dark_theme()


func backdrop_shader() -> Shader:
	return BACKDROP_INK_SHADER if uses_ink() else BACKDROP_SHADER


func particle_shader() -> Shader:
	return PARTICLE_INK_SHADER if uses_ink() else PARTICLE_SHADER


func mote_shader() -> Shader:
	return MOTE_INK_SHADER if uses_ink() else MOTE_SHADER


func light_shader() -> Shader:
	return LIGHT_INK_SHADER if uses_ink() else LIGHT_SHADER


func on_theme_changed() -> void:
	apply_theme()
	pass


## Swapping the shader on the existing materials keeps the instanced swarm alive: the multimeshes
## are never rebuilt, so a theme switch costs one shader bind per layer plus the form marks.
func apply_theme() -> void:
	if backdrop_material == null:
		return
	backdrop_material.shader = backdrop_shader()
	particle_material.shader = particle_shader()
	mote_material.shader = mote_shader()
	light_material.shader = light_shader()
	forms.apply_theme(not uses_ink())
	push_uniforms()
	pass


func fade_in_seconds() -> float:
	return 0.8


func fade_out_seconds() -> float:
	return 0.6


func _process(delta: float) -> void:
	if not visible:
		return
	var frame := size
	if frame.x < 2.0 or frame.y < 2.0:
		return
	var dt := minf(delta, 0.05)
	universe.update(dt)
	update_pointer(dt)
	var aspect := frame.x / frame.y
	camera.update(universe, dt, universe.time, GalaxyCamera.fit_distance(aspect), pointer_parallax, aspect < 0.9)
	push_uniforms()
	pass


## ---------------------------------------------------------------- layers

func build_layers() -> void:
	backdrop_material = ShaderMaterial.new()
	backdrop_material.shader = backdrop_shader()
	backdrop = make_surface("Backdrop", backdrop_material)

	particle_material = ShaderMaterial.new()
	particle_material.shader = particle_shader()
	star_layer = make_particle_layer(star_count(), particle_material)

	mote_material = ShaderMaterial.new()
	mote_material.shader = mote_shader()
	var motes := MultiMeshInstance2D.new()
	motes.multimesh = build_multimesh(mote_count())
	motes.material = mote_material
	motes.name = "Motes"
	add_child(motes)

	light_material = ShaderMaterial.new()
	light_material.shader = light_shader()
	light = make_surface("Light", light_material)

	lens_material = ShaderMaterial.new()
	lens_material.shader = LENS_SHADER
	lens = make_surface("Lens", lens_material)

	add_child(forms)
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


func make_particle_layer(instance_count: int, base_material: ShaderMaterial) -> MultiMeshInstance2D:
	var instance := MultiMeshInstance2D.new()
	instance.multimesh = build_multimesh(instance_count)
	instance.material = base_material
	instance.name = "Stars"
	add_child(instance)
	return instance


## One draw call for the whole swarm: every instance is the same quad and the vertex shader
## places it, so no per-particle transform is ever written from the CPU.
func build_multimesh(instance_count: int) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = false
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = maxi(instance_count, 1)
	for index in range(multimesh.instance_count):
		multimesh.set_instance_transform_2d(index, Transform2D.IDENTITY)
	return multimesh


func star_count() -> int:
	return STAR_COUNT_MOBILE if OS.has_feature("mobile") else STAR_COUNT_DESKTOP


func mote_count() -> int:
	return MOTE_COUNT_MOBILE if OS.has_feature("mobile") else MOTE_COUNT_DESKTOP


## ---------------------------------------------------------------- uniforms

func push_uniforms() -> void:
	var frame := size
	if frame.x < 2.0 or frame.y < 2.0:
		return
	var fade := modulate.a
	var center := camera.center(frame)
	var focal := camera.focal(frame.y)
	var view_scale := frame.y / 1000.0
	var aspect := frame.x / frame.y
	var portrait := aspect < 0.9
	var hole_strength := universe.hole_strength()
	var hole_radius := camera.hole_radius_normalized(frame.y) * universe.horizon_radius() * 0.95
	var shock_radius := camera.hole_radius_normalized(frame.y) * universe.shock_r
	var hole_center := center / frame
	# the word form is three letters wide: pull it back when the frame is too narrow for it
	var gai_fit := gai_word_fit(frame)
	var nebula_weight := universe.form_weight(GalaxyUniverse.Form.NEBULA)
	var hole_weight := universe.form_weight(GalaxyUniverse.BLACK_HOLE)
	var wormhole_weight := universe.form_weight(GalaxyUniverse.WORMHOLE)

	var particle_materials: Array[ShaderMaterial] = [particle_material, mote_material]
	for particle_material_item: ShaderMaterial in particle_materials:
		particle_material_item.set_shader_parameter("fade", fade)
		particle_material_item.set_shader_parameter("resolution", frame)
		particle_material_item.set_shader_parameter("cam_pos", camera.cam_pos)
		particle_material_item.set_shader_parameter("cam_right", camera.cam_right)
		particle_material_item.set_shader_parameter("cam_up", camera.cam_up)
		particle_material_item.set_shader_parameter("cam_forward", camera.cam_forward)
		particle_material_item.set_shader_parameter("frame_center", center)
		particle_material_item.set_shader_parameter("focal", focal)
		particle_material_item.set_shader_parameter("uTime", universe.time)
		particle_material_item.set_shader_parameter("uMorph", universe.morph)
		particle_material_item.set_shader_parameter("uFormA", universe.form_a)
		particle_material_item.set_shader_parameter("uFormB", universe.form_b)
		particle_material_item.set_shader_parameter("uGalaxyAngle", universe.galaxy_angle)
		particle_material_item.set_shader_parameter("uDiskTime", universe.disk_time)
		particle_material_item.set_shader_parameter("uDnaAngle", universe.dna_angle)
		particle_material_item.set_shader_parameter("uDnaTilt", 0.08 if portrait else 1.22)
		particle_material_item.set_shader_parameter("uBirth", universe.birth)
		particle_material_item.set_shader_parameter("uCollapse", universe.collapse)
		particle_material_item.set_shader_parameter("uHorizon", universe.horizon_radius() * 0.95)
		particle_material_item.set_shader_parameter("uConsume", universe.consume())
		particle_material_item.set_shader_parameter("uBlast", universe.blast)
		particle_material_item.set_shader_parameter("uBlastAge", universe.blast_age)
		particle_material_item.set_shader_parameter("uEnergy", universe.flash * 0.2 + universe.pulse * 0.3)
		particle_material_item.set_shader_parameter("uTurb", 0.12 + nebula_weight * 0.55)
		particle_material_item.set_shader_parameter("uRecover", universe.recover)
		particle_material_item.set_shader_parameter("uPointSize", POINT_SIZE)
		particle_material_item.set_shader_parameter("uPixelRatio", 1.0)
		particle_material_item.set_shader_parameter("uViewScale", view_scale)
		particle_material_item.set_shader_parameter("uAlphaScale", 0.19 * sqrt(float(ALPHA_REFERENCE_COUNT) / float(star_count())))
		particle_material_item.set_shader_parameter("uHoleViewZ", camera.origin_view_z())
		particle_material_item.set_shader_parameter("uFocusDist", camera.cam_pos.length())
		# the long-lens black-hole shot stops down: an open aperture would smear its thin disk away
		# the wormhole stops down too: a blurred throat would read as a flat ring, not a tunnel
		particle_material_item.set_shader_parameter("uAperture", 1.0 + nebula_weight * 0.9 + universe.collapse * 0.5 - hole_weight * 0.45 - wormhole_weight * 0.35)
		particle_material_item.set_shader_parameter("uSpikes", universe.spike_strength())
		particle_material_item.set_shader_parameter("uGaiFit", gai_fit)
		particle_material_item.set_shader_parameter("uIntensity", GalaxyUniverse.smooth01(0.2, 1.0, universe.birth))

	# only the swarm consumes the shell kick: the supernova's ejecta keep travelling outward
	# for a moment after a detonation instead of freezing with the rest of the frame
	particle_material.set_shader_parameter("uShellKick", minf(universe.shock_amp, 1.2))

	backdrop_material.set_shader_parameter("fade", fade)
	backdrop_material.set_shader_parameter("resolution", frame)
	backdrop_material.set_shader_parameter("cam_right", camera.cam_right)
	backdrop_material.set_shader_parameter("cam_up", camera.cam_up)
	backdrop_material.set_shader_parameter("cam_forward", camera.cam_forward)
	backdrop_material.set_shader_parameter("frame_center", center)
	backdrop_material.set_shader_parameter("focal", focal)
	backdrop_material.set_shader_parameter("uTime", universe.time)
	backdrop_material.set_shader_parameter("uSky", 1.0)
	backdrop_material.set_shader_parameter("uStars", 1.0)
	backdrop_material.set_shader_parameter("uExposure", universe.exposure * (0.35 + 0.65 * universe.birth))
	backdrop_material.set_shader_parameter("octaves", 2 if OS.has_feature("mobile") else 4)

	light_material.set_shader_parameter("fade", fade)
	light_material.set_shader_parameter("resolution", frame)
	light_material.set_shader_parameter("hole_center", hole_center)
	light_material.set_shader_parameter("hole_radius", hole_radius)
	light_material.set_shader_parameter("hole_strength", hole_strength)
	light_material.set_shader_parameter("shock_radius", shock_radius)
	light_material.set_shader_parameter("shock_strength", universe.shock_amp)
	light_material.set_shader_parameter("flare", 0.06 + universe.collapse * 0.3 + universe.flash * 0.9 + hole_strength * 0.15 + universe.pulse * 0.35)
	light_material.set_shader_parameter("flash", universe.flash * universe.flash * 0.6)
	light_material.set_shader_parameter("exposure", universe.exposure)
	light_material.set_shader_parameter("bloom_strength", 0.4 + universe.collapse * 0.25 + universe.flash * 0.4)
	light_material.set_shader_parameter("uTime", universe.time)

	lens_material.set_shader_parameter("fade", fade)
	lens_material.set_shader_parameter("resolution", frame)
	lens_material.set_shader_parameter("hole_center", hole_center)
	lens_material.set_shader_parameter("hole_radius", hole_radius)
	lens_material.set_shader_parameter("hole_strength", hole_strength)
	lens_material.set_shader_parameter("shock_radius", shock_radius)
	lens_material.set_shader_parameter("shock_strength", universe.shock_amp)
	lens_material.set_shader_parameter("pointer", pointer / frame)
	lens_material.set_shader_parameter("pointer_strength", pointer_strength)
	lens_material.set_shader_parameter("uTime", universe.time)

	var weights := PackedFloat32Array()
	for form in range(GalaxyUniverse.FORM_COUNT):
		weights.append(universe.form_weight(form))
	forms.show_weights(weights, fade)
	pass


## How much of the GAI word's width survives the current frame. The word is 1071 x 378 logo
## units at [constant GAI_WORD_SCALE] in the shader, so its half extents are fixed here; a portrait
## window can only show a little over half of it, and the shader shrinks the letters to match.
func gai_word_fit(frame: Vector2) -> float:
	var half_height := camera.distance * tan(deg_to_rad(maxf(camera.view_fov, 8.0) * 0.5))
	var half_width := half_height * (frame.x / maxf(frame.y, 1.0))
	var fit_width := half_width * 0.9 / 2.78
	var fit_height := half_height * 0.75 / 0.98
	return clampf(minf(fit_width, fit_height), 0.15, 1.0)


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if should_show:
		push_uniforms()
	pass


## ---------------------------------------------------------------- pointer

func update_pointer(delta: float) -> void:
	var mouse := get_global_mouse_position()
	if not pointer_primed:
		last_pointer = mouse
		pointer_primed = true
	var speed := (mouse - last_pointer).length()
	last_pointer = mouse
	pointer = mouse
	# a fast hand bends space a little harder; the lens fades back as the hand settles
	pointer_strength = maxf(pointer_strength - delta * 1.1, minf(speed * 0.05, 1.0))
	if size.x > 2.0 and size.y > 2.0:
		pointer_parallax = ((mouse / size) - Vector2(0.5, 0.5)) * 2.0
	pass


## ---------------------------------------------------------------- agent events

func on_agent_start(_session_id: int) -> void:
	universe.rebirth()
	camera.snap_shot(GalaxyUniverse.Form.GALAXY)
	pointer_primed = false
	push_uniforms()
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	universe.finish()
	push_uniforms()
	if is_inside_tree():
		await get_tree().create_timer(GalaxyUniverse.end_animation_seconds()).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	universe.idle_time = 0.0
	universe.energy_target = minf(universe.energy_target + 0.1, 1.2)
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if chunk.is_empty():
		return
	universe.idle_time = 0.0
	universe.energy_target = clampf(universe.energy_target + float(chunk.length()) * 0.0025, 0.55, 1.25)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	universe.idle_time = 0.0
	pass


## Every tool call is one form: queued so a burst of fast tools plays out one morph at a time.
func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	universe.request_form_change()
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	universe.request_blast()
	pass
