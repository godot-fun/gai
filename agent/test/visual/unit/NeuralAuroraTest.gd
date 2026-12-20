extends RefCounted

const Score := NeuralAurora.AuroraScore


static func neural_aurora_factory_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.NEURAL_AURORA)
	assert(effect is NeuralAurora)
	effect.free()
	pass


static func neural_aurora_tool_label_test() -> void:
	assert(ToolVisualDisplay.upper_name(WebSearchTool.NAME) == "WEB SEARCH")
	assert(ToolVisualDisplay.upper_name("") == "TOOL")
	pass


static func content_pulse_is_throttled_test() -> void:
	var effect := NeuralAurora.new()
	effect.on_message_update(1, "first", "content")
	assert(effect.output_pulse == 1.0)
	assert(effect.output_pulse_cooldown == NeuralAurora.OUTPUT_PULSE_INTERVAL)
	effect.output_pulse = 0.25
	effect.on_message_update(1, "second", "content")
	assert(effect.output_pulse == 0.25)
	effect.advance_output_pulse(NeuralAurora.OUTPUT_PULSE_INTERVAL)
	effect.on_message_update(1, "third", "content")
	assert(effect.output_pulse == 1.0)
	effect.free()
	pass


static func fast_tool_waits_for_full_arc_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "fast", "read", {})
	effect.on_tool_execution_end(1, "fast", "read", AgentToolResult.ok("ok"))
	effect.advance_tool_timeline(0.1)
	assert(effect.success_pulse == 0.0)
	assert(not effect.playing_tool.is_empty())
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.success_pulse == 1.0)
	assert(effect.tool_result_hold_seconds == NeuralAurora.TOOL_RESULT_HOLD_SECONDS)
	effect.tool_label.free()
	effect.free()
	pass


static func fast_tools_play_in_order_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "first", "read", {})
	effect.on_tool_execution_end(1, "first", "read", AgentToolResult.ok("ok"))
	effect.on_tool_execution_start(1, "second", "web_search", {})
	effect.on_tool_execution_end(1, "second", "web_search", AgentToolResult.error("failed"))
	assert(String(effect.playing_tool["id"]) == "first")
	assert(effect.pending_tool_calls.size() == 1)
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	effect.advance_tool_timeline(NeuralAurora.TOOL_RESULT_HOLD_SECONDS)
	assert(String(effect.playing_tool["id"]) == "second")
	effect.tool_label.free()
	effect.free()
	pass


static func failure_sparks_reveal_over_time_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "failed", "grep", {})
	effect.on_tool_execution_end(1, "failed", "grep", AgentToolResult.error("failed"))
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.failure_pulse == 1.0)
	assert(effect.failure_progress == 0.0)
	effect.advance_failure(NeuralAurora.FAILURE_REVEAL_SECONDS * 0.5)
	assert(effect.failure_progress > 0.0 and effect.failure_progress < 1.0)
	effect.advance_failure(NeuralAurora.FAILURE_REVEAL_SECONDS)
	assert(effect.failure_progress == 1.0)
	effect.tool_label.free()
	effect.free()
	pass


static func reversal_integrates_velocity_independently_of_frame_rate_test() -> void:
	var coarse := NeuralAurora.new()
	var fine := NeuralAurora.new()
	coarse.advance_flow(120.0)
	fine.advance_flow(120.0)
	coarse.on_turn_start(1)
	fine.on_turn_start(1)
	coarse.advance_flow(1.0)
	for i in 120:
		fine.advance_flow(1.0 / 120.0)
	assert(absf(coarse.flow_time - fine.flow_time) < 0.00001)
	assert(coarse.flow_time > 119.0 and coarse.flow_time < 120.0)
	assert(is_equal_approx(fine.age, 121.0))
	coarse.free()
	fine.free()
	pass


static func same_tool_id_different_sessions_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "shared", "read", {})
	effect.on_tool_execution_start(2, "shared", "grep", {})
	effect.on_tool_execution_end(2, "shared", "grep", AgentToolResult.error("failed"))
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.failure_pulse == 0.0 and effect.tool_pulse == 1.0)
	effect.on_tool_execution_end(1, "shared", "read", AgentToolResult.ok("done"))
	effect.advance_tool_timeline(0.01)
	assert(effect.success_pulse == 1.0)
	effect.advance_tool_timeline(NeuralAurora.TOOL_RESULT_HOLD_SECONDS * 0.5)
	assert(is_equal_approx(effect.success_pulse, 0.5))
	effect.advance_tool_timeline(NeuralAurora.TOOL_RESULT_HOLD_SECONDS * 0.5)
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.success_pulse == 0.0 and effect.failure_pulse == 1.0)
	effect.tool_label.free()
	effect.free()
	pass


static func detaching_session_releases_queued_tools_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.on_tool_execution_start(1, "b", "grep", {})
	effect.on_tool_execution_start(2, "a", "edit", {})
	effect.on_session_detached(1)
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("stale"))
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.playing_tool["session"] == 2)
	assert(effect.pending_tool_calls.is_empty())
	assert(effect.tool_pulse == 1.0 and effect.failure_pulse == 0.0)
	effect.tool_label.free()
	effect.free()
	pass


static func stop_and_restart_resets_the_closing_timeline_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.on_agent_end(1, "Stop..")
	assert(effect.playing_tool.is_empty() and effect.failure_pulse == 0.0)
	effect.completing = true
	effect.completion = 1.0
	effect.on_agent_start(2)
	assert(not effect.completing and effect.completion == 0.0)
	effect.advance_output_pulse(NeuralAurora.OUTPUT_PULSE_INTERVAL)
	assert(effect.output_pulse == 0.0 and effect.output_pulse_cooldown == 0.0)
	effect.tool_label.free()
	effect.free()
	pass


static func rendering_budget_preserves_the_viewport_shape_test() -> void:
	assert(NeuralAurora.AuroraField.stage_size(Vector2.ZERO) == Vector2i(2, 2))
	assert(NeuralAurora.AuroraField.stage_size(Vector2(720, 1280)) == Vector2i(720, 1280))
	assert(NeuralAurora.AuroraField.stage_size(Vector2(7680, 4320)) == Vector2i(3840, 2160))
	var panorama := NeuralAurora.AuroraField.stage_size(Vector2(16384, 512))
	assert(panorama == Vector2i(8192, 256))
	pass


static func late_restart_keeps_the_new_tools_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "one", "read", {})
	effect.on_tool_execution_start(1, "two", "write", {})
	effect.on_tool_execution_end(1, "one", "read", AgentToolResult.error("failure"))
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.failure_pulse == 1.0)
	effect.on_agent_start(2)
	effect.on_tool_execution_start(2, "one", "grep", {})
	effect.on_tool_execution_end(1, "one", "read", AgentToolResult.error("stale"))
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.playing_tool["session"] == 2 and effect.pending_tool_calls.is_empty())
	assert(effect.failure_pulse == 0.0 and effect.tool_pulse == 1.0)
	effect.tool_label.free()
	effect.free()
	pass


static func draining_tools_preserves_early_results_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.on_tool_execution_start(1, "b", "grep", {})
	effect.on_tool_execution_end(1, "b", "grep", AgentToolResult.ok("done"))
	effect.on_agent_end(1, "session failure")
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.failure_pulse == 1.0)
	effect.advance_tool_timeline(NeuralAurora.TOOL_RESULT_HOLD_SECONDS)
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.success_pulse == 1.0 and effect.failure_pulse == 0.0)
	effect.tool_label.free()
	effect.free()
	pass


static func queued_visuals_release_tool_payloads_test() -> void:
	var effect := NeuralAurora.new()
	effect.tool_label = Label.new()
	effect.on_tool_execution_start(1, "one", "read", {})
	effect.on_tool_execution_start(1, "two", "write", {})
	var payload := AgentToolResult.ok("content")
	var ref: WeakRef = weakref(payload)
	effect.on_tool_execution_end(1, "one", "read", payload)
	effect.on_tool_execution_end(1, "two", "write", payload)
	payload = null
	assert(ref.get_ref() == null)
	effect.advance_tool_timeline(NeuralAurora.MIN_TOOL_PLAY_SECONDS)
	assert(effect.success_pulse == 1.0)
	effect.tool_label.free()
	effect.free()
	pass


## Every cycle contains each form and every gesture deck is exhausted before
## a refill. The last and first gestures at the join must differ as well.
static func full_decks_keep_evolving_test() -> void:
	var score := Score.new()
	score.begin(408)
	var forms: Array[int] = []
	var gestures: Array[int] = []
	var previous := -1
	var first_order: Array[int] = []
	var changed := false
	for i in 120:
		var form := int(score.current.x)
		assert(not forms.has(form) and form != int(score.incoming.x))
		assert(not gestures.has(score.gesture) and score.gesture != previous)
		assert(score.hold > 0.0 and score.duration > 0.0)
		forms.append(form)
		gestures.append(score.gesture)
		previous = score.gesture
		if forms.size() == Score.Form.size():
			assert(forms.front() == Score.Form.AURORA)
			if first_order.is_empty():
				first_order.assign(forms)
			elif first_order != forms:
				changed = true
			forms.clear()
		if gestures.size() == Score.Gesture.size():
			gestures.clear()
		score.advance(score.hold + score.duration)
	assert(changed)
	pass


static func handoff_preserves_the_moving_destination_test() -> void:
	var score := Score.new()
	score.begin(319)
	for i in Score.Form.size():
		var target := score.incoming
		var travel := score.duration
		score.advance(score.hold)
		assert(score.transition == 0.0 and score.incoming.y == 0.0)
		score.advance(travel * 0.625)
		assert(is_equal_approx(score.transition, 0.625))
		assert(is_equal_approx(score.incoming.y, travel * 0.625))
		assert(score.incoming.z == target.z)
		score.advance(travel * 0.375 + 0.05)
		assert(score.transition == 0.0)
		assert(score.current.x == target.x and score.current.z == target.z and score.current.w == target.w)
		assert(is_equal_approx(score.current.y, travel + 0.05))
	pass


static func long_delta_agrees_with_frame_steps_test() -> void:
	var jump := Score.new()
	jump.begin(-121)
	jump.advance(193.75)
	for fps: int in [30, 60, 120]:
		var score := Score.new()
		score.begin(-121)
		for frame in fps * 193:
			score.advance(1.0 / fps)
		score.advance(0.75)
		assert(score.current.is_equal_approx(jump.current))
		assert(score.incoming.is_equal_approx(jump.incoming))
		assert(score.gesture == jump.gesture and is_equal_approx(score.hold, jump.hold))
		assert(score.cycle == jump.cycle and score.visitor == jump.visitor)
		assert(is_equal_approx(score.arrival, jump.arrival))
		assert(is_equal_approx(score.transition, jump.transition))
	pass


static func early_restart_and_turn_keep_the_choreography_test() -> void:
	var effect := NeuralAurora.new()
	effect.on_agent_start(1)
	effect.score.begin(37)
	effect.advance_flow(17.0)
	var current := effect.score.current
	var incoming := effect.score.incoming
	effect.on_turn_start(1)
	effect.completing = true
	effect.completion = 0.31
	effect.on_agent_start(2)
	assert(effect.score.current == current and effect.score.incoming == incoming)
	effect.completing = true
	effect.completion = 0.8
	effect.on_agent_start(3)
	assert(effect.score.current.x == Score.Form.AURORA)
	assert(effect.score.current.y == 0.0 and effect.score.transition == 0.0)
	assert(effect.age == 0.0 and effect.completion == 0.0)
	effect.free()
	pass


static func patch_budget_and_shader_ids_test() -> void:
	var common := preload("res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc")
	assert(Score.PATCHES.size() == Score.Form.size())
	for form in Score.Form.size():
		var cue := Score.cue(form, 4.5, 0.83)
		assert(cue.w <= Score.MAX_PATCHES)
		assert((cue.w == 0.0) == (form == Score.Form.AURORA))
		assert(Score.anchor(cue).length() < 0.2)
		assert(common.code.contains("const int %s = %d;" % [Score.Form.find_key(form), form]))
	for gesture in Score.Gesture.size():
		assert(common.code.contains("const int %s = %d;" % [Score.Gesture.find_key(gesture), gesture]))
	pass


## Exercise the seams between decks, including all six combinations of the
## two- and three-visit sequences. A restart forgets the previous encounters.
static func encounters_rotate_without_repeating_neighbors_test() -> void:
	var score := Score.new()
	for seed_value in 128:
		score.begin(seed_value)
		assert(score.arrival == 0.0 and score.cycle == 0)
		var last_guest := Score.Visitor.NONE
		var lead := -1
		var seen := {}
		for cycle in 7:
			assert(score.cycle == cycle)
			assert(lead != int(score.incoming.x))
			lead = int(score.incoming.x)
			for index in Score.Form.size():
				var form := int(score.current.x)
				if cycle == 0 or index == 0:
					assert(score.visitor == Score.Visitor.NONE)
				else:
					assert(score.visitor != Score.Visitor.NONE and score.visitor != last_guest)
					assert(score.visitor != seen.get(form, Score.Visitor.NONE))
					assert(score.visitor in Score.ENCOUNTERS[form])
					seen[form] = score.visitor
				last_guest = score.visitor
				score.advance(score.hold + score.duration)
				assert(is_equal_approx(score.elapsed, score.arrival))
		assert(seen.size() == Score.Form.size() - 1)
	pass


static func visitor_ids_and_patch_counts_test() -> void:
	var shader := preload("res://agent/views/visuals/neural_aurora/AuroraVisitors.gdshader")
	assert(Score.VISITOR_PATCHES.size() == Score.Visitor.size())
	assert(Score.VISITOR_PATCHES[Score.Visitor.NONE] == 0)
	var scheduled := {}
	for choices: Array in Score.ENCOUNTERS.values():
		for kind: int in choices:
			scheduled[kind] = true
	for kind in range(1, Score.Visitor.size()):
		assert(scheduled.has(kind))
		assert(Score.VISITOR_PATCHES[kind] > 0 and Score.VISITOR_PATCHES[kind] <= Score.MAX_PATCHES)
		assert(shader.code.contains("const int %s = %d;" % [Score.Visitor.find_key(kind), kind]))
	pass


static func encounters_survive_long_frames_and_restarts_test() -> void:
	var effect := NeuralAurora.new()
	effect.on_agent_start(1)
	var reference := Score.new()
	reference.begin(10158)
	var elapsed := 0.0
	for i in Score.Form.size() * 2:
		var span := reference.hold + reference.duration
		elapsed += span
		reference.advance(span)
		if reference.cycle == 1 and int(reference.current.x) == Score.Form.HORIZON:
			break
	var score := effect.score
	score.begin(10158)
	effect.advance_flow(elapsed + 2.0)
	assert(score.cycle == 1 and score.visitor == Score.Visitor.WHALE)
	assert(int(score.current.x) == Score.Form.HORIZON)
	var time := score.elapsed - score.arrival
	assert(is_equal_approx(time, 2.0))
	effect.completion = 0.33
	effect.on_agent_start(2)
	assert(score.visitor == Score.Visitor.WHALE and is_equal_approx(time, score.elapsed - score.arrival))
	effect.completion = 0.83
	effect.on_agent_start(3)
	assert(score.cycle == 0 and score.visitor == Score.Visitor.NONE)
	effect.free()
	pass
