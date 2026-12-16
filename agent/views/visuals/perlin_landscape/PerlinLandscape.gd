class_name PerlinLandscape
extends VisualEffect

## GPU implementation of aljazfrancic's MIT-licensed Perlin Landscape:
## https://github.com/aljazfrancic/generative-art-gallery/blob/main/src/algorithms/perlin-landscape.js
## The shader analytically inverts the source projection, so one transparent GPU draw replaces
## thousands of per-frame CanvasItem line submissions without introducing diagonal mesh edges.

const LANDSCAPE_SHADER: Shader = preload("res://agent/views/visuals/perlin_landscape/PerlinLandscape.gdshader")
const BASE_FLIGHT_SPEED := 2.0

var canvas: ColorRect
var shader_material: ShaderMaterial
var travel := 0.0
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
	canvas.name = "PerlinLandscapeCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = LANDSCAPE_SHADER
	canvas.material = shader_material
	add_child(canvas)
	update_background_theme()
	update_shader_uniforms()
	pass


func on_theme_changed() -> void:
	update_background_theme()
	pass


func on_theme_color_changed() -> void:
	update_background_theme()
	pass


func on_resized() -> void:
	update_shader_uniforms()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, 4.2, 1.8)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, 3.8, 1.4)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, 6.0, 2.6)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, 6.0, 2.8)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, 6.0, 2.8)
	travel += frame_delta * BASE_FLIGHT_SPEED * 2.0 * (1.0 + response_energy * 0.55 + tool_pulse * 0.4)
	update_shader_uniforms()
	pass


func on_agent_start(_session_id: int) -> void:
	travel = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	update_shader_uniforms()
	pass


func on_turn_start(_session_id: int) -> void:
	target_reasoning_energy = maxf(target_reasoning_energy, 0.28)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 90.0, 0.05, 0.3)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse, 1.0)
	else:
		target_response_energy = minf(target_response_energy + impulse, 1.0)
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


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_success_pulse = maxf(target_success_pulse, 0.42)
	pass


func update_shader_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("travel", travel)
	shader_material.set_shader_parameter("response_energy", response_energy)
	shader_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	shader_material.set_shader_parameter("tool_pulse", tool_pulse)
	shader_material.set_shader_parameter("success_pulse", success_pulse)
	shader_material.set_shader_parameter("failure_pulse", failure_pulse)
	pass


## Only the distant atmospheric background follows the UI accent. Terrain colors stay authored.
func update_background_theme() -> void:
	if shader_material == null:
		return
	var accent := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	shader_material.set_shader_parameter("atmosphere_color", accent)
	pass


func decay_targets(delta: float) -> void:
	target_response_energy = move_toward(target_response_energy, 0.0, delta * 0.7)
	target_reasoning_energy = move_toward(target_reasoning_energy, 0.0, delta * 0.48)
	target_tool_pulse = move_toward(target_tool_pulse, 0.0, delta * 0.8)
	target_success_pulse = move_toward(target_success_pulse, 0.0, delta * 0.9)
	target_failure_pulse = move_toward(target_failure_pulse, 0.0, delta * 0.9)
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
