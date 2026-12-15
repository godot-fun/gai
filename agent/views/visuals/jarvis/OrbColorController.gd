class_name OrbColorController
extends RefCounted

## Titanium and cobalt stay cool when a tool starts. Gold is reserved for
## action paths, their reflections and a few inlaid details.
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


func broadcast(key: StringName, value: Variant) -> void:
	for material in materials:
		material.set_shader_parameter(key, value)
	pass


func sync_palette(phase: OrbPhase.Phase, delta: float, immediate: bool = false) -> void:
	var target := OrbPhase.color_for(phase)
	var light := ThemeColor.is_light_theme()
	if not immediate and tint == target and light_theme == light:
		return
	light_theme = light
	tint = target if immediate or tint.is_equal_approx(target) else tint.lerp(target, 1.0 - exp(-6.2 * delta))
	display_color = VisualColor.appearance_color(tint)
	broadcast(&"primary", tint)
	broadcast(&"light_theme", light)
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
