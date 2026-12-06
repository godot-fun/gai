static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PERLIN_LANDSCAPE)
	assert(effect is PerlinLandscape)
	effect.free()
	pass


func gpu_canvas_builds_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := PerlinLandscape.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.canvas.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.shader_material != null)
	assert(effect.shader_material.shader == PerlinLandscape.LANDSCAPE_SHADER)
	var expected_background := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	var actual_background: Color = effect.shader_material.get_shader_parameter("atmosphere_color")
	assert(actual_background.is_equal_approx(expected_background))
	effect.free()
	pass


func visible_transparent_effect_draws_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := PerlinLandscape.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.visible = true
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	assert(effect.is_visible_in_tree())
	effect.free()
	pass


static func background_drawing_is_absent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/perlin_landscape/PerlinLandscape.gd")
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/perlin_landscape/PerlinLandscape.gdshader")
	assert(not source.contains("draw_rect("))
	assert(shader_source.contains("float atmosphere ="))
	assert(shader_source.contains("uniform vec3 atmosphere_color : source_color"))
	assert(source.contains("VisualColor.appearance_color(ThemeColor.accent_theme_color())"))
	assert(shader_source.contains("float atmosphere_profile = exp("))
	assert(shader_source.contains("float atmosphere_dither ="))
	assert(not shader_source.contains("atmosphere_top"))
	assert(not shader_source.contains("atmosphere_bottom"))
	assert(shader_source.contains("There is deliberately no opaque full-screen background"))
	assert(not shader_source.contains("COLOR = vec4(vec3(0.0), 1.0)"))
	assert(shader_source.contains("combined_alpha"))
	pass


static func shader_uses_projected_quad_grid_without_diagonals_test() -> void:
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/perlin_landscape/PerlinLandscape.gdshader")
	assert(shader_source.contains("float column ="))
	assert(shader_source.contains("float row ="))
	assert(shader_source.contains("max(line_mask.x, line_mask.y)"))
	assert(not shader_source.contains("draw_primitive"))
	assert(not shader_source.contains("triangle"))
	pass


func model_events_drive_landscape_test() -> void:
	var effect := PerlinLandscape.new()
	effect.on_turn_start(1)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_message_update(1, "visible answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_tool_execution_start(1, "call", "test", {})
	assert(is_equal_approx(effect.target_tool_pulse, 1.0))
	effect.on_tool_execution_end(1, "call", "test", AgentToolResult.ok("done"))
	assert(is_equal_approx(effect.target_success_pulse, 1.0))
	effect.on_tool_execution_end(1, "call", "test", AgentToolResult.error("failed"))
	assert(is_equal_approx(effect.target_failure_pulse, 1.0))
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_perlin_landscape\""))
	pass
