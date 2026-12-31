extends RefCounted


func capsule_resize_and_material_isolation_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var target := Control.new()
	target.size = Vector2(240, 48)
	var capsule := MovingAccentBorder.attach(target)
	assert(capsule.border_material.get_shader_parameter("rect_size") == capsule.size)
	assert(capsule.border_material.get_shader_parameter("accent_color") == ThemeColor.theme_color)
	var rounded := MovingAccentBorder.attach(target, 8.0, 1.0)
	(Engine.get_main_loop() as SceneTree).root.add_child(target)
	assert(capsule.border_material != rounded.border_material)
	assert(capsule.border_material.get_shader_parameter("corner_radius") == 24.0)
	target.size.y = 80
	assert(capsule.border_material.get_shader_parameter("rect_size") == capsule.size)
	assert(capsule.border_material.get_shader_parameter("corner_radius") == 40.0)
	assert(rounded.border_material.get_shader_parameter("corner_radius") == 8.0)
	assert(rounded.border_material.get_shader_parameter("highlight_strength") == 1.0)
	target.free()
	pass
