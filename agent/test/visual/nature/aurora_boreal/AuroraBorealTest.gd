static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.AURORA_BOREAL)
	assert(effect is AuroraBoreal)
	effect.free()
	pass


func the_scene_composites_once_above_the_chat_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := AuroraBoreal.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.layer != null)
	assert(effect.layer.host == effect)
	assert(effect.shader_material.shader == AuroraBoreal.SKY_SHADER)
	assert(effect.canvas.get_parent() == effect.composite_viewport)
	assert(effect.layer.get_parent() == effect.composite_viewport)
	# Sky and ridge paint opaque into the composite; the transcript only sees the painting through
	# the display's brightness-weighted alpha, which keeps the night sky see-through.
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), AuroraBoreal.BUFFER_OPACITY))
	assert(effect.composite_viewport.size == Vector2i(1280, 600))
	assert(effect.display.texture == effect.composite_viewport.get_texture())
	var overlay: ShaderMaterial = effect.display.material
	assert(overlay != null)
	assert(overlay.shader == AuroraBoreal.OVERLAY_SHADER)
	assert(is_equal_approx(overlay.get_shader_parameter("bright_alpha"), AuroraBoreal.CURTAIN_OPACITY))
	assert(is_equal_approx(overlay.get_shader_parameter("dark_alpha"), AuroraBoreal.NIGHT_OPACITY))
	assert(AuroraBoreal.NIGHT_OPACITY < AuroraBoreal.CURTAIN_OPACITY)
	assert(AuroraBoreal.CURTAIN_OPACITY < 1.0)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.unit_scale(), effect.size.y / AuroraBoreal.SOURCE_HEIGHT))
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("star_seed"), effect.star_seed))
	effect.set_visual_visible(false, false)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func the_ridges_span_the_visible_width_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := AuroraBoreal.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(600.0, 1920.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	# One source pixel per screen pixel, so 600px of overlay is 600 source px of ridge.
	assert(is_equal_approx(effect.frame_source_width(), 600.0))
	assert(effect.ridges.size() == AuroraBoreal.RIDGE_BASE.size())
	for index in range(effect.ridges.size()):
		var ridge := effect.ridges[index]
		assert(ridge.size() > 100)
		assert(is_equal_approx(ridge[0].x, 0.0))
		assert(ridge[ridge.size() - 1].x <= effect.frame_source_width())
		for point: Vector2 in ridge:
			assert(point.y <= AuroraBoreal.RIDGE_BASE[index])
			assert(point.y >= AuroraBoreal.RIDGE_BASE[index] - AuroraBoreal.RIDGE_AMPLITUDE[index] - 0.001)
	# The source layers them back to front with their feet 40, 20 and 0 px below the horizon.
	assert(is_equal_approx(AuroraBoreal.RIDGE_BASE[0], AuroraBoreal.RIDGE_BASE[1] + 20.0))
	assert(is_equal_approx(AuroraBoreal.RIDGE_BASE[1], AuroraBoreal.RIDGE_BASE[2] + 20.0))
	assert(is_equal_approx(AuroraBoreal.RIDGE_BASE[2], AuroraBoreal.HORIZON * AuroraBoreal.SOURCE_HEIGHT))
	effect.free()
	pass


func pines_stand_on_the_front_ridge_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := AuroraBoreal.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(540.0, 960.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var front := effect.ridges[effect.ridges.size() - 1]
	# One pine every fourth sample, a little over half of them kept.
	assert(effect.pines.size() > 0)
	assert(effect.pines.size() <= int(front.size() / AuroraBoreal.TREE_SAMPLE_STEP) + 1)
	var planted := 0
	for pine: AuroraBoreal.Pine in effect.pines:
		var matches := 0
		for index in range(front.size()):
			if is_equal_approx(front[index].x, pine.x):
				matches += 1
				assert(is_equal_approx(pine.base_y, front[index].y))
				assert(index % AuroraBoreal.TREE_SAMPLE_STEP == 0)
		assert(matches == 1)
		assert(pine.height >= AuroraBoreal.TREE_HEIGHT_MIN)
		assert(pine.height <= AuroraBoreal.TREE_HEIGHT_MAX)
		assert(pine.width >= pine.height * AuroraBoreal.TREE_WIDTH_MIN)
		assert(pine.width <= pine.height * AuroraBoreal.TREE_WIDTH_MAX)
		planted += 1
	assert(planted == effect.pines.size())
	effect.free()
	pass


func agent_start_regenerates_the_sky_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := AuroraBoreal.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(540.0, 960.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var first_star_seed := effect.star_seed
	var first_ridge_seed := effect.ridge_seed
	var first_ridge := effect.ridges[2].duplicate()
	effect.aurora_time = 42.0
	effect.on_agent_start(1)
	assert(effect.aurora_time == 0.0)
	assert(effect.success_pulse == 0.0)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("star_seed"), effect.star_seed))
	# A new night sky and a new ridge: the sketch reseeds everything on load.
	var changed := not is_equal_approx(first_star_seed, effect.star_seed) or first_ridge_seed != effect.ridge_seed
	for index in range(mini(first_ridge.size(), effect.ridges[2].size())):
		changed = changed or not is_equal_approx(first_ridge[index].y, effect.ridges[2][index].y)
	assert(changed)
	effect.free()
	pass


func resizing_keeps_the_same_ridge_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := AuroraBoreal.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(540.0, 960.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var seed_before := effect.ridge_seed
	var star_before := effect.star_seed
	var first_ridge := effect.ridges[2].duplicate()
	effect.size = Vector2(1080.0, 960.0)
	effect.on_resized()
	await tree.process_frame
	assert(effect.ridge_seed == seed_before)
	assert(is_equal_approx(effect.star_seed, star_before))
	# The same seeded noise line simply extends to the new width.
	for index in range(mini(first_ridge.size(), effect.ridges[2].size())):
		assert(is_equal_approx(first_ridge[index].y, effect.ridges[2][index].y))
	assert(effect.ridges[2].size() > first_ridge.size())
	assert(effect.ridges[2][effect.ridges[2].size() - 1].x <= effect.frame_source_width())
	effect.free()
	pass


func agent_activity_drives_the_curtains_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := AuroraBoreal.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(540.0, 960.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var calm_time := effect.aurora_time
	effect._process(0.5)
	assert(effect.aurora_time > calm_time)
	effect.on_turn_start(1)
	assert(effect.target_reasoning_energy >= 0.30)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.30)
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	effect.on_tool_execution_end(1, "call-1", "read_file", AgentToolResult.new())
	assert(effect.target_success_pulse == 1.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_message_complete(1, null)
	assert(effect.target_success_pulse > 0.0)
	# A busy run pushes the sketch's clock along faster than an idle one.
	effect.response_energy = 1.0
	effect.reasoning_energy = 1.0
	var before_busy := effect.aurora_time
	effect._process(0.5)
	var busy_step := effect.aurora_time - before_busy
	effect.response_energy = 0.0
	effect.reasoning_energy = 0.0
	effect.tool_pulse = 0.0
	effect.success_pulse = 0.0
	var before_idle := effect.aurora_time
	effect._process(0.5)
	assert(effect.aurora_time - before_idle < busy_step)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("aurora_time"), effect.aurora_time))
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_aurora_boreal\""))
	pass
