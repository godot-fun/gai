static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SAND_DUNES)
	assert(effect is SandDunes)
	effect.free()
	pass


func canvas_uses_dunes_shader_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SandDunes.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.shader_material != null)
	assert(effect.shader_material.shader == SandDunes.DUNES_SHADER)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), SandDunes.OVERLAY_OPACITY))
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size.max(Vector2.ONE))
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.elapsed, SandDunes.START_TIME))
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_sand_dunes\""))
	pass
