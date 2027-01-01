static func visual_script_instantiates_test() -> void:
	var effect := Visuals.create(Visuals.Type.ELECTRONIC_CONTOURS)
	assert(effect is ElectronicContours)
	effect.free()
	pass


static func stream_is_bounded_and_empty_deltas_are_ignored_test() -> void:
	var effect := ElectronicContours.new()
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.charge == 0.0)
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	var thought := effect.charge
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(thought > 0.0 and effect.charge > thought)
	effect.on_message_update(1, "a".repeat(4000), OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.charge == 1.0)
	effect.free()
	pass


static func single_character_stream_sustains_then_releases_test() -> void:
	var effect := ElectronicContours.new()
	for frame in 120:
		if frame % 6 == 0:
			effect.on_message_update(1, "字", OpenAiClient.STREAM_KIND_CONTENT)
		effect.advance(1.0 / 60.0)
	assert(effect.brightness > 0.8)
	for frame in 240:
		effect.advance(1.0 / 60.0)
	assert(effect.charge == 0.0 and effect.brightness == 0.0)
	effect.free()
	pass


static func frame_rate_independent_motion_test() -> void:
	var slow := ElectronicContours.new()
	var fast := ElectronicContours.new()
	for effect: ElectronicContours in [slow, fast]:
		effect.on_agent_start(1)
		effect.on_tool_execution_start(1, "a", "read", {})
	for frame in 8:
		slow.advance(0.1)
	for frame in 96:
		fast.advance(1.0 / 120.0)
	assert(absf(slow.brightness - fast.brightness) < 0.005)
	assert(is_equal_approx(slow.phase, fast.phase))
	assert(is_equal_approx(slow.ignition, fast.ignition))
	assert(is_equal_approx(slow.tool_load, fast.tool_load))
	slow.free()
	fast.free()
	pass


static func long_tools_share_current_until_the_last_session_detaches_test() -> void:
	var effect := ElectronicContours.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.on_tool_execution_start(2, "a", "read", {})
	effect.on_tool_execution_start(2, "b", "grep", {})
	effect.on_tool_execution_end(2, "a", "read", AgentToolResult.ok("done"))
	effect.on_session_detached(1)
	for frame in 100:
		effect.advance(0.1)
	assert(effect.busy.size() == 1 and effect.busy[2].has("b"))
	assert(effect.brightness > 0.6 and effect.tool_load > 0.9)
	effect.on_tool_execution_end(2, "b", "grep", AgentToolResult.ok("done"))
	assert(effect.busy.is_empty() and effect.pulse == 0.0)
	for frame in 50:
		effect.advance(0.1)
	assert(effect.brightness == 0.0 and effect.pulse == 1.0)
	effect.free()
	pass


static func quick_batch_shares_one_pulse_and_keeps_failure_test() -> void:
	var effect := ElectronicContours.new()
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	assert(effect.fault == 1.0 and effect.pulse == 0.0)
	effect.advance(0.08)
	var progress := effect.pulse
	effect.on_tool_execution_end(2, "b", "grep", AgentToolResult.ok("ok"))
	assert(effect.pulse == progress and effect.fault > 0.0)
	for frame in 20:
		effect.advance(0.1)
	assert(effect.pulse == 1.0 and effect.fault == 0.0)
	effect.free()
	pass


func user_stop_skips_failure_and_release_test() -> void:
	var effect := ElectronicContours.new()
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		await effect.on_agent_end(1, marker)
		assert(not effect.closing and effect.fault == 0.0 and effect.pulse == 1.0)
	await effect.on_agent_end(1, "Request failed")
	effect.advance(0.1)
	assert(effect.closing and effect.fault > 0.0 and effect.release > 0.0)
	effect.free()
	pass


func queued_run_keeps_phase_and_clears_fault_test() -> void:
	var effect := ElectronicContours.new()
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	await effect.on_agent_end(1, "Request failed")
	effect.advance(0.2)
	var phase := effect.phase
	var amount := effect.brightness
	var release := effect.release
	effect.modulate.a = 0.4
	effect.on_agent_start(2)
	assert(effect.phase == phase and is_equal_approx(effect.brightness, amount * 0.4))
	assert(not effect.closing and effect.release == release and effect.fault == 0.0 and effect.pulse == 1.0)
	effect.advance(0.04)
	assert(effect.release > 0.0 and effect.release < release)
	effect.advance(0.15)
	assert(effect.release == 0.0)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var visuals := VisualLayer.new()
	stage.add_child(visuals)
	var effect := SimulateAgent.prepare_effect(visuals, Visuals.Type.ELECTRONIC_CONTOURS) as ElectronicContours
	assert(effect.contour_material.shader != null)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE and effect.field.gui_disable_input)
	assert(not effect.screen_rect.visible and not effect.is_processing())
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect._process(0.1)
	assert(effect.screen_rect.visible and effect.is_processing())
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	var phase := effect.phase
	stage.size = Vector2i(3840, 2160)
	assert(effect.phase == phase)
	assert(effect.contour_material.get_shader_parameter("map_size") == Vector2(stage.size))
	assert(effect.contour_material.get_shader_parameter("paper") == Colors.app_background)
	assert(effect.field.size.x * effect.field.size.y <= effect.field.MAX_CELLS)
	assert(absf(Vector2(effect.field.size).aspect() - Vector2(stage.size).aspect()) < 0.005)
	for frame in 240:
		if not effect.is_processing():
			break
		effect._process(1.0 / 60.0)
	assert(not effect.screen_rect.visible and not effect.is_processing())
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.field.capture.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.is_processing())
	effect._process(0.1)
	assert(effect.screen_rect.visible)
	effect.hide()
	assert(not effect.is_processing() and effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.field.size == Vector2i(2, 2) and effect.field.capture.size == effect.field.size)
	stage.queue_free()
	await tree.process_frame
	pass


## Move the only piece of UI without advancing time. The traces must follow on the
## same frame, even when the content is on a sibling CanvasLayer like the preview.
func rendered_contours_follow_current_screen_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1100, 600))
	var ui := CanvasLayer.new()
	ui.layer = 0
	stage.add_child(ui)
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	ui.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := ColorRect.new()
	# Reproduce the three-level difference at the dark sidebar divider.
	panel.color = paper.color
	panel.color.b += (-3.0 if paper.color.b > 0.5 else 3.0) / 255.0
	panel.position = Vector2(330, 250)
	panel.size = Vector2(120, 100)
	ui.add_child(panel)
	var visuals := VisualLayer.new()
	stage.add_child(visuals)
	var effect := SimulateAgent.prepare_effect(visuals, Visuals.Type.ELECTRONIC_CONTOURS) as ElectronicContours
	effect.process_mode = Node.PROCESS_MODE_DISABLED
	effect.set_visual_visible(true, false)
	var motion := InputEventMouseMotion.new()
	motion.position = panel.get_global_rect().get_center()
	stage.push_input(motion, true)
	effect.on_message_update(1, "hello", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.25)
	await RenderingServer.frame_post_draw
	assert(stage.gui_get_hovered_control() == panel and effect.pointer_light > 0.0)
	var left := stage.get_texture().get_image()
	var first_field := effect.field.get_texture().get_image()
	var next_edge := Vector2i(Vector2(650, 300) * Vector2(first_field.get_size()) / Vector2(stage.size))
	assert(first_field.get_pixelv(next_edge).b == 0.0)
	panel.position.x = 650.0
	effect.field.advance(1.0 / 60.0)
	await RenderingServer.frame_post_draw
	var right := stage.get_texture().get_image()
	var moved_field := effect.field.get_texture().get_image()
	assert(moved_field.get_pixelv(next_edge).b > 0.8)
	# The flash fades at rest without erasing the contour or moving the phase.
	for frame in 4:
		effect.field.advance(0.2)
		await RenderingServer.frame_post_draw
	var steady := effect.field.get_texture().get_image()
	assert(steady.get_pixelv(next_edge).b == 0.0)
	assert(steady.get_pixelv(next_edge).r == moved_field.get_pixelv(next_edge).r)
	panel.hide()
	await RenderingServer.frame_post_draw
	var empty := stage.get_texture().get_image()
	var a := Rect2i(265, 250, 65, 100)
	var b := Rect2i(770, 250, 65, 100)
	assert(left.get_region(a).get_data() != empty.get_region(a).get_data())
	assert(right.get_region(b).get_data() != empty.get_region(b).get_data())
	assert(left.get_region(b).get_data() == empty.get_region(b).get_data())
	assert(right.get_region(a).get_data() == empty.get_region(a).get_data())
	assert(empty.get_pixel(550, 300) == empty.get_pixel(300, 300))
	stage.queue_free()
	await tree.process_frame
	pass


## Sliding rows replace and reveal edges together. They should keep their lines
## without continuously triggering the flash intended for newly added content.
func rendered_scrolling_limits_repeated_flashes_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(400, 300))
	var rows := Node2D.new()
	stage.add_child(rows)
	for i in range(-3, 8):
		var bar := ColorRect.new()
		bar.color = Colors.primary_text
		bar.size = Vector2(340, 12)
		bar.position = Vector2(30, i * 48)
		rows.add_child(bar)
	var effect := ElectronicContours.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.process_mode = Node.PROCESS_MODE_DISABLED
	effect.set_visual_visible(true, false)
	effect.on_message_complete(1, OpenAiUsage.new())
	effect._process(0.2)
	await RenderingServer.frame_post_draw
	var observed: Array[float] = []
	for frame in 6:
		rows.position.y += 16.0
		effect.field.advance(1.0 / 60.0)
		await RenderingServer.frame_post_draw
		var field := effect.field.get_texture().get_image()
		var energy := 0.0
		var count := 0
		for y in range(field.get_height() / 4, field.get_height() * 3 / 4):
			energy += field.get_pixel(field.get_width() / 2, y).b
			count += 1
		observed.append(energy / count)
	assert(observed.front() > 0.05 and observed.back() < observed.front() * 0.4)
	stage.queue_free()
	await tree.process_frame
	pass


## The dummy renderer cannot read back screen textures. Run this scene with
## the project's GL renderer to check actual text coverage and inherited alpha.
func rendered_text_and_fade_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(480, 270))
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
	effect.on_message_complete(1, OpenAiUsage.new())
	effect._process(0.25)
	await RenderingServer.frame_post_draw
	var active := stage.get_texture().get_image()
	await RenderingServer.frame_post_draw
	var still := stage.get_texture().get_image()
	assert(active.get_data() == still.get_data())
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
