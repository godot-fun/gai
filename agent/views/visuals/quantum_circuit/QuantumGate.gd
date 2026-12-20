extends Node2D

## One instanced draw for all beveled gates. Draw glyphs in a separate pass
## so they stay crisp and use the same font metrics as the rest of the overlay.
const GATE_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumGate.gdshader")

var batch := MultiMesh.new()
var shader_material := ShaderMaterial.new()
var labels := PackedStringArray()
var centers := PackedVector2Array()
var inks := PackedColorArray()


func _init(capacity: int) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	shader_material.shader = GATE_SHADER
	var instances := MultiMeshInstance2D.new()
	instances.multimesh = batch
	instances.material = shader_material
	instances.show_behind_parent = true
	add_child(instances)
	pass


func refresh_palette() -> void:
	shader_material.set_shader_parameter("surface", Colors.deep_surface)
	shader_material.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	shader_material.set_shader_parameter("glint", Colors.primary_text)
	pass


func begin_frame() -> void:
	labels.clear()
	centers.clear()
	inks.clear()
	pass


func add_gate(pos: Vector2, label: String, tint: Color, alpha: float, signed_radius: float, spin: float, signal_value: float, kind: int, lift: float) -> void:
	var index := labels.size()
	var scale_factor := (absf(signed_radius) + 19.0) * 2.0
	batch.set_instance_transform_2d(index, Transform2D(0.0, Vector2.ONE * scale_factor, 0.0, pos))
	batch.set_instance_color(index, Color(tint, alpha))
	# Pack the short reveal in the fractional part, preserving the gate kind.
	batch.set_instance_custom_data(index, Color(signed_radius, spin, signal_value, kind + (1.0 - lift) * 0.5))
	labels.append(label)
	centers.append(pos)
	inks.append(VisualColor.stroke(tint.lerp(Colors.primary_text, 0.69), alpha * smoothstep(0.40, 0.88, lift)))
	pass


func end_frame() -> void:
	batch.visible_instance_count = labels.size()
	queue_redraw()
	pass


func _draw() -> void:
	if labels.is_empty():
		return
	var font := Fonts.semibold()
	var font_size := Typography.label_small
	for i in range(labels.size()):
		var width := font.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, centers[i] + Vector2(-width * 0.5, 4.5), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, inks[i])
	pass
