class_name Pillars
extends VisualEffect

## Port of amycardoso/creative-coding's Nebulae #2 "Pillars" (Pillars of Creation, Eagle Nebula):
## https://github.com/amycardoso/creative-coding/blob/main/sketches/series/nebulae/pillars/sketch.js
##
## One rule draws everything: photoevaporation. Domain-warped gas fills the frame and is lit by
## young stars above it. For every pixel the shader marches toward the light and adds up the
## optical depth. Where light gets through, the gas is ionised and glows; where a dense knot shades
## it, the dust stays and swallows what is behind it. The pillars are never drawn: they are what
## the shadows keep. The ionising stars wander on a slow circle, so the columns lean and reshape
## over one seamless loop of [constant LOOP_SECONDS].
##
## Rendering follows [Shells]: the gas costs several hundred noise samples per pixel, so it is
## drawn offscreen at [constant NEBULA_SCALE] and a cheap composite adds that texture to the screen
## at full resolution. The chat therefore stays sharp and keeps its own contrast, and the GPU cost
## barely changes with window size or refresh rate. The fade of [VisualEffect] is folded into the
## composite by hand because that pass replaces the screen instead of blending over it.
##
## Unlike [Shells], whose nebula is a bright blob on black, this gas fills the whole frame. That is
## why the gas pass runs at the full frame rate: at a lower rate the whole screen would change in
## visible steps, and an interface that steps in brightness reads as flicker.
##
## The sky is a separate star field in the composite pass, at full window resolution: every star
## twinkles a whole number of times per loop, so the sky never jumps when the gas loop wraps. Dust
## hides the stars behind it, as in the reference.
##
## Event vocabulary:
## - Start: a fresh seed, so every run draws its own gas field and its own knots.
## - Streaming: pressure widens the ionised rim, slowly, so a chunk never steps the gas.
## - Turn and finished message: a short flare brightens the glowing front without clipping to white.
## Events never gain the whole image: the gas fills the frame, so a screen-wide pulse would read as
## the interface flickering.
## - Tool call: a new young star ignites at that tool's anchor, clears the dust around it and glows.
## - Tool error: the nebula shifts to the error tint.
## - End: the last flare settles before [VisualControl] fades the overlay out.

const PILLARS_SHADER: Shader = preload("res://agent/ui/visuals/pillars/Pillars.gdshader")
const COMPOSITE_SHADER: Shader = preload("res://agent/ui/visuals/pillars/PillarsComposite.gdshader")
## The gas is a soft, slow field: it is rendered at this fraction of the window size. Every pixel
## marches toward the light, so this is the difference between a quiet GPU and a loud one on a 4K
## or high-refresh display, and a bilinear upscale of the result is invisible.
const NEBULA_SCALE := 0.5
const NEBULA_MIN_SIZE := 64.0
## One loop is one orbit of the ionising stars: the light circles the frame and the shadows follow.
const LOOP_SECONDS := 14.0
## The shader has this many newborn-star slots; older stars are dropped first.
const MAX_SPOTS := 8
## A newborn star keeps clearing its cavity for this long, then the dust closes over it again.
const SPOT_LIFE_SECONDS := 3.2
const SPOT_MERGE_DISTANCE := 0.06
const ACTIVITY_DECAY_PER_SECOND := 0.45
const FLARE_DECAY_PER_SECOND := 1.1
const FAILURE_DECAY_PER_SECOND := 0.6
## [constant SimulationEffect.stream_energy_for_length] tops out near 0.045 per chunk; scale it
## so a steady stream widens the ionised rim without saturating on one long chunk.
const STREAM_ACTIVITY_GAIN := 2.5
## Events raise the target values below; the visible ones chase them through this slow response, so
## a chunk impulse is averaged out instead of stepping the gas. The whole frame is this effect, and
## anything that steps it reads as the interface flickering.
const EVENT_RESPONSE := 1.6
const TURN_FLARE := 0.25
const COMPLETE_FLARE := 0.2
const END_FLARE := 0.4
## The gas is added onto the screen, so the reference colours arrive at full strength while the
## interface underneath keeps all of its own contrast.
const DARK_GLOW_GAIN := 1.0
## Light themes cannot be brightened, so the same nebula is printed as ink instead, and the star
## field is dropped: paper has no night sky.
const LIGHT_INK_STRENGTH := 0.86
## Keep the additive sky subordinate to the nebula. Near-white subpixel stars at full strength
## produce much harsher local contrast than the broad, filtered gas underneath.
const DARK_STAR_STRENGTH := 0.55
const END_SETTLE_MSEC := 900
const END_SETTLE_FLARE := 0.15
## The reference palette, kept verbatim on dark themes.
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


var nebula_viewport: SubViewport
var nebula_surface: ColorRect
var gas_material: ShaderMaterial
var composite_rect: ColorRect
var composite_material: ShaderMaterial
## Seconds since the run started; the sky twinkles on this clock, which is independent of the loop
## phase so a wrap never jumps the field.
var star_time: float = 0.0
## Loop phase in [0, 1); advanced by [method step], never by the shader clock.
var phase: float = 0.0
var nebula_seed: float = 3.0
## Streaming pressure, chased towards [member target_activity] instead of jumping per chunk.
var activity: float = 0.0
var target_activity: float = 0.0
var flare: float = 0.0
var target_flare: float = 0.0
var failure_tint: float = 0.0
var target_failure_tint: float = 0.0
var spots: Array[Spot] = []


func _ready() -> void:
	super._ready()
	build_surface()
	update_render_size()
	resized.connect(update_render_size)
	gdf.events.theme_changed.connect(update_theme_presentation)
	update_theme_presentation()
	apply_star_state()
	pass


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
	nebula_surface.material = gas_material
	nebula_viewport.add_child(nebula_surface)

	composite_material = ShaderMaterial.new()
	composite_material.shader = COMPOSITE_SHADER
	composite_material.set_shader_parameter("nebula_tex", nebula_viewport.get_texture())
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
	star_time = 0.0
	phase = 0.0
	activity = 0.0
	target_activity = 0.0
	target_flare = 0.0
	flare = TURN_FLARE
	failure_tint = 0.0
	target_failure_tint = 0.0
	spots.clear()
	render_nebula()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	activity = 0.0
	target_activity = 0.0
	target_flare = maxf(target_flare, END_FLARE)
	if StringUtils.is_not_blank(error_message):
		target_failure_tint = 1.0
	if not is_inside_tree():
		return
	# Hold the overlay while the ionised front brightens, so the run does not vanish mid-orbit.
	var start_msec := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_msec < END_SETTLE_MSEC and flare > END_SETTLE_FLARE:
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
	step(minf(delta, 1.0 / 20.0))
	apply_star_state()
	# The gas covers the frame, so its temporal resolution is what the eye judges: it is re-rendered
	# every frame. Half resolution keeps that at ~1 ms on a 1080p window and ~3.5 ms at 4K.
	render_nebula()
	pass


## Advances the sky, the loop phase, the one-shot controls and the age of the newborn stars.
func step(delta: float) -> void:
	star_time += delta
	phase = fmod(phase + delta / LOOP_SECONDS, 1.0)
	target_activity = maxf(target_activity - ACTIVITY_DECAY_PER_SECOND * delta, 0.0)
	target_flare = maxf(target_flare - FLARE_DECAY_PER_SECOND * delta, 0.0)
	target_failure_tint = maxf(target_failure_tint - FAILURE_DECAY_PER_SECOND * delta, 0.0)
	activity = lerpf(activity, target_activity, 1.0 - exp(-EVENT_RESPONSE * delta))
	flare = lerpf(flare, target_flare, 1.0 - exp(-EVENT_RESPONSE * delta))
	failure_tint = lerpf(failure_tint, target_failure_tint, 1.0 - exp(-EVENT_RESPONSE * delta))
	var alive: Array[Spot] = []
	for spot: Spot in spots:
		spot.age += delta
		if spot.age < SPOT_LIFE_SECONDS:
			alive.append(spot)
	spots = alive
	pass


## Ignites a young star at [param center] in viewport UV; a star already there is reignited.
func spawn_spot(center: Vector2, strength: float) -> Spot:
	for spot: Spot in spots:
		if spot.center.distance_to(center) < SPOT_MERGE_DISTANCE:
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


## The sky twinkles every frame, so it is pushed to the composite at frame rate.
func apply_star_state() -> void:
	if composite_material == null:
		return
	composite_material.set_shader_parameter("star_time", star_time)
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
	var shapes := PackedVector4Array()
	shapes.resize(MAX_SPOTS)
	for index in range(mini(spots.size(), MAX_SPOTS)):
		var spot := spots[index]
		shapes[index] = Vector4(spot.center.x, spot.center.y, spot.age, spot.strength)
	gas_material.set_shader_parameter("spot_count", mini(spots.size(), MAX_SPOTS))
	gas_material.set_shader_parameter("spot_shape", shapes)
	gas_material.set_shader_parameter("phase", phase)
	gas_material.set_shader_parameter("seed", nebula_seed)
	gas_material.set_shader_parameter("activity", activity)
	gas_material.set_shader_parameter("flare", flare)
	gas_material.set_shader_parameter("failure_tint", failure_tint)
	pass


func update_render_size() -> void:
	if gas_material == null or nebula_viewport == null:
		return
	var pixel_size := (size * NEBULA_SCALE).max(Vector2(NEBULA_MIN_SIZE, NEBULA_MIN_SIZE)).floor()
	nebula_viewport.size = Vector2i(pixel_size)
	nebula_surface.size = pixel_size
	gas_material.set_shader_parameter("render_size", pixel_size)
	composite_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	render_nebula()
	pass


## A reference swatch on dark; the same hue compressed into the ink band on light themes.
func resolved_color(authored: Color, light_value_scale: float = 0.68) -> Color:
	if ThemeColor.is_dark_theme():
		return authored
	return VisualColor.ink_color(authored, 0.0, 1.2, light_value_scale)


func update_theme_presentation() -> void:
	if gas_material == null:
		return
	var dark := ThemeColor.is_dark_theme()
	# Dark themes get the reference palette verbatim: it is already an emission nebula, so the neon
	# value floor would only push its crimson towards pink.
	gas_material.set_shader_parameter("amber_tint", resolved_color(AMBER_COLOR))
	gas_material.set_shader_parameter("teal_tint", resolved_color(TEAL_COLOR))
	gas_material.set_shader_parameter("crimson_tint", resolved_color(CRIMSON_COLOR))
	gas_material.set_shader_parameter("dust_tint", resolved_color(DUST_COLOR))
	gas_material.set_shader_parameter("front_tint", resolved_color(FRONT_COLOR, 0.9))
	gas_material.set_shader_parameter("failure_color", Colors.error)
	gas_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	composite_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	composite_material.set_shader_parameter("glow_gain", DARK_GLOW_GAIN)
	composite_material.set_shader_parameter("ink_strength", LIGHT_INK_STRENGTH)
	composite_material.set_shader_parameter("star_strength", DARK_STAR_STRENGTH if dark else 0.0)
	render_nebula()
	pass
