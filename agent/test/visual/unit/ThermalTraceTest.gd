extends RefCounted


func thermal_stream_raises_sensitivity_test() -> void:
	var effect := ThermalTrace.new()
	var idle_sensitivity := effect.current_sensitivity()
	effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.current_sensitivity() > idle_sensitivity)
	effect.free()
	pass


func thermal_tool_error_flares_heat_test() -> void:
	var effect := ThermalTrace.new()
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.failure_tint == 1.0)
	assert(effect.hotspots[0].w > 1.0)
	effect.free()
	pass


func concurrent_tool_sources_stop_independently_test() -> void:
	var effect := ThermalTrace.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "call", "read", {})
	effect.on_tool_execution_start(2, "call", "grep", {})
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.ok("ok"))
	var before := effect.hotspot_count
	effect.warm_tools(1.0 / 60.0)
	assert(effect.hotspot_count == before + 1)
	var point := effect.hotspots[before]
	assert(Vector2(point.x, point.y).is_equal_approx(VisualEffect.tool_anchor("grep")))
	effect.on_session_detached(2)
	effect.warm_tools(1.0 / 60.0)
	assert(effect.hotspot_count == before + 1)
	for i in ThermalTrace.MAX_HOTSPOTS:
		effect.add_hotspot(Vector2.ZERO, 0.03, 1.0)
	assert(effect.hotspot_count == ThermalTrace.MAX_HOTSPOTS)
	effect.free()
	pass


func thermal_render_lifecycle_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := ThermalTrace.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	effect.size = Vector2(800, 600)
	assert(effect.sensor.get_shader_parameter("previous_frame_tex") == tree.root.get_texture())
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	for frame in 4:
		await tree.process_frame
	assert(effect.hotspot_count == 0)
	for buffer in effect.buffers:
		assert(buffer.size == (Vector2i(2, 2) if buffer == effect.meter else Vector2i(400, 300)))
		assert(buffer.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.size = Vector2(7680, 4320)
	assert(effect.field_buffer.size.x <= ThermalTrace.MAX_GRID)
	effect.size = Vector2(400, 300)
	assert(effect.field_buffer.size == Vector2i(200, 150))
	assert(effect.meter.size == Vector2i(2, 2))
	await effect.on_agent_end(1, "Stop.")
	assert(effect.failure_tint == 0.0 and not effect.is_processing_input())
	effect.modulate.a = 0.4
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(is_equal_approx(effect.strength, 0.4) and not effect.settling)
	assert(effect.is_processing_input())
	effect.set_visual_visible(false, false)
	await tree.process_frame
	assert(not effect.is_processing() and not effect.is_processing_input())
	for buffer in effect.buffers:
		assert(buffer.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func pointer_heats_only_continuous_motion_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := ThermalTrace.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	await tree.process_frame
	effect.size = Vector2(800, 600)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	var event := InputEventMouseMotion.new()
	event.position = Vector2(50, 100)
	effect._input(event)
	effect.update_stroke(1.0 / 60.0)
	assert(effect.sensor.get_shader_parameter("stroke_heat") == 0.0)
	event.position += Vector2(20, 0)
	effect._input(event)
	effect.update_stroke(1.0 / 60.0)
	var trail: float = effect.sensor.get_shader_parameter("stroke_heat")
	assert(trail > 0.0 and trail < 0.1)
	effect.update_stroke(1.0 / 60.0)
	assert(effect.sensor.get_shader_parameter("stroke_heat") == 0.0)
	event.position = Vector2(730, 470)
	effect._input(event)
	effect.update_stroke(1.0 / 60.0)
	assert(effect.sensor.get_shader_parameter("stroke_heat") == 0.0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = effect.size * 0.5
	effect._input(click)
	assert(effect.hotspot_count == 1 and effect.hotspots[0].w < 0.3)
	assert(effect.contact_time == 1.0)
	effect.free()
	pass


func button_hover_follows_clipped_control_and_passes_input_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(400, 240))
	var layer := CanvasLayer.new()
	layer.offset = Vector2(40, 24)
	layer.scale = Vector2(2, 2)
	view.add_child(layer)
	var clip := Control.new()
	clip.size = Vector2(100, 60)
	clip.clip_contents = true
	layer.add_child(clip)
	var button := Button.new()
	button.position = Vector2(20, 12)
	button.size = Vector2(120, 36)
	button.toggle_mode = true
	clip.add_child(button)
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.size = button.size
	button.add_child(label)
	var effect := ThermalTrace.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	await tree.process_frame
	view.notify_mouse_entered()
	var mouse := InputEventMouseMotion.new()
	mouse.position = Vector2(100, 80)
	view.push_input(mouse, true)
	assert(view.gui_get_hovered_control() == label)
	assert(effect.hovered_button() == button)
	assert(effect.button_rect(button) == Rect2(80, 48, 160, 72))
	effect.update_sensor(0.05)
	mouse.position.x += 40.0
	view.push_input(mouse, true)
	effect.update_sensor(0.05)
	var bounds: Vector4 = effect.sensor.get_shader_parameter("button_uv")
	assert(bounds.is_equal_approx(Vector4(0.4, 0.35, 0.2, 0.15)))
	assert(effect.sensor.get_shader_parameter("button_heat") == 1.0)
	assert(effect.sensor.get_shader_parameter("stroke_heat") == 0.0)
	effect.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	effect.update_sensor(0.05)
	assert(effect.sensor.get_shader_parameter("button_heat") == 0.0)
	effect.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	effect.update_sensor(0.05)
	assert(effect.sensor.get_shader_parameter("button_heat") > 0.0)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = mouse.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		view.push_input(click, true)
	assert(button.button_pressed)
	button.disabled = true
	effect.update_sensor(0.05)
	assert(effect.sensor.get_shader_parameter("button_heat") == 0.0)
	button.disabled = false
	await effect.on_agent_end(1, "Stop.")
	effect.update_sensor(0.05)
	assert(effect.sensor.get_shader_parameter("button_heat") == 0.0)
	view.notify_mouse_exited()
	view.free()
	pass


## Even a button with identical normal and hover styles should heat all the way
## across, stay hot without mouse motion and cool down when the pointer leaves.
func stationary_hover_warms_the_entire_button_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(384, 216))
	var button := Button.new()
	button.position = Vector2(64, 72)
	button.size = Vector2(192, 48)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("303040")
	ButtonStyle.apply_style(button, style, style, style)
	view.add_child(button)
	var effect := ThermalTrace.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.seconds = 3.0
	for frame in 5:
		effect._process(1.0 / 30.0)
		await RenderingServer.frame_post_draw
	view.notify_mouse_entered()
	var mouse := InputEventMouseMotion.new()
	mouse.position = Vector2(80, 96)
	view.push_input(mouse, true)
	var field := effect.field_buffer.get_texture()
	for frame in 35:
		effect._process(1.0 / 30.0)
		await RenderingServer.frame_post_draw
		if frame in [3, 34]:
			var hot := field.get_image()
			assert(hot.get_pixel(40, 48).r > 0.3)
			assert(hot.get_pixel(120, 48).r > 0.3)
			assert(hot.get_pixel(140, 48).r < 0.02)
	view.notify_mouse_exited()
	for frame in 60:
		effect._process(1.0 / 30.0)
		await RenderingServer.frame_post_draw
		if frame == 0:
			assert(field.get_image().get_pixel(120, 48).r > 0.15)
	assert(field.get_image().get_pixel(120, 48).r < 0.025)
	view.free()
	pass


## A real GPU must distinguish a changing UI from its own thermal overlay.
func screen_changes_heat_locally_and_cool_without_feedback_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(384, 216))
	var paper := ColorRect.new()
	paper.color = Color("191924")
	paper.size = view.size
	view.add_child(paper)
	var patch := ColorRect.new()
	patch.size = Vector2(52, 44)
	patch.position = Vector2(48, 36)
	patch.hide()
	view.add_child(patch)
	var effect := ThermalTrace.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.seconds = 2.0
	for frame in 6:
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
	patch.show()
	for frame in 3:
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
	var field := effect.field_buffer.get_texture()
	var hot := field.get_image()
	var inside := Vector2i((patch.position + patch.size * 0.5) * Vector2(hot.get_size()) / Vector2(view.size))
	assert(hot.get_pixelv(inside).r > 0.55)
	assert(hot.get_pixelv(hot.get_size() - inside).r < 0.015)
	for frame in 65:
		effect._process(1.0 / 30.0)
		await RenderingServer.frame_post_draw
	assert(field.get_image().get_pixelv(inside).r < 0.025)
	paper.color = Color.WHITE
	for frame in 3:
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
	var average := effect.meter.get_texture().get_image().get_pixel(1, 1)
	assert(average.r > 0.5 and average.g > 0.25)
	view.free()
	pass
