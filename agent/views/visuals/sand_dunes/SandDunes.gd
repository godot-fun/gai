class_name SandDunes
extends VisualEffect

## A Godot canvas-shader interpretation of cool-web-fx's Sand Dunes study. The terrain,
## terraced sandstone strands, warm lighting, long-lens haze, and pointer parallax all run on
## the GPU; no source video or texture assets are required.

const DUNES_SHADER: Shader = preload("res://agent/views/visuals/sand_dunes/SandDunes.gdshader")
## `mouse += (target - mouse) * .04` at the reference's nominal 60 fps.
const POINTER_EASE := 2.45
## The source deliberately renders `(now - t0) / 1000 + 8`, choosing a stronger opening vista.
const START_TIME := 8.0
## Keep the chat legible beneath this full-screen effect. VisualEffect's modulate remains free
## to perform its independent fade-in and fade-out animation.
const OVERLAY_OPACITY := 0.48

var canvas: ColorRect
var shader_material: ShaderMaterial
var pointer_target := Vector2.ZERO
var pointer := Vector2.ZERO
var elapsed := START_TIME


func _ready() -> void:
	super._ready()
	canvas = ColorRect.new()
	canvas.name = "SandDunesCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = DUNES_SHADER
	shader_material.set_shader_parameter("overlay_opacity", OVERLAY_OPACITY)
	canvas.material = shader_material
	add_child(canvas)
	update_shader_size()
	pass


func on_resized() -> void:
	update_shader_size()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	elapsed += minf(delta, 0.1)
	pointer = pointer.lerp(pointer_target, 1.0 - exp(-POINTER_EASE * minf(delta, 0.1)))
	shader_material.set_shader_parameter("pointer", pointer)
	shader_material.set_shader_parameter("elapsed", elapsed)
	pass


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseMotion:
		return
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	pointer_target = event.position / viewport_size - Vector2(0.5, 0.5)
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = START_TIME
	pointer = Vector2.ZERO
	pointer_target = Vector2.ZERO
	if shader_material != null:
		shader_material.set_shader_parameter("pointer", pointer)
		shader_material.set_shader_parameter("elapsed", elapsed)
	pass


func update_shader_size() -> void:
	if shader_material != null:
		shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	pass
