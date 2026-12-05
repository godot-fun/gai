class_name Ephemeris
extends VisualEffect

## EPHEMERIS — the particle universe from `space/god-mode`, running behind the agent.
##
## Godot port of the WebGL piece: procedural forms (GALAXY, BLACK HOLE, DNA, NEBULA,
## SINGULARITY from the original, plus PULSAR, PLANET_RING, WORMHOLE, SUPERNOVA,
## GLOBULAR_CLUSTER, COSMIC_WEB, COMET, GALAXY_MERGER, STELLAR_STREAM, BIPOLAR_NEBULA,
## CORONA_LOOPS, DARK_NEBULA) assembled from per-particle seeds, framed by a per-form camera
## shot and lit by a lens, a bloom pass and an anamorphic flare.
##
## An ephemeris is a table of where each body will be, in order, at each moment; this effect is
## that table for an agent run — **every tool call advances the universe by one form** — and a
## morph always finishes before the next one starts, so a burst of fast tools never makes the
## swarm jump between shapes.
##
## What the port drops, on purpose:
##   * text — no title, telemetry, hint, chapter cards, form labels or reticle labels;
##   * audio — the synthesized WebAudio score is not ported;
##   * letterbox — no cinemascope bars, the frame keeps its full height;
##   * the global grade — bloom/flare/grain are additive and the lens composites back only
##     inside the disk around the horizon; nothing veils or tints the app.
##
## Light and dark pages: additive stars are invisible on white, so the swarm is drawn twice from
## the same `MultiMesh` — subtracted (`ep_ink.gdshader`) under everything, added
## (`ep_particle.gdshader`) above the backdrop. Each pass disappears where it cannot show. No
## layer reads `ThemeColor` or `VisualColor`: one palette, one intensity, whatever the theme.
##
## Layers, bottom to top:
##   0. the swarm as subtracted ink (light pages)         — ep_ink.gdshader       (subtractive)
##   1. deep space (dust gradient + far stars)            — ep_backdrop.gdshader  (additive)
##   2. the swarm (procedural forms)                      — ep_particle.gdshader  (additive)
##   3. foreground motes, always out of focus             — ep_motes.gdshader     (additive)
##   4. bloom, photon ring, shockwave, flare, grain       — ep_light.gdshader     (additive)
##   5. gravitational lens + event horizon                — ep_lens.gdshader      (masked)
##   6. form indicator, one mark per form (no text)       — EphemerisForms

const PARTICLE_SHADER: Shader = preload("res://agent/ui/visuals/ephemeris/ep_particle.gdshader")
const INK_SHADER: Shader = preload("res://agent/ui/visuals/ephemeris/ep_ink.gdshader")
const BACKDROP_SHADER: Shader = preload("res://agent/ui/visuals/ephemeris/ep_backdrop.gdshader")
const MOTE_SHADER: Shader = preload("res://agent/ui/visuals/ephemeris/ep_motes.gdshader")
const LIGHT_SHADER: Shader = preload("res://agent/ui/visuals/ephemeris/ep_light.gdshader")
const LENS_SHADER: Shader = preload("res://agent/ui/visuals/ephemeris/ep_lens.gdshader")

const STAR_COUNT_DESKTOP := 65536
const STAR_COUNT_MOBILE := 20000
const MOTE_COUNT_DESKTOP := 14
const MOTE_COUNT_MOBILE := 10

## Reference particle count the original's alpha scale is normalized against (256²).
const ALPHA_REFERENCE_COUNT := 65536
const POINT_SIZE := 2.3
## How hard the subtracted twin presses. Additive light is invisible on a white page, so on a
## light theme this pass is the whole picture; on a dark one it clamps to black and disappears.
const INK_SCALE := 1.0

var universe := EphemerisUniverse.new()
var camera := EphemerisCamera.new()
var forms := EphemerisForms.new()

var backdrop: ColorRect
var star_layer: MultiMeshInstance2D
var ink_layer: MultiMeshInstance2D
var light: ColorRect
var lens: ColorRect

var backdrop_material: ShaderMaterial
var particle_material: ShaderMaterial
var ink_material: ShaderMaterial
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
	camera.update(universe, dt, universe.time, EphemerisCamera.fit_distance(aspect), pointer_parallax, aspect < 0.9)
	push_uniforms()
	pass


## ---------------------------------------------------------------- layers

func build_layers() -> void:
	# the ink twin comes first: it subtracts from whatever the app painted, so it sits under the
	# backdrop and under the swarm's own light. Both layers share one MultiMesh: the same
	# particles, drawn twice with opposite blends.
	var swarm_mesh := build_multimesh(star_count())
	ink_material = ShaderMaterial.new()
	ink_material.shader = INK_SHADER
	ink_layer = make_particle_layer(swarm_mesh, ink_material)
	ink_layer.name = "Ink"

	backdrop_material = ShaderMaterial.new()
	backdrop_material.shader = BACKDROP_SHADER
	backdrop = make_surface("Backdrop", backdrop_material)

	particle_material = ShaderMaterial.new()
	particle_material.shader = PARTICLE_SHADER
	star_layer = make_particle_layer(swarm_mesh, particle_material)

	mote_material = ShaderMaterial.new()
	mote_material.shader = MOTE_SHADER
	var motes := MultiMeshInstance2D.new()
	motes.multimesh = build_multimesh(mote_count())
	motes.material = mote_material
	motes.name = "Motes"
	add_child(motes)

	light_material = ShaderMaterial.new()
	light_material.shader = LIGHT_SHADER
	light = make_surface("Light", light_material)

	lens_material = ShaderMaterial.new()
	lens_material.shader = LENS_SHADER
	lens = make_surface("Lens", lens_material)

	add_child(forms)
	pass


func make_surface(node_name: String, material: ShaderMaterial) -> ColorRect:
	var surface := ColorRect.new()
	surface.name = node_name
	surface.color = Color(1.0, 1.0, 1.0)
	surface.material = material
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(surface)
	return surface


func make_particle_layer(swarm_mesh: MultiMesh, material: ShaderMaterial) -> MultiMeshInstance2D:
	var instance := MultiMeshInstance2D.new()
	instance.multimesh = swarm_mesh
	instance.material = material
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
	var nebula_weight := universe.form_weight(EphemerisUniverse.Form.NEBULA)
	var hole_weight := universe.form_weight(EphemerisUniverse.BLACK_HOLE)
	var wormhole_weight := universe.form_weight(EphemerisUniverse.WORMHOLE)

	var particle_materials: Array[ShaderMaterial] = [particle_material, mote_material, ink_material]
	for material: ShaderMaterial in particle_materials:
		material.set_shader_parameter("fade", fade)
		material.set_shader_parameter("resolution", frame)
		material.set_shader_parameter("cam_pos", camera.cam_pos)
		material.set_shader_parameter("cam_right", camera.cam_right)
		material.set_shader_parameter("cam_up", camera.cam_up)
		material.set_shader_parameter("cam_forward", camera.cam_forward)
		material.set_shader_parameter("frame_center", center)
		material.set_shader_parameter("focal", focal)
		material.set_shader_parameter("uTime", universe.time)
		material.set_shader_parameter("uMorph", universe.morph)
		material.set_shader_parameter("uFormA", universe.form_a)
		material.set_shader_parameter("uFormB", universe.form_b)
		material.set_shader_parameter("uGalaxyAngle", universe.galaxy_angle)
		material.set_shader_parameter("uDiskTime", universe.disk_time)
		material.set_shader_parameter("uDnaAngle", universe.dna_angle)
		material.set_shader_parameter("uDnaTilt", 0.08 if portrait else 1.22)
		material.set_shader_parameter("uBirth", universe.birth)
		material.set_shader_parameter("uCollapse", universe.collapse)
		material.set_shader_parameter("uHorizon", universe.horizon_radius() * 0.95)
		material.set_shader_parameter("uConsume", universe.consume())
		material.set_shader_parameter("uBlast", universe.blast)
		material.set_shader_parameter("uBlastAge", universe.blast_age)
		material.set_shader_parameter("uEnergy", universe.flash * 0.2 + universe.pulse * 0.3)
		material.set_shader_parameter("uTurb", 0.12 + nebula_weight * 0.55)
		material.set_shader_parameter("uRecover", universe.recover)
		material.set_shader_parameter("uPointSize", POINT_SIZE)
		material.set_shader_parameter("uPixelRatio", 1.0)
		material.set_shader_parameter("uViewScale", view_scale)
		material.set_shader_parameter("uAlphaScale", 0.19 * sqrt(float(ALPHA_REFERENCE_COUNT) / float(star_count())))
		material.set_shader_parameter("uHoleViewZ", camera.origin_view_z())
		material.set_shader_parameter("uFocusDist", camera.cam_pos.length())
		# the long-lens black-hole shot stops down: an open aperture would smear its thin disk away
		# the wormhole stops down too: a blurred throat would read as a flat ring, not a tunnel
		material.set_shader_parameter("uAperture", 1.0 + nebula_weight * 0.9 + universe.collapse * 0.5 - hole_weight * 0.45 - wormhole_weight * 0.35)
		material.set_shader_parameter("uSpikes", (1.0 - hole_weight) * (1.0 - universe.collapse) * universe.recover)
		material.set_shader_parameter("uGaiFit", gai_fit)
		material.set_shader_parameter("uIntensity", EphemerisUniverse.smooth01(0.2, 1.0, universe.birth))
		material.set_shader_parameter("uInk", 0.0)
		material.set_shader_parameter("uInkScale", INK_SCALE)

	# only the swarm consumes the shell kick: the supernova's ejecta keep travelling outward
	# for a moment after a detonation instead of freezing with the rest of the frame. The ink
	# twin must move in lock step, or the two passes draw two different swarms.
	var shell_kick := minf(universe.shock_amp, 1.2)
	particle_material.set_shader_parameter("uShellKick", shell_kick)

	ink_material.set_shader_parameter("fade", fade)
	ink_material.set_shader_parameter("uShellKick", shell_kick)
	ink_material.set_shader_parameter("uInk", 1.0)
	ink_material.set_shader_parameter("uInkScale", INK_SCALE)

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
	for form in range(EphemerisUniverse.FORM_COUNT):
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
	pass


func set_visual_visible(show: bool, animated: bool) -> void:
	super.set_visual_visible(show, animated)
	if show:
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
	camera.snap_shot(EphemerisUniverse.Form.GALAXY)
	pointer_primed = false
	push_uniforms()
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	universe.finish()
	push_uniforms()
	if is_inside_tree():
		await get_tree().create_timer(EphemerisUniverse.end_animation_seconds()).timeout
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
