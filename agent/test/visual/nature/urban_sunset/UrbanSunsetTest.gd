static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.URBAN_SUNSET)
	assert(effect is UrbanSunset)
	effect.free()
	pass


func the_scene_composites_once_above_the_chat_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := UrbanSunset.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.layer != null)
	assert(effect.layer.host == effect)
	assert(effect.shader_material.shader == UrbanSunset.SKY_SHADER)
	assert(effect.canvas.get_parent() == effect.composite_viewport)
	assert(effect.layer.get_parent() == effect.composite_viewport)
	# Sky and skyline are painted opaque into the composite; the dark city can only reach the
	# transcript through the one display alpha, so it never becomes a solid block over the chat.
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), UrbanSunset.BUFFER_OPACITY))
	assert(effect.composite_viewport.size == Vector2i(1280, 600))
	assert(effect.display.texture == effect.composite_viewport.get_texture())
	assert(is_equal_approx(effect.display.modulate.a, UrbanSunset.OVERLAY_OPACITY))
	assert(UrbanSunset.OVERLAY_OPACITY < 1.0)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.unit_scale(), effect.size.y / UrbanSunset.SOURCE_HEIGHT))
	effect.set_visual_visible(false, false)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func the_city_spans_the_visible_width_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := UrbanSunset.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1200.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	# One source pixel per screen pixel, so 1200px of overlay is 1200 source px of city.
	assert(is_equal_approx(effect.frame_source_width(), 1200.0))
	assert(effect.buildings.size() > 5)
	assert(effect.buildings[0].x <= 0.0)
	assert(effect.buildings[effect.buildings.size() - 1].x + effect.buildings[effect.buildings.size() - 1].width >= 1200.0)
	for building: UrbanSunset.Building in effect.buildings:
		assert(building.width >= UrbanSunset.BUILDING_MIN_WIDTH)
		assert(building.width <= UrbanSunset.BUILDING_MIN_WIDTH + UrbanSunset.BUILDING_WIDTH_SPREAD)
		assert(building.height >= UrbanSunset.BUILDING_MIN_HEIGHT)
		assert(building.height <= UrbanSunset.BUILDING_MIN_HEIGHT + UrbanSunset.BUILDING_HEIGHT_SPREAD)
	assert(effect.power_poles.size() >= 10)
	for pole: UrbanSunset.PowerPole in effect.power_poles:
		assert(is_equal_approx(pole.ground_y, UrbanSunset.SKYLINE_Y * UrbanSunset.SOURCE_HEIGHT + UrbanSunset.POLE_FOOT_OFFSET))
		assert(is_equal_approx(pole.crossbar_y, pole.height - UrbanSunset.CROSSBAR_FROM_TOP))
	# Three wires per span, plus the leading and trailing run-off pairs.
	var spans := effect.power_poles.size() - 1
	assert(effect.wires.size() == spans * UrbanSunset.WIRE_ATTACH_OFFSETS.size() + UrbanSunset.WIRE_ATTACH_OFFSETS.size() * 2)
	effect.free()
	pass


func agent_start_regenerates_the_city_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := UrbanSunset.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var first_seed := effect.city_seed
	var first_cloud_seed := effect.cloud_seed
	var first_widths := PackedFloat32Array()
	for building: UrbanSunset.Building in effect.buildings:
		first_widths.append(building.width)
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.cloud_time == 0.0)
	assert(effect.success_pulse == 0.0)
	assert(effect.shader_material.get_shader_parameter("cloud_seed") == effect.cloud_seed)
	# The source's "R" reseeds the skyline, so a second run differs.
	var changed := first_seed != effect.city_seed or not is_equal_approx(first_cloud_seed, effect.cloud_seed)
	for index in range(mini(first_widths.size(), effect.buildings.size())):
		changed = changed or not is_equal_approx(first_widths[index], effect.buildings[index].width)
	assert(changed)
	effect.free()
	pass


func windows_and_wires_sit_inside_their_buildings_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := UrbanSunset.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var lit := 0
	for building: UrbanSunset.Building in effect.buildings:
		var rows := int(floor((building.height - UrbanSunset.WINDOW_MARGIN * 2.0) / UrbanSunset.WINDOW_SPACING.y))
		var columns := int(floor((building.width - UrbanSunset.WINDOW_MARGIN * 2.0) / UrbanSunset.WINDOW_SPACING.x))
		for spec: UrbanSunset.LitWindow in building.windows:
			assert(spec.offset.x >= UrbanSunset.WINDOW_MARGIN)
			assert(spec.offset.y >= UrbanSunset.WINDOW_MARGIN)
			assert(spec.offset.x + spec.size.x <= UrbanSunset.WINDOW_MARGIN + float(columns) * UrbanSunset.WINDOW_SPACING.x)
			assert(spec.offset.y + spec.size.y <= UrbanSunset.WINDOW_MARGIN + float(rows) * UrbanSunset.WINDOW_SPACING.y)
			if spec.lit:
				lit += 1
	# The source lights ~30% of the cells it keeps.
	assert(lit > 0)
	for wire: UrbanSunset.Wire in effect.wires:
		assert(wire.sag >= UrbanSunset.WIRE_LEAD_SAG)
		assert(wire.from.x < wire.to.x)
	effect.free()
	pass


func resizing_keeps_the_same_city_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := UrbanSunset.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(600.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var seed_before := effect.city_seed
	var first_widths := PackedFloat32Array()
	for building: UrbanSunset.Building in effect.buildings:
		first_widths.append(building.width)
	effect.size = Vector2(1000.0, 600.0)
	effect.on_resized()
	await tree.process_frame
	assert(effect.city_seed == seed_before)
	for index in range(mini(first_widths.size(), effect.buildings.size())):
		assert(is_equal_approx(first_widths[index], effect.buildings[index].width))
	assert(effect.buildings.size() > first_widths.size())
	assert(effect.buildings[effect.buildings.size() - 1].x + effect.buildings[effect.buildings.size() - 1].width >= 1000.0)
	effect.free()
	pass


func agent_activity_drives_the_dusk_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := UrbanSunset.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var calm_sway := effect.wire_sway(effect.wires[0])
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	effect.on_tool_execution_end(1, "call-1", "read_file", AgentToolResult.new())
	assert(effect.target_success_pulse == 1.0)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_message_complete(1, null)
	assert(effect.target_success_pulse > 0.0)
	effect.reasoning_energy = 1.0
	assert(effect.wire_sway(effect.wires[0]) != calm_sway)
	var spec: UrbanSunset.LitWindow = null
	for building: UrbanSunset.Building in effect.buildings:
		for candidate: UrbanSunset.LitWindow in building.windows:
			if candidate.lit:
				spec = candidate
				break
		if spec != null:
			break
	assert(spec != null)
	var calm_alpha := effect.window_alpha(spec)
	effect.success_pulse = 1.0
	assert(effect.window_alpha(spec) > calm_alpha)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_urban_sunset\""))
	pass
