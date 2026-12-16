class_name NoiseTerrain
extends VisualEffect

## GPU isometric height field adapted from creative-lab's MIT-licensed "007 Noise Terrain":
## https://github.com/bkmashiro/creative-lab/blob/main/demos/007-noise-terrain.html
## The model lifecycle supplies every animation impulse; there is no pointer interaction.

const LANDSCAPE_SHADER: Shader = preload("res://agent/views/visuals/noise_terrain/NoiseTerrain.gdshader")
const RESPONSE_DECAY := 0.72
const REASONING_DECAY := 0.48
const TOOL_DECAY := 0.62
const RESULT_DECAY := 0.78
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 2.1
const PULSE_RISE_SPEED := 5.5
const PULSE_FALL_SPEED := 2.8

var canvas: ColorRect
var shader_material: ShaderMaterial
var elapsed := 0.0
var noise_phase := 0.0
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
	canvas.name = "NoiseTerrainCanvas"
	canvas.color = Color.TRANSPARENT
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = LANDSCAPE_SHADER
	canvas.material = shader_material
	add_child(canvas)
	update_shader_uniforms()
	pass


func on_resized() -> void:
	update_shader_uniforms()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	target_response_energy = move_toward(target_response_energy, 0.0, RESPONSE_DECAY * frame_delta)
	target_reasoning_energy = move_toward(target_reasoning_energy, 0.0, REASONING_DECAY * frame_delta)
	target_tool_pulse = move_toward(target_tool_pulse, 0.0, TOOL_DECAY * frame_delta)
	target_success_pulse = move_toward(target_success_pulse, 0.0, RESULT_DECAY * frame_delta)
	target_failure_pulse = move_toward(target_failure_pulse, 0.0, RESULT_DECAY * frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	noise_phase += frame_delta * (0.10 + response_energy * 0.34 + tool_pulse * 0.25)
	update_shader_uniforms()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	noise_phase = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	target_response_energy = 0.0
	target_reasoning_energy = 0.0
	target_tool_pulse = 0.0
	target_success_pulse = 0.0
	target_failure_pulse = 0.0
	update_shader_uniforms()
	pass


func on_turn_start(_session_id: int) -> void:
	target_reasoning_energy = maxf(target_reasoning_energy, 0.24)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 72.0, 0.06, 0.34)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse * 1.25, 1.0)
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


static func smooth_energy(current: float, target: float, delta: float, rise_speed: float, fall_speed: float) -> float:
	var speed := rise_speed if target > current else fall_speed
	return lerpf(current, target, 1.0 - exp(-speed * delta))


func update_shader_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("elapsed", elapsed)
	shader_material.set_shader_parameter("noise_phase", noise_phase)
	shader_material.set_shader_parameter("response_energy", response_energy)
	shader_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	shader_material.set_shader_parameter("tool_pulse", tool_pulse)
	shader_material.set_shader_parameter("success_pulse", success_pulse)
	shader_material.set_shader_parameter("failure_pulse", failure_pulse)
	pass
