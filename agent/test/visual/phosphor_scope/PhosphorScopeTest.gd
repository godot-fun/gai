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


func cold_start_joins_the_pilot_sweep_without_advancing_the_clock_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	assert(effect.sweep == 0.0 and effect.head == Vector2i.ZERO)
	effect.on_message_update(1, "开始", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_scope_field(PhosphorScope.SAMPLE_TIME)
	assert(effect.sample_index == 1 and effect.head == Vector2i.RIGHT)
	var row := PhosphorScope.SWEEPS - 1
	var at_zero := effect.history.get_pixel(0, 0)
	var live := effect.history.get_pixelv(effect.head)
	assert(effect.history.get_pixel(PhosphorScope.SWEEP_SAMPLES, row) == at_zero)
	assert(absf(live.r - at_zero.r) < 0.03 and absf(live.g - at_zero.g) < 0.03)
	var pilot := effect.history.get_pixel(900, row)
	assert(pilot.b > 0.0 and pilot.a > 0.0)
	assert(effect.history.get_pixel(900, 0) == Color(0, 0, 0, 0))
	# A queued run keeps the previous sweep. After hiding, the next
	# cold start must restore the pilot from its independent recording.
	effect.history.set_pixel(900, row, Color.RED)
	effect.on_agent_start(2)
	effect.step_scope_field(PhosphorScope.SAMPLE_TIME)
	assert(effect.history.get_pixel(900, row) == Color.RED)
	effect.set_visual_visible(false, false)
	effect.on_agent_start(3)
	effect.step_scope_field(PhosphorScope.SAMPLE_TIME)
	assert(effect.history.get_pixel(900, row) == pilot)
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


func streaming_packets_have_separate_attacks_and_sustain_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "字", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.packet_drive == Vector2.ZERO and effect.packet_charge.x > 0.0)
	effect.step_scope_field(0.025)
	var attack := effect.packet_drive.x
	assert(attack > 0.10 and effect.packet_drive.y == 0.0)
	effect.step_scope_field(0.2)
	assert(effect.packet_drive.x < attack * 0.15 and effect.reasoning_drive > 0.25)
	effect.on_message_update(1, "a much longer second packet", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_scope_field(0.025)
	assert(effect.packet_drive.y > attack and effect.packet_drive.x < attack * 0.15)
	effect.on_agent_start(2)
	assert(effect.packet_drive == Vector2.ZERO and effect.packet_charge == Vector2.ZERO)
	effect.free()
	pass


## Irregular streams can change the brightness at any sample. They should
## not add tiny reversals around the three and seven carrier cycles.
func packets_preserve_the_carrier_turns_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	var turns := Vector2i.ZERO
	var previous := effect.voltage
	var slope := Vector2.ZERO
	for i in 4 * PhosphorScope.SWEEP_SAMPLES:
		if i % 97 == 0:
			effect.on_message_update(1, "分析一下这个问题", OpenAiClient.STREAM_KIND_REASONING)
		if i % 73 == 0:
			effect.on_message_update(1, "输出下一段文字", OpenAiClient.STREAM_KIND_CONTENT)
		effect.advance_beam()
		var change := effect.voltage - previous
		if i >= PhosphorScope.SWEEP_SAMPLES:
			if slope.x * change.x < 0.0:
				turns.x += 1
			if slope.y * change.y < 0.0:
				turns.y += 1
		previous = effect.voltage
		slope = change
	# Count three complete sweeps, allowing a partial period at each end.
	assert(absi(turns.x - 18) <= 2 and absi(turns.y - 42) <= 2)
	effect.free()
	pass


func long_call_keeps_the_edges_locked_while_ringing_evolves_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", "read", {})
	for i in 12:
		effect.step_scope_field(0.25)
	var change := 0.0
	for i in PhosphorScope.SWEEP_SAMPLES:
		var first := effect.history.get_pixel(i, 1)
		var second := effect.history.get_pixel(i, 2)
		assert(absf(first.r - second.r) < 0.01)
		change += absf(first.g - second.g)
	assert(change / PhosphorScope.SWEEP_SAMPLES > 0.02)
	effect.free()
	pass


func tool_gate_survives_flyback_and_multiple_sweeps_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	for i in 4:
		effect.step_scope_field(0.225)
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.step_scope_field(0.2)
	assert(effect.head == Vector2i(PhosphorScope.SWEEP_SAMPLES / 10, 1))
	assert(effect.tool_gate == 1.0 and effect.active_pulse != null)
	for i in 21:
		effect.step_scope_field(0.25)
	assert(effect.tool_gate == 1.0 and effect.active_pulse != null)
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
	effect.step_scope_field(0.225)
	assert(effect.tool_gate == 0.0 and effect.active_pulse == null)
	effect.free()
	pass


## Hold the trace still. The tool state should never add a readout or cursor
## to this frame. The signal itself will change on the next sampling tick.
func grid_stays_faint_and_tools_do_not_add_overlays_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var effect := PhosphorScope.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.aperture = 1.0
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var reference := stage.get_texture().get_image()
	for y in range(0, stage.size.y, 2):
		for x in range(0, stage.size.x, 2):
			var difference := reference.get_pixel(x, y) - paper.color
			assert(maxf(absf(difference.r), maxf(absf(difference.g), absf(difference.b))) < 0.08)
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	assert(stage.get_texture().get_image().get_data() == reference.get_data())
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("error"))
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	assert(stage.get_texture().get_image().get_data() == reference.get_data())
	stage.queue_free()
	await tree.process_frame
	pass


func overlapping_calls_restore_the_original_duty_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "shared", "grep", {})
	var first := effect.active_pulse
	effect.step_scope_field(0.2)
	effect.on_tool_execution_start(2, "shared", "read", {})
	assert(effect.active_pulse != first and not is_equal_approx(effect.duty_cycle, first.duty))
	effect.step_scope_field(0.2)
	effect.on_tool_execution_end(2, "shared", "read", AgentToolResult.ok("ok"))
	assert(effect.active_pulse == first and effect.duty_cycle == first.duty)
	assert(effect.sample_index == 480)
	effect.on_tool_execution_start(3, "shared", "write", {})
	effect.on_session_detached(3)
	effect.step_scope_field(0.1)
	effect.on_tool_execution_end(3, "shared", "write", AgentToolResult.error("late"))
	assert(effect.active_pulse == first and effect.sample_index == 600)
	assert(effect.failure_tint == 0.0 and effect.trigger_age > 0.09)
	effect.on_session_detached(1)
	assert(effect.active_pulse == null and effect.tools.is_empty() and effect.trigger_age == 1.0)
	effect.free()
	pass


func concurrent_calls_in_one_sample_restore_in_issue_order_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.on_tool_execution_start(2, "b", "grep", {})
	effect.on_tool_execution_start(1, "c", "write", {})
	var third := effect.active_pulse
	effect.on_tool_execution_start(3, "d", "read", {})
	effect.on_session_detached(3)
	assert(effect.active_pulse == third and effect.duty_cycle == third.duty)
	effect.free()
	pass


func preview_interpolates_between_events_without_changing_the_recording_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var preview := preload("res://agent/test/visual/phosphor_scope/PhosphorScopePreview.tscn").instantiate()
	stage.add_child(preview)
	preview.set_process(false)
	var scope: PhosphorScope = preview.scope
	preview.seek_frame(328)
	preview.paused = false
	preview._process(1.0 / 144.0)
	assert(preview.frame == 328 and scope.sample_index == 328 * 20 + 8)
	assert(is_equal_approx(scope.trace.get_shader_parameter("sample_blend"), 1.0 / 3.0))
	for i in 11:
		preview._process(1.0 / 144.0)
	assert(preview.frame == 333 and scope.call_sequence == 1)
	var recording := scope.history.get_data()
	preview.restart()
	preview.seek_frame(333)
	assert(scope.history.get_data() == recording)
	preview.seek_frame(360)
	assert(scope.head == Vector2i(0, 1))
	assert(scope.trace.get_shader_parameter("head") == Vector2i(PhosphorScope.SWEEP_SAMPLES - 1, 0))
	preview.paused = false
	preview._process(1.0 / 240.0)
	assert(scope.trace.get_shader_parameter("head") == Vector2i(4, 1))
	stage.queue_free()
	await tree.process_frame
	pass


func preview_frame_step_reconstructs_the_recording_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var preview := preload("res://agent/test/visual/phosphor_scope/PhosphorScopePreview.tscn").instantiate()
	stage.add_child(preview)
	var scope: PhosphorScope = preview.scope
	preview.seek_frame(591)
	var recorded := scope.history.get_data()
	var head := scope.head
	assert(preview.paused and scope.history.get_pixelv(scope.head).a < 0.0)
	var press := InputEventKey.new()
	press.pressed = true
	press.keycode = KEY_LEFT
	preview._unhandled_key_input(press)
	assert(preview.frame == 590 and scope.history.get_pixelv(scope.head).a > 0.0)
	press.keycode = KEY_RIGHT
	preview._unhandled_key_input(press)
	assert(preview.frame == 591 and scope.history.get_pixelv(scope.head).a < 0.0)
	assert(scope.history.get_data() == recorded and scope.head == head)
	await tree.process_frame
	assert(preview.paused and scope.head == head)
	press.keycode = KEY_R
	preview._unhandled_key_input(press)
	assert(not preview.paused and scope.sample_index == 0 and scope.active_pulse == null)
	stage.queue_free()
	await tree.process_frame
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
	assert(effect.head == before and effect.trigger_age == 0.0)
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


func tool_release_preserves_momentum_across_signal_phases_test() -> void:
	for i in 24:
		var effect := PhosphorScope.new()
		effect.on_tool_execution_start(1, "read", "grep", {})
		effect.step_scope_field(0.25)
		effect.step_scope_field(i * 0.01)
		var previous := effect.history.get_pixelv(effect.head)
		var velocity := effect.velocity
		var result := AgentToolResult.ok("ok") if i % 2 == 0 else AgentToolResult.error("error")
		effect.on_tool_execution_end(1, "read", "grep", result)
		assert(effect.velocity == velocity)
		effect.step_scope_field(PhosphorScope.SAMPLE_TIME)
		var current := effect.history.get_pixelv(effect.head)
		assert(absf(current.g - previous.g) < 0.24)
		assert((current.a < 0.0) == result.is_error)
		effect.free()
	pass


func same_sample_retry_cannot_erase_the_error_pulse_test() -> void:
	var effect := PhosphorScope.new()
	effect.on_tool_execution_start(1, "a", "write", {})
	effect.step_scope_field(0.2)
	effect.on_tool_execution_end(1, "a", "write", AgentToolResult.error("failure"))
	effect.on_tool_execution_start(1, "b", "write", {})
	effect.step_scope_field(0.04)
	assert(effect.history.get_pixelv(effect.head).a < 0.0)
	effect.step_scope_field(0.15)
	assert(effect.history.get_pixelv(effect.head).a > 0.0 and effect.tool_gate == 1.0)
	effect.free()
	pass


func parallel_streams_still_modulate_their_own_channel_test() -> void:
	var control := PhosphorScope.new()
	var reasoning := PhosphorScope.new()
	var answer := PhosphorScope.new()
	for effect: PhosphorScope in [control, reasoning, answer]:
		effect.on_tool_execution_start(1, "a", "read", {})
		effect.step_scope_field(0.2)
	reasoning.on_message_update(2, "分析", OpenAiClient.STREAM_KIND_REASONING)
	answer.on_message_update(3, "输出一小段文字", OpenAiClient.STREAM_KIND_CONTENT)
	assert(answer.packet_charge.y > reasoning.packet_charge.x)
	var upper := 0.0
	var lower := 0.0
	for i in 120:
		control.advance_beam()
		reasoning.advance_beam()
		answer.advance_beam()
		var original := control.history.get_pixelv(control.head)
		var thought := reasoning.history.get_pixelv(reasoning.head)
		var reply := answer.history.get_pixelv(answer.head)
		assert(original.r == reply.r and original.g == thought.g)
		upper = maxf(upper, absf(original.r - thought.r))
		lower = maxf(lower, absf(original.g - reply.g))
	assert(upper > 0.01 and lower > 0.01)
	control.free()
	reasoning.free()
	answer.free()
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
	var point := effect.head
	var sample := effect.history.get_pixelv(point)
	for bounds: Vector2i in [Vector2i(560, 810), Vector2i(1536, 412), Vector2i(960, 640)]:
		stage.size = bounds
		await scene_tree.process_frame
		assert(effect.tube.size == bounds and effect.screen_rect.size == Vector2(bounds))
		assert(effect.sweep >= phase and effect.history.get_pixelv(point) == sample)
		var frame: Vector4 = effect.scope_material.get_shader_parameter("frame")
		assert(is_equal_approx(frame.x, frame.z) and is_equal_approx(frame.x + frame.z, bounds.x))
		assert(frame.w > 0.42 * bounds.y and frame.y + frame.w < bounds.y)
		assert(effect.trace.get_shader_parameter("frame") == frame)
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing() and effect.tube.size == Vector2i(2, 2))
	assert(effect.tube.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	stage.queue_free()
	await scene_tree.process_frame
	pass


func simultaneous_scopes_share_geometry_but_keep_independent_recordings_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(480, 320))
	var first := PhosphorScope.new()
	var second := PhosphorScope.new()
	for scope: PhosphorScope in [first, second]:
		stage.add_child(scope)
		scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scope.on_agent_start(1)
		scope.set_visual_visible(true, false)
		scope.set_process(false)
	var a := first.tube.get_node("Traces") as MultiMeshInstance2D
	var b := second.tube.get_node("Traces") as MultiMeshInstance2D
	assert(a.multimesh == b.multimesh and a.material != b.material)
	assert(first.recording != second.recording and first.scope_material != second.scope_material)
	first.on_tool_execution_start(1, "id", "read", {})
	first.step_scope_field(0.15)
	first.apply_shader_state()
	second.apply_shader_state()
	assert(first.tool_gate == 1.0 and second.tool_gate == 0.0)
	assert(first.history.get_pixelv(first.head).b > 0.0 and second.history.get_pixelv(first.head).b == 0.0)
	assert(first.trace.get_shader_parameter("head") != second.trace.get_shader_parameter("head"))
	stage.queue_free()
	await tree.process_frame
	pass


## The dummy renderer has no screen texture. The GL run also verifies the
## composite, including pixels in the gaps between the two channels.
func phosphor_preserves_ink_and_parent_alpha_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var original_theme := ThemeColor.current_theme
	for theme in [ThemeColor.ThemeEnum.DARK, ThemeColor.ThemeEnum.LIGHT]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		await check_composite()
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func check_composite() -> void:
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


## Keep the beam highlight on the last interpolated sample. The bright
## portion just behind it must remain a continuous ink stroke on light paper.
func writing_spots_track_both_channels_without_bleaching_the_trail_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var paper := ColorRect.new()
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var effect := PhosphorScope.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.aperture = 1.0
	effect.head = Vector2i(901, 0)
	effect.sample_remainder = 0.5
	for x in PhosphorScope.SWEEP_SAMPLES + 1:
		effect.history.set_pixel(x, 0, Color(0.26, -0.26, 1.15, 1.15))
	# The last segment turns sharply. Only an interpolated spot can sit
	# halfway up this edge instead of lighting either endpoint.
	effect.history.set_pixelv(effect.head, Color(0.58, -0.58, 1.15, 1.15))
	var initial_theme := ThemeColor.current_theme
	var initial_color := ThemeColor.theme_color
	ThemeColor.theme_color = ThemeColor.DEFAULT_THEME_COLOR
	var frame: Vector4 = effect.scope_material.get_shader_parameter("frame")
	var tip := floori(stage.size.x * 900.5 / PhosphorScope.SWEEP_SAMPLES)
	for theme in [ThemeColor.ThemeEnum.DARK, ThemeColor.ThemeEnum.LIGHT]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		paper.color = Colors.app_background
		effect.on_theme_changed()
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var result := stage.get_texture().get_image()
		for side in [-1.0, 1.0]:
			var y := floori(frame.y + side * (0.5 + 0.4 * 0.26) * frame.w)
			var tip_y := floori(frame.y + side * (0.5 + 0.4 * 0.42) * frame.w)
			var spot := result.get_pixel(tip, tip_y)
			var trail := result.get_pixel(tip - 320, y)
			assert(spot.r > trail.r + 0.20)
			assert(trail.g > trail.b if side < 0.0 else trail.b > trail.r)
			if ThemeColor.is_light_theme():
				for x in range(tip - 40, tip - 10):
					assert(result.get_pixel(x, y).r < 0.50)
	ThemeColor.theme_color = initial_color
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	stage.queue_free()
	await tree.process_frame
	pass


## Use a known pair of voltages on the previous sweep. Check the final
## composite, because a full-width recording could still be masked by a bezel.
func traces_reach_both_edges_in_wide_and_tall_windows_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(896, 360))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	stage.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var effect := PhosphorScope.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.aperture = 1.0
	effect.head = Vector2i(0, 1)
	for bounds: Vector2i in [Vector2i(896, 360), Vector2i(360, 800)]:
		stage.size = bounds
		effect.set_process(false)
		effect.history.fill(Color.TRANSPARENT)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var background := stage.get_texture().get_image()
		for col in PhosphorScope.SWEEP_SAMPLES + 1:
			effect.history.set_pixel(col, 0, Color(1.15, -1.15, 1.0, 1.0))
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var lit := stage.get_texture().get_image()
		for x in [0, bounds.x - 1]:
			var upper := 0.0
			var lower := 0.0
			for y in range(roundi(bounds.y * 0.16)):
				var end := bounds.y - 1 - y
				upper = maxf(upper, absf(lit.get_pixel(x, y).g - background.get_pixel(x, y).g))
				lower = maxf(lower, absf(lit.get_pixel(x, end).g - background.get_pixel(x, end).g))
			assert(upper > 0.12 and lower > 0.12)
	stage.queue_free()
	await tree.process_frame
	pass


## The phosphor buffer's alpha isolates the direct trace from its wide
## halo. Probe a gap well away from either core, including after flyback.
func only_matching_sweeps_share_afterglow_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 720))
	var effect := PhosphorScope.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.aperture = 1.0
	var center := PhosphorScope.SWEEP_SAMPLES / 2
	var last := PhosphorScope.SWEEPS - 1
	var frame: Vector4 = effect.trace.get_shader_parameter("frame")
	var y := roundi(frame.y + frame.w * (0.5 - 0.4 * 0.10))
	for mode: String in ["blank", "parallel", "flyback", "reversed", "failed"]:
		effect.head = Vector2i(101, 1) if mode == "flyback" else Vector2i(901, 0)
		for i in range(-50, 51):
			var slope := 0.006 * i
			effect.history.set_pixel(center + i, 0, Color(0.0, 0.25 + slope, 0.0, 1.0))
			var previous := -0.25 + (-slope if mode == "reversed" else slope)
			var current := -1.0 if mode == "failed" else 1.0
			if mode != "blank":
				effect.history.set_pixel(center + i, last, Color(0.0, previous, 0.0, current))
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var image := effect.tube.get_texture().get_image()
		var charge := 0.0
		for row in range(y - 3, y + 4):
			charge = maxf(charge, image.get_pixel(roundi(frame.x), row).a)
		if mode in ["parallel", "flyback"]:
			assert(charge > 0.025)
		else:
			assert(charge < 0.01)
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
	var fresh_width := 0
	for row in PhosphorScope.SWEEPS:
		effect.head = Vector2i(PhosphorScope.SWEEP_SAMPLES * 2 / 3, row)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var tube := effect.tube.get_texture().get_image()
		var peak := 0.0
		var ahead := 0.0
		var core_peak := 0.0
		for y in range(100, 165):
			var sample := tube.get_pixel(320, y)
			peak = maxf(peak, sample.r)
			core_peak = maxf(core_peak, sample.a)
			ahead = maxf(ahead, tube.get_pixel(490, y).r)
		if row == 0:
			assert(peak > 0.35 and ahead < 0.03)
		if row <= 2:
			assert(peak > 0.015 and peak < last)
		# RGB includes the bright halo. Alpha isolates the filament so
		# its width can be compared at the same fraction of its own peak.
		if row == 0 or row == 2:
			var width := 0
			for y in range(100, 165):
				if tube.get_pixel(320, y).a > core_peak * 0.25:
					width += 1
			if row == 0:
				fresh_width = width
			else:
				assert(fresh_width > 0 and width > fresh_width)
		last = peak
	assert(last < 0.01)
	stage.queue_free()
	await tree.process_frame
	pass
