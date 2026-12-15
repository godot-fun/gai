class_name OrbColorController
extends RefCounted

## The entire instrument shares a phase tint, a cooler shadow and a contrasting signal.
var materials: Array[ShaderMaterial] = []
var display_color := Color.TRANSPARENT
var secondary_color := Color.TRANSPARENT
var signal_color := Color.TRANSPARENT
var light_theme := false


func make_material(shader: Shader, priority: int = 0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = priority
	material.set_shader_parameter(&"camera_distance", OrbVisualScale.CAMERA_DISTANCE)
	material.set_shader_parameter(&"core_radius", OrbVisualScale.CORE_RADIUS)
	material.set_shader_parameter(&"tool_axis", OrbVisualScale.tool_axis())
	materials.append(material)
	return material


func sync_palette(phase: OrbPhase.Phase, delta: float, immediate: bool = false) -> void:
	var target := OrbPhase.color_for(phase)
	var light := ThemeColor.is_light_theme()
	var warm := target.h < 0.225 or target.h >= 0.92
	var secondary := VisualColor.shift_hsv(target, -0.085 if warm else 0.112, 1.15, 0.98)
	var signal_hue := 0.51 if warm else 0.095
	var highlight := VisualColor.appearance_color(Color.from_hsv(signal_hue, 0.8, 1.0))
	if not immediate and light_theme == light and display_color == target and secondary_color == secondary and signal_color == highlight:
		return
	light_theme = light
	# Interpolate all three swatches independently. A hue crossing the warm/cool
	# boundary must never flip all the signal lights in a single frame.
	var blend := 1.0 if immediate else 1.0 - exp(-5.5 * delta)
	display_color = blend_color(display_color, target, blend)
	secondary_color = blend_color(secondary_color, secondary, blend)
	signal_color = blend_color(signal_color, highlight, blend)
	for material in materials:
		material.set_shader_parameter(&"primary", display_color.lightened(0.035 if light else 0.12))
		material.set_shader_parameter(&"secondary", secondary_color.lightened(0.035 if light else 0.07))
		material.set_shader_parameter(&"signal_color", signal_color)
		material.set_shader_parameter(&"light_theme", light)
	pass


func blend_color(current: Color, target: Color, amount: float) -> Color:
	return target if current.is_equal_approx(target) or amount >= 1.0 else current.lerp(target, amount)


func animate(motion: Vector4, wave: Vector4, form: Vector4, activity: Vector4) -> void:
	for material in materials:
		material.set_shader_parameter(&"motion", motion)
		material.set_shader_parameter(&"wave", wave)
		material.set_shader_parameter(&"form", form)
		material.set_shader_parameter(&"activity", activity)
	pass
