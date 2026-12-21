class_name Shells
extends VisualEffect

## A bipolar reinterpretation of amycardoso/creative-coding's Nebulae #4 "Shells" (Cat's Eye Nebula).
##
## The camera banks through a magnetic arch, watches the core collapse,
## is overtaken by a supernova shock and turns back to its expanding
## remnant. A second dive crosses the remnant and both rotating poles
## of its neutron star. Pulling away reveals a companion in a tightening
## orbit. After the kilonova the lens passes through the outflow, skims
## the accretion disk of the collapsed core and watches starlight bend.
##
## Each shell travels out from a precessing centre, swells unevenly and
## thins as it ages, so the rings are a record of the rhythm. One loop of the shader phase is one
## period. Four periods carry the tilted dust torus through a complete precession.
## Along each ray the volume shader accumulates absorption and emission around the
## projected shells. GPU particles share that frame and stream out along both poles.
##
## The winds, dust lanes and nested shock fronts share a gas target that adapts to GPU
## time and updates at 30 Hz in repose and 60 Hz in flight. A full-resolution
## composite resolves the photosphere, prominences and star field every frame. The chat stays sharp and
## keeps its own contrast through an edge mask around text and icons. The
## fade of [VisualEffect] is folded into the composite by hand because that pass replaces the
## screen instead of blending over it.
##
## The sky is a separate six-layer star field in the composite pass: every layer drifts at its own
## speed on [member star_time] (so it parallaxes like a real star field and never jumps when the
## nebula loop wraps) and every star twinkles at its own rate. Gas hides the stars behind it.
##
## Event vocabulary:
## - Start: a fresh seed, so every run draws its own star, shell count, spacing and precession.
## - Streaming: pressure gradually bends the advancing shock fronts.
## - Turn and finished message: the gas churns a little harder. Nothing brightens: a pulse in
##   brightness would read as a regular blink that has nothing to do with the shell rhythm.
## - Tool call: a blue knot travels to the anchor. The result sends a warm knot back.
## - Tool error: the nebula shifts to the error tint.
## - End: the gas settles as [VisualControl] fades the overlay out.

const SHELLS_SHADER: Shader = preload("res://agent/views/visuals/shells/Shells.gdshader")
const EJECTA_SHADER: Shader = preload("res://agent/views/visuals/shells/ShellEjecta.gdshader")
const COMPOSITE_SHADER: Shader = preload("res://agent/views/visuals/shells/ShellsComposite.gdshader")
const LightBending := preload("res://agent/views/visuals/shells/LightBending.gd")
## Start with a conservative gas budget. A sustained low GPU time allows
## the filaments to be resolved at native size, up to a 4K target.
const NEBULA_SCALE := 0.75
const NEBULA_PIXEL_BUDGET := 1440.0 * 810.0
const MAX_GAS_PIXELS := 3840.0 * 2160.0
const TIMING_WINDOW := 45
const RESOLUTION_STEP := 0.75
const MIN_QUALITY := RESOLUTION_STEP * RESOLUTION_STEP
## Spend the extra gas frames on the dolly and both turns, where foreground
## dust and the shell rim can move many pixels in one display frame.
const NEBULA_FRAMES_PER_SECOND := 30.0
const FLIGHT_FRAMES_PER_SECOND := 60.0
const NEBULA_MIN_SIZE := 64.0
## One loop is one mass-loss period: a shell is born at the centre as the oldest dissolves.
const LOOP_SECONDS := 21.0
const PRECESSION_SECONDS := LOOP_SECONDS * 4.0
const PULSAR_SECONDS := LOOP_SECONDS * 2.0
const KILONOVA_SECONDS := LOOP_SECONDS * 2.0
const HORIZON_SECONDS := LOOP_SECONDS * 2.0
const JOURNEY_SECONDS := PRECESSION_SECONDS + PULSAR_SECONDS + KILONOVA_SECONDS + HORIZON_SECONDS
const REVEAL_SECONDS := 114.0
const CONTACT_SECONDS := 138.0
## Sum of both tidally elongated equatorial radii at contact.
const CONTACT_DISTANCE := 2.28
## Times relative to the start of the dive. An odd half-turn count
## between the two crossings brings the opposite pole to the observer.
const NORTH_PASS := 19.0
const SOUTH_PASS := 28.0
## A short, fixed exposure keeps fine detail legible at any refresh rate.
const SHUTTER_SECONDS := 1.0 / 240.0
## Latitude of the magnetic north pole relative to the spin equator.
const POLE_LATITUDE := 0.53
const CORE_RADIUS := 0.0002
const SCHWARZSCHILD_RADIUS := 0.68 * CORE_RADIUS
const RETURN_SECONDS := CONTACT_SECONDS + 8.0
const SHADOW_SECONDS := 151.5
## Time, orbital radius in Schwarzschild radii, and logarithmic radial
## speed. The two endpoints are matched to the incoming and outgoing shots.
const FLYBY := [
	Vector3(148.5, 0.0, 0.0), Vector3(156.0, 28.5, -0.14),
	Vector3(162.0, 16.3, -0.069), Vector3(169.0, 9.52, -0.091),
	Vector3(174.0, 6.42, -0.041), Vector3(180.0, 5.38, 0.0),
	Vector3(185.0, 7.1, 0.128), Vector3(191.0, 17.0, 0.17),
	Vector3(196.0, 69.0, 0.39), Vector3(203.0, 2000.0, 0.45),
	Vector3(JOURNEY_SECONDS, 0.0, 0.0)
]
## The shock and all ejecta use this instant as their common time origin.
const BREAKOUT_SECONDS := 55.0
const VOLUME_SIZE := 64
const EJECTA_COUNT := 2600
const DUST_COUNT := 1800
## Reuse these slots for coronal rain, shell fragments, winds and merger debris.
const TRACER_COUNT := 12000
## The shader has this many jet slots; older jets are dropped first.
const MAX_SPOTS := 8
## A jet keeps expanding for this long, then it is gone from the gas.
const SPOT_LIFE_SECONDS := 3.2
const FLIGHT_SECONDS := 0.64
const SPOT_MERGE_DISTANCE := 0.06
const ACTIVITY_DECAY_PER_SECOND := 0.45
const PRESSURE_RESPONSE := 5.0
const FAILURE_DECAY_PER_SECOND := 0.6
## [constant SimulationEffect.stream_energy_for_length] tops out near 0.045 per chunk; scale it
## so a steady stream holds the gas thick without saturating on one long chunk.
const STREAM_ACTIVITY_GAIN := 6.0
const TURN_LOAD := 0.35
const COMPLETE_LOAD := 0.25
## The gas is added onto the screen, so the reference colours arrive at full strength while the
## interface underneath keeps all of its own contrast.
const DARK_GLOW_GAIN := 1.0
## Light themes cannot be brightened, so the same nebula is blended in as ink instead, and the
## star field is dropped: paper has no night sky.
const LIGHT_INK_STRENGTH := 0.62
const DARK_STAR_STRENGTH := 1.0
## The reference palette, kept verbatim on dark themes.
const SHELL_COLD_COLOR := Color(0.60, 0.04, 0.10)
const SHELL_HOT_COLOR := Color(0.90, 0.30, 0.05)
const FOG_COLOR := Color(0.05, 0.62, 0.62)
const CORE_COLOR := Color(0.95, 0.38, 0.42)
const HOT_CORE_COLOR := Color(0.30, 0.65, 1.0)
const SEED_MIN := 1
const SEED_MAX := 996


class Spot extends RefCounted:
	var center: Vector2
	var age: float = 0.0
	var strength: float = 1.0
	var impact_delay: float = 0.0
	var returning: bool = false


static var turbulence: ImageTexture3D

var nebula_viewport: SubViewport
var nebula_surface: ColorRect
var shell_material: ShaderMaterial
var ejecta: MultiMeshInstance2D
var ejecta_material: ShaderMaterial
var composite_rect: ColorRect
var composite_material: ShaderMaterial
var paths_bound := false
## Seconds since the gas pass was last rendered.
var nebula_age: float = 0.0
var gas_quality := 1.0
var timing_samples := 0
var gas_milliseconds := 0.0
var fast_windows := 0
## Seconds since the run started; the star field drifts and twinkles on this clock, which is
## independent of the loop phase so a wrap never jumps the sky. Also drives precession.
var star_time: float = 0.0
## The preview can slow the physical clock while gas still renders at display cadence.
var playback_rate := 1.0
## Loop phase in [0, 1); advanced by [method step], never by the shader clock.
var phase: float = 0.0
var nebula_seed: float = 3.0
var activity: float = 0.0
var pressure: float = 0.0
var failure_tint: float = 0.0
var spots: Array[Spot] = []


func _ready() -> void:
	super._ready()
	build_surface()
	RenderingServer.viewport_set_measure_render_time(nebula_viewport.get_viewport_rid(), true)
	update_render_size()
	update_theme_presentation()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_resized() -> void:
	update_render_size()
	pass


## A repeating lattice sampled with trilinear filtering by the volume pass.
## Frequency one puts uncorrelated values on the texels. The sampler interpolates them.
static func volume_texture() -> ImageTexture3D:
	if turbulence == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_VALUE
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.frequency = 1.0
		var slices := noise.get_image_3d(VOLUME_SIZE, VOLUME_SIZE, VOLUME_SIZE)
		turbulence = ImageTexture3D.new()
		var error := turbulence.create(Image.FORMAT_L8, VOLUME_SIZE, VOLUME_SIZE, VOLUME_SIZE, false, slices)
		assert(error == OK)
	return turbulence


func build_surface() -> void:
	nebula_viewport = SubViewport.new()
	nebula_viewport.name = "NebulaViewport"
	nebula_viewport.disable_3d = true
	nebula_viewport.transparent_bg = false
	# Float targets keep the long, dark gradients of the nebula free of banding.
	nebula_viewport.use_hdr_2d = true
	nebula_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(nebula_viewport)
	nebula_surface = ColorRect.new()
	nebula_surface.name = "NebulaSurface"
	nebula_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shell_material = ShaderMaterial.new()
	shell_material.shader = SHELLS_SHADER
	shell_material.set_shader_parameter("turbulence", volume_texture())
	nebula_surface.material = shell_material
	nebula_viewport.add_child(nebula_surface)

	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = QuadMesh.new()
	batch.instance_count = EJECTA_COUNT + DUST_COUNT + TRACER_COUNT
	# Upload every identity before restricting the draw range. Per-instance
	# updates on the compatibility renderer can skip hidden buffer pages,
	# leaving later tracers with a zero transform when they become visible.
	var transforms := PackedFloat32Array()
	transforms.resize(batch.instance_count * 8)
	for index in batch.instance_count:
		transforms[index * 8] = 1.0
		transforms[index * 8 + 5] = 1.0
	batch.buffer = transforms
	batch.visible_instance_count = EJECTA_COUNT + DUST_COUNT
	ejecta = MultiMeshInstance2D.new()
	ejecta.name = "Ejecta"
	ejecta.multimesh = batch
	ejecta_material = ShaderMaterial.new()
	ejecta_material.shader = EJECTA_SHADER
	ejecta_material.set_shader_parameter("wind_count", EJECTA_COUNT)
	ejecta_material.set_shader_parameter("tracer_start", EJECTA_COUNT + DUST_COUNT)
	ejecta.material = ejecta_material
	nebula_viewport.add_child(ejecta)

	composite_material = ShaderMaterial.new()
	composite_material.shader = COMPOSITE_SHADER
	composite_material.set_shader_parameter("turbulence", volume_texture())
	paths_bound = false
	composite_material.set_shader_parameter("nebula_tex", nebula_viewport.get_texture())
	composite_rect = ColorRect.new()
	composite_rect.name = "ShellsComposite"
	composite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	composite_rect.material = composite_material
	add_child(composite_rect)
	pass


func fade_in_seconds() -> float:
	return 0.5


func fade_out_seconds() -> float:
	return 0.6


func on_agent_start(_session_id: int) -> void:
	nebula_seed = float(randi_range(SEED_MIN, SEED_MAX))
	star_time = 0.0
	phase = 0.0
	pressure = 0.0
	nebula_age = 0.0
	activity = 0.0
	failure_tint = 0.0
	spots.clear()
	render_nebula()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	activity = 0.0
	if StringUtils.is_not_blank(error_message):
		failure_tint = 1.0
	pass


func on_turn_start(_session_id: int) -> void:
	activity = SimulationEffect.combine_energy(activity, TURN_LOAD)
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := SimulationEffect.stream_energy_for_length(chunk.length())
	activity = SimulationEffect.combine_energy(activity, clampf(energy * STREAM_ACTIVITY_GAIN, 0.0, 0.6))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	activity = SimulationEffect.combine_energy(activity, COMPLETE_LOAD)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	spawn_spot(SimulationEffect.tool_anchor(tool_name), 1.0, FLIGHT_SECONDS)
	activity = SimulationEffect.combine_energy(activity, 0.4)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	var anchor := SimulationEffect.tool_anchor(tool_name)
	spawn_spot(anchor, 1.0, 0.0, true)
	if agent_tool_result.is_error:
		failure_tint = 1.0
		for index in range(3):
			spawn_spot(anchor + Vector2.from_angle(float(index) * TAU / 3.0) * (1.1 * SPOT_MERGE_DISTANCE), 0.7)
	pass


func _process(delta: float) -> void:
	if not visible or shell_material == null:
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	step(safe_delta * playback_rate)
	nebula_age += safe_delta
	var interval := gas_interval(star_time)
	if nebula_age >= interval or is_equal_approx(nebula_age, interval):
		# Preserve sub-frame time on fast displays and drop missed frames after a stall.
		nebula_age = fmod(maxf(nebula_age - interval, 0.0), interval)
		sample_gas_time(RenderingServer.viewport_get_measured_render_time_gpu(nebula_viewport.get_viewport_rid()))
		render_nebula()
	else:
		apply_star_state()
	pass


static func gas_interval(seconds: float) -> float:
	var time := fposmod(seconds, JOURNEY_SECONDS)
	return 1.0 / FLIGHT_FRAMES_PER_SECOND if time >= 11.0 else 1.0 / NEBULA_FRAMES_PER_SECOND


## Advances the sky, the loop phase, the one-shot controls and the age of the jets.
func step(delta: float) -> void:
	star_time += delta
	phase = fmod(phase + delta / LOOP_SECONDS, 1.0)
	activity = maxf(activity - ACTIVITY_DECAY_PER_SECOND * delta, 0.0)
	# Ease chunk impulses into the wind so a burst of tokens cannot snap the outer rims.
	pressure = lerpf(pressure, activity, 1.0 - exp(-PRESSURE_RESPONSE * delta))
	failure_tint = maxf(failure_tint - FAILURE_DECAY_PER_SECOND * delta, 0.0)
	if spots.is_empty():
		return
	var alive: Array[Spot] = []
	for spot: Spot in spots:
		spot.age += delta
		if spot.age < SPOT_LIFE_SECONDS:
			alive.append(spot)
	spots = alive
	pass


## Throws a jet at [param center] in viewport UV; a jet already there is reignited in place.
func spawn_spot(center: Vector2, strength: float, delay: float = 0.0, returning: bool = false) -> Spot:
	for spot: Spot in spots:
		if spot.center.distance_to(center) < SPOT_MERGE_DISTANCE:
			# A quick result waits for the outbound knot before travelling back.
			spot.impact_delay = maxf(spot.impact_delay - spot.age, 0.0) if returning else delay
			spot.returning = returning
			spot.age = 0.0
			spot.strength = maxf(spot.strength, strength)
			return spot
	if spots.size() >= MAX_SPOTS:
		spots.pop_front()
	var spot := Spot.new()
	spot.center = center
	spot.strength = strength
	spot.impact_delay = delay
	spot.returning = returning
	spots.append(spot)
	return spot


## The photosphere and background sky follow the display clock between gas updates.
func apply_star_state(include_gas: bool = false) -> void:
	if composite_material == null:
		return
	var camera := camera_at(star_time, size.x / maxf(1.0, size.y))
	var attitude := attitude_at(camera)
	var radii := radii_at(camera.w)
	var seconds := fposmod(star_time, JOURNEY_SECONDS)
	if not paths_bound and seconds >= REVEAL_SECONDS:
		var budget := LightBending.COLUMNS if seconds >= SHADOW_SECONDS else 6
		if LightBending.prepare(budget):
			shell_material.set_shader_parameter("light_paths", LightBending.texture())
			composite_material.set_shader_parameter("light_paths", LightBending.texture())
			paths_bound = true
	var pulsar := pulsar_at(seconds - PRECESSION_SECONDS)
	var binary := binary_at(seconds - REVEAL_SECONDS)
	var sweep := pulsar_at(pulsar.x + SHUTTER_SECONDS).z - pulsar.z if pulsar.x >= 0.0 else 0.0
	apply_camera(composite_material, camera, attitude, radii, pulsar, binary)
	composite_material.set_shader_parameter("angular_exposure", sweep)
	composite_material.set_shader_parameter("star_time", star_time)
	composite_material.set_shader_parameter("star_seed", nebula_seed)
	if not include_gas:
		return
	var tracers := (seconds > 27.0 and seconds < 73.0) or (pulsar.x > 0.0 and seconds < 193.0)
	var count := -1 if tracers else EJECTA_COUNT + DUST_COUNT
	if ejecta.multimesh.visible_instance_count != count:
		ejecta.multimesh.visible_instance_count = count
	# Keep the remnant turning gently during the final orbit. The angular
	# velocity at each end matches the preceding four wind periods.
	var wind := seconds / PRECESSION_SECONDS if pulsar.x < 0.0 else 0.5 / TAU * sin(TAU * pulsar.x / PULSAR_SECONDS)
	for layer: ShaderMaterial in [shell_material, ejecta_material]:
		apply_camera(layer, camera, attitude, radii, pulsar, binary)
		layer.set_shader_parameter("phase", phase)
		layer.set_shader_parameter("precession_phase", fposmod(wind, 1.0))
		layer.set_shader_parameter("seed", nebula_seed)
		layer.set_shader_parameter("failure_tint", failure_tint)
	pass


## Renders the gas once; the back buffer keeps showing that texture until the next update.
func render_nebula() -> void:
	apply_shader_state()
	nebula_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


## Keep the lens, plasma and shock front on the same clock. Radii are in
## nebula coordinates, even during the time-lapse of the giant's expansion.
static func radii_at(journey: float) -> Vector2:
	var cycle := minf(1.0, journey * JOURNEY_SECONDS / PRECESSION_SECONDS)
	var ignition := smoothstep(0.10, 0.31, cycle)
	var giant := smoothstep(0.39, 0.62, cycle)
	var age := cycle * PRECESSION_SECONDS - BREAKOUT_SECONDS
	var collapse := smoothstep(-0.90, -0.10, age)
	var precursor := 0.0036 * smoothstep(-2.35, -1.10, age)
	var radius := lerpf(0.003 + 0.013 * ignition + 0.020 * giant + precursor, 0.00038, collapse)
	radius -= (0.00038 - CORE_RADIUS) * smoothstep(0.84, 1.0, cycle) + (0.003 - CORE_RADIUS) * (1.0 - smoothstep(0.0, 0.10, cycle))
	# The fast front crosses the moving lens first. As it decelerates the
	# lens catches up and escapes. The old remnant persists across the loop.
	# Briefly stretch the first moments of the explosion. Recover the
	# flight clock as the front is about to reach the observer.
	var elapsed := fposmod(age, PRECESSION_SECONDS)
	var expansion := elapsed * lerpf(0.44, 1.0, smoothstep(1.65, 3.6, elapsed))
	var wall := 0.0016 + 0.52 * (1.0 - exp(-0.127 * expansion))
	return Vector2(radius, wall)


## Interpolate altitude above the growing star in log space. The path is
## wider on portrait displays until the camera turns to follow the limb.
static func camera_at(seconds: float, aspect: float) -> Vector4:
	var time := fposmod(seconds, JOURNEY_SECONDS)
	var journey := time / JOURNEY_SECONDS
	if time >= PRECESSION_SECONDS:
		return pulsar_camera(time - PRECESSION_SECONDS, aspect, journey)
	var cycle := time / PRECESSION_SECONDS
	var angle := TAU * cycle
	var approach := 0.5 - 0.5 * cos(angle)
	var wide := smoothstep(0.65, 1.6, aspect)
	var closest := lerpf(0.128, 0.076, maxf(wide, smoothstep(46.0, 56.0, time)))
	var distance := exp(lerpf(log(1.13), log(closest), approach))
	var skim := smoothstep(24.0, 36.0, time) * (1.0 - smoothstep(47.0, 55.5, time))
	var radius := radii_at(journey).x
	var clearance := 0.017 + 0.015 * (1.0 - wide) + 0.011 * smoothstep(0.0, 6.0, absf(time - 43.5))
	distance = radius + exp(lerpf(log(distance - radius), log(radius * clearance), skim))
	var wake := smoothstep(58.5, 62.0, time) * (1.0 - smoothstep(63.0, 67.0, time))
	distance *= 1.0 - 0.18 * wake
	var x := sin(angle * 2.0 + 0.85) * lerpf(0.11 * aspect, 0.342, wide)
	var y := sin(angle * 3.0) * (0.10 - 0.052 * approach)
	var pan := approach * (1.0 - smoothstep(24.0, 35.0, time)) + 0.48 * smoothstep(48.0, 53.0, time) * (1.0 - smoothstep(53.0, 57.0, time))
	return Vector4(distance, x * pan, y * pan, journey)


## Travel through several orders of magnitude of scale. The moving
## optical centre keeps the bright core framed as filaments pass nearby.
static func pulsar_camera(age: float, aspect: float, journey: float) -> Vector4:
	var wide := smoothstep(0.55, 1.6, aspect)
	var dive := smoothstep(0.0, 17.4, age)
	var orbit := 4.8 - 1.68 * smoothstep(16.7, 23.6, age) + 2.74 * smoothstep(24.6, 31.0, age)
	var closest := CORE_RADIUS * orbit * lerpf(1.16, 1.0, wide)
	var distance := exp(lerpf(log(1.13), log(closest), dive))
	var pan := smoothstep(0.0, 4.8, age)
	var x := lerpf(0.058, 0.163, wide) * sin(0.39 * age - 0.71)
	var y := 0.061 * cos(0.52 * age + 0.43)
	if age >= REVEAL_SECONDS - PRECESSION_SECONDS:
		var origin := Vector3(closest / CORE_RADIUS, x, y)
		return binary_camera(age - (REVEAL_SECONDS - PRECESSION_SECONDS), aspect, journey, origin)
	return Vector4(distance, x * pan, y * pan, journey)


## The camera starts on the pulsar. Tracking shifts to the barycentre
## as the second star enters the frame. The pullback reveals the orbit
## before the lens follows it inward to first contact.
static func binary_camera(age: float, aspect: float, journey: float, origin: Vector3) -> Vector4:
	var wide := smoothstep(0.55, 1.6, aspect)
	var orbit := binary_at(age)
	var distance := (1.28 * orbit.y + 3.8) * lerpf(1.38, 1.0, wide)
	var offset := Vector2(origin.y, origin.z) * (1.0 - smoothstep(0.0, 6.0, age))
	if orbit.x > 0.0:
		# Arrest the recoil as the approaching wall overtakes the camera.
		var t := minf(orbit.x, 10.5)
		var travel := t * t / 3.2 if t < 1.6 else t - 0.8
		travel -= pow(maxf(0.0, t - 8.0), 2.0) / 5.0
		var contact := (1.28 * CONTACT_DISTANCE + 3.8) * lerpf(1.38, 1.0, wide)
		distance = exp(lerpf(log(contact), log(1.13 / CORE_RADIUS), travel / 25.2))
		var drift := smoothstep(0.0, 5.0, t) * (1.0 - smoothstep(8.0, 14.0, orbit.x))
		offset = Vector2(sin(0.34 * t) * 0.083 * wide, cos(0.32 * t) * 0.049) * drift
		if orbit.x >= 8.0:
			var seconds := orbit.x + CONTACT_SECONDS
			offset += horizon_framing(seconds, wide)
			if seconds >= FLYBY[0].x:
				return Vector4(flyby_distance(seconds, distance * CORE_RADIUS, wide), offset.x, offset.y, journey)
	distance = lerpf(origin.x, distance, smoothstep(0.0, 7.0, age))
	return Vector4(distance * CORE_RADIUS, offset.x, offset.y, journey)


## Cubic Hermite interpolation in log distance keeps radial velocity
## continuous from the expanding ejecta down to the inner disk.
static func flyby_distance(seconds: float, entry: float, wide: float) -> float:
	var unit := SCHWARZSCHILD_RADIUS * lerpf(1.36, 1.0, wide)
	for i in range(1, FLYBY.size()):
		var finish: Vector3 = FLYBY[i]
		if seconds > finish.x:
			continue
		var start: Vector3 = FLYBY[i - 1]
		var span := finish.x - start.x
		var t := clampf((seconds - start.x) / span, 0.0, 1.0)
		var a := log(entry if i == 1 else start.y * unit)
		var b := log(1.13 if i == FLYBY.size() - 1 else finish.y * unit)
		var tangent := span * t * (1.0 - t) * lerpf(start.z, -finish.z, t)
		return exp(lerpf(a, b, t * t * (3.0 - 2.0 * t)) + tangent)
	return 1.13


## Let the near side of the disk fill the foreground, then follow the
## brighter limb across the frame during the closest pass.
static func horizon_framing(seconds: float, wide: float) -> Vector2:
	var t := seconds - RETURN_SECONDS
	var x := -0.13 * smoothstep(0.0, 10.0, t) + 0.23 * smoothstep(10.0, 21.0, t)
	x += 0.24 * smoothstep(21.0, 33.0, t) - 0.56 * smoothstep(33.0, 44.0, t)
	var y := 0.077 * smoothstep(0.0, 9.5, t) - 0.084 * smoothstep(10.0, 18.0, t)
	y += 0.134 * smoothstep(18.0, 31.0, t) - 0.18 * smoothstep(32.0, 41.0, t)
	return Vector2(x * lerpf(0.12, 1.0, wide), y) * (1.0 - smoothstep(44.0, 55.0, t))


static func horizon_at(seconds: float, radius: float) -> Vector3:
	var reveal := smoothstep(SHADOW_SECONDS, 157.0, seconds) * (1.0 - smoothstep(193.5, 200.0, seconds))
	return Vector3(seconds - RETURN_SECONDS, radius / SCHWARZSCHILD_RADIUS, reveal)


## Seconds from contact, centre separation in stellar radii, true
## longitude, angular speed. The orbit is time-compressed. Let d^(3/2)
## fall linearly so Kepler's angular speed is proportional to 1 / rate.
## Integrating it analytically keeps the orbit identical at any frame rate.
static func binary_at(age: float) -> Vector4:
	const START_DISTANCE := 11.8
	const OMEGA := 0.578
	const INSPIRAL := CONTACT_SECONDS - REVEAL_SECONDS
	var elapsed := age - INSPIRAL
	var k := (1.0 - pow(CONTACT_DISTANCE / START_DISTANCE, 1.5)) / INSPIRAL
	var rate := 1.0 - k * clampf(age, 0.0, INSPIRAL)
	var separation := START_DISTANCE * pow(rate, 2.0 / 3.0)
	var start := TAU * smoothstep(0.0, PULSAR_SECONDS, REVEAL_SECONDS - PRECESSION_SECONDS)
	var longitude := start + 1.28 - OMEGA * log(rate) / k
	var speed := OMEGA / rate
	if elapsed > 0.0:
		separation *= 1.0 - smoothstep(0.0, 0.39, elapsed)
		# A final fraction of a turn, then the ejecta coast outward.
		longitude += speed * 0.25 * (1.0 - exp(-4.0 * elapsed))
		speed *= exp(-4.0 * elapsed)
	return Vector4(elapsed, separation, longitude, speed)


## Ease the observer's angular motion through the two alignments with
## background stars. Keep moving radially while the two images join.
static func alignment_time(time: float) -> float:
	if time <= RETURN_SECONDS:
		return time
	if time < 157.0:
		# Head into the flow along a radius as the nearest sheets pass.
		var crossing := time - 151.5
		return time - 0.84 * crossing * (1.0 - smoothstep(0.81, 5.5, absf(crossing)))
	var blue := time - 164.6
	var cyan := time - 190.5
	return time - 0.83 * blue * exp(-0.38 * blue * blue) - 0.86 * cyan * exp(-0.69 * cyan * cyan)


## Time after the look back, observer longitude, stellar spin. Slow the
## apparent rotation at closest approach to resolve each lighthouse pass.
static func pulsar_at(age: float) -> Vector3:
	if age < 0.0:
		return Vector3(age, 0.0, 0.0)
	var longitude := TAU * smoothstep(0.0, PULSAR_SECONDS, age)
	var orbit_age := alignment_time(age + PRECESSION_SECONDS) - PRECESSION_SECONDS
	longitude += TAU * smoothstep(0.0, KILONOVA_SECONDS, orbit_age - PULSAR_SECONDS)
	longitude += TAU * smoothstep(82.0, 118.0, orbit_age)
	var phase_angle := PI * (age - NORTH_PASS)
	var alignment := minf(absf(age - NORTH_PASS), absf(age - SOUTH_PASS))
	var slowdown := 0.318 * exp(-0.81 * alignment * alignment)
	var before := minf(age - 15.0, 0.0)
	var after := clampf(age - 31.0, 0.0, 2.0)
	var spin := phase_angle - slowdown * sin(2.0 * phase_angle) + 0.21 * (after * after - before * before)
	spin += 0.84 * maxf(0.0, age - 33.0)
	return Vector3(age, longitude, spin + longitude)


## Both polar caps, the jets and the light scattered off the remnant
## share a single rotating unit vector in world space.
static func magnetic_axis(spin: float) -> Vector3:
	var r := cos(POLE_LATITUDE)
	return Vector3(-r * sin(spin), sin(POLE_LATITUDE), r * cos(spin))


## Integrate a smooth angular velocity ramp at both ends of the turn.
## A short cruise through the middle avoids whipping past the gas wall.
static func outward_turn(time: float) -> float:
	const RAMP := 0.21
	var progress := clampf(inverse_lerp(58.85, 64.0, time), 0.0, 1.0)
	var edge := minf(progress, 1.0 - progress)
	var arc := edge - 0.5 * RAMP
	if edge < RAMP:
		var t := edge / RAMP
		arc = RAMP * t * t * t * (1.0 - 0.5 * t)
	arc /= 1.0 - RAMP
	return arc if progress <= 0.5 else 1.0 - arc


## Meridian, pitch, bank and yaw, in radians. The arch stands on the zero
## meridian. The pitch follows the true tangent, so the horizon stays in
## view while the lens is climbing or descending. Both turns face right.
static func attitude_at(camera: Vector4) -> Vector4:
	var time := camera.w * JOURNEY_SECONDS
	if time >= PRECESSION_SECONDS:
		var age := time - PRECESSION_SECONDS
		var gain := smoothstep(0.0, 17.5, age) * (1.0 - smoothstep(31.0, PULSAR_SECONDS, age))
		var latitude := POLE_LATITUDE * cos(PI * (age - NORTH_PASS) / (SOUTH_PASS - NORTH_PASS))
		var bank := 0.29 + 0.26 * sin(0.31 * age - 0.76)
		if time >= REVEAL_SECONDS:
			var incline := -0.42 - 0.70 * smoothstep(121.0, 131.0, time) + 0.34 * smoothstep(133.0, CONTACT_SECONDS, time)
			var roll := 0.35 - 0.79 * smoothstep(119.0, 129.0, time) + 0.68 * smoothstep(130.0, 139.0, time)
			incline += 0.45 * smoothstep(CONTACT_SECONDS, RETURN_SECONDS, time)
			var aim := alignment_time(time)
			incline += 0.73 * smoothstep(RETURN_SECONDS, 155.0, aim) - 0.34 * smoothstep(155.0, 171.0, aim)
			incline += 0.023 * smoothstep(165.0, 172.0, aim) * (1.0 - smoothstep(177.0, 183.0, aim))
			incline += 0.47 * smoothstep(178.0, 191.0, aim) - 0.32 * smoothstep(191.0, 202.0, aim)
			roll += 0.32 * smoothstep(139.0, 145.0, time) - 0.82 * smoothstep(145.0, 157.0, time)
			roll += 0.36 * smoothstep(157.0, 167.0, time) - 0.25 * smoothstep(167.0, 174.0, time)
			roll += 0.41 * smoothstep(174.0, 182.0, time) - 0.61 * smoothstep(182.0, 193.0, time)
			latitude = lerpf(latitude, incline, smoothstep(REVEAL_SECONDS, 119.0, time))
			bank = lerpf(bank, roll, smoothstep(REVEAL_SECONDS, 120.0, time))
			gain = 1.0 - smoothstep(196.0, JOURNEY_SECONDS, time)
		return Vector4(latitude * gain, 0.0, bank * gain, TAU)
	var follow := smoothstep(24.0, 34.0, time) * (1.0 - smoothstep(48.0, 55.0, time))
	var meridian := (time - 43.5) * 0.033 * smoothstep(21.0, 33.0, time) * (1.0 - smoothstep(49.0, 58.0, time))
	var horizon := asin(clampf(radii_at(camera.w).x / camera.x, 0.0, 1.0))
	# Track the luminous underside overhead, then pick up the far horizon.
	var glance := smoothstep(36.0, 40.8, time) * (1.0 - smoothstep(40.8, 45.1, time))
	var pitch := horizon + 0.092 * sin((time - 33.0) * 0.43) + 0.81 * glance
	var bank := 0.12 * sin((time - 33.0) * 0.48) - 0.035
	# Hold on the epicentre until the blast has passed the camera.
	var yaw := PI * (outward_turn(time) + smoothstep(68.0, 77.0, time))
	var roll := -0.095 * smoothstep(58.6, 60.5, time) * (1.0 - smoothstep(61.0, 64.5, time))
	return Vector4(meridian, pitch * follow, bank * follow + roll, yaw)


static func apply_camera(layer: ShaderMaterial, camera: Vector4, attitude: Vector4, radii: Vector2, pulsar: Vector3, binary: Vector4) -> void:
	var stellar_time := minf(camera.w * JOURNEY_SECONDS, PRECESSION_SECONDS)
	layer.set_shader_parameter("camera_path", camera)
	layer.set_shader_parameter("camera_attitude", attitude)
	layer.set_shader_parameter("stellar_radii", radii)
	layer.set_shader_parameter("blast_age", stellar_time - BREAKOUT_SECONDS)
	layer.set_shader_parameter("stellar_cycle", stellar_time / PRECESSION_SECONDS)
	layer.set_shader_parameter("pulsar_path", pulsar)
	layer.set_shader_parameter("binary_orbit", binary)
	layer.set_shader_parameter("horizon_path", horizon_at(camera.w * JOURNEY_SECONDS, camera.x))
	layer.set_shader_parameter("magnetic_axis", magnetic_axis(pulsar.z))
	pass


func apply_shader_state() -> void:
	if shell_material == null:
		return
	var shapes := PackedVector4Array()
	shapes.resize(MAX_SPOTS)
	for index in range(mini(spots.size(), MAX_SPOTS)):
		var spot := spots[index]
		shapes[index] = Vector4(spot.center.x, spot.center.y, spot.age - spot.impact_delay, -spot.strength if spot.returning else spot.strength)
	shell_material.set_shader_parameter("flight_seconds", FLIGHT_SECONDS)
	shell_material.set_shader_parameter("spot_count", mini(spots.size(), MAX_SPOTS))
	shell_material.set_shader_parameter("spot_shape", shapes)
	shell_material.set_shader_parameter("activity", pressure)
	apply_star_state(true)
	pass


## Ignore unavailable GPU timings. Use the cost of the gas pass alone
## so a frame cap, idle window or slow agent callback cannot lower detail.
## Only resize just before a fresh frame is submitted to the viewport.
func sample_gas_time(milliseconds: float) -> void:
	if milliseconds <= 0.0 or size.x < 1.0 or size.y < 1.0:
		return
	gas_milliseconds += minf(milliseconds, 40.0)
	timing_samples += 1
	if timing_samples < TIMING_WINDOW:
		return
	var average := gas_milliseconds / timing_samples
	timing_samples = 0
	gas_milliseconds = 0.0
	var maximum := native_gas_scale() / base_gas_scale()
	var previous := gas_quality
	fast_windows = fast_windows + 1 if average < 4.8 else 0
	if average > 11.0:
		gas_quality = maxf(MIN_QUALITY, previous * RESOLUTION_STEP)
	elif fast_windows >= 2:
		gas_quality = minf(maximum, previous / RESOLUTION_STEP)
		fast_windows = 0
	if not is_equal_approx(previous, gas_quality):
		resize_gas_target()
	pass


func base_gas_scale() -> float:
	return minf(NEBULA_SCALE, sqrt(NEBULA_PIXEL_BUDGET / maxf(size.x * size.y, 1.0)))


func native_gas_scale() -> float:
	return minf(1.0, sqrt(MAX_GAS_PIXELS / maxf(size.x * size.y, 1.0)))


func resize_gas_target() -> void:
	var base := base_gas_scale()
	var render_scale := minf(gas_quality * base, native_gas_scale())
	var pixel_size := (size * render_scale).max(Vector2(NEBULA_MIN_SIZE, NEBULA_MIN_SIZE)).floor()
	nebula_viewport.size = Vector2i(pixel_size)
	nebula_surface.size = pixel_size
	ejecta_material.set_shader_parameter("particle_scale", maxf(1.0, render_scale / base))
	ejecta_material.set_shader_parameter("render_size", pixel_size)
	shell_material.set_shader_parameter("render_size", pixel_size)
	pass


func update_render_size() -> void:
	if shell_material == null or nebula_viewport == null:
		return
	timing_samples = 0
	gas_milliseconds = 0.0
	fast_windows = 0
	gas_quality = minf(gas_quality, native_gas_scale() / base_gas_scale())
	resize_gas_target()
	composite_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	render_nebula()
	pass


## Use the reference swatch on dark backgrounds and ink on light ones.
func resolved_color(authored: Color, dark: bool) -> Color:
	if dark:
		return authored
	return VisualColor.ink_color(authored, 0.0, 1.2, 0.68)


func update_theme_presentation(dark: bool = ThemeColor.is_dark_theme()) -> void:
	if shell_material == null:
		return
	ejecta.visible = dark
	# Dark themes get the reference palette verbatim: an emission nebula is already bright enough,
	# so the neon value floor would only push its crimson towards pink.
	shell_material.set_shader_parameter("shell_cold", resolved_color(SHELL_COLD_COLOR, dark))
	shell_material.set_shader_parameter("shell_hot", resolved_color(SHELL_HOT_COLOR, dark))
	shell_material.set_shader_parameter("fog_tint", resolved_color(FOG_COLOR, dark))
	shell_material.set_shader_parameter("core_tint", resolved_color(CORE_COLOR, dark))
	shell_material.set_shader_parameter("spark_tint", resolved_color(HOT_CORE_COLOR, dark))
	shell_material.set_shader_parameter("failure_color", Colors.error)
	shell_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	composite_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	composite_material.set_shader_parameter("glow_gain", DARK_GLOW_GAIN)
	composite_material.set_shader_parameter("ink_strength", LIGHT_INK_STRENGTH)
	composite_material.set_shader_parameter("star_strength", DARK_STAR_STRENGTH if dark else 0.0)
	render_nebula()
	pass
