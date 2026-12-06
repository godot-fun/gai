static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.NOISE_TERRAIN)
	assert(effect is NoiseTerrain)
	effect.free()
	pass


func shader_canvas_builds_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := NoiseTerrain.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.shader_material != null)
	assert(effect.shader_material.shader == NoiseTerrain.LANDSCAPE_SHADER)
	assert(effect.canvas.color == Color.TRANSPARENT)
	assert(effect.canvas.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.response_energy, 0.0))
	effect.free()
	pass


func model_events_drive_distinct_energies_test() -> void:
	var effect := NoiseTerrain.new()
	effect.on_message_update(1, "reasoning response", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	assert(is_equal_approx(effect.response_energy, 0.0))
	effect.on_message_update(1, "final response", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_tool_execution_start(1, "call", "test", {})
	assert(is_equal_approx(effect.target_tool_pulse, 1.0))
	assert(is_equal_approx(effect.tool_pulse, 0.0))
	effect.on_tool_execution_end(1, "call", "test", AgentToolResult.ok("done"))
	assert(is_equal_approx(effect.target_success_pulse, 1.0))
	effect.on_tool_execution_end(1, "call", "test", AgentToolResult.error("failed"))
	assert(is_equal_approx(effect.target_failure_pulse, 1.0))
	effect.free()
	pass


static func event_energy_changes_continuously_test() -> void:
	var first := NoiseTerrain.smooth_energy(0.0, 1.0, 1.0 / 60.0, NoiseTerrain.PULSE_RISE_SPEED, NoiseTerrain.PULSE_FALL_SPEED)
	var second := NoiseTerrain.smooth_energy(first, 1.0, 1.0 / 60.0, NoiseTerrain.PULSE_RISE_SPEED, NoiseTerrain.PULSE_FALL_SPEED)
	assert(first > 0.0 and first < 1.0)
	assert(second > first and second < 1.0)
	var falling := NoiseTerrain.smooth_energy(second, 0.0, 1.0 / 60.0, NoiseTerrain.PULSE_RISE_SPEED, NoiseTerrain.PULSE_FALL_SPEED)
	assert(falling > 0.0 and falling < second)
	pass


static func mouse_interaction_is_absent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/noise_terrain/NoiseTerrain.gd")
	assert(not source.contains("func _input("))
	assert(not source.contains("InputEventMouse"))
	assert(not source.contains("dragging"))
	assert(not source.contains("previous_pointer"))
	pass


static func full_screen_background_is_absent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/noise_terrain/NoiseTerrain.gd")
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/noise_terrain/NoiseTerrain.gdshader")
	assert(not source.contains("func draw_background("))
	assert(not source.contains("draw_background()"))
	assert(shader_source.contains("COLOR = vec4(0.0)"))
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_noise_terrain\""))
	pass
