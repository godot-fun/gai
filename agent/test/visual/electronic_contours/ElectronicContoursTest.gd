static func visual_script_instantiates_test() -> void:
	var effect := ElectronicContours.new()
	assert(effect.get_script() == ElectronicContours)
	effect.free()
	pass


static func stream_energy_is_bounded_test() -> void:
	var effect := ElectronicContours.new()
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.relief_energy, 0.004))
	effect.relief_energy = 0.0
	effect.on_message_update(1, "a".repeat(10), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.relief_energy, 0.017))
	effect.relief_energy = 0.0
	effect.on_message_update(1, "a".repeat(1000), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.relief_energy, 0.042))
	effect.free()
	pass


static func scan_density_adapts_to_viewport_height_test() -> void:
	assert(ElectronicContours.line_count_for_height(0.0) == 72.0)
	assert(ElectronicContours.line_count_for_height(600.0) == 72.0)
	assert(ElectronicContours.line_count_for_height(1080.0) == 127.0)
	assert(ElectronicContours.line_count_for_height(1440.0) == 169.0)
	assert(ElectronicContours.line_count_for_height(2160.0) == 254.0)
	assert(ElectronicContours.line_count_for_height(4320.0) == 260.0)
	pass


static func single_character_stream_sustains_then_releases_test() -> void:
	var effect := ElectronicContours.new()
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.relief_energy == 0.0 and effect.stream_drive == 0.0)
	for frame in 120:
		if frame % 6 == 0:
			effect.on_message_update(1, "字", OpenAiClient.STREAM_KIND_CONTENT)
		effect.step_relief(1.0 / 60.0)
	assert(effect.relief_amount > 0.6)
	for frame in 180:
		effect.step_relief(1.0 / 60.0)
	assert(effect.relief_amount == 0.0 and effect.relief_velocity == 0.0)
	effect.free()
	pass


static func frame_rate_independent_motion_test() -> void:
	var slow := ElectronicContours.new()
	var fast := ElectronicContours.new()
	for effect: ElectronicContours in [slow, fast]:
		effect.trigger_quake(0.74)
	for frame in 8:
		slow.step_relief(0.1)
	for frame in 96:
		fast.step_relief(1.0 / 120.0)
	assert(absf(slow.relief_amount - fast.relief_amount) < 0.005)
	assert(absf(slow.raster_phase - fast.raster_phase) < 0.005)
	assert(slow.quake.is_equal_approx(fast.quake))
	slow.free()
	fast.free()
	pass


static func tool_fronts_merge_overlap_and_retire_test() -> void:
	var effect := ElectronicContours.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.step_relief(0.05)
	var progress := effect.quake_progress
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	assert(effect.quake_progress == progress and effect.quake.w == -1.0)
	assert(effect.echo == Vector4.ZERO)
	var first := effect.quake
	effect.on_tool_execution_start(2, "b", "grep", {})
	assert(effect.echo == first and effect.quake.w > 0.0)
	assert(Vector2(effect.quake.x, effect.quake.y).is_equal_approx(VisualEffect.tool_anchor("grep")))
	effect.step_relief(0.1)
	assert(effect.echo.z > first.z and effect.echo.w > first.w and effect.echo.w < 0.0)
	for frame in 90:
		effect.step_relief(1.0 / 60.0)
	assert(effect.quake == Vector4.ZERO and effect.echo == Vector4.ZERO)
	effect.free()
	pass


func user_stop_skips_failure_wave_test() -> void:
	var effect := ElectronicContours.new()
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		await effect.on_agent_end(1, marker)
		assert(effect.quake_energy == 0.0 and effect.relief_energy == 0.0)
	await effect.on_agent_end(1, "Request failed")
	assert(effect.quake.w < 0.0)
	effect.free()
	pass


func spring_builds_and_releases_terrain_test() -> void:
	var effect := ElectronicContours.new()
	effect.relief_energy = 1.0
	for _index in range(18):
		effect.step_relief(1.0 / 60.0)
	assert(effect.relief_amount > 0.0)
	assert(effect.raster_phase > 0.0)
	effect.relief_energy = 0.0
	for _index in range(240):
		effect.step_relief(1.0 / 60.0)
	assert(effect.relief_amount < 0.01)
	effect.free()
	pass


func quake_front_advances_test() -> void:
	var effect := ElectronicContours.new()
	effect.trigger_quake(0.8)
	var start_progress := effect.quake_progress
	effect.step_relief(1.0 / 60.0)
	assert(effect.quake_progress > start_progress)
	assert(effect.quake_energy < 0.8)
	effect.free()
	pass


func queued_run_keeps_phase_and_clears_fault_test() -> void:
	var effect := ElectronicContours.new()
	effect.set_visual_visible(true, false)
	effect.trigger_quake(1.0, Vector2(0.25, 0.75), true)
	effect.step_relief(0.2)
	var phase := effect.raster_phase
	var amount := effect.relief_amount
	effect.modulate.a = 0.4
	effect.on_agent_start(2)
	assert(effect.raster_phase == phase and is_equal_approx(effect.relief_amount, amount * 0.4))
	assert(effect.quake == Vector4.ZERO and effect.echo == Vector4.ZERO)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect := ElectronicContours.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	await scene_tree.process_frame
	var stage := SubViewport.new()
	stage.size = Vector2i(1280, 720)
	scene_tree.root.add_child(stage)
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assert(effect.relief_material != null)
	assert(effect.relief_material.shader != null)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(not effect.screen_rect.visible and not effect.is_processing())
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect._process(0.1)
	assert(effect.screen_rect.visible and effect.is_processing())
	var phase := effect.raster_phase
	stage.size = Vector2i(1920, 1080)
	assert(effect.raster_phase == phase)
	assert(effect.relief_material.get_shader_parameter("map_size") == Vector2(stage.size))
	assert(effect.relief_material.get_shader_parameter("line_count") == 127.0)
	assert(effect.relief_material.get_shader_parameter("paper") == Colors.app_background)
	for frame in 240:
		if not effect.is_processing():
			break
		effect._process(1.0 / 60.0)
	assert(not effect.screen_rect.visible and not effect.is_processing())
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.is_processing())
	effect._process(0.1)
	assert(effect.screen_rect.visible)
	effect.hide()
	assert(not effect.is_processing())
	stage.queue_free()
	await scene_tree.process_frame
	pass


## The dummy headless renderer cannot read back screen textures. Run this scene with
## the project's GL renderer to check the actual shader, screen copy and parent alpha.
func rendered_text_and_fade_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SubViewport.new()
	stage.size = Vector2i(480, 270)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(stage)
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "电子轮廓   GAI   100%"
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_color_override("font_color", Colors.primary_text)
	label.add_theme_font_size_override("font_size", Typography.title_large)
	stage.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var effect := ElectronicContours.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.process_mode = Node.PROCESS_MODE_DISABLED
	await RenderingServer.frame_post_draw
	var original := stage.get_texture().get_image()
	effect.set_visual_visible(true, false)
	effect.trigger_quake(1.0)
	effect._process(0.25)
	await RenderingServer.frame_post_draw
	var active := stage.get_texture().get_image()
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	var faded := stage.get_texture().get_image()
	assert(faded.get_data() == original.get_data())
	var ink_pixels := 0
	var changed_pixels := 0
	for y in range(0, stage.size.y, 2):
		for x in range(0, stage.size.x, 2):
			var source := original.get_pixel(x, y)
			var result := active.get_pixel(x, y)
			if absf(source.get_luminance() - paper.color.get_luminance()) > 0.15:
				ink_pixels += 1
				assert(source == result)
			elif absf(source.get_luminance() - result.get_luminance()) > 0.04:
				changed_pixels += 1
	assert(ink_pixels > 0 and changed_pixels > 100)
	stage.queue_free()
	await tree.process_frame
	pass
