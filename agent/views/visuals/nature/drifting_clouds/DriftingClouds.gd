class_name DriftingClouds
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Drifting Clouds":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/drifting-clouds
##
## One canvas shader paints the deep blue sky and its four parallax cumulus passes with their
## volumetric lighting; nothing is drawn on the CPU. This controller only integrates the wind that
## moves those passes: reasoning, tool work and the start of a new turn all speed it up, and every
## run reseeds the four noise fields.
##
## The wind only ever travels one way. Air does not reverse course mid-run, so a new turn is marked
## by a gust of faster air (which then decays) rather than by the sky drifting backwards.
##
## The whole sky is one full-window [ColorRect] with a single shader draw call, laid over the chat
## at [constant OVERLAY_OPACITY]: the alpha comes straight out of the fragment shader, so the opaque
## sky never hides the transcript and no extra render buffer is needed.

const SKY_SHADER: Shader = preload("res://agent/views/visuals/nature/drifting_clouds/DriftingCloudsSky.gdshader")
## A midday sky is far brighter than the dark landscapes the other full-window effects paint, so it
## sits lower than their 0.88: the transcript has to stay readable through a bright blue day.
const OVERLAY_OPACITY := 0.78
## Wind travel per second, in the source's own u_time units.
const WIND_BASE_SPEED := 1.0
const WIND_REASONING_GAIN := 0.35
const WIND_TOOL_GUST := 0.90
## A new turn sends a gust through the sky; it decays over about a second back to the calm wind.
const WIND_TURN_GUST := 0.70
const WIND_TURN_GUST_DECAY := 0.85
## The wind is not perfectly level: the passes also slide slowly downwards, which is what keeps the
## four layers bedding against each other. It is one-directional too, so nothing ever travels back.
const VERTICAL_LIFT_RATE := 0.02
## The sun climbs from behind the cloud band towards the zenith over a run, so the light direction,
## the warmth and the shading all change while the agent works instead of the sky sitting still.
const SUN_HEIGHT_START := 0.52
const SUN_HEIGHT_END := 0.88
const SUN_RISE_SPEED := 0.010
const SEED_RANGE := 1000.0
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


var canvas: ColorRect
var shader_material: ShaderMaterial
var rng := RandomNumberGenerator.new()
## Noise offsets for the haze, background, hero and wisp passes, in that order.
var layer_seed_offset := Vector4.ZERO
## Accumulated wind travel in the source's u_time units. It only ever grows: the cloud passes never
## travel backwards.
var wind_phase := 0.0
## One-shot envelope for the gust that opens a new turn.
var wind_turn_gust := 0.0
var sun_height := SUN_HEIGHT_START
var response_energy := 0.0
var reasoning_energy := 0.0
var tool_pulse := 0.0
var success_pulse := 0.0
var failure_pulse := 0.0
var target_response_energy := 0.0
var target_reasoning_energy := 0.0
var target_tool_pulse := 0.0
var target_success_pulse := 0.0
var target_failure_pulse := 0.0


func _ready() -> void:
	super._ready()
	canvas = ColorRect.new()
	canvas.name = "DriftingCloudsSky"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = SKY_SHADER
	canvas.material = shader_material
	add_child(canvas)
	resized.connect(on_resized)
	reseed_clouds()
	layout_scene()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	advance_wind(frame_delta)
	sun_height = minf(sun_height + frame_delta * SUN_RISE_SPEED, SUN_HEIGHT_END)
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	update_dynamic_uniforms()
	pass


func on_agent_start(_session_id: int) -> void:
	wind_phase = 0.0
	wind_turn_gust = 0.0
	sun_height = SUN_HEIGHT_START
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	reseed_clouds()
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func on_turn_start(_session_id: int) -> void:
	# A new turn freshens the air: the four parallax passes visibly pick up speed, then settle back
	# into the same one-directional drift. The wind never reverses.
	wind_turn_gust = 1.0
	target_reasoning_energy = maxf(target_reasoning_energy, 0.30)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 90.0, 0.05, 0.30)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse, 1.0)
	else:
		target_response_energy = minf(target_response_energy + impulse, 1.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_success_pulse = maxf(target_success_pulse, 0.42)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	target_tool_pulse = 1.0
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		target_failure_pulse = 1.0
	else:
		target_success_pulse = 1.0
	pass


## A new sky: the four noise passes each move to their own patch of the field.
func reseed_clouds() -> void:
	rng.randomize()
	layer_seed_offset = Vector4(
		rng.randf_range(0.0, SEED_RANGE),
		rng.randf_range(0.0, SEED_RANGE),
		rng.randf_range(0.0, SEED_RANGE),
		rng.randf_range(0.0, SEED_RANGE))
	pass


func on_resized() -> void:
	layout_scene()
	pass


## The shader needs the window size for its aspect correction, nothing else is laid out by hand.
func layout_scene() -> void:
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


## Current wind speed multiplier: a calm sky at rest, quicker while the model reasons, while a tool
## is running, and right after a new turn sends its gust through.
func wind_speed() -> float:
	return WIND_BASE_SPEED + reasoning_energy * WIND_REASONING_GAIN + tool_pulse * WIND_TOOL_GUST \
		+ wind_turn_gust * WIND_TURN_GUST


## Integrates the wind travel. [member wind_phase] only ever grows, so every pass keeps drifting the
## same way for the whole run.
func advance_wind(delta: float) -> void:
	wind_turn_gust = move_toward(wind_turn_gust, 0.0, delta * WIND_TURN_GUST_DECAY)
	wind_phase += delta * wind_speed()
	pass


func update_static_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("layer_seed_offset", layer_seed_offset)
	shader_material.set_shader_parameter("overlay_opacity", OVERLAY_OPACITY)
	pass


## Slow vertical bedding of the passes: without it the four layers move as one flat sheet. Like the
## horizontal travel it only ever moves one way.
func vertical_lift() -> float:
	return wind_phase * VERTICAL_LIFT_RATE


## How much cloud material the sky holds. Reasoning towers the cumulus up, streamed content thickens
## it and tool work gusts through. Derived from the smoothed energies, so GDScript and the shader
## can never disagree about how lively the sky is.
func cloud_growth() -> float:
	return clampf(reasoning_energy * 0.85 + response_energy * 0.55 + tool_pulse * 0.35, 0.0, 1.0)


func update_dynamic_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("wind_phase", wind_phase)
	shader_material.set_shader_parameter("vertical_lift", vertical_lift())
	shader_material.set_shader_parameter("cloud_growth", cloud_growth())
	shader_material.set_shader_parameter("sun_height", sun_height)
	shader_material.set_shader_parameter("response_energy", response_energy)
	shader_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	shader_material.set_shader_parameter("tool_pulse", tool_pulse)
	shader_material.set_shader_parameter("success_pulse", success_pulse)
	shader_material.set_shader_parameter("failure_pulse", failure_pulse)
	pass


func decay_targets(delta: float) -> void:
	target_response_energy = move_toward(target_response_energy, 0.0, delta * ENERGY_DECAY)
	target_reasoning_energy = move_toward(target_reasoning_energy, 0.0, delta * REASONING_DECAY)
	target_tool_pulse = move_toward(target_tool_pulse, 0.0, delta * PULSE_DECAY)
	target_success_pulse = move_toward(target_success_pulse, 0.0, delta * PULSE_DECAY)
	target_failure_pulse = move_toward(target_failure_pulse, 0.0, delta * PULSE_DECAY)
	pass


func reset_targets() -> void:
	target_response_energy = 0.0
	target_reasoning_energy = 0.0
	target_tool_pulse = 0.0
	target_success_pulse = 0.0
	target_failure_pulse = 0.0
	pass


static func smooth_energy(current: float, target: float, delta: float, rise_speed: float, fall_speed: float) -> float:
	var speed := rise_speed if target > current else fall_speed
	return lerpf(current, target, 1.0 - exp(-speed * delta))
