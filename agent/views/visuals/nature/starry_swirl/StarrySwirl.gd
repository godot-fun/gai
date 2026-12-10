class_name StarrySwirl
extends VisualEffect

## Godot port of amycardoso's MIT-licensed "Starry Swirl" p5/GLSL sketch.
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/starry-swirl

const SWIRL_SHADER: Shader = preload("res://agent/views/visuals/nature/starry_swirl/StarrySwirl.gdshader")
## Dark swirl regions fall back to this alpha so the transcript remains readable underneath.
const DARK_ALPHA := 0.12
const BRIGHT_ALPHA := 0.62
const DARK_LEVEL := 0.10
const BRIGHT_LEVEL := 0.42

var canvas: ColorRect
var swirl_material: ShaderMaterial
var elapsed := 0.0
var response_energy := 0.0
var reasoning_energy := 0.0
var tool_pulse := 0.0
var success_pulse := 0.0
var failure_pulse := 0.0

func _ready() -> void:
	super._ready()
	canvas = ColorRect.new()
	canvas.name = "StarrySwirlCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	swirl_material = ShaderMaterial.new()
	swirl_material.shader = SWIRL_SHADER
	swirl_material.set_shader_parameter("aspect_ratio", 1.0)
	swirl_material.set_shader_parameter("dark_alpha", DARK_ALPHA)
	swirl_material.set_shader_parameter("bright_alpha", BRIGHT_ALPHA)
	swirl_material.set_shader_parameter("dark_level", DARK_LEVEL)
	swirl_material.set_shader_parameter("bright_level", BRIGHT_LEVEL)
	canvas.material = swirl_material
	add_child(canvas)
	pass

func _process(delta: float) -> void:
	if not visible or swirl_material == null:
		return
	var step := minf(delta, 0.1)
	elapsed += step
	response_energy = lerpf(response_energy, 0.0, 1.0 - exp(-2.2 * step))
	reasoning_energy = lerpf(reasoning_energy, 0.0, 1.0 - exp(-1.4 * step))
	tool_pulse = lerpf(tool_pulse, 0.0, 1.0 - exp(-4.0 * step))
	success_pulse = lerpf(success_pulse, 0.0, 1.0 - exp(-3.0 * step))
	failure_pulse = lerpf(failure_pulse, 0.0, 1.0 - exp(-3.0 * step))
	swirl_material.set_shader_parameter("elapsed", elapsed)
	swirl_material.set_shader_parameter("response_energy", response_energy)
	swirl_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	swirl_material.set_shader_parameter("tool_pulse", tool_pulse)
	swirl_material.set_shader_parameter("success_pulse", success_pulse)
	swirl_material.set_shader_parameter("failure_pulse", failure_pulse)
	swirl_material.set_shader_parameter("aspect_ratio", size.x / maxf(size.y, 1.0))
	pass

func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	pass

func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 100.0, 0.04, 0.25)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_energy = minf(reasoning_energy + impulse, 1.0)
	else:
		response_energy = minf(response_energy + impulse, 1.0)
	pass

func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	tool_pulse = 1.0
	pass

func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		failure_pulse = 1.0
	else:
		success_pulse = 1.0
	pass

func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	success_pulse = maxf(success_pulse, 0.5)
	pass
