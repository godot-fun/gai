static func visual_script_instantiates_test() -> void:
	var effect := PhaseWeave.new()
	assert(effect.get_script() == PhaseWeave)
	effect.free()
	pass


static func slice_count_adapts_to_viewport_width_test() -> void:
	assert(PhaseWeave.slice_count_for_width(0.0) == 28.0)
	assert(PhaseWeave.slice_count_for_width(800.0) == 28.0)
	assert(PhaseWeave.slice_count_for_width(1920.0) == 51.0)
	assert(PhaseWeave.slice_count_for_width(2560.0) == 67.0)
	assert(PhaseWeave.slice_count_for_width(3840.0) == 96.0)
	pass


func active_events_add_energy_without_replacing_phase_test() -> void:
	var effect := PhaseWeave.new()
	effect.temporal_energy = 0.5
	effect.temporal_phase = 2.4
	effect.temporal_direction = -1.0
	effect.pulse(0.5)
	assert(effect.temporal_energy > 0.5)
	assert(is_equal_approx(effect.temporal_phase, 2.4))
	assert(is_equal_approx(effect.temporal_direction, -1.0))
	effect.free()
	pass


func temporal_field_decays_to_original_frame_test() -> void:
	var effect := PhaseWeave.new()
	effect.temporal_energy = 0.8
	effect.step_temporal_field(1.0 / 60.0)
	assert(effect.temporal_energy < 0.8)
	assert(effect.temporal_phase > 0.0)
	effect.temporal_energy = 0.0001
	effect.step_temporal_field(1.0 / 60.0)
	assert(effect.temporal_energy == 0.0)
	effect.free()
	pass


static func advance(effect: PhaseWeave, frames: int, fps: float = 60.0) -> void:
	for frame in frames:
		effect.step_temporal_field(1.0 / fps)
	pass


func same_beat_reaches_later_columns_after_a_delay_test() -> void:
	var effect := PhaseWeave.new()
	effect.on_agent_start(1)
	advance(effect, 12)
	var beat := effect.delayed_motion(0.0)
	assert(beat.z > 0.0)
	assert(effect.delayed_motion(0.5) == Vector4.ZERO)
	assert(effect.delayed_motion(1.0) == Vector4.ZERO)
	var half_screen := roundi(PhaseWeave.TRANSIT_SECONDS * 30.0)
	advance(effect, half_screen)
	assert(effect.delayed_motion(0.5).is_equal_approx(beat))
	assert(effect.delayed_motion(1.0) == Vector4.ZERO)
	advance(effect, half_screen)
	assert(effect.delayed_motion(1.0).is_equal_approx(beat))
	effect.free()
	pass


func frame_rates_agree_after_phase_and_buffer_wrap_test() -> void:
	var slow := PhaseWeave.new()
	var fast := PhaseWeave.new()
	for effect: PhaseWeave in [slow, fast]:
		effect.on_agent_start(1)
		effect.on_tool_execution_start(1, "a", "read", {})
	advance(slow, 48, 12.0)
	advance(fast, 576, 144.0)
	assert(is_equal_approx(slow.temporal_phase, fast.temporal_phase))
	for column in 97:
		var x := float(column) / 96.0
		assert(slow.delayed_motion(x).is_equal_approx(fast.delayed_motion(x)))
	slow.free()
	fast.free()
	pass


func short_stream_sustains_motion_and_reverses_only_after_the_tail_test() -> void:
	var effect := PhaseWeave.new()
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.temporal_energy == 0.0)
	effect.on_message_update(1, "想", OpenAiClient.STREAM_KIND_REASONING)
	var thought := effect.temporal_energy
	var direction := effect.temporal_direction
	for beat in 30:
		effect.on_message_update(1, "字", OpenAiClient.STREAM_KIND_CONTENT)
		advance(effect, 6)
	assert(effect.strength > thought and effect.strength < 1.0)
	advance(effect, 70)
	assert(effect.temporal_energy == 0.0 and effect.delayed_motion(1.0) != Vector4.ZERO)
	effect.pulse(0.6)
	assert(effect.temporal_direction == direction)
	advance(effect, 240)
	assert(effect.live_ticks == 0 and effect.delayed_motion(1.0) == Vector4.ZERO)
	effect.pulse(0.6)
	assert(effect.temporal_direction == -direction)
	effect.free()
	pass


func long_reply_settles_and_completion_restores_the_beat_test() -> void:
	var effect := PhaseWeave.new()
	effect.on_agent_start(1)
	var opening := 0.0
	for word in 80:
		effect.on_message_update(1, "字", OpenAiClient.STREAM_KIND_CONTENT)
		advance(effect, 6)
		if word == 14:
			opening = effect.strength
	var held := effect.strength
	assert(held > 0.28 and held < opening * 0.7)
	var phase := effect.temporal_phase
	effect.on_message_complete(1, null)
	assert(effect.temporal_phase == phase)
	advance(effect, 15)
	assert(effect.strength > opening)
	assert(effect.delayed_motion(0.0).z > 0.2 and effect.delayed_motion(1.0).z < 0.01)
	effect.free()
	pass


func long_tools_are_scoped_to_their_session_test() -> void:
	var effect := PhaseWeave.new()
	effect.on_tool_execution_start(1, "same", "read", {})
	effect.on_tool_execution_start(2, "same", "read", {})
	effect.on_tool_execution_start(2, "other", "grep", {})
	effect.on_tool_execution_end(2, "other", "grep", AgentToolResult.ok("done"))
	effect.on_session_detached(1)
	advance(effect, 600)
	assert(effect.busy.size() == 1 and effect.busy[2].has("same"))
	assert(effect.temporal_energy == 0.0 and effect.strength > 0.5)
	effect.on_tool_execution_end(2, "same", "read", AgentToolResult.error("failed"))
	advance(effect, 12)
	assert(effect.busy.is_empty() and effect.delayed_motion(0.0).w > 0.0)
	assert(effect.delayed_motion(1.0).w == 0.0)
	advance(effect, 240)
	assert(effect.live_ticks == 0 and effect.fault == 0.0)
	effect.free()
	pass


func user_stop_clears_motion_without_a_failure_pulse_test() -> void:
	var effect := PhaseWeave.new()
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		effect.on_tool_execution_start(1, "a", "read", {})
		advance(effect, 90)
		await effect.on_agent_end(1, marker)
		assert(effect.busy.is_empty() and effect.live_ticks == 0)
		assert(not effect.closing and effect.fault == 0.0 and effect.temporal_energy == 0.0)
		assert(effect.delayed_motion(1.0) == Vector4.ZERO)
	await effect.on_agent_end(1, "Request failed")
	assert(effect.closing and effect.fault > 0.0)
	effect.free()
	pass


func resize_and_resume_preserve_the_running_wave_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.PHASE_WEAVE) as PhaseWeave
	assert(effect.weave_material.shader == PhaseWeave.WEAVE_SHADER)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(not effect.is_processing() and not effect.screen_rect.visible)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	advance(effect, 48)
	effect.apply_shader_state()
	var phase := effect.temporal_phase
	var sample := effect.delayed_motion(0.5)
	view.size = Vector2i(3840, 2160)
	assert(effect.active_slice_count == 96.0 and effect.screen_rect.size == Vector2(view.size))
	assert(effect.temporal_phase == phase and effect.delayed_motion(0.5) == sample)
	effect.modulate.a = 0.5
	effect.on_agent_start(2)
	assert(effect.temporal_phase == phase and effect.delayed_motion(0.5).is_equal_approx(sample * 0.25))
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing() and not effect.screen_rect.visible)
	view.free()
	pass


func queued_run_survives_previous_completion_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.PHASE_WEAVE) as PhaseWeave
	effect.on_agent_start(-1)
	effect.set_visual_visible(true, false)
	advance(effect, 36)
	layer.on_session_stop(-1, "Request failed")
	advance(effect, 12)
	assert(layer.finishing and effect.closing)
	var phase := effect.temporal_phase
	var previous := effect.delayed_motion(0.1)
	assert(previous.w > 0.0)
	layer.on_agent_start(-2)
	assert(layer.current_effect == effect and not layer.finishing and not effect.closing)
	assert(effect.temporal_phase == phase and effect.fault == 0.0)
	previous.w = 0.0
	assert(effect.delayed_motion(0.1).is_equal_approx(previous))
	for sample in effect.motion:
		assert(sample.w == 0.0)
	await tree.create_timer(PhaseWeave.TRANSIT_SECONDS + 0.5).timeout
	assert(effect.visible and effect.is_processing() and effect.modulate.a == 1.0)
	layer.on_session_stop(-2, "Stop.")
	assert(not effect.is_processing() and not effect.screen_rect.visible)
	view.free()
	pass


## Even a corner click should hit a visually stationary button. Keep the
## rest of the frame moving, and let the underlying GUI receive the click.
func hovered_button_stays_in_place_during_refraction_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	paper.size = view.size
	view.add_child(paper)
	var band := ColorRect.new()
	band.color = Colors.surface_container
	band.position.y = 262.0
	band.size = Vector2(view.size.x, 48.0)
	view.add_child(band)
	var button := Button.new()
	button.text = "OK"
	button.position = Vector2(270.0, 246.0)
	button.size = Vector2(68.0, 34.0)
	button.toggle_mode = true
	view.add_child(button)
	var effect := PhaseWeave.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mouse := InputEventMouseMotion.new()
	mouse.position = button.position + Vector2.ONE
	view.notify_mouse_entered()
	view.push_input(mouse, true)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	var region := Rect2i(button.get_rect())
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	advance(effect, 48)
	effect.apply_shader_state()
	effect.set_process(false)
	await RenderingServer.frame_post_draw
	var active := view.get_texture().get_image()
	assert(active.get_data() != original.get_data())
	assert(active.get_region(region).get_data() == original.get_region(region).get_data())
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = mouse.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		view.push_input(event, true)
	assert(button.button_pressed)
	view.notify_mouse_exited()
	assert(effect.pointer_bounds() == Vector4.ZERO)
	view.free()
	pass


## A fold would duplicate a range of source pixels, reversing a gray ramp.
func horizontal_order_is_preserved_under_load_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 360))
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.width = view.size.x
	ramp.height = 2
	var backdrop := TextureRect.new()
	backdrop.texture = ramp
	backdrop.size = view.size
	view.add_child(backdrop)
	var effect := PhaseWeave.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.on_tool_execution_start(1, "test", "read", {})
	for beat in 12:
		effect.pulse(1.0)
		advance(effect, 8)
		effect.apply_shader_state()
		effect.set_process(false)
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		for y in range(0, frame.get_height(), 40):
			var peak := 0
			for x in frame.get_width():
				var value := frame.get_pixel(x, y).r8
				assert(value >= peak - 1, "Fold at (%d, %d) in beat %d" % [x, y, beat])
				peak = maxi(peak, value)
			assert(peak >= 254)
	view.free()
	pass


## The dummy renderer has no back buffer. On a GPU, check the actual live
## texture, untouched columns, parent fade and exact return to the source.
func live_screen_refraction_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(896, 320))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	paper.size = view.size
	view.add_child(paper)
	var stripe := ColorRect.new()
	stripe.color = Colors.primary_text
	stripe.size = Vector2(view.size.x, 20.0)
	stripe.position.y = 150.0
	view.add_child(stripe)
	var effect := PhaseWeave.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	advance(effect, 15)
	effect.apply_shader_state()
	effect.set_process(false)
	await RenderingServer.frame_post_draw
	var active := view.get_texture().get_image()
	var left := Rect2i(0, 116, 224, 88)
	var right := Rect2i(448, 0, 448, 320)
	assert(active.get_region(left).get_data() != original.get_region(left).get_data())
	assert(active.get_region(right).get_data() == original.get_region(right).get_data())
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == original.get_data())
	effect.modulate.a = 1.0
	stripe.hide()
	await RenderingServer.frame_post_draw
	var blank := view.get_texture().get_image()
	effect.reset_temporal_field()
	await RenderingServer.frame_post_draw
	assert(blank.get_data() == view.get_texture().get_image().get_data())
	stripe.show()
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == original.get_data())
	view.free()
	pass
