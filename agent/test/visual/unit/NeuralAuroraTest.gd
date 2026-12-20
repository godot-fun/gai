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


## Every unlocked form appears once before the next aurora. Debuts join
## mid-cycle and the gesture bag can cross the boundary in either direction.
static func full_decks_keep_evolving_test() -> void:
	var score := Score.new()
	score.begin(408)
	var forms: Array[int] = []
	var gestures: Array[int] = []
	var previous := -1
	var first_order: Array[int] = []
	var changed := false
	for i in 418:
		var form := score.shot.form
		assert(not forms.has(form) and form != score.next_shot.form)
		assert(not gestures.has(score.gesture) and score.gesture != previous)
		assert(score.hold > 0.0 and score.duration > 0.0)
		forms.append(form)
		gestures.append(score.gesture)
		previous = score.gesture
		if score.next_shot.form == Score.Form.AURORA:
			assert(forms.front() == Score.Form.AURORA)
			assert(forms.size() == score.unlocked.size() + 1)
			for actor: int in score.unlocked:
				assert(forms.has(actor))
			if forms.size() == Score.Form.size():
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
	jump.advance(2231.75)
	for fps: int in [30, 60, 120]:
		var score := Score.new()
		score.begin(-121)
		for frame in fps * 2231:
			score.advance(1.0 / fps)
		score.advance(0.75)
		assert(score.current.is_equal_approx(jump.current))
		assert(score.incoming.is_equal_approx(jump.incoming))
		assert(score.gesture == jump.gesture and is_equal_approx(score.hold, jump.hold))
		assert(score.cycle == jump.cycle and score.visitor == jump.visitor)
		assert(score.serial == jump.serial and score.history == jump.history)
		assert(score.passage == jump.passage and score.echo == jump.echo and score.next_echo == jump.next_echo)
		assert(score.recent_echoes == jump.recent_echoes)
		assert(score.archive.size() == jump.archive.size())
		for i in score.archive.size():
			assert(score.archive[i].signature() == jump.archive[i].signature())
		assert(score.path_id == jump.path_id and score.shot.staging == jump.shot.staging)
		assert(score.shot.setting == jump.shot.setting and score.next_shot.setting == jump.next_shot.setting)
		assert(is_equal_approx(score.arrival, jump.arrival))
		assert(is_equal_approx(score.transition, jump.transition))
	pass


## End and 24 one-hour jumps must reach the same handoff and recover the
## same past image, long after both history buffers have wrapped.
static func day_seek_preserves_the_flock_test() -> void:
	var direct := Score.new()
	var hourly := Score.new()
	direct.begin(10158)
	hourly.begin(10158)
	direct.advance(24.0 * 3600.0)
	for hour in 24:
		hourly.advance(3600.0)
	assert(direct.serial == hourly.serial and direct.serial > Score.MEMORY)
	assert(direct.history == hourly.history and direct.history.size() == Score.MEMORY)
	assert(direct.current.is_equal_approx(hourly.current) and direct.incoming.is_equal_approx(hourly.incoming))
	assert(direct.shot.form == Score.Form.DRAGON and direct.passage == Score.Passage.IRIS)
	assert(direct.passage == hourly.passage and is_equal_approx(direct.hold, hourly.hold))
	for score: Score in [direct, hourly]:
		score.advance(score.hold + score.duration)
		assert(score.shot.form == Score.Form.MURMURATION and score.echo == Score.Echo.IMPRINT)
		assert(score.archive.size() == Score.ARCHIVE_SIZE and score.archive.has(score.recollection))
		assert(score.recollection.form == Score.Form.LOTUS)
	assert(direct.recollection.signature() == hourly.recollection.signature())
	assert(direct.recollection.seed_value == hourly.recollection.seed_value)
	assert(direct.recollection.staging == hourly.recollection.staging)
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
		assert((cue.w == 0.0) == (form == Score.Form.AURORA or form >= Score.Form.PEACOCK))
		assert(Score.anchor(cue).length() < 0.2)
		assert(common.code.contains("const int %s = %d;" % [Score.Form.find_key(form), form]))
	for group: Dictionary in [Score.Gesture, Score.Firmament, Score.Weather]:
		for id in group.size():
			assert(common.code.contains("const int %s = %d;" % [group.find_key(id), id]))
	var passages := preload("res://agent/views/visuals/neural_aurora/AuroraPassages.gdshaderinc")
	var reprise := preload("res://agent/views/visuals/neural_aurora/AuroraReprise.gdshaderinc")
	for id in range(1, Score.Passage.size()):
		assert(passages.code.contains("const int %s = %d;" % [Score.Passage.find_key(id), id]))
	for id in range(1, Score.Echo.size()):
		assert(reprise.code.contains("const int %s = %d;" % [Score.Echo.find_key(id), id]))
	const Scenery := NeuralAurora.AuroraField.Stage.Scenery
	assert(Scenery.EVENT_COUNTS.size() == Score.Weather.size())
	assert(Scenery.PALETTES.size() == Score.PALETTE_COUNT)
	for form in range(Score.Form.PEACOCK, Score.Form.CLOCK):
		assert(Scenery.LIVING_COUNTS[form] > 0)
	pass


static func encounters_rotate_without_repeating_neighbors_test() -> void:
	var score := Score.new()
	for seed_value in 64:
		score.begin(seed_value)
		assert(score.arrival == 0.0 and score.cycle == 0)
		var last_guest := Score.Visitor.NONE
		var lead := -1
		var seen := {}
		for index in 288:
			var form := score.shot.form
			if form == Score.Form.AURORA:
				assert(lead != score.next_shot.form)
				lead = score.next_shot.form
			var inhabited := form in [Score.Form.GROVE, Score.Form.REEF]
			if not Score.ENCOUNTERS.has(form) or (not inhabited and not seen.has(form)):
				assert(score.visitor == Score.Visitor.NONE)
			else:
				assert(score.visitor != Score.Visitor.NONE and score.visitor != last_guest)
				assert(score.visitor != seen.get(form, Score.Visitor.NONE))
				assert(score.visitor in Score.ENCOUNTERS[form])
			seen[form] = score.visitor
			last_guest = score.visitor
			score.advance(score.hold + score.duration)
			assert(is_equal_approx(score.elapsed, score.arrival))
		assert(seen.size() == Score.Form.size())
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


## Inspect both ends of each handoff. Even a secondary set must have had its
## own premiere. A new random seed or tint cannot hide a repeated signature.
static func half_hour_reveals_and_bounded_memory_test() -> void:
	var score := Score.new()
	for seed_value in 32:
		score.begin(seed_value)
		var first := {}
		var seen := {}
		var poses := {}
		var sides := {}
		var paths := {}
		var seconds := 0.0
		for i in 720:
			var shot := score.shot
			var form := shot.form
			assert(score.serial == i and score.history.size() == mini(i + 2, Score.MEMORY))
			assert(score.used.size() == score.history.size())
			assert(is_equal_approx(score.next_crossing, seconds + score.hold))
			if not first.has(form):
				first[form] = seconds - shot.arrival
				assert(shot.setting == form and shot.staging == 0)
				if Score.PREMIERES.has(form):
					var gate: float = Score.PREMIERES[form]
					assert(first[form] >= gate and first[form] < gate + 17.5)
			if shot.setting != form:
				assert(first.has(shot.setting) and shot.setting in Score.SETTINGS[form])
			var key := shot.signature()
			if seen.has(key):
				assert(i - seen[key] > Score.MEMORY)
			seen[key] = i
			assert(shot.sky != score.next_shot.sky and shot.weather != score.next_shot.weather)
			assert(shot.palette != score.next_shot.palette)
			if not poses.has(form) or poses[form].size() == Score.STAGINGS:
				poses[form] = {}
			assert(not poses[form].has(shot.staging))
			poses[form][shot.staging] = true
			var pose := Vector2i(form, shot.staging)
			assert(sides.get(pose, -1) != shot.camera % 2)
			sides[pose] = shot.camera % 2
			var size := Score.PATH_STYLES * Score.PATH_ORDERS
			if not paths.has(score.gesture) or paths[score.gesture].size() == size:
				paths[score.gesture] = {}
			assert(score.path_id >= 0 and score.path_id < size)
			assert(not paths[score.gesture].has(score.path_id))
			paths[score.gesture][score.path_id] = true
			var step := score.hold + score.duration
			seconds += step
			score.advance(step)
		assert(first.size() == Score.Form.size() and first[Score.Form.TRAIN] >= 1800.0)
		score.begin(seed_value)
		assert(score.history.size() == 2 and score.serial == 0)
		assert(score.premieres.size() == Score.PREMIERES.size())
	pass


## A window shows a past visual plan. It must neither feed itself nor select
## the same memory twice in a row for the same subject across deck boundaries.
static func portals_and_recollections_test() -> void:
	var score := Score.new()
	var modes := {}
	for seed_value in 12:
		score.begin(seed_value)
		assert(score.recollection == null and score.archive.is_empty() and score.last_echo.is_empty())
		var last := {}
		var recent: Array[int] = []
		var doors := {}
		var visits := {}
		var previous_door := -1
		for i in 720:
			var plan := score.shot
			assert(plan.visit == visits.get(plan.form, 0))
			visits[plan.form] = plan.visit + 1
			assert(score.archive.size() == mini(i, Score.ARCHIVE_SIZE))
			assert((score.echo == Score.Echo.NONE) == (score.recollection == null))
			if score.recollection != null:
				var memory := score.recollection
				var index := score.archive.find(memory)
				assert(index >= 0 and index < score.archive.size() - 5)
				assert(memory.form != plan.form and memory.form == memory.setting)
				assert(memory.form != last.get(plan.form, -1) and not recent.has(memory.form))
				assert(plan.form == plan.setting or score.echo == Score.Echo.CABIN)
				assert((score.echo == Score.Echo.IMPRINT) == (plan.form == Score.Form.MURMURATION))
				last[plan.form] = memory.form
				recent.append(memory.form)
				if recent.size() > 5:
					recent.pop_front()
				modes[score.echo] = true
			if score.passage != Score.Passage.DUST:
				assert(i - previous_door <= 5 and not doors.has(score.passage))
				previous_door = i
				doors[score.passage] = true
				if doors.size() == Score.Passage.size() - 1:
					doors.clear()
			assert(i - previous_door < 5)
			var future := score.next_shot
			score.advance(score.hold + score.duration)
			assert(score.shot == future and score.archive.back() == plan)
	assert(modes.size() == Score.Echo.size() - 1)
	pass
