class_name OpenOcean
extends VisualEffect

## A Godot port of amycardoso's MIT-licensed p5/GLSL sketch "Open Ocean":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/open-ocean
##
## The source is a single full-screen fragment shader. This controller keeps that structure and
## only supplies the viewport, seeded noise offset, and gentle agent-reactive motion parameters.
## The shader remains an atmospheric overlay so the chat stays readable underneath it.

const OCEAN_SHADER: Shader = preload("res://agent/views/visuals/nature/open_ocean/OpenOcean.gdshader")
const OVERLAY_OPACITY := 0.80
const BASE_SPEED := 1.0
const REASONING_SPEED_GAIN := 0.18
const TOOL_SPEED_GAIN := 0.35
const TURN_GUST_SPEED := 0.28
const TURN_GUST_DECAY := 0.95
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
var seed_offset := Vector2.ZERO
var elapsed := 0.0
var turn_gust := 0.0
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
	canvas.name = "OpenOceanCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = OCEAN_SHADER
	canvas.material = shader_material
	add_child(canvas)
	resized.connect(on_resized)
	reseed_ocean()
	layout_scene()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	turn_gust = move_toward(turn_gust, 0.0, frame_delta * TURN_GUST_DECAY)
	elapsed += frame_delta * animation_speed()
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	update_dynamic_uniforms()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	turn_gust = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	reseed_ocean()
	layout_scene()
	pass


func on_turn_start(_session_id: int) -> void:
	turn_gust = 1.0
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


func on_resized() -> void:
	layout_scene()
	pass


func reseed_ocean() -> void:
	rng.randomize()
	seed_offset = Vector2(rng.randf_range(0.0, 1000.0), rng.randf_range(0.0, 1000.0))
	pass


func layout_scene() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("seed_offset", seed_offset)
	shader_material.set_shader_parameter("overlay_opacity", OVERLAY_OPACITY)
	update_dynamic_uniforms()
	pass


func animation_speed() -> float:
	return BASE_SPEED + reasoning_energy * REASONING_SPEED_GAIN + tool_pulse * TOOL_SPEED_GAIN + turn_gust * TURN_GUST_SPEED


func update_dynamic_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("elapsed", elapsed)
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
