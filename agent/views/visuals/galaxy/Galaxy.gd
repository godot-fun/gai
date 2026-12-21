class_name Galaxy
extends VisualEffect

## A continuous spiral galaxy. Agent activity moves the camera and sends
## light along the arms. The alternate forms remain available for manual previews.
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
##   3. local stars and a young open cluster               — galaxy_motes.gdshader      (additive)
##   4. preserve detail in the underlying UI               — galaxy_reading.gdshader    (masked)
##   5. gravitational lens + event horizon                — galaxy_lens.gdshader       (masked)
##   6. bloom, photon ring, shockwave, flare, grain       — galaxy_light.gdshader      (additive)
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
const READING_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_reading.gdshader")
const LIGHT_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_light.gdshader")
const LIGHT_INK_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_light_ink.gdshader")
const LENS_SHADER: Shader = preload("res://agent/views/visuals/galaxy/galaxy_lens.gdshader")

const STAR_COUNT_DESKTOP := 65536
const STAR_COUNT_MOBILE := 20000
const MOTE_COUNT_DESKTOP := 24576
const MOTE_COUNT_MOBILE := 8192
const CLUSTER_COUNT_DESKTOP := 8192
const CLUSTER_COUNT_MOBILE := 2560

## Reference particle count the original's alpha scale is normalized against (256²).
const ALPHA_REFERENCE_COUNT := 65536
const POINT_SIZE := 2.3

var universe := GalaxyUniverse.new()
var camera := GalaxyCamera.new()

var backdrop: ColorRect
var star_layer: MultiMeshInstance2D
var motes: MultiMeshInstance2D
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
## are never rebuilt, so a theme switch costs one shader bind per layer.
func apply_theme() -> void:
	if backdrop_material == null:
		return
	backdrop_material.shader = backdrop_shader()
	particle_material.shader = particle_shader()
	mote_material.shader = mote_shader()
	light_material.shader = light_shader()
	push_uniforms()
	pass


func fade_in_seconds() -> float:
	return 0.8


func fade_out_seconds() -> float:
	return 0.6


func _process(delta: float) -> void:
	if not visible or size.x < 2.0 or size.y < 2.0:
		return
	var dt := minf(delta, 0.05)
	update_pointer(dt)
	advance_flight(dt)
	push_uniforms()
	pass


## Advance without drawing so the standalone preview can seek along the same route.
func advance_flight(delta: float) -> void:
	universe.update(delta)
	var aspect := size.x / maxf(size.y, 1.0)
	camera.update(universe, delta, universe.time, GalaxyCamera.fit_distance(aspect), pointer_parallax, aspect < 0.9)
	pass


## ---------------------------------------------------------------- layers

func build_layers() -> void:
	backdrop_material = ShaderMaterial.new()
	backdrop_material.shader = backdrop_shader()
	backdrop = make_surface("Backdrop", backdrop_material)
	RenderingServer.canvas_item_set_copy_to_backbuffer(backdrop.get_canvas_item(), true, Rect2())

	particle_material = ShaderMaterial.new()
	particle_material.shader = particle_shader()
	star_layer = make_particle_layer(star_count(), particle_material)

	mote_material = ShaderMaterial.new()
	mote_material.shader = mote_shader()
	motes = MultiMeshInstance2D.new()
	motes.multimesh = build_multimesh(mote_count() + cluster_count())
	motes.material = mote_material
	motes.name = "Motes"
	add_child(motes)

	var reading_material := ShaderMaterial.new()
	reading_material.shader = READING_SHADER
	make_surface("Readability", reading_material)

	# Both screen readers see the same backbuffer. Draw the rim after the lens
	# so the shadow cannot replace it with the original, unlit star field.
	lens_material = ShaderMaterial.new()
	lens_material.shader = LENS_SHADER
	lens = make_surface("Lens", lens_material)

	light_material = ShaderMaterial.new()
	light_material.shader = light_shader()
	light = make_surface("Light", light_material)
	set_lens_active(false)
	pass


## Recapture after restoring text so both optical passes see the stars.
## Only the first visible pass needs to request a second screen copy.
func set_lens_active(active: bool) -> void:
	lens.visible = active
	RenderingServer.canvas_item_set_copy_to_backbuffer(lens.get_canvas_item(), active, Rect2())
	RenderingServer.canvas_item_set_copy_to_backbuffer(light.get_canvas_item(), not active, Rect2())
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
	# Godot packs a 2D transform as two rows of four floats. Upload the
	# identity rows together to avoid almost 100,000 server calls at startup.
	var transforms := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
	var length := multimesh.instance_count * transforms.size()
	while transforms.size() < length:
		transforms.append_array(transforms.duplicate())
	transforms.resize(length)
	multimesh.buffer = transforms
	return multimesh


func star_count() -> int:
	return STAR_COUNT_MOBILE if OS.has_feature("mobile") else STAR_COUNT_DESKTOP


func mote_count() -> int:
	return MOTE_COUNT_MOBILE if OS.has_feature("mobile") else MOTE_COUNT_DESKTOP


func cluster_count() -> int:
	return CLUSTER_COUNT_MOBILE if OS.has_feature("mobile") else CLUSTER_COUNT_DESKTOP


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
	camera.frame_encounter(universe, aspect)
	var hole_strength := universe.hole_strength()
	var hole_radius := camera.hole_radius_normalized(frame.y) * universe.horizon_radius() * 0.95
	var shock_radius := camera.hole_radius_normalized(frame.y) * universe.shock_r
	var hole_center := center / frame
	# the word form is three letters wide: pull it back when the frame is too narrow for it
	var gai_fit := gai_word_fit(frame)
	var nebula_weight := universe.form_weight(GalaxyUniverse.Form.NEBULA)
	var hole_weight := universe.form_weight(GalaxyUniverse.BLACK_HOLE)
	var wormhole_weight := universe.form_weight(GalaxyUniverse.WORMHOLE)

	# All three layers share the projection and the foreground star's silhouette.
	for layer: ShaderMaterial in [backdrop_material, particle_material, mote_material]:
		layer.set_shader_parameter("fade", fade)
		layer.set_shader_parameter("cam_right", camera.cam_right)
		layer.set_shader_parameter("cam_up", camera.cam_up)
		layer.set_shader_parameter("cam_forward", camera.cam_forward)
		layer.set_shader_parameter("frame_center", center)
		layer.set_shader_parameter("focal", focal)
		layer.set_shader_parameter("uTime", universe.time)
		layer.set_shader_parameter("giant_body", camera.giant)
		layer.set_shader_parameter("companion_body", camera.companion)
		layer.set_shader_parameter("giant_light", camera.giant_light)
	particle_material.set_shader_parameter("uViewScale", view_scale)
	mote_material.set_shader_parameter("uViewScale", view_scale)
	particle_material.set_shader_parameter("cam_pos", camera.cam_pos)
	particle_material.set_shader_parameter("uBlast", universe.blast)
	particle_material.set_shader_parameter("uBlastAge", universe.blast_age)
	particle_material.set_shader_parameter("uFocusDist", camera.cam_pos.length())
	particle_material.set_shader_parameter("uAperture", 1.0 + nebula_weight * 0.9 + universe.collapse * 0.5 - hole_weight * 0.45 - wormhole_weight * 0.35)

	particle_material.set_shader_parameter("uMorph", universe.morph)
	particle_material.set_shader_parameter("uFormA", universe.form_a)
	particle_material.set_shader_parameter("uFormB", universe.form_b)
	particle_material.set_shader_parameter("uGalaxyAngle", universe.galaxy_angle)
	particle_material.set_shader_parameter("wave_radius", universe.wave_radius)
	particle_material.set_shader_parameter("uDiskTime", universe.disk_time)
	particle_material.set_shader_parameter("uDnaAngle", universe.dna_angle)
	particle_material.set_shader_parameter("uDnaTilt", 0.08 if portrait else 1.22)
	particle_material.set_shader_parameter("uBirth", universe.birth)
	particle_material.set_shader_parameter("uCollapse", universe.collapse)
	particle_material.set_shader_parameter("uHorizon", universe.horizon_radius() * 0.95)
	particle_material.set_shader_parameter("uConsume", universe.consume())
	particle_material.set_shader_parameter("uEnergy", universe.flash * 0.2 + universe.pulse * 0.3 + maxf(0.0, universe.energy - 0.55) * 0.22)
	particle_material.set_shader_parameter("uTurb", 0.12 + nebula_weight * 0.55)
	particle_material.set_shader_parameter("uRecover", universe.recover)
	particle_material.set_shader_parameter("uPointSize", POINT_SIZE)
	particle_material.set_shader_parameter("uAlphaScale", 0.19 * sqrt(float(ALPHA_REFERENCE_COUNT) / float(star_count())))
	particle_material.set_shader_parameter("uSpikes", universe.spike_strength())
	particle_material.set_shader_parameter("uGaiFit", gai_fit)
	particle_material.set_shader_parameter("immersion", camera.immersion)
	backdrop_material.set_shader_parameter("immersion", camera.immersion)
	for layer: ShaderMaterial in [backdrop_material, mote_material]:
		layer.set_shader_parameter("nursery_center", camera.nursery)
		layer.set_shader_parameter("nursery_light", camera.nursery_light)
		layer.set_shader_parameter("giant_heat", camera.giant_heat)
	motes.multimesh.visible_instance_count = -1 if camera.nursery_light > 0.0 else mote_count()
	mote_material.set_shader_parameter("field_count", mote_count())
	mote_material.set_shader_parameter("cluster_speed", camera.nursery_speed)
	mote_material.set_shader_parameter("flight_position", camera.flight_position)
	mote_material.set_shader_parameter("flight_velocity", camera.flight_velocity)
	mote_material.set_shader_parameter("uIntensity", universe.disk_weight() * (0.08 + 0.92 * camera.immersion))

	# only the swarm consumes the shell kick: the supernova's ejecta keep travelling outward
	# for a moment after a detonation instead of freezing with the rest of the frame
	particle_material.set_shader_parameter("uShellKick", minf(universe.shock_amp, 1.2))

	backdrop_material.set_shader_parameter("resolution", frame)
	backdrop_material.set_shader_parameter("cam_pos", camera.cam_pos)
	backdrop_material.set_shader_parameter("uGalaxyAngle", universe.galaxy_angle)
	backdrop_material.set_shader_parameter("disk_weight", universe.disk_weight())
	backdrop_material.set_shader_parameter("wave_radius", universe.wave_radius)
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
	var active := (hole_strength > 0.001 or pointer_strength > 0.001) and fade > 0.0
	if lens.visible != active:
		set_lens_active(active)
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
	var mouse := get_local_mouse_position()
	if not pointer_primed:
		last_pointer = mouse
		pointer_primed = true
	var speed := (mouse - last_pointer).length()
	last_pointer = mouse
	pointer = mouse
	# a fast hand bends space a little harder; the lens fades back as the hand settles
	pointer_strength = maxf(pointer_strength - delta * 1.1, minf(speed * 0.05, 1.0))
	if size.x > 2.0 and size.y > 2.0:
		pointer_parallax = (mouse / size).clamp(Vector2.ZERO, Vector2.ONE) * 2.0 - Vector2.ONE
	pass


## ---------------------------------------------------------------- agent events

func on_agent_start(_session_id: int) -> void:
	universe.rebirth()
	camera.snap_shot(GalaxyUniverse.Form.GALAXY)
	pointer_primed = false
	push_uniforms()
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	universe.pull_back()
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


## Tool bursts share the same travelling wave so the disk never flashes.
func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	universe.light_arms()
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	universe.light_arms()
	pass
