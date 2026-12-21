class_name Pillars
extends VisualEffect

## Procedural Eagle Nebula inspired by amycardoso/creative-coding's Nebulae #2:
## https://github.com/amycardoso/creative-coding/blob/main/sketches/series/nebulae/pillars/sketch.js
##
## Cross the central pillar and the heart of its protostar, then emerge into the
## next valley. Dust and plasma integrate front to back. Stars and foreground
## grains use the same camera at display resolution, preserving UI contrast.

const FlightPath := preload("res://agent/views/visuals/pillars/PillarsFlight.gd")
const PILLARS_SHADER: Shader = preload("res://agent/views/visuals/pillars/Pillars.gdshader")
const COMPOSITE_SHADER: Shader = preload("res://agent/views/visuals/pillars/PillarsComposite.gdshader")
## Start at native resolution up to 4K. Only the volume scales when the
## measured frame cadence is persistently low, never the text or stars.
const NEBULA_PIXEL_BUDGET := 3840.0 * 2160.0
const VOLUME_SCALES := [1.0, 0.8, 0.64, 0.5, 0.4]
const SAMPLE_SECONDS := 0.8
const RECOVERY_SAMPLES := 4
const RETRY_SAMPLES := 20
const NEBULA_MIN_SIZE := 64.0
## One forward flight from one valley to the next.
const LOOP_SECONDS := FlightPath.DURATION
const ECHO_SECONDS := 2.4
## The shader has this many newborn-star slots; older stars are dropped first.
const MAX_SPOTS := 8
## A newborn star keeps clearing its cavity for this long, then the dust closes over it again.
const SPOT_LIFE_SECONDS := 3.2
const SPOT_MERGE_DISTANCE := 0.06
const SPOT_IGNITION_SECONDS := 0.25
const SPOT_INITIAL_RADIUS := 0.045
const ACTIVITY_DECAY_PER_SECOND := 0.45
const FLARE_DECAY_PER_SECOND := 1.1
const FAILURE_DECAY_PER_SECOND := 0.6
## [constant SimulationEffect.stream_energy_for_length] tops out near 0.045 per chunk; scale it
## so a steady stream brightens the ionised rim without saturating on one long chunk.
const STREAM_ACTIVITY_GAIN := 2.5
## Events raise the target values below; the visible ones chase them through this slow response, so
## a chunk impulse is averaged out instead of stepping the gas. The whole frame is this effect, and
## anything that steps it reads as the interface flickering.
const EVENT_RESPONSE := 1.6
const TURN_FLARE := 0.25
const COMPLETE_FLARE := 0.2
const END_FLARE := 0.4
## The composite limits this gain at glyph edges and on bright surfaces.
const DARK_GLOW_GAIN := 1.0
## Keep the additive sky subordinate to the nebula. Near-white subpixel stars at full strength
## produce much harsher local contrast than the broad, filtered gas underneath.
const DARK_STAR_STRENGTH := 0.79
const END_SETTLE_MSEC := 1450
const ECHO_HOLD_SECONDS := 1.15
const END_SETTLE_FLARE := 0.15
## Emission colours shared by both themes.
const AMBER_COLOR := Color(0.90, 0.48, 0.12)
const TEAL_COLOR := Color(0.05, 0.50, 0.62)
const CRIMSON_COLOR := Color(0.55, 0.06, 0.08)
const DUST_COLOR := Color(0.30, 0.11, 0.05)
## The lit rim where the ionising front meets dense gas.
const FRONT_COLOR := Color(1.0, 0.68, 0.38)
const SEED_MIN := 1
const SEED_MAX := 996


class Spot extends RefCounted:
	var center: Vector2
	var age: float = 0.0
	var strength: float = 1.0
	var initial_energy: float = 0.0
	var initial_radius: float = SPOT_INITIAL_RADIUS


	## Carry the current energy and radius into a repeat, including a quick tool result.
	func shape() -> Vector4:
		var ignition := smoothstep(0.0, SPOT_IGNITION_SECONDS, age)
		var energy := lerpf(initial_energy, strength, ignition) * exp(-age * 0.95)
		energy *= 1.0 - smoothstep(SPOT_LIFE_SECONDS - 0.8, SPOT_LIFE_SECONDS, age)
		var radius := lerpf(initial_radius, SPOT_INITIAL_RADIUS + 0.105 * age, ignition)
		return Vector4(center.x, center.y, radius, energy)


static var lattice: ImageTexture3D

var nebula_viewport: SubViewport
var nebula_surface: ColorRect
var gas_material: ShaderMaterial
var composite_rect: ColorRect
var composite_material: ShaderMaterial
## Seconds since the run started; the sky twinkles on this clock, which is independent of the loop
## phase so a wrap never jumps the field.
var star_time: float = 0.0
## The preview can slow the entire simulation without changing the UI clock.
var playback_rate := 1.0
## Loop phase in [0, 1); advanced by [method step], never by the shader clock.
var phase: float = 0.0
var nebula_seed: float = 3.0
## Streaming pressure, chased towards [member target_activity] instead of jumping per chunk.
var activity: float = 0.0
var target_activity: float = 0.0
var flare: float = 0.0
var target_flare: float = 0.0
var echo_age: float = ECHO_SECONDS
var failure_tint: float = 0.0
var target_failure_tint: float = 0.0
var spots: Array[Spot] = []
var volume_level := 0
var volume_scale: float:
	get:
		return VOLUME_SCALES[volume_level]
var sample_time := 0.0
var sample_frames := 0
var fast_samples := 0
var recovery_samples := RECOVERY_SAMPLES
var checking_upgrade := false


func _ready() -> void:
	super._ready()
	build_surface()
	update_render_size()
	apply_star_state()
	pass


func on_resized() -> void:
	update_render_size()
	pass


## One repeatable noise lattice shared by the density and lighting samples.
## The seed translates the cloud through this volume without rebuilding the texture.
static func noise_volume() -> ImageTexture3D:
	if lattice != null:
		return lattice
	const SIDE := 64
	var random := RandomNumberGenerator.new()
	random.seed = 37841
	var slices: Array[Image] = []
	var pixels := PackedByteArray()
	pixels.resize(SIDE * SIDE)
	for z in range(SIDE):
		for index in range(0, pixels.size(), 4):
			pixels.encode_u32(index, random.randi())
		slices.append(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, pixels))
	lattice = ImageTexture3D.new()
	lattice.create(Image.FORMAT_R8, SIDE, SIDE, SIDE, false, slices)
	return lattice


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
	gas_material = ShaderMaterial.new()
	gas_material.shader = PILLARS_SHADER
	gas_material.set_shader_parameter("lattice", noise_volume())
	nebula_surface.material = gas_material
	nebula_viewport.add_child(nebula_surface)

	composite_material = ShaderMaterial.new()
	composite_material.shader = COMPOSITE_SHADER
	composite_material.set_shader_parameter("nebula_tex", nebula_viewport.get_texture())
	gas_material.set_shader_parameter("amber_tint", AMBER_COLOR)
	gas_material.set_shader_parameter("teal_tint", TEAL_COLOR)
	gas_material.set_shader_parameter("crimson_tint", CRIMSON_COLOR)
	gas_material.set_shader_parameter("dust_tint", DUST_COLOR)
	gas_material.set_shader_parameter("front_tint", FRONT_COLOR)
	gas_material.set_shader_parameter("failure_color", Colors.error)
	composite_material.set_shader_parameter("glow_gain", DARK_GLOW_GAIN)
	composite_material.set_shader_parameter("star_strength", DARK_STAR_STRENGTH)
	gas_material.set_shader_parameter("loop_seconds", LOOP_SECONDS)
	composite_material.set_shader_parameter("loop_seconds", LOOP_SECONDS)
	# This selects only the blend math. Both modes use the same authored dark nebula palette, and a
	# new short-lived effect snapshots the current surface without subscribing to theme changes.
	composite_material.set_shader_parameter("bright_background", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	composite_rect = ColorRect.new()
	composite_rect.name = "PillarsComposite"
	composite_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	composite_rect.material = composite_material
	add_child(composite_rect)
	pass


func fade_in_seconds() -> float:
	return 0.7


func fade_out_seconds() -> float:
	return 0.8


func on_agent_start(_session_id: int) -> void:
	nebula_seed = float(randi_range(SEED_MIN, SEED_MAX))
	sample_time = 0.0
	sample_frames = 0
	fast_samples = 0
	recovery_samples = RECOVERY_SAMPLES
	checking_upgrade = false
	star_time = 0.0
	phase = 0.0
	apply_star_state()
	activity = 0.0
	target_activity = 0.0
	target_flare = 0.0
	echo_age = ECHO_SECONDS
	flare = TURN_FLARE
	failure_tint = 0.0
	target_failure_tint = 0.0
	spots.clear()
	render_nebula()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	target_activity = 0.0
	target_flare = maxf(target_flare, END_FLARE)
	if StringUtils.is_not_blank(error_message):
		target_failure_tint = 1.0
	if not is_inside_tree():
		return
	# Let the final echo cross the central pillars before the overlay fades.
	var start_msec := Time.get_ticks_msec()
	while visible and Time.get_ticks_msec() - start_msec < END_SETTLE_MSEC:
		if echo_age >= ECHO_HOLD_SECONDS and maxf(flare, target_flare) <= END_SETTLE_FLARE:
			break
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	target_flare = maxf(target_flare, TURN_FLARE)
	target_activity = SimulationEffect.combine_energy(target_activity, 0.3)
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := SimulationEffect.stream_energy_for_length(chunk.length())
	target_activity = SimulationEffect.combine_energy(target_activity, clampf(energy * STREAM_ACTIVITY_GAIN, 0.0, 0.6))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	if echo_age >= ECHO_SECONDS:
		echo_age = 0.0
	target_flare = maxf(target_flare, COMPLETE_FLARE)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	spawn_spot(SimulationEffect.tool_anchor(tool_name), 1.0)
	target_activity = SimulationEffect.combine_energy(target_activity, 0.4)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	var anchor := SimulationEffect.tool_anchor(tool_name)
	spawn_spot(anchor, 1.0)
	if agent_tool_result.is_error:
		target_failure_tint = 1.0
		for index in range(3):
			spawn_spot(anchor + Vector2.from_angle(float(index) * TAU / 3.0) * SPOT_MERGE_DISTANCE, 0.7)
	else:
		target_flare = maxf(target_flare, COMPLETE_FLARE)
	pass


func _process(delta: float) -> void:
	if not visible or gas_material == null:
		return
	adapt_resolution(delta)
	step(minf(delta, 1.0 / 20.0) * playback_rate)
	apply_star_state()
	render_nebula()
	pass


## A vsynced 60 Hz display cannot report spare GPU capacity. Try the next
## level after sustained smooth playback and back off if it immediately stalls.
func adapt_resolution(delta: float) -> void:
	sample_time += minf(delta, 0.08)
	sample_frames += 1
	if sample_time < SAMPLE_SECONDS:
		return
	var fps := float(sample_frames) / sample_time
	sample_time = 0.0
	sample_frames = 0
	var previous := volume_level
	fast_samples = fast_samples + 1 if volume_level > 0 and fps >= 57.0 else 0
	if fps < 49.0:
		volume_level = mini(volume_level + 1, VOLUME_SCALES.size() - 1)
		recovery_samples = RETRY_SAMPLES if checking_upgrade else RECOVERY_SAMPLES
	elif fast_samples >= recovery_samples:
		volume_level -= 1
		fast_samples = 0
		recovery_samples = RECOVERY_SAMPLES
	checking_upgrade = volume_level < previous
	if previous != volume_level:
		update_render_size()
	pass


## Advances the sky, the loop phase, the one-shot controls and the age of the newborn stars.
func step(delta: float) -> void:
	star_time += delta
	echo_age = minf(echo_age + delta, ECHO_SECONDS)
	phase = fmod(phase + delta / LOOP_SECONDS, 1.0)
	# A complete fixed-step loop can end one rounding error below 1.0.
	# Canonicalise the seam before the uniforms lose precision on the GPU.
	if phase > 1.0 - 1.0e-10:
		phase = 0.0
	target_activity = maxf(target_activity - ACTIVITY_DECAY_PER_SECOND * delta, 0.0)
	target_flare = maxf(target_flare - FLARE_DECAY_PER_SECOND * delta, 0.0)
	target_failure_tint = maxf(target_failure_tint - FAILURE_DECAY_PER_SECOND * delta, 0.0)
	activity = lerpf(activity, target_activity, 1.0 - exp(-EVENT_RESPONSE * delta))
	flare = lerpf(flare, target_flare, 1.0 - exp(-EVENT_RESPONSE * delta))
	failure_tint = lerpf(failure_tint, target_failure_tint, 1.0 - exp(-EVENT_RESPONSE * delta))
	for index in range(spots.size() - 1, -1, -1):
		var spot := spots[index]
		spot.age += delta
		if spot.age >= SPOT_LIFE_SECONDS:
			spots.remove_at(index)
	pass


## Ignites a young star at [param center] in viewport UV; a star already there is reignited.
func spawn_spot(center: Vector2, strength: float) -> Spot:
	for spot: Spot in spots:
		if spot.center.distance_to(center) < SPOT_MERGE_DISTANCE:
			var current := spot.shape()
			spot.initial_energy = current.w
			spot.initial_radius = current.z
			spot.age = 0.0
			spot.strength = maxf(spot.strength, strength)
			return spot
	if spots.size() >= MAX_SPOTS:
		spots.pop_front()
	var spot := Spot.new()
	spot.center = center
	spot.strength = strength
	spots.append(spot)
	return spot


## The sky clock and the gas phase advance together.
func apply_star_state() -> void:
	if composite_material == null:
		return
	composite_material.set_shader_parameter("star_time", fmod(star_time, LOOP_SECONDS))
	composite_material.set_shader_parameter("star_seed", nebula_seed)
	pass


## Renders the gas once; the back buffer keeps showing that texture until the next update.
func render_nebula() -> void:
	apply_shader_state()
	nebula_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func apply_shader_state() -> void:
	if gas_material == null:
		return
	FlightPath.apply(phase, gas_material, composite_material)
	var count := mini(spots.size(), MAX_SPOTS)
	gas_material.set_shader_parameter("spot_count", count)
	composite_material.set_shader_parameter("spot_count", count)
	if count > 0:
		var shapes := PackedVector4Array()
		shapes.resize(MAX_SPOTS)
		for index in range(count):
			shapes[index] = spots[index].shape()
		gas_material.set_shader_parameter("spot_shape", shapes)
		composite_material.set_shader_parameter("spot_shape", shapes)
	gas_material.set_shader_parameter("phase", phase)
	composite_material.set_shader_parameter("phase", phase)
	gas_material.set_shader_parameter("seed", nebula_seed)
	gas_material.set_shader_parameter("activity", activity)
	gas_material.set_shader_parameter("flare", flare)
	gas_material.set_shader_parameter("echo_progress", echo_age / ECHO_SECONDS)
	gas_material.set_shader_parameter("failure_tint", failure_tint)
	pass


func update_render_size() -> void:
	if gas_material == null or nebula_viewport == null:
		return
	var sample_scale := volume_scale * minf(1.0, sqrt(NEBULA_PIXEL_BUDGET / maxf(1.0, size.x * size.y)))
	var pixel_size := (size * sample_scale).max(Vector2(NEBULA_MIN_SIZE, NEBULA_MIN_SIZE)).floor()
	nebula_viewport.size = Vector2i(pixel_size)
	nebula_surface.size = pixel_size
	var aspect := maxf(size.x, 1.0) / maxf(size.y, 1.0)
	gas_material.set_shader_parameter("aspect", aspect)
	composite_material.set_shader_parameter("aspect", aspect)
	gas_material.set_shader_parameter("render_size", pixel_size)
	composite_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	render_nebula()
	pass
