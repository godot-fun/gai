class_name OrbColorController
extends RefCounted

## Titanium and cobalt stay cool when a tool starts. Gold is reserved for
## action paths, their reflections and a few inlaid details.
class Layer:
	const PREPARE_LEAD := 0.014

	var instance: GeometryInstance3D
	var material: ShaderMaterial
	var program: Shader
	var threshold: float

	func unfold(progress: float) -> void:
		# Let the renderer prepare the shader before the first visible draw.
		if progress >= threshold - PREPARE_LEAD and material.shader == null:
			material.shader = program
		instance.visible = progress >= threshold
		pass


var layers: Array[Layer] = []
var deployment := 1.0
var materials: Array[ShaderMaterial] = []
var display_color := Color.TRANSPARENT
var light_theme := false
var tint := Color.TRANSPARENT
var detail := 1.0


func make_material(shader: Shader, priority: int = 0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	material.set_shader_parameter(&"camera_distance", OrbVisualScale.CAMERA_DISTANCE)
	material.set_shader_parameter(&"detail", detail)
	materials.append(material)
	return material


## A first shader bind is expensive in Compatibility. Stage the bindings
## across the entrance, just before each mesh can reach the screen. All
## uniforms are already populated, including on an instantaneous open.
func stage(parent: Node3D, label: String, mesh: Mesh, program: Shader, count: int, threshold: float, priority: int = 0) -> MultiMeshInstance3D:
	var instance := JarvisGeometry.batch(parent, label, mesh, make_material(null, priority), count)
	stage_shader(instance, program, threshold)
	return instance


func stage_shader(instance: GeometryInstance3D, program: Shader, threshold: float) -> void:
	var layer := Layer.new()
	layer.program = program
	layer.threshold = threshold
	layer.material = instance.material_override as ShaderMaterial
	layer.instance = instance
	layer.unfold(deployment)
	layers.append(layer)
	pass


func set_deployment(progress: float) -> void:
	deployment = progress
	for layer in layers:
		layer.unfold(progress)
	broadcast(&"deployment", progress)
	pass


func broadcast(key: StringName, value: Variant) -> void:
	for material in materials:
		material.set_shader_parameter(key, value)
	pass


func set_light_theme(light: bool) -> void:
	light_theme = light
	broadcast(&"light_theme", light)
	update_display_color()
	pass


func update_display_color() -> void:
	display_color = VisualColor.ink_color(tint, 0.0, 1.08) if light_theme else VisualColor.neon_color(tint)
	pass


func sync_palette(phase: OrbPhase.Phase, delta: float, immediate: bool = false) -> void:
	var target := OrbPhase.color_for(phase)
	if not immediate and tint == target:
		return
	tint = target if immediate or tint.is_equal_approx(target) else tint.lerp(target, 1.0 - exp(-6.2 * delta))
	update_display_color()
	broadcast(&"primary", tint)
	pass


func set_detail(value: float) -> void:
	detail = value
	broadcast(&"detail", detail)
	pass


func animate(motion: Vector4, wave: Vector4, form: Vector4, activity: Vector4, behavior: Vector4, optics: Vector4) -> void:
	for material in materials:
		material.set_shader_parameter(&"motion", motion)
		material.set_shader_parameter(&"wave", wave)
		material.set_shader_parameter(&"form", form)
		material.set_shader_parameter(&"activity", activity)
		material.set_shader_parameter(&"behavior", behavior)
		material.set_shader_parameter(&"optics", optics)
	pass
