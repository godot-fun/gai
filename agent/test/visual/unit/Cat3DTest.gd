extends RefCounted


const Stories := Cat3D.Actor.Stories


static func story_schedule_test() -> void:
	var story := Stories.new()
	story.rng.seed = 42
	story.advance(36.0, true, false, false, -1.0)
	assert(story.beat == Stories.Beat.NONE)
	story.advance(0.1, false, true, true, -1.0)
	assert(story.beat == Stories.Beat.BREAK)
	assert(story.effort == 0.0 and story.break_due > story.clock + 90.0)
	story.advance(0.45, true, false, false, -1.0)
	assert(story.beat == Stories.Beat.NONE)
	story.start(Stories.Beat.BUTTERFLY)
	for i in 100:
		assert(story.choose() in [Stories.Beat.NOTE, Stories.Beat.FIREFLY])
	story.clock = story.rare_due
	var fish := false
	for i in 100:
		var choice := story.choose()
		assert(choice != Stories.Beat.BUTTERFLY)
		fish = fish or choice == Stories.Beat.FISH
	assert(fish)
	story.start(Stories.Beat.FISH)
	story.start(Stories.Beat.FIREFLY)
	assert(story.choose() == Stories.Beat.NOTE)
	pass


static func story_session_cooldown_test() -> void:
	var last_time := Stories.next_rare_ms
	var last_event := Stories.recent_rare
	var last_prop := Stories.recent_prop
	var first := Stories.new()
	first.begin_session()
	first.start(Stories.Beat.FISH)
	var second := Stories.new()
	second.begin_session()
	var remaining := second.rare_due
	var recent := second.last_rare
	Stories.next_rare_ms = last_time
	Stories.recent_rare = last_event
	Stories.recent_prop = last_prop
	assert(remaining > 179.0 and remaining <= 180.0)
	assert(recent == Stories.Beat.FISH)
	pass


static func work_break_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	const STEP := 1.0 / 60.0
	actor.story.effort = 35.0
	var cleaned := false
	var groomed := false
	var pressed := Vector2i.ZERO
	for i in 300:
		actor.pose(Cat3D.Mood.THINK, i * STEP, 5.0 + i * STEP, STEP)
		if actor.story.rub > 0.9:
			cleaned = cleaned or actor.lids[1].visible
		if actor.story.comb > 0.9:
			groomed = groomed or actor.paws[0].rotation.x < -2.5
		for j in 2:
			if actor.keys[actor.key_targets[j]].position.y < 0.46:
				pressed[j] += 1
	assert(cleaned and groomed and pressed.x > 0 and pressed.y > 0)
	assert(actor.story.beat == Stories.Beat.NONE)
	actor.free()
	pass


static func story_interruption_test() -> void:
	const STEP := 1.0 / 60.0
	for kind in [Stories.Beat.NOTE, Stories.Beat.FIREFLY, Stories.Beat.FISH, Stories.Beat.BUTTERFLY, Stories.Beat.BREAK]:
		var actor := Cat3D.Actor.new()
		actor._ready()
		actor.story.start(kind)
		for i in 125:
			actor.pose(Cat3D.Mood.REST, i * STEP, i * STEP, STEP)
		assert(actor.story.weight > 0.95)
		for i in 24:
			var last := actor.paws[1].rotation
			actor.pose(Cat3D.Mood.TYPE, (125 + i) * STEP, i * STEP, STEP)
			assert(actor.paws[1].rotation.distance_to(last) < 0.15)
		assert(actor.story.weight == 0.0 and actor.story.beat == Stories.Beat.NONE)
		assert(actor.story.taps == Vector2.ZERO and actor.story.swat == 0.0)
		actor.free()
	pass


static func independent_cat_test() -> void:
	var cat := VisualControl.create_effect(VisualControl.Type.CAT_3D) as Cat3D
	assert(cat != null)
	cat.on_agent_start(1)
	assert(cat.mood == Cat3D.Mood.THINK)
	cat.on_message_update(1, "hello", OpenAiClient.STREAM_KIND_CONTENT)
	assert(cat.mood == Cat3D.Mood.TYPE)
	cat.on_tool_execution_start(1, "a", "read", {})
	cat.on_tool_execution_start(2, "a", "write", {})
	cat.advance(0.5)
	assert(cat.mood == Cat3D.Mood.WAIT)
	cat.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	assert(cat.mood == Cat3D.Mood.STARTLED)
	cat.advance(0.7)
	assert(cat.mood == Cat3D.Mood.WAIT)
	cat.on_tool_execution_end(2, "a", "write", AgentToolResult.ok("ok"))
	assert(cat.mood == Cat3D.Mood.NOD)
	cat.advance(0.7)
	assert(cat.mood == Cat3D.Mood.TYPE)
	cat.on_agent_end(2, "")
	assert(cat.mood == Cat3D.Mood.CELEBRATE)
	cat.on_agent_start(3)
	cat.on_agent_end(3, "stopped")
	assert(cat.mood == Cat3D.Mood.CANCEL)
	cat.free()
	pass


static func tool_bubble_priority_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	assert(cat.status_mood() == Cat3D.Mood.THINK)
	cat.on_tool_execution_start(1, "a", "read_file", {})
	cat.on_tool_execution_end(1, "a", "", AgentToolResult.ok("ok"))
	cat.on_tool_execution_start(1, "b", "write_file", {})
	assert(cat.status_mood() == Cat3D.Mood.PRESS)
	assert(cat.status_tool() == "Write File")
	cat.on_tool_execution_end(1, "b", "", AgentToolResult.error("failed"))
	cat.on_tool_execution_start(2, "a", "search", {})
	cat.on_tool_execution_end(2, "a", "", AgentToolResult.ok("ok"))
	cat.advance(0.8)
	assert(cat.status_mood() == Cat3D.Mood.STARTLED)
	assert(cat.status_tool() == "Write File")
	cat.on_tool_execution_start(1, "c", "search", {})
	cat.advance(1.0)
	assert(cat.status_mood() == Cat3D.Mood.WAIT)
	assert(cat.status_tool() == "Search")
	cat.on_tool_execution_end(1, "c", "", AgentToolResult.ok("ok"))
	cat.on_agent_end(1, "")
	assert(cat.status_mood() == Cat3D.Mood.CELEBRATE)
	assert(cat.status_tool().is_empty())
	cat.free()
	pass


static func rapid_calls_share_gesture_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	for i in 8:
		cat.on_tool_execution_start(1, str(i), "read_file", {})
		cat.on_tool_execution_end(1, str(i), "", AgentToolResult.ok("ok"))
		cat.advance(0.05)
		assert(cat.mood == Cat3D.Mood.PRESS)
		assert(cat.status_mood() == Cat3D.Mood.NOD)
	cat.advance(0.05)
	assert(cat.mood == Cat3D.Mood.NOD)
	for i in 6:
		cat.on_tool_execution_start(1, str(i), "search", {})
		cat.on_tool_execution_end(1, str(i), "", AgentToolResult.ok("ok"))
		cat.advance(0.1)
		assert(cat.mood == Cat3D.Mood.NOD)
	cat.advance(0.05)
	assert(cat.mood == Cat3D.Mood.THINK)
	cat.on_tool_execution_start(1, "last", "search", {})
	cat.on_tool_execution_end(1, "last", "", AgentToolResult.error("failed"))
	cat.advance(0.45)
	assert(cat.mood == Cat3D.Mood.STARTLED)
	cat.on_agent_end(1, "")
	cat.advance(1.0)
	assert(cat.mood == Cat3D.Mood.CELEBRATE)
	cat.free()
	pass


static func idle_wake_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.REST, 32, 32, 1)
	assert(actor.groom > 0.9)
	actor.pose(Cat3D.Mood.REST, 69, 69, 1)
	assert(actor.gasp.visible)
	actor.pose(Cat3D.Mood.REST, 181, 181, 1)
	assert(actor.sleep_depth == 1.0 and actor.lids[0].visible)
	actor.pose(Cat3D.Mood.PRESS, 181.04, 0.04, 0.04)
	assert(actor.sleep_depth > 0.0 and actor.sleep_depth < 1.0)
	actor.pose(Cat3D.Mood.WAIT, 181.5, 0.5, 0.46)
	assert(is_zero_approx(actor.sleep_depth))
	actor.pose(Cat3D.Mood.WAIT, 400, 218, 1)
	assert(is_zero_approx(actor.sleep_depth))
	actor.free()
	pass


static func monitor_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.update_monitor(Cat3D.Mood.WAIT, ToolVisualDisplay.title_name(WebSearchTool.NAME), 0.1)
	assert(actor.screen_mode == Cat3D.Actor.Screen.SEARCH)
	actor.update_monitor(Cat3D.Mood.PRESS, "Bash", 0.1)
	assert(actor.screen_mode == Cat3D.Actor.Screen.TERMINAL)
	actor.pose(Cat3D.Mood.PRESS, 0.4, 0.4, 0.1)
	assert(actor.keys[8].position.y < 0.46)
	actor.update_monitor(Cat3D.Mood.STARTLED, "Bash", 0.1)
	assert(actor.screen_mode == Cat3D.Actor.Screen.FAILURE)
	actor.pose(Cat3D.Mood.STARTLED, 0.6, 0.2, 0.2)
	assert(actor.keys[8].position.y > 0.489)
	actor.free()
	pass


static func attention_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	var step := 1.0 / 30.0
	for frame in 15:
		actor.pose(Cat3D.Mood.THINK, frame * step, frame * step, step)
	assert(actor.head.rotation.x < 0 and actor.gaze.y > 0)
	actor.pose(Cat3D.Mood.WAIT, 0.5, 0, step)
	assert(actor.gaze.x < 0 and actor.head.rotation.y > 0)
	for frame in 30:
		actor.pose(Cat3D.Mood.WAIT, 0.5 + (frame + 1) * step, frame * step, step)
	assert(actor.head.rotation.x > 0 and actor.head.rotation.y < 0)
	assert(absf(actor.bell.rotation.z) < 0.03)
	actor.free()
	pass


static func pose_continuity_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	var step := 1.0 / 30.0
	var peak := 0.0
	var elapsed := 0.0
	for mood in [Cat3D.Mood.THINK, Cat3D.Mood.PRESS, Cat3D.Mood.NOD, Cat3D.Mood.STARTLED, Cat3D.Mood.TYPE]:
		for frame in (13 if mood == Cat3D.Mood.PRESS else 20):
			var head := actor.head.rotation
			var paw := actor.paws[1].rotation
			elapsed += step
			actor.pose(mood, elapsed, frame * step, step)
			peak = maxf(peak, actor.paw_lift)
			assert(actor.head.rotation.distance_to(head) < 0.2)
			assert(actor.paws[1].rotation.distance_to(paw) < 0.2)
	assert(peak > 0.4)
	assert(actor.paw_lift < 0.01)
	actor.free()
	pass


static func work_gestures_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	var step := 1.0 / 30.0
	actor.pose(Cat3D.Mood.THINK, 2.5, 2.5, 0.8)
	assert(actor.paws[0].rotation.x < -2.0)
	for i in 12:
		var age := (i + 1) * step
		actor.pose(Cat3D.Mood.PRESS, 2.5 + age, age, step)
	assert(actor.keys[8].position.y < 0.46 and is_zero_approx(actor.chin_rest))
	actor.pose(Cat3D.Mood.TYPE, 8.4, 5.5, 0.5)
	assert(actor.peek > 0.95 and actor.typing < 0.05)
	actor.pose(Cat3D.Mood.TYPE, 9.4, 6.5, 0.5)
	assert(actor.peek < 0.05)
	actor.free()
	pass


static func reaction_memory_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	for i in 6:
		actor.pose(Cat3D.Mood.STARTLED, i * 0.1, i * 0.1, 0.1)
	assert(actor.attitude < -0.3 and actor.confidence > -0.5)
	actor.pose(Cat3D.Mood.WAIT, 0.8, 0.2, 0.2)
	actor.pose(Cat3D.Mood.STARTLED, 1.0, 0.2, 0.2)
	assert(actor.confidence < -0.8)
	actor.pose(Cat3D.Mood.NOD, 1.5, 0.5, 0.5)
	assert(actor.attitude > 0.6)
	actor.pose(Cat3D.Mood.REST, 15.0, 13.5, 13.5)
	assert(is_zero_approx(actor.attitude))
	actor.free()
	pass


static func monitor_light_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.update_monitor(Cat3D.Mood.NOD, "", 0.1)
	var mint := actor.screen_light
	assert(mint.y > mint.x and mint.y > mint.z)
	actor.update_monitor(Cat3D.Mood.STARTLED, "", 0.01)
	assert(actor.screen_light.y > actor.screen_light.x)
	actor.update_monitor(Cat3D.Mood.STARTLED, "", 0.15)
	assert(actor.screen_light.x > actor.screen_light.y)
	var peak := actor.screen_light.length()
	actor.update_monitor(Cat3D.Mood.STARTLED, "", 1.5)
	assert(actor.screen_light.length() < peak * 0.2)
	actor.update_monitor(Cat3D.Mood.REST, "", 1.0)
	assert(actor.screen_light.is_zero_approx())
	actor.free()
	pass


static func happy_blush_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.NOD, 0.3, 0.3, 0.3)
	assert(is_zero_approx(actor.blush))
	actor.pose(Cat3D.Mood.PRESS, 0.8, 0.4, 0.5)
	actor.pose(Cat3D.Mood.NOD, 1.1, 0.3, 0.3)
	assert(actor.blush > 0.4)
	actor.pose(Cat3D.Mood.STARTLED, 1.4, 0.3, 0.3)
	assert(is_zero_approx(actor.blush))
	actor.pose(Cat3D.Mood.CELEBRATE, 1.8, 0.4, 0.4)
	assert(actor.blush == 1.0)
	actor.pose(Cat3D.Mood.CELEBRATE, 3.0, 1.6, 1.2)
	assert(is_zero_approx(actor.blush))
	actor.free()
	pass


static func startled_recheck_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.STARTLED, 0.12, 0.12, 0.12)
	assert(actor.gasp.visible and actor.pupil < 0.35)
	assert(actor.ears[0].rotation.z > 0.5)
	actor.pose(Cat3D.Mood.STARTLED, 0.55, 0.55, 0.43)
	assert(not actor.gasp.visible and actor.gaze.x < -0.9)
	assert(actor.lid_drop > 0.4 and actor.head.rotation.y < -0.2)
	actor.pose(Cat3D.Mood.NOD, 0.85, 0.3, 0.3)
	assert(actor.recovered and actor.blush > 0.5 and actor.lids[0].visible)
	assert(actor.sparks[2].visible and not actor.sparks[1].visible)
	actor.free()
	pass


static func graded_joy_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.NOD, 0.3, 0.3, 0.3)
	assert(actor.eyes[0].visible and not actor.sparks[0].visible)
	actor.pose(Cat3D.Mood.PRESS, 0.8, 0.4, 0.5)
	actor.pose(Cat3D.Mood.NOD, 1.1, 0.3, 0.3)
	assert(not actor.recovered and actor.sparks[0].visible and not actor.sparks[2].visible)
	actor.pose(Cat3D.Mood.CELEBRATE, 1.5, 0.4, 0.4)
	assert(actor.tongue.visible and actor.sparks[1].visible)
	actor.pose(Cat3D.Mood.CELEBRATE, 3.0, 1.9, 1.5)
	assert(not actor.sparks[0].visible and is_zero_approx(actor.blush))
	actor.free()
	pass


static func celebration_scope_test() -> void:
	var effects := Cat3D.Effects.new()
	effects._ready()
	for mood in [Cat3D.Mood.NOD, Cat3D.Mood.SAD, Cat3D.Mood.CANCEL, Cat3D.Mood.STARTLED]:
		effects.present(mood, 0.4, 0.4, 0.4, 0.0)
		assert(effects.burst < 0.0)
	effects.present(Cat3D.Mood.CELEBRATE, 0.5, 0.5, 0.1, 0.0)
	assert(effects.burst > 0.0 and effects.burst < 1.0)
	effects.present(Cat3D.Mood.CELEBRATE, 1.95, 1.95, 1.45, 0.0)
	assert(effects.burst >= 1.0)
	effects.present(Cat3D.Mood.THINK, 4.0, 2.0, 2.0, 0.0)
	assert(effects.ideas > 0.9 and effects.burst < 0.0)
	effects.free()
	pass


static func key_contact_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	var pressed := false
	for i in 30:
		actor.pose(Cat3D.Mood.TYPE, i / 30.0, i / 30.0, 1.0 / 30)
		for key in actor.keys:
			if key.position.y < 0.47:
				var x := key.position.x
				assert(minf(absf(x - actor.paw_contacts.x), absf(x - actor.paw_contacts.y)) < 0.2)
				pressed = true
	assert(pressed and actor.code_time > 0.0)
	actor.pose(Cat3D.Mood.REST, 2.0, 1.0, 1.0)
	for key in actor.keys:
		assert(is_equal_approx(key.position.y, 0.49))
	actor.free()
	pass


static func pointer_attention_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.observe_pointer(Vector2(345, 165), true, 0.0)
	actor.observe_pointer(Vector2(545, 165), true, 0.1)
	actor.pose(Cat3D.Mood.REST, 0.5, 0.5, 0.4)
	assert(actor.gaze.x > 0.6)
	actor.pose(Cat3D.Mood.REST, 1.95, 1.95, 1.45)
	assert(actor.curiosity < 0.01)
	actor.observe_pointer(Vector2(145, 165), true, 2.0)
	assert(actor.attention_until < 2.0)
	actor.free()
	pass


static func insight_and_return_test() -> void:
	var effects := Cat3D.Effects.new()
	effects.present(Cat3D.Mood.THINK, 2.4, 2.4, 2.4, 0.0)
	effects.present(Cat3D.Mood.TYPE, 2.5, 0.1, 0.1, 0.0)
	assert(effects.insight_at == 2.5)
	effects.present(Cat3D.Mood.THINK, 5.0, 2.5, 2.5, 0.0)
	effects.present(Cat3D.Mood.PRESS, 5.1, 0.1, 0.1, 0.0)
	assert(effects.insight_at == 2.5)
	effects.free()
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.CELEBRATE, 0.5, 0.5, 0.5)
	assert(actor.lids[0].visible and actor.tail_bend > 0.15)
	actor.pose(Cat3D.Mood.CELEBRATE, 1.8, 1.8, 1.3)
	assert(actor.eyes[0].visible and actor.head.rotation.z > 0.09)
	actor.free()
	pass


static func bubble_burst_test() -> void:
	var bubble := Cat3D.Bubble.new()
	bubble.present(Cat3D.Mood.THINK, "", 1.0)
	bubble.present(Cat3D.Mood.PRESS, "Read", 1.5)
	bubble.present(Cat3D.Mood.NOD, "Read", 1.55)
	bubble.present(Cat3D.Mood.NOD, "Glob", 1.6)
	assert(bubble.tool == "Glob" and bubble.detail_at == 1.6)
	assert(bubble.started == 1.0 and bubble.title_at == 1.55)
	bubble.free()
	pass


static func interrupted_gestures_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.STARTLED, 0.5, 0.5, 0.5)
	assert(is_zero_approx(actor.cheek_rub))
	actor.pose(Cat3D.Mood.THINK, 0.7, 0.2, 0.2)
	actor.pose(Cat3D.Mood.STARTLED, 1.2, 0.5, 0.5)
	assert(actor.cheek_rub > 0.9)
	actor.pose(Cat3D.Mood.WAIT, 25.2, 24.0, 24.0)
	assert(actor.stretch > 0.95 and actor.gasp.visible)
	var raised := actor.paws[1].rotation
	actor.pose(Cat3D.Mood.TYPE, 25.23, 0.03, 0.03)
	assert(raised.distance_to(actor.paws[1].rotation) < 0.2)
	actor.pose(Cat3D.Mood.TYPE, 26.0, 0.8, 0.77)
	assert(actor.stretch < 0.01 and actor.paws[1].rotation.x > -1.1)
	actor.free()
	pass


static func long_task_wave_test() -> void:
	var cat := Cat3D.new()
	cat.effects = Cat3D.Effects.new()
	cat.add_child(cat.effects)
	cat.on_agent_start(1)
	cat.advance(16.0)
	cat.react(Cat3D.Mood.CELEBRATE)
	assert(cat.effects.paw_trail)
	cat.on_agent_start(2)
	cat.advance(2.0)
	cat.react(Cat3D.Mood.CELEBRATE)
	assert(not cat.effects.paw_trail)
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.CELEBRATE, 1.1, 1.1, 1.1)
	assert(actor.wave > 0.95 and actor.paws[1].rotation.x < -2.0)
	actor.pose(Cat3D.Mood.CELEBRATE, 1.9, 1.9, 0.8)
	assert(is_zero_approx(actor.wave))
	actor.free()
	cat.free()
	pass


static func staggered_wake_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.REST, 181, 181, 1)
	actor.pose(Cat3D.Mood.PRESS, 181.16, 0.16, 0.16)
	assert(actor.eyes[0].visible and actor.lids[1].visible)
	actor.pose(Cat3D.Mood.WAIT, 181.46, 0.04, 0.30)
	assert(actor.lids[0].visible and actor.lids[1].visible)
	actor.pose(Cat3D.Mood.TYPE, 181.86, 0.1, 0.4)
	assert(actor.eyes[0].visible and actor.eyes[1].visible)
	actor.free()
	pass


static func work_release_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	for i in 5:
		actor.pose(Cat3D.Mood.TYPE, i + 1.0, i + 1.0, 1.0)
	actor.pose(Cat3D.Mood.NOD, 5.4, 0.4, 0.4)
	assert(actor.work_energy > 0.9 and is_zero_approx(actor.release))
	actor.pose(Cat3D.Mood.REST, 5.9, 0.5, 0.5)
	assert(actor.release > 0.5)
	actor.pose(Cat3D.Mood.REST, 8.9, 3.5, 3.0)
	assert(is_zero_approx(actor.work_energy) and actor.release < 0.001)
	actor.free()
	pass


static func key_wave_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.PRESS, 0.4, 0.4, 0.4)
	assert(actor.key_waves.y == actor.keys[8].position.x and is_zero_approx(actor.key_waves.w))
	actor.pose(Cat3D.Mood.CELEBRATE, 0.9, 0.5, 0.5)
	for paint in actor.key_materials:
		assert(absf(paint.get_shader_parameter("sweep_x")) < 0.5)
	actor.pose(Cat3D.Mood.TYPE, 1.0, 0.1, 0.1)
	for paint in actor.key_materials:
		assert(paint.get_shader_parameter("sweep_x") < -1.0)
	actor.free()
	pass


static func gesture_cadence_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	assert(actor.frame_rate(Cat3D.Mood.REST, 1, 1) == 20.0)
	actor.pose(Cat3D.Mood.REST, 15, 15, 1)
	assert(actor.knead > 0.9 and actor.frame_rate(Cat3D.Mood.REST, 15, 15) == 30.0)
	actor.pose(Cat3D.Mood.REST, 32.1, 32.1, 1)
	assert(actor.wipe > 0.9 and actor.knead < 0.01)
	actor.pose(Cat3D.Mood.REST, 181, 181, 1)
	assert(actor.frame_rate(Cat3D.Mood.REST, 181, 181) == 12.0)
	actor.free()
	pass


static func wait_interruption_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.update_monitor(Cat3D.Mood.WAIT, "Read", 0.5)
	actor.pose(Cat3D.Mood.WAIT, 2, 2, 0.5)
	assert(actor.inspect > 0.9 and actor.brows[0].visible)
	actor.pose(Cat3D.Mood.WAIT, 13, 13, 1)
	assert(actor.lounge > 0.9 and actor.inspect < 0.01)
	var lowered := actor.head.position.y
	actor.pose(Cat3D.Mood.TYPE, 13.03, 0.03, 0.03)
	assert(actor.head.position.y > lowered and actor.head.position.y - lowered < 0.12)
	actor.pose(Cat3D.Mood.TYPE, 14, 1, 0.97)
	assert(actor.lounge < 0.01)
	actor.free()
	pass


static func expressive_tail_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.THINK, 1, 1, 1)
	assert(actor.tail_pose.x > 0.9)
	actor.pose(Cat3D.Mood.STARTLED, 1.1, 0.1, 0.1)
	assert(actor.tail_pose.z > 0.7)
	actor.pose(Cat3D.Mood.PRESS, 1.8, 0.3, 0.7)
	actor.pose(Cat3D.Mood.STARTLED, 1.9, 0.1, 0.1)
	assert(actor.tail_pose.z < 0.01)
	actor.free()
	pass


static func compact_detail_test() -> void:
	var bubble := Cat3D.Bubble.new()
	bubble.size = Vector2(208, 160)
	bubble.present(Cat3D.Mood.WAIT, "Read", 1)
	assert(is_zero_approx(bubble.detail_weight) and bubble.tool == "Read")
	bubble.size = Vector2(608, 473)
	bubble.present(Cat3D.Mood.WAIT, "Read", 2)
	assert(bubble.detail_weight > 0.99)
	bubble.free()
	pass


static func wrist_contact_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.pose(Cat3D.Mood.CELEBRATE, 1.1, 1.1, 1.1)
	assert(absf(actor.wrists[1].rotation.z) > 0.1)
	actor.pose(Cat3D.Mood.PRESS, 1.14, 0.4, 0.04)
	assert(actor.enter_press > 0.45 and actor.paw_contacts.w > 0.9)
	assert(is_equal_approx(actor.keys[8].position.y, 0.49))
	actor.free()
	pass


static func tool_pose_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.update_monitor(Cat3D.Mood.WAIT, "Read", 0.1)
	actor.pose(Cat3D.Mood.WAIT, 0.1, 0.1, 0.1)
	var left := actor.gaze.x
	actor.pose(Cat3D.Mood.WAIT, 0.65, 0.65, 0.55)
	assert(actor.gaze.x > left + 0.2)
	actor.pose(Cat3D.Mood.WAIT, 36, 36, 1)
	assert(actor.groom > 0.95)
	actor.update_monitor(Cat3D.Mood.WAIT, "Write", 0.1)
	actor.pose(Cat3D.Mood.WAIT, 37, 37, 1)
	assert(actor.groom < 0.01)
	actor.pose(Cat3D.Mood.THINK, 43, 6, 1)
	assert(actor.cradle > 0.9)
	actor.pose(Cat3D.Mood.THINK, 48, 11, 1)
	assert(actor.thought_style == 3 and actor.cradle < 0.01)
	actor.free()
	pass


static func ending_history_test() -> void:
	var cat := Cat3D.new()
	cat.actor = Cat3D.Actor.new()
	cat.effects = Cat3D.Effects.new()
	cat.add_child(cat.actor)
	cat.add_child(cat.effects)
	cat.on_agent_start(1)
	cat.on_tool_execution_start(1, "a", "Bash", {})
	cat.on_tool_execution_end(1, "a", "Bash", AgentToolResult.error("failed"))
	cat.on_agent_end(1, "")
	assert(cat.actor.ending == Cat3D.Actor.Ending.RELIEF and cat.effects.quiet_finish)
	cat.on_agent_start(2)
	cat.on_agent_end(2, "")
	assert(cat.actor.ending == Cat3D.Actor.Ending.QUICK)
	cat.on_agent_start(3)
	cat.advance(16)
	cat.on_agent_end(3, "")
	assert(cat.actor.ending == Cat3D.Actor.Ending.LONG and not cat.effects.quiet_finish)
	cat.free()
	pass


static func arm_reach_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	for i in 2:
		actor.place_wrist(i, Vector3(0.04, -1.2, 0.12))
		var wrist := actor.wrists[i].position
		var elbow: Vector3 = actor.arm_paints[i].get_shader_parameter("elbow")
		assert(wrist.length() < 0.644)
		assert(is_equal_approx(elbow.length(), 0.322))
		assert(is_equal_approx(wrist.distance_to(elbow), 0.322))
		assert((actor.arm_paints[i].next_pass as ShaderMaterial).get_shader_parameter("wrist") == wrist)
	assert(actor.arm_paints[0] != actor.arm_paints[1])
	actor.free()
	pass


static func idle_mouse_interruption_test() -> void:
	for seed_value in range(12):
		check_mouse_interruption(seed_value)
	pass


static func check_mouse_interruption(seed_value: int) -> void:
	var actor := Cat3D.Actor.new()
	actor.random.seed = seed_value
	actor._ready()
	const STEP := 1.0 / 60.0
	for i in 90:
		actor.pose(Cat3D.Mood.REST, i * STEP, 25.35 + i * STEP, STEP)
	assert(actor.mouse_reach == 1.0 and actor.mouse.position.x > 1.69)
	assert(actor.gaze.x > 0.5 and actor.gaze.y < -0.5 and is_zero_approx(actor.click))
	var last := actor.body.transform * actor.paws[1].transform * actor.wrists[1].transform * Vector3(0, -0.15, 0)
	for i in 36:
		actor.update_monitor(Cat3D.Mood.TYPE, "", STEP)
		actor.pose(Cat3D.Mood.TYPE, (90 + i) * STEP, i * STEP, STEP)
		var pad := actor.body.transform * actor.paws[1].transform * actor.wrists[1].transform * Vector3(0, -0.15, 0)
		assert(pad.distance_to(last) < 0.16)
		last = pad
	assert(actor.mouse_reach == 0.0 and actor.play_mouse < 0.01)
	actor.free()
	pass


static func landing_follow_through_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	const STEP := 1.0 / 60.0
	for style in [Cat3D.Actor.Ending.NORMAL, Cat3D.Actor.Ending.QUICK]:
		actor.ending = style
		var peak := 0.0
		var rebound := 0.0
		for i in 100:
			actor.pose(Cat3D.Mood.CELEBRATE, i * STEP, i * STEP, STEP)
			peak = maxf(peak, actor.recoil)
			rebound = minf(rebound, actor.recoil)
			assert(actor.chest.get_shader_parameter("squash") == (actor.chest.next_pass as ShaderMaterial).get_shader_parameter("squash"))
		if style == Cat3D.Actor.Ending.NORMAL:
			assert(peak > 0.67 and rebound < -0.29)
		else:
			assert(peak < 0.01 and rebound > -0.01)
		assert(absf(actor.recoil) < 0.001)
	actor.free()
	pass


static func mouse_read_and_release_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	const STEP := 1.0 / 60.0
	var peak := 0.0
	var previous := Vector3.ZERO
	for frame in 152:
		var reading := frame < 120
		actor.update_monitor(Cat3D.Mood.WAIT, "Read" if reading else "Edit", STEP)
		actor.pose(Cat3D.Mood.WAIT, frame * STEP, (frame if reading else frame - 120) * STEP, STEP)
		var pad := actor.body.transform * actor.paws[1].transform * actor.wrists[1].transform * Vector3(0, -0.15, 0)
		if frame < 24:
			assert(is_zero_approx(actor.mouse_reach))
		if frame >= 60 and reading:
			var offset := pad - actor.mouse.position
			assert(absf(offset.x + 0.034) < 0.015 and absf(offset.z + 0.135) < 0.015)
			assert(absf(offset.y - 0.32 + 0.023 * actor.click) < 0.015)
			peak = maxf(peak, actor.click)
		if frame >= 120:
			assert(pad.distance_to(previous) < 0.135)
		previous = pad
	assert(peak > 0.7 and is_zero_approx(actor.mouse_reach))
	assert(actor.monitor.get_shader_parameter("pointer") == Vector4.ZERO)
	assert(actor.monitor.get_shader_parameter("editing"))
	actor.update_monitor(Cat3D.Mood.WAIT, "Write", STEP)
	assert(not actor.monitor.get_shader_parameter("editing"))
	actor.free()
	pass


static func reading_return_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.update_monitor(Cat3D.Mood.WAIT, "Read", 0.1)
	actor.pose(Cat3D.Mood.WAIT, 3.6, 3.6, 3.6)
	var previous := actor.head.position
	for i in 36:
		var age := 3.8 + i / 60.0
		actor.pose(Cat3D.Mood.WAIT, age, age, 1.0 / 60)
		assert(previous.distance_to(actor.head.position) < 0.032)
		if i < 12:
			assert(actor.frame_rate(Cat3D.Mood.WAIT, age, age) == 60.0)
		previous = actor.head.position
	assert(actor.inspect < 0.04)
	assert(Cat3D.Actor.blink_curve(-0.065) > Cat3D.Actor.blink_curve(0.065))
	actor.free()
	pass


static func burst_priority_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	cat.on_tool_execution_start(1, "a", "Read", {})
	cat.advance(0.09)
	cat.on_tool_execution_start(1, "b", "Grep", {})
	assert(cat.continuing_work(cat.mood))
	cat.on_tool_execution_end(1, "b", "Grep", AgentToolResult.error("failed"))
	assert(not cat.continuing_work(cat.mood))
	cat.on_agent_start(2)
	assert(not cat.continuing_work(Cat3D.Mood.PRESS))
	cat.free()
	pass


static func immediate_retry_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	cat.on_tool_execution_start(1, "a", "Bash", {})
	cat.advance(0.5)
	cat.on_tool_execution_end(1, "a", "", AgentToolResult.error("failed"))
	cat.advance(0.2)
	cat.on_tool_execution_start(1, "b", "Bash", {})
	assert(cat.display_mood() == Cat3D.Mood.STARTLED)
	cat.advance(0.2)
	assert(cat.display_mood() == Cat3D.Mood.WAIT)
	cat.on_tool_execution_end(1, "b", "", AgentToolResult.ok(""))
	assert(cat.display_mood() == Cat3D.Mood.NOD and cat.status_tool() == "Bash")
	cat.free()
	pass


static func shared_bubble_labels_test() -> void:
	assert(Cat3D.Bubble.LABELS[Cat3D.Mood.THINK] == "agent.visuals.status.thinking")
	assert(Cat3D.Bubble.LABELS[Cat3D.Mood.THINK] == CircuitBoard.PHASE_KEYS["REASONING"])
	assert(Cat3D.Bubble.LABELS[Cat3D.Mood.SAD] == ToolVisualDisplay.TASK_FAILED)
	assert(Cat3D.Bubble.LABELS[Cat3D.Mood.CANCEL] == ToolVisualDisplay.STOPPED)
	var original := TranslationServer.get_locale()
	for language: String in I18nHelper.LOCALE_PATHS:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		for key: String in Cat3D.Bubble.LABELS.values() + Shiba3D.Bubble.SHARED_LABELS.values():
			assert(not StringUtils.is_blank(data.data.get(key, "")), "missing %s in %s" % [key, language])
		var translation := I18n.create_translation(data)
		TranslationServer.add_translation(translation)
		TranslationServer.set_locale(data.locale)
		var cat := Cat3D.new()
		cat.on_agent_start(1)
		cat.on_tool_execution_start(1, "a", ReadTool.NAME, {})
		cat.on_tool_execution_start(1, "b", GrepTool.NAME, {})
		var detail := cat.bubble_detail(cat.status_mood(), cat.status_tool())
		cat.free()
		var bubble := Shiba3D.Bubble.new()
		bubble.cue = "parallel"
		bubble.detail = "2"
		var caption := bubble.caption()
		bubble.free()
		TranslationServer.remove_translation(translation)
		TranslationServer.set_locale(original)
		assert(detail == data.data["agent.visuals.parallel_tools"] % 2 and caption == detail)
	pass


static func parallel_identity_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	cat.on_tool_execution_start(1, "a", "Bash", {})
	cat.on_tool_execution_start(1, "b", "Bash", {})
	cat.advance(0.6)
	assert(cat.bubble_detail(cat.status_mood(), cat.status_tool()).contains("2"))
	cat.on_tool_execution_end(1, "a", "", AgentToolResult.error("failed"))
	cat.on_tool_execution_start(2, "c", "Bash", {})
	for i in [1, 2]:
		cat.on_tool_execution_end(i, "b" if i == 1 else "c", "", AgentToolResult.ok(""))
		assert(cat.status_mood() == Cat3D.Mood.STARTLED)
	cat.advance(2.0)
	cat.on_tool_execution_start(1, "d", "Read", {})
	cat.advance(65.1)
	assert(cat.bubble_detail(cat.status_mood(), cat.status_tool()) == "Read · 01:05")
	cat.free()
	pass


static func output_drive_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	cat.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	assert(is_zero_approx(cat.output_activity))
	for i in 20:
		cat.on_message_update(1, "hello", OpenAiClient.STREAM_KIND_CONTENT)
	assert(cat.output_activity == 1.0)
	cat.advance(1.0)
	assert(cat.output_activity < 0.03)
	cat.free()
	pass


static func cheek_to_enter_test() -> void:
	for fps: int in [30, 60, 120]:
		var actor := Cat3D.Actor.new()
		actor._ready()
		actor.random.seed = 42
		actor.pose(Cat3D.Mood.THINK, 6.2, 6.2, 1.0)
		var step := 1.0 / fps
		var last := actor.paws[1].transform * actor.wrists[1].transform * Vector3(0, -0.15, 0)
		var impacts := 0
		for i in fps:
			var age := (i + 1) * step
			var pressing := age < Cat3D.PRESS_SECONDS
			actor.pose(Cat3D.Mood.PRESS if pressing else Cat3D.Mood.WAIT, 6.2 + age, age if pressing else age - Cat3D.PRESS_SECONDS, step)
			var pad := actor.paws[1].transform * actor.wrists[1].transform * Vector3(0, -0.15, 0)
			assert(last.distance_to(pad) < 11.0 * step)
			last = pad
			if is_zero_approx(actor.impact_age):
				impacts += 1
		assert(impacts == 1 and is_equal_approx(actor.keys[8].position.y, 0.49))
		actor.free()
	pass


static func closing_gestures_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.ending = Cat3D.Actor.Ending.PROUD
	actor.pose(Cat3D.Mood.CELEBRATE, 1.31, 1.31, 1.31)
	assert(actor.eyes[0].visible and actor.lids[1].visible)
	actor.pose(Cat3D.Mood.CELEBRATE, 1.95, 1.95, 0.64)
	assert(actor.eyes[1].visible and is_zero_approx(actor.high_five))
	actor.free()
	pass


static func idle_contact_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	var touched := false
	for i in 180:
		var t := (i + 1) / 60.0
		actor.pose(Cat3D.Mood.REST, t, 39.9 + t, 1.0 / 60.0)
		if actor.bell_contact:
			assert(actor.bell_watch > 0.5)
			touched = true
	assert(touched and not actor.bell_contact)
	actor.pose(Cat3D.Mood.TYPE, 3.3, 0.3, 0.3)
	assert(actor.bell_watch < 0.01 and actor.tail_watch < 0.01)
	actor.free()
	pass


static func cadence_consistency_test() -> void:
	for fps: int in [30, 60, 90, 120, 144]:
		var actor := Cat3D.Actor.new()
		actor._ready()
		actor.random.seed = 42
		var step := 1.0 / fps
		var peak := 0.0
		for frame in 2 * fps:
			var t := (frame + 1) * step
			actor.stream_drive = 1.0 if t <= 1.0 else 0.0
			actor.pose(Cat3D.Mood.TYPE, t, t, step)
			peak = maxf(peak, actor.typing)
			assert(actor.head.position.is_finite() and actor.wrists[0].position.is_finite())
		assert(peak > 0.8 and actor.typing < 0.01)
		actor.free()
	pass


static func burst_display_test() -> void:
	var cat := Cat3D.new()
	cat.on_agent_start(1)
	for i in 50:
		cat.on_tool_execution_start(1, str(i), "Read", {})
		cat.advance(0.05)
		cat.on_tool_execution_end(1, str(i), "", AgentToolResult.ok(""))
		cat.advance(0.05)
		assert(cat.status_mood() == Cat3D.Mood.NOD)
		if i > 0:
			assert(cat.display_mood() == Cat3D.Mood.WAIT)
	cat.advance(0.08)
	assert(cat.display_mood() == Cat3D.Mood.NOD)
	cat.on_tool_execution_start(1, "failure", "Grep", {})
	cat.on_tool_execution_end(1, "failure", "", AgentToolResult.error("failed"))
	assert(cat.display_mood() == Cat3D.Mood.STARTLED)
	cat.free()
	pass


static func monitor_focus_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	actor.update_monitor(Cat3D.Mood.WAIT, "Read Image", 0.1)
	assert(actor.screen_mode == Cat3D.Actor.Screen.IMAGE)
	actor.update_monitor(Cat3D.Mood.WAIT, "Audio", 0.1)
	assert(actor.screen_mode == Cat3D.Actor.Screen.AUDIO)
	actor.update_monitor(Cat3D.Mood.WAIT, "Grep", 2.0)
	actor.update_monitor(Cat3D.Mood.WAIT, "Glob", 0.1)
	actor.pose(Cat3D.Mood.WAIT, 2.3, 2.3, 0.1)
	assert(is_zero_approx(actor.pointing))
	assert(actor.frame_rate(Cat3D.Mood.REST, 2.7, actor.next_blink) == 60.0)
	actor.free()
	pass


static func expressive_gestures_test() -> void:
	var actor := Cat3D.Actor.new()
	actor._ready()
	for frame in 120:
		var elapsed := (frame + 1) / 60.0
		actor.update_monitor(Cat3D.Mood.WAIT, "Grep", 1.0 / 60.0)
		actor.pose(Cat3D.Mood.WAIT, elapsed, elapsed, 1.0 / 60.0)
		if frame == 90:
			assert(is_zero_approx(actor.pointing))
	var locked := actor.search_target
	actor.update_monitor(Cat3D.Mood.WAIT, "Grep", 0.1)
	actor.pose(Cat3D.Mood.WAIT, 2.1, 2.1, 0.1)
	assert(locked.is_equal_approx(actor.search_target))
	assert(actor.pointing > 0.9)
	for i in 3:
		actor.pose(Cat3D.Mood.PRESS, 2.2 + i, 0.1, 0.1)
		actor.pose(Cat3D.Mood.STARTLED, 2.4 + i, 0.4, 0.4)
		assert((actor.cover > 0.9) == (i == 2))
	assert(is_zero_approx(actor.pointing))
	actor.pose(Cat3D.Mood.NOD, 5.0, 0.3, 0.3)
	assert(actor.failure_streak == 0 and is_zero_approx(actor.cover))
	actor.ending = Cat3D.Actor.Ending.PROUD
	actor.pose(Cat3D.Mood.CELEBRATE, 6.1, 1.1, 0.3)
	assert(actor.high_five > 0.9)
	actor.free()
	pass
