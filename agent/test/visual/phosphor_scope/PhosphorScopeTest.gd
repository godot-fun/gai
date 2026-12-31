static func visual_type_is_registered_test() -> void:
	var effect := Visuals.create(Visuals.Type.PHOSPHOR_SCOPE)
	assert(effect != null)
	assert(effect.get_script() == PhosphorScope)
	effect.free()
	pass


static func visual_script_instantiates_test() -> void:
	var effect := PhosphorScope.new()
	assert(effect.get_script() == PhosphorScope)
	effect.free()
	pass


static func beam_offset_is_zero_when_drives_are_idle_test() -> void:
	var offset: Vector2 = PhosphorScope.beam_offset(1.2, 1.5, 0.0, 0.0, 34.0)
	assert(offset.is_equal_approx(Vector2.ZERO))
	pass


static func phase_speed_rest_when_motion_is_idle_test() -> void:
	assert(is_equal_approx(PhosphorScope.phase_speed_for_motion(0.0), 0.0))
	assert(PhosphorScope.phase_speed_for_motion(1.0) > 7.0)
	pass


static func tool_phase_kick_is_stable_for_name_test() -> void:
	var first: float = PhosphorScope.phase_kick_for_tool("grep")
	var second: float = PhosphorScope.phase_kick_for_tool("grep")
	assert(is_equal_approx(first, second))
	assert(first >= 0.0 and first <= TAU)
	pass


static func coupled_beam_keeps_both_axes_during_reasoning_test() -> void:
	var reasoning_only: Vector2 = PhosphorScope.beam_offset(PI * 0.5, 1.5, 1.0, 0.0, 10.0, 0.0)
	assert(absf(reasoning_only.x) > 0.5)
	assert(absf(reasoning_only.y) > 0.05)
	var content_only: Vector2 = PhosphorScope.beam_offset(0.0, 1.5, 0.0, 1.0, 10.0, 0.0)
	assert(absf(content_only.y) > 0.4)
	assert(absf(content_only.x) > 0.05)
	pass


func reasoning_stream_raises_reasoning_drive_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_message_update(1, "think", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_drive > 0.0)
	effect.step_scope_field(1.0 / 60.0)
	assert(effect.reasoning_drive > 0.0)
	assert(effect.reasoning_drive > effect.content_drive)
	effect.free()
	pass


func content_stream_raises_content_drive_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_content_drive > 0.0)
	effect.step_scope_field(1.0 / 60.0)
	assert(effect.content_drive > 0.0)
	effect.free()
	pass


func turn_start_swaps_frequency_ratio_without_resetting_phase_test() -> void:
	var effect := PhosphorScope.new()
	effect.beam_phase = 1.7
	effect.frequency_ratio_index = 0
	effect.on_turn_start(1)
	assert(effect.frequency_ratio_index == 1)
	assert(is_equal_approx(effect.beam_phase, 1.7))
	effect.free()
	pass


func scope_field_decays_to_rest_test() -> void:
	var effect := PhosphorScope.new()
	effect.target_reasoning_drive = 0.8
	effect.target_content_drive = 0.6
	effect.beam_energy = 0.7
	for _index in range(90):
		effect.step_scope_field(1.0 / 60.0)
	assert(effect.scope_is_idle())
	effect.free()
	pass


func one_character_steers_the_trace_without_a_phase_reset_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_content_drive == 0.0)
	for i in 15:
		effect.on_message_update(1, "字", OpenAiClient.STREAM_KIND_CONTENT)
		effect.step_scope_field(0.1)
	assert(effect.content_drive > 0.4)
	var before := effect.head
	var stored := effect.history.get_pixelv(before)
	effect.on_message_update(1, "想", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.head == before and effect.content_drive > 0.4)
	effect.step_scope_field(0.2)
	assert(effect.head.x > before.x and effect.reasoning_drive > 0.0)
	assert(effect.history.get_pixelv(before) == stored)
	effect.free()
	pass


func frame_rate_independent_sweep_test() -> void:
	var slow := PhosphorScope.new()
	var fast := PhosphorScope.new()
	for effect: PhosphorScope in [slow, fast]:
		effect.on_agent_start(1)
		effect.on_turn_start(1)
		effect.on_message_update(1, "think", OpenAiClient.STREAM_KIND_REASONING)
		effect.on_tool_execution_start(1, "id", "grep", {})
	for i in 8:
		slow.step_scope_field(0.1)
	for i in 96:
		fast.step_scope_field(1.0 / 120.0)
	assert(is_equal_approx(slow.sweep, fast.sweep))
	assert(is_equal_approx(slow.beam_phase, fast.beam_phase))
	assert(slow.head == fast.head)
	assert(slow.history.get_data() == fast.history.get_data())
	assert(is_equal_approx(slow.aperture, fast.aperture))
	slow.free()
	fast.free()
	pass


func concurrent_tools_release_only_their_own_gate_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "shared", "read", {})
	effect.on_tool_execution_start(2, "shared", "grep", {})
	effect.on_tool_execution_start(2, "next", "read", {})
	effect.on_session_detached(1)
	effect.on_tool_execution_end(2, "next", "read", AgentToolResult.ok("ok"))
	for i in 15:
		effect.step_scope_field(0.2)
	assert(effect.tool_gate == 1.0 and effect.trigger_age == 1.0)
	assert(not effect.scope_is_idle())
	effect.on_tool_execution_end(2, "shared", "grep", AgentToolResult.ok("ok"))
	assert(effect.tools.is_empty())
	for i in 15:
		effect.step_scope_field(0.2)
	assert(effect.scope_is_idle())
	effect.free()
	pass


func sweep_wraps_without_overwriting_the_previous_pass_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.step_scope_field(0.1)
	assert(effect.head == Vector2i(PhosphorScope.SWEEP_SAMPLES / 10, 0))
	var first := effect.history.get_pixelv(effect.head)
	assert(first.b > 0.0 and first.a > 0.0)
	for i in 9:
		effect.step_scope_field(0.1)
	assert(effect.head == Vector2i(0, 1))
	var end := effect.history.get_pixel(PhosphorScope.SWEEP_SAMPLES, 0)
	assert(effect.history.get_pixel(0, 1) == end)
	for i in (PhosphorScope.SWEEPS - 1) * 4:
		effect.step_scope_field(0.25)
	assert(effect.head == Vector2i.ZERO)
	assert(effect.history.get_pixel(PhosphorScope.SWEEP_SAMPLES / 10, 0) == first)
	effect.on_message_update(1, "abc", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_scope_field(0.1)
	assert(effect.history.get_pixelv(effect.head) != first)
	effect.free()
	pass


func short_failure_only_colors_its_own_samples_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.step_scope_field(0.06)
	var before := effect.head
	var old_sample := effect.history.get_pixelv(before)
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failure"))
	assert(is_equal_approx(effect.trigger_x, -0.88))
	effect.step_scope_field(0.04)
	var failed := effect.head
	assert(effect.history.get_pixelv(failed).a < 0.0)
	assert(old_sample.a > 0.0 and old_sample == effect.history.get_pixelv(before))
	effect.step_scope_field(0.15)
	assert(effect.history.get_pixelv(effect.head).a > 0.0)
	effect.on_tool_execution_start(1, "b", "grep", {})
	assert(effect.history.get_pixelv(failed).a < 0.0)
	assert(effect.trigger_age == 0.0 and effect.failure_tint == 0.0)
	effect.free()
	pass


func tool_edges_produce_damped_oscillations_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", "grep", {})
	for i in 3:
		effect.step_scope_field(0.25)
	var edge := roundi((1.0 - 0.06) * PhosphorScope.SWEEP_SAMPLES / 3.0)
	var overshoot := 0.0
	var first_peak := 0.0
	var first_trough := 0.0
	var tail := 0.0
	for i in 120:
		var pair := effect.history.get_pixel(edge + i, 0)
		overshoot = maxf(overshoot, pair.r)
		first_peak = maxf(first_peak, pair.g)
		first_trough = minf(first_trough, pair.g)
		if i > 96:
			tail = maxf(tail, absf(pair.g))
	assert(overshoot > 0.82)
	assert(first_peak > 0.85 and first_trough < -0.55)
	assert(tail < first_peak * 0.38)
	effect.free()
	pass


func stop_is_quiet_and_queued_run_reopens_in_place_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for i in 5:
		effect.step_scope_field(0.2)
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		await effect.on_agent_end(1, marker)
		assert(not effect.closing and effect.trigger_age == 1.0 and effect.failure_tint == 0.0)
	await effect.on_agent_end(1, "Request failed")
	effect.step_scope_field(0.2)
	assert(effect.closing and effect.aperture < 1.0 and effect.failure_tint > 0.0)
	var phase := effect.sweep
	var opening := effect.aperture
	effect.on_agent_start(2)
	assert(effect.sweep == phase and effect.aperture == opening)
	assert(not effect.closing and effect.failure_tint == 0.0 and effect.trigger_age == 1.0)
	effect.step_scope_field(0.1)
	assert(effect.aperture > opening)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	await scene_tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(scene_tree.root, Vector2i(960, 640))
	var layer := VisualLayer.new()
	stage.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.PHOSPHOR_SCOPE) as PhosphorScope
	assert(effect.scope_material.shader == PhosphorScope.SCOPE_SHADER)
	assert(effect.trace.shader == PhosphorScope.TRACE_SHADER)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE and effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(not effect.is_processing() and effect.tube.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	await scene_tree.process_frame
	assert(effect.is_processing() and effect.tube.size == stage.size)
	assert(effect.screen_rect.size == effect.size and effect.size == Vector2(stage.size))
	effect.step_scope_field(0.25)
	var phase := effect.sweep
	stage.size = Vector2i(560, 810)
	await scene_tree.process_frame
	assert(effect.tube.size == stage.size and effect.sweep >= phase)
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing() and effect.tube.size == Vector2i(2, 2))
	assert(effect.tube.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	stage.queue_free()
	await scene_tree.process_frame
	pass


## The dummy renderer has no screen texture. The GL run also verifies the
## composite, including pixels in the gaps between the two channels.
func phosphor_preserves_ink_and_parent_alpha_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "磷光示波器   CH1   Phosphor Oscilloscope"
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.title_large)
	label.add_theme_color_override("font_color", Colors.primary_text)
	stage.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.position.y -= 46.0
	var effect := PhosphorScope.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await RenderingServer.frame_post_draw
	var original := stage.get_texture().get_image()

	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	for i in 6:
		effect.step_scope_field(0.2)
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var lit := stage.get_texture().get_image()
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	var faded := stage.get_texture().get_image()
	assert(faded.get_data() == original.get_data())
	var ink_pixels := 0
	var bright_pixels := 0
	for y in range(0, stage.size.y, 2):
		for x in range(0, stage.size.x, 2):
			var source := original.get_pixel(x, y)
			var result := lit.get_pixel(x, y)
			if absf(source.get_luminance() - paper.color.get_luminance()) > 0.15:
				ink_pixels += 1
				assert(source == result)
			elif absf(source.get_luminance() - result.get_luminance()) > 0.18:
				bright_pixels += 1
	assert(ink_pixels > 40 and bright_pixels > 150)
	stage.queue_free()
	await tree.process_frame
	pass


## Leave a known voltage in the entire row, including ahead of the beam.
## Check clipping on the current pass, then the decay of old passes.
func phosphor_writes_left_to_right_and_fades_in_place_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var effect := PhosphorScope.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.aperture = 1.0
	for col in PhosphorScope.SWEEP_SAMPLES + 1:
		effect.history.set_pixel(col, 0, Color(0.0, 0.0, 0.72, 0.72))
	var last := 2.0
	for row in PhosphorScope.SWEEPS:
		effect.head = Vector2i(PhosphorScope.SWEEP_SAMPLES * 2 / 3, row)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var tube := effect.tube.get_texture().get_image()
		var peak := 0.0
		var ahead := 0.0
		for y in range(100, 165):
			peak = maxf(peak, tube.get_pixel(320, y).r)
			ahead = maxf(ahead, tube.get_pixel(490, y).r)
		if row == 0:
			assert(peak > 0.35 and ahead < 0.03)
		if row <= 2:
			assert(peak > 0.015 and peak < last)
		last = peak
	assert(last < 0.01)
	stage.queue_free()
	await tree.process_frame
	pass
