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
	assert(RenderingServer.frame_pre_draw.is_connected(effect.field.refresh_regions))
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
	assert(not RenderingServer.frame_pre_draw.is_connected(effect.field.refresh_regions))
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
	# Geometry must survive even the three-level difference at the dark sidebar divider.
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
	# UPDATE_ONCE can remain on the node after the renderer consumes it.
	# Clear it explicitly to detect a fresh layout request on an idle frame.
	effect.field.capture.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# The flash fades at rest without erasing the contour or moving the phase.
	for frame in 4:
		effect.field.advance(0.2)
		await RenderingServer.frame_post_draw
	var steady := effect.field.get_texture().get_image()
	assert(steady.get_pixelv(next_edge).b == 0.0)
	assert(steady.get_pixelv(next_edge).r == moved_field.get_pixelv(next_edge).r)
	assert(effect.field.capture.render_target_update_mode == SubViewport.UPDATE_DISABLED)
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
	# Also protect the gaps around and between letters. A glyph must never
	# generate a path, even outside the opaque parts of its strokes.
	var interior := Rect2i(50, 55, 380, 160)
	assert(active.get_region(interior).get_data() == original.get_region(interior).get_data())
	assert(effect.field.region_count == 0)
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


## One trace per surface or button group, even as labels reflow. Clipping
## hides part of the original path without creating an edge at the clip line.
func visible_regions_ignore_text_and_group_buttons_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1100, 600))
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = Vector2(140, 80)
	clip.size = Vector2(800, 410)
	stage.add_child(clip)
	var panel := Panel.new()
	panel.position = Vector2(-90, 20)
	panel.size = Vector2(720, 160)
	panel.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Colors.surface, ControlSize.radius_lg))
	clip.add_child(panel)
	var label := Label.new()
	label.text = "First line"
	panel.add_child(label)
	var group := HFlowContainer.new()
	group.position = Vector2(0, 230)
	group.size = Vector2(780, 100)
	clip.add_child(group)
	for i in 3:
		var button := Button.new()
		button.custom_minimum_size = Vector2(210, 40)
		group.add_child(button)
	var effect := ElectronicContours.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.field.refresh_regions()
	assert(effect.field.region_count == 2)
	var original := effect.field.bounds.duplicate()
	var box := original[0]
	assert(box.x - box.z < effect.field.clips[0].x)
	label.text = "New content\n第二行文字，仍然使用同一条边线。"
	effect.field.refresh_regions()
	assert(effect.field.region_count == 2 and effect.field.bounds == original)
	group.hide()
	effect.field.refresh_regions()
	assert(effect.field.region_count == 1)
	# Exercise both ends of the shader array when many surfaces open and close.
	var rows := Control.new()
	stage.add_child(rows)
	var limit := effect.field.MAX_REGIONS
	for i in limit + 4:
		var row := ColorRect.new()
		row.position = Vector2(160, 10 + i * 16)
		row.size = Vector2(320, 12)
		rows.add_child(row)
	effect.field.refresh_regions()
	assert(effect.field.region_count == limit)
	assert(effect.contour_material.get_shader_parameter("region_count") == limit)
	rows.hide()
	effect.field.refresh_regions()
	assert(effect.contour_material.get_shader_parameter("region_count") == 1)
	stage.queue_free()
	await tree.process_frame
	pass


## Track both the screen (top to right) and a panel (right to bottom). A
## global brightness animation would brighten every probe at the same time.
func rendered_current_travels_around_corner_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 480))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := Panel.new()
	panel.position = Vector2(200, 120)
	panel.size = Vector2(400, 240)
	panel.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(paper.color, ControlSize.radius_lg))
	stage.add_child(panel)
	var effect := ElectronicContours.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.process_mode = Node.PROCESS_MODE_DISABLED
	effect.set_visual_visible(true, false)
	# Expected bright segments at 0.25, 0.75 and 1.5 seconds.
	var screen_probes: Array[Rect2i] = [Rect2i(520, 0, 72, 20), Rect2i(654, 0, 72, 20), Rect2i(780, 74, 20, 72)]
	var panel_probes: Array[Rect2i] = [Rect2i(559, 109, 53, 60), Rect2i(586, 194, 26, 72), Rect2i(511, 348, 78, 24)]
	var screen_light: Array[Vector3] = []
	var panel_light: Array[Vector3] = []
	for tick in range(1, 7):
		effect.on_message_complete(1, OpenAiUsage.new())
		effect._process(0.25)
		if tick not in [1, 3, 6]:
			continue
		await RenderingServer.frame_post_draw
		var image := stage.get_texture().get_image()
		screen_light.append(read_light(image, paper.color, screen_probes))
		panel_light.append(read_light(image, paper.color, panel_probes))
	for i in 3:
		assert(screen_light[i][i] > screen_light[(i + 1) % 3][i] * 1.25)
		assert(panel_light[i][i] > panel_light[(i + 1) % 3][i] * 1.25)
	stage.queue_free()
	await tree.process_frame
	pass


static func read_light(image: Image, paper: Color, probes: Array[Rect2i]) -> Vector3:
	var energy := Vector3.ZERO
	for i in probes.size():
		var area := probes[i]
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var diff := image.get_pixel(x, y) - paper
				energy[i] += absf(diff.r) + absf(diff.g) + absf(diff.b)
	return energy


## Sample the location of the brightest part of the stroke along the four
## diagonals. A spot on an unchanged rounded frame cannot pass this check.
func rendered_arc_leaves_and_rejoins_all_four_corners_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 480))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var toolbar := ColorRect.new()
	toolbar.color = paper.color
	toolbar.size = Vector2(stage.size.x, ControlSize.xl)
	toolbar.hide()
	stage.add_child(toolbar)
	var effect := ElectronicContours.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.process_mode = Node.PROCESS_MODE_DISABLED
	effect.set_visual_visible(true, false)
	effect.on_message_complete(1, OpenAiUsage.new())
	effect._process(0.25)
	var samples: Array[Vector4] = []
	for t: float in [0.25, 0.50, 0.56, 0.615, 0.82, 1.08, 1.14, 1.20, 1.44]:
		effect.phase = t
		effect._process(0.0)
		await RenderingServer.frame_post_draw
		var image := stage.get_texture().get_image()
		samples.append(corner_profile(image, paper.color, effect.field.pitch))
		if t == 0.50:
			# A toolbar flush with the screen must never leave a square edge
			# behind when the glowing stroke jumps away from the corner.
			var corner_pixels := Rect2i(0, 0, 5, 5)
			toolbar.show()
			await RenderingServer.frame_post_draw
			var with_toolbar := stage.get_texture().get_image()
			assert(effect.field.region_count == 1)
			assert(with_toolbar.get_region(corner_pixels).get_data() == image.get_region(corner_pixels).get_data())
	# With this aspect ratio the top-left and bottom-right arcs arrive first.
	for corner in 4:
		var first := 1 if corner % 2 == 0 else 5
		var rest := samples[0][corner]
		var peak := maxf(samples[first][corner], maxf(samples[first + 1][corner], samples[first + 2][corner]))
		assert(peak > rest + 4.0)
		assert(absf(samples[4][corner] - rest) <= 1.0)
		assert(absf(samples[8][corner] - rest) <= 1.0)
	stage.queue_free()
	await tree.process_frame
	pass


## Integrate across the stroke to avoid mistaking one antialiased pixel
## for the centerline. Return the four insets clockwise from the top left.
static func corner_profile(image: Image, paper: Color, pitch: float) -> Vector4:
	var last := image.get_size() - Vector2i.ONE
	var depth := Vector4.ZERO
	for corner in 4:
		var peak := 0.0
		for i in range(5, ceili(23.0 * pitch)):
			var energy := 0.0
			for offset in range(-4, 5):
				var p := Vector2i(i + offset, i - offset)
				if corner == 1 or corner == 2:
					p.x = last.x - p.x
				if corner >= 2:
					p.y = last.y - p.y
				var diff := image.get_pixelv(p) - paper
				energy += absf(diff.r) + absf(diff.g) + absf(diff.b)
			if energy > peak:
				peak = energy
				depth[corner] = i / pitch
	return depth
