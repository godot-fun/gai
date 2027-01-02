func both_streams_survive_a_burst_without_a_backlog_test() -> void:
	var effect := InkFluid.new()
	for i in range(100):
		effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
		effect.on_message_update(1, "reasoning", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_field(1.0 / 60.0)
	assert(effect.impulse_shapes.size() == 2)
	assert(effect.impulse_shapes[0].w > 0.0 and effect.impulse_shapes[1].w < 0.0)
	effect.step_field(1.0 / 60.0)
	assert(effect.impulse_shapes.size() == 2)
	for i in range(60):
		effect.step_field(1.0 / 60.0)
	assert(effect.impulse_shapes.size() == 4)
	effect.free()
	pass


func stop_releases_both_brushes_without_an_error_test() -> void:
	var effect := InkFluid.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("missing"))
	assert(effect.failure_tint == 1.0 and effect.fault_position == VisualEffect.tool_anchor("read"))
	effect.on_message_update(1, "unfinished answer", OpenAiClient.STREAM_KIND_CONTENT)
	await effect.on_agent_end(1, "Stop..")
	assert(effect.failure_tint == 0.0 and effect.activity_floor == 0.0)
	var count := effect.impulse_shapes.size()
	for i in range(120):
		effect.step_field(1.0 / 60.0)
	assert(effect.impulse_shapes.size() == count)
	effect.on_agent_start(2)
	assert(effect.impulse_shapes.size() == 2 and effect.field_time == 0.0)
	await effect.on_agent_end(2, "failed")
	assert(effect.failure_tint == 1.0)
	effect.free()
	pass


func drag_stirs_only_the_live_effect_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := InkFluid.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	await tree.process_frame
	effect.size = Vector2(800, 500)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(100, 300)
	effect._input(click)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = Vector2(200, 250)
	effect._input(motion)
	effect.step_field(1.0 / 60.0)
	var stroke := effect.impulse_shapes[-1]
	assert(Vector2(stroke.x, stroke.y).is_equal_approx(Vector2(0.25, 0.5)))
	assert(effect.impulse_vectors[-1].x > 0.0 and effect.impulse_vectors[-1].y < 0.0)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var count := effect.impulse_shapes.size()
	effect.step_field(1.0 / 60.0)
	effect.set_visual_visible(false, false)
	effect._input(click)
	assert(effect.impulse_shapes.size() == count)
	effect.free()
	pass


## No new pours during the resize. Both colors must come from the old field.
func rendered_pigments_survive_resize_and_leave_text_intact_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 480)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(stage)
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "Ink Fluid"
	label.position = Vector2(100, 300)
	label.add_theme_color_override("font_color", Colors.primary_text)
	stage.add_child(label)
	var effect := InkFluid.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	await RenderingServer.frame_post_draw
	var original := stage.get_texture().get_image()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for frame in range(24):
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
	var active := stage.get_texture().get_image()
	var text_pixels := 0
	var changed := 0
	for y in range(240, 400):
		for x in range(40, 260):
			var before := original.get_pixel(x, y)
			var after := active.get_pixel(x, y)
			if absf(before.r - paper.color.r) > 0.25:
				assert(before == after)
				text_pixels += 1
			elif absf(before.g - after.g) > 0.04:
				changed += 1
	assert(text_pixels > 30 and changed > 300)
	stage.size = Vector2i(540, 680)
	for frame in range(16):
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
	var image := effect.pigment.get_texture().get_image()
	assert(image.get_size() == stage.size)
	var peak := Vector2.ZERO
	for y in range(0, image.get_height(), 5):
		for x in range(0, image.get_width(), 5):
			var dye := image.get_pixel(x, y)
			peak = peak.max(Vector2(dye.r, dye.g))
	assert(peak.x > 0.08 and peak.y > 0.08)
	await effect.on_agent_end(1, "Stop.")
	effect.step_activity(2.0)
	effect._process(1.0 / 60.0)
	await RenderingServer.frame_post_draw
	assert(not effect.chain.running and not effect.pigment.running)
	var idle := stage.get_texture().get_image()
	effect.set_visual_visible(false, false)
	await RenderingServer.frame_post_draw
	assert(idle.get_data() == stage.get_texture().get_image().get_data())
	stage.free()
	pass
