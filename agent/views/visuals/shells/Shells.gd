class_name Shells
extends VisualEffect

## Port of amycardoso/creative-coding's Nebulae #4 "Shells" (Cat's Eye Nebula).
##
## A dying star throws off a shell once every period. A shell is not drawn: it is a soft
## compression in the gas density that travels out from a precessing centre, swells unevenly and
## thins as it ages, so the rings are a record of the rhythm. One loop of the shader phase is one
## period, and every shell shape depends only on its age, so the loop is seamless.
##
## Rendering: the gas is a few hundred noise samples per pixel, so it is drawn offscreen at
## [constant NEBULA_SCALE] and re-rendered at [constant NEBULA_FRAMES_PER_SECOND]; a cheap
## composite then adds that texture to the screen every frame. The chat therefore stays sharp and
## keeps its own contrast, and the GPU cost barely changes with window size or refresh rate. The
## fade of [VisualEffect] is folded into the composite by hand because that pass replaces the
## screen instead of blending over it.
##
## The sky is a separate six-layer star field in the composite pass: every layer drifts at its own
## speed on [member star_time] (so it parallaxes like a real star field and never jumps when the
## nebula loop wraps) and every star twinkles at its own rate. Gas hides the stars behind it.
##
## Event vocabulary:
## - Start: a fresh seed, so every run draws its own star, shell count, spacing and precession.
## - Streaming: pressure thickens the gas envelope while a reply is being written.
## - Turn and finished message: the gas churns a little harder. Nothing brightens: a pulse in
##   brightness would read as a regular blink that has nothing to do with the shell rhythm.
## - Tool call: a jet of its own at the tool's anchor spot, brightest while the tool runs.
## - Tool error: the nebula shifts to the error tint.
## - End: the gas settles as [VisualControl] fades the overlay out.

const SHELLS_SHADER: Shader = preload("res://agent/views/visuals/shells/Shells.gdshader")
const COMPOSITE_SHADER: Shader = preload("res://agent/views/visuals/shells/ShellsComposite.gdshader")
## The gas is a soft, slow field: it is rendered at this fraction of the window size. Every pixel
## costs several hundred noise samples, so this is the difference between a quiet GPU and a loud
## one on a 4K or high-refresh display, and a bilinear upscale of the result is invisible.
const NEBULA_SCALE := 0.5
## The loop is ambient, so the gas is re-rendered at this rate while the composite runs every
## frame. The nebula moves too slowly for the difference to be visible.
const NEBULA_FRAMES_PER_SECOND := 30.0
const NEBULA_MIN_SIZE := 64.0
## One loop is one mass-loss period: a shell is born at the centre as the oldest dissolves.
const LOOP_SECONDS := 21.0
## The shader has this many jet slots; older jets are dropped first.
const MAX_SPOTS := 8
## A jet keeps expanding for this long, then it is gone from the gas.
const SPOT_LIFE_SECONDS := 3.2
const SPOT_MERGE_DISTANCE := 0.06
const ACTIVITY_DECAY_PER_SECOND := 0.45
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


var nebula_viewport: SubViewport
var nebula_surface: ColorRect
var shell_material: ShaderMaterial
var composite_rect: ColorRect
var composite_material: ShaderMaterial
## Seconds since the gas pass was last rendered.
var nebula_age: float = 0.0
## Seconds since the run started; the star field drifts and twinkles on this clock, which is
## independent of the loop phase so a wrap never jumps the sky.
var star_time: float = 0.0
## Loop phase in [0, 1); advanced by [method step], never by the shader clock.
var phase: float = 0.0
var nebula_seed: float = 3.0
var activity: float = 0.0
var failure_tint: float = 0.0
var spots: Array[Spot] = []


func _ready() -> void:
	super._ready()
	build_surface()
	update_render_size()
	update_theme_presentation()
	apply_star_state()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_resized() -> void:
	update_render_size()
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
	shell_material = ShaderMaterial.new()
	shell_material.shader = SHELLS_SHADER
	nebula_surface.material = shell_material
	nebula_viewport.add_child(nebula_surface)

	composite_material = ShaderMaterial.new()
	composite_material.shader = COMPOSITE_SHADER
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
	spawn_spot(SimulationEffect.tool_anchor(tool_name), 1.0)
	activity = SimulationEffect.combine_energy(activity, 0.4)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	var anchor := SimulationEffect.tool_anchor(tool_name)
	spawn_spot(anchor, 1.0)
	if agent_tool_result.is_error:
		failure_tint = 1.0
		for index in range(3):
			spawn_spot(anchor + Vector2.from_angle(float(index) * TAU / 3.0) * SPOT_MERGE_DISTANCE, 0.7)
	pass


func _process(delta: float) -> void:
	if not visible or shell_material == null:
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	step(safe_delta)
	apply_star_state()
	nebula_age += safe_delta
	if nebula_age >= 1.0 / NEBULA_FRAMES_PER_SECOND:
		nebula_age = 0.0
		render_nebula()
	pass


## Advances the sky, the loop phase, the one-shot controls and the age of the jets.
func step(delta: float) -> void:
	star_time += delta
	phase = fmod(phase + delta / LOOP_SECONDS, 1.0)
	activity = maxf(activity - ACTIVITY_DECAY_PER_SECOND * delta, 0.0)
	failure_tint = maxf(failure_tint - FAILURE_DECAY_PER_SECOND * delta, 0.0)
	var alive: Array[Spot] = []
	for spot: Spot in spots:
		spot.age += delta
		if spot.age < SPOT_LIFE_SECONDS:
			alive.append(spot)
	spots = alive
	pass


## Throws a jet at [param center] in viewport UV; a jet already there is reignited in place.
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


## The star field moves every frame, so it is pushed to the composite at frame rate.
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
	if shell_material == null:
		return
	var shapes := PackedVector4Array()
	shapes.resize(MAX_SPOTS)
	for index in range(mini(spots.size(), MAX_SPOTS)):
		var spot := spots[index]
		shapes[index] = Vector4(spot.center.x, spot.center.y, spot.age, spot.strength)
	shell_material.set_shader_parameter("spot_count", mini(spots.size(), MAX_SPOTS))
	shell_material.set_shader_parameter("spot_shape", shapes)
	shell_material.set_shader_parameter("phase", phase)
	shell_material.set_shader_parameter("seed", nebula_seed)
	shell_material.set_shader_parameter("activity", activity)
	shell_material.set_shader_parameter("failure_tint", failure_tint)
	pass


func update_render_size() -> void:
	if shell_material == null or nebula_viewport == null:
		return
	var pixel_size := (size * NEBULA_SCALE).max(Vector2(NEBULA_MIN_SIZE, NEBULA_MIN_SIZE)).floor()
	nebula_viewport.size = Vector2i(pixel_size)
	nebula_surface.size = pixel_size
	shell_material.set_shader_parameter("render_size", pixel_size)
	composite_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	render_nebula()
	pass


## A reference swatch on dark; the same hue compressed into the ink band on light themes.
func resolved_color(authored: Color, light_value_scale: float = 0.68) -> Color:
	if ThemeColor.is_dark_theme():
		return authored
	return VisualColor.ink_color(authored, 0.0, 1.2, light_value_scale)


func update_theme_presentation() -> void:
	if shell_material == null:
		return
	var dark := ThemeColor.is_dark_theme()
	# Dark themes get the reference palette verbatim: an emission nebula is already bright enough,
	# so the neon value floor would only push its crimson towards pink.
	shell_material.set_shader_parameter("shell_cold", resolved_color(SHELL_COLD_COLOR))
	shell_material.set_shader_parameter("shell_hot", resolved_color(SHELL_HOT_COLOR))
	shell_material.set_shader_parameter("fog_tint", resolved_color(FOG_COLOR))
	shell_material.set_shader_parameter("core_tint", resolved_color(CORE_COLOR))
	shell_material.set_shader_parameter("spark_tint", resolved_color(HOT_CORE_COLOR))
	shell_material.set_shader_parameter("star_tint", resolved_color(Color(1.0, 1.0, 1.0), 0.9))
	shell_material.set_shader_parameter("failure_color", Colors.error)
	shell_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	composite_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	composite_material.set_shader_parameter("glow_gain", DARK_GLOW_GAIN)
	composite_material.set_shader_parameter("ink_strength", LIGHT_INK_STRENGTH)
	composite_material.set_shader_parameter("star_strength", DARK_STAR_STRENGTH if dark else 0.0)
	render_nebula()
	pass
