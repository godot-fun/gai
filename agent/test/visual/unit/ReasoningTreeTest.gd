extends RefCounted

const Geometry := preload("res://agent/views/visuals/reasoning_tree/ReasoningTreeGeometry.gd")


func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.REASONING_TREE)
	assert(effect is ReasoningTree)
	effect.free()
	pass


func layout_is_centered_and_fits_test() -> void:
	for bounds: Vector2 in [Vector2(360, 720), Vector2(800, 600), Vector2(1600, 1000), Vector2(3840, 2160), Vector2(5120, 1440)]:
		var area := ReasoningTree.fit_area(bounds)
		assert(area.has_area())
		assert(area.get_center().is_equal_approx(bounds * 0.5))
		assert(area.size.x <= bounds.x and area.size.y <= bounds.y)
		assert(area.size.aspect() >= 1.22 and area.size.aspect() <= Geometry.SPAN.aspect() + 0.001)
		assert(is_equal_approx(area.size.x, bounds.x) or is_equal_approx(area.size.y, bounds.y))
	pass


func geometry_has_valid_interleaved_attributes_test() -> void:
	var geometry := Geometry.new()
	geometry.grow()
	for batch: Geometry.Batch in [geometry.wood, geometry.foliage, geometry.phoenix, geometry.landscape, geometry.koi]:
		var count := batch.points.size()
		assert(count > 0)
		assert(batch.colors.size() == count)
		assert(batch.parameters.size() == count)
		assert(batch.uvs.size() == count)
		assert(not batch.indices.is_empty() and batch.indices.size() % 3 == 0)
		if batch == geometry.wood or batch == geometry.foliage:
			assert(batch.destinations.size() == count)
			for anchor in batch.destinations:
				assert(anchor.is_finite())
		for index in batch.indices:
			assert(index >= 0 and index < count)
		for i in range(count):
			assert(batch.points[i].is_finite() and batch.uvs[i].is_finite())
			var data := batch.parameters[i]
			assert(data.is_finite() and data.x >= 0.0)
			if batch == geometry.phoenix:
				assert(data.x <= Geometry.Plumage.Part.CREST and absf(data.z) == 1.0)
				assert(data.w >= 0.0 and data.w <= 1.0)
			elif batch == geometry.wood or batch == geometry.foliage:
				assert(data.z >= 0.0 and data.z <= 1.55)
				assert(data.w >= -1.0 and data.w < Geometry.BOUGH_COUNT)
		var mesh := batch.bake()
		assert(mesh.get_surface_count() == 1)
		assert(mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES)
	pass


func leaves_target_real_feathers_on_their_own_side_test() -> void:
	var geometry := ReasoningTree.grow_tree()
	var bird := geometry.phoenix
	var shafts: Dictionary[Vector4, bool] = {}
	for i in range(0, bird.vane_vertices, 2):
		var p := (bird.points[i] + bird.points[i + 1]) * 0.5
		var rig := bird.parameters[i]
		shafts[Vector4(p.x, p.y, rig.x + rig.w * 0.5, rig.y)] = true
	var leaves := geometry.foliage
	var sides: Dictionary[bool, bool] = {}
	for i in range(0, leaves.points.size(), 4):
		if roundi(leaves.colors[i].r * 255.0) != Geometry.Motif.LEAF:
			continue
		var target := leaves.destinations[i]
		assert(shafts.has(target) and (target.x < 0.0) == (leaves.points[i].x < 0.0))
		sides[target.x < 0.0] = true
		for j in range(4):
			assert(leaves.destinations[i + j] == target)
			var uv := leaves.uvs[i + j]
			assert(absf(uv.x) >= 1.0 and absf(uv.y) >= 1.0 and absf(uv.x) <= 3.0 and absf(uv.y) <= 3.0)
			assert(uv.sign() == Vector2(1 if j % 2 else -1, 1 if j >= 2 else -1))
	assert(sides.size() == 2)
	pass


func flight_trails_attach_to_real_feather_tips_test() -> void:
	var bird := Geometry.Plumage.new()
	bird.build()
	var tips: Dictionary[Vector4, bool] = {}
	for i in range(0, bird.vane_vertices, 2):
		if bird.uvs[i].y == 1.0:
			var p := (bird.points[i] + bird.points[i + 1]) * 0.5
			var rig := bird.parameters[i]
			tips[Vector4(p.x, p.y, rig.x, rig.w)] = true
	var left := false
	var right := false
	for i in range(bird.vane_vertices, bird.points.size(), 2):
		assert(roundi(bird.colors[i].r * 255.0) == Geometry.Plumage.Ink.WAKE)
		var p := bird.points[i]
		var rig := bird.parameters[i]
		assert(tips.has(Vector4(p.x, p.y, rig.x, rig.w)))
		assert(bird.points[i + 1] == p and bird.parameters[i + 1] == rig)
		left = left or p.x < 0.0
		right = right or p.x > 0.0
	assert(left and right)
	pass


func every_branch_has_a_matching_pendant_and_drop_test() -> void:
	var geometry := Geometry.new()
	geometry.grow()
	assert(geometry.flowers.size() == Geometry.BOUGH_COUNT)
	var buds := {}
	var drops := {}
	var impacts := {}
	for i in range(0, geometry.foliage.points.size(), 4):
		var data := geometry.foliage.parameters[i]
		var kind := roundi(geometry.foliage.colors[i].r * 255.0)
		if kind == Geometry.Motif.GEM:
			buds[int(data.w)] = geometry.foliage.points[i]
		if kind == Geometry.Motif.DROP:
			drops[int(data.w)] = geometry.foliage.points[i]
		if kind == Geometry.Motif.SPLASH:
			var x := 0.0 if data.w < 0.0 else geometry.flowers[int(data.w)].x
			assert(geometry.foliage.points[i] == Vector2(x, 0.0))
			impacts[int(data.w)] = true
	assert(impacts.size() == Geometry.BOUGH_COUNT + 1 and impacts.has(-1))
	assert(buds.size() == Geometry.BOUGH_COUNT and drops.size() == Geometry.BOUGH_COUNT)
	for i in range(geometry.flowers.size()):
		var tip := geometry.flowers[i]
		assert(buds[i] == tip and drops[i] == tip)
		assert(tip.y < 0.0 and Rect2(Vector2.ZERO, Geometry.SPAN).has_point(tip + Geometry.ROOT))
		assert((tip.x < 0) == (i % 2 == 0))
		for j in range(i):
			assert(tip.distance_to(geometry.flowers[j]) > 64.0)
	pass


func growth_begins_at_impact_independent_of_frame_rate_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree._process(ReasoningTree.LANDING_TIME - 0.02)
	assert(tree.growth == 0.0 and tree.branch_time == 0.0)
	tree._process(0.12)
	assert(is_equal_approx(tree.growth, 0.1 * ReasoningTree.INTRO_SPEED))
	var early := tree.growth
	tree.on_agent_start(2)
	tree._process(ReasoningTree.LANDING_TIME + 0.1)
	assert(is_equal_approx(tree.growth, early))
	tree.free()
	pass


func year_follows_elapsed_time_and_freezes_for_the_flight_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree._process(ReasoningTree.LANDING_TIME)
	assert(tree.year_phase == 0.0)
	tree._process(2.41 * ReasoningTree.SEASON_SECONDS)
	assert(is_equal_approx(tree.year_phase, 2.41) and tree.turn_index == 0)
	tree.on_turn_start(1)
	tree._process(1.72 * ReasoningTree.SEASON_SECONDS)
	assert(is_equal_approx(tree.year_phase, 0.13) and tree.turn_index == 1)
	tree.on_agent_end(1, "")
	tree._process(ReasoningTree.BLOOM_SECONDS)
	assert(is_equal_approx(tree.year_phase, 0.13))
	tree.on_agent_start(2)
	assert(tree.year_phase == 0.0)
	tree.free()
	pass


func winter_ridges_and_summer_flowers_follow_the_branches_test() -> void:
	var geometry := ReasoningTree.grow_tree()
	var ridges := {}
	for i in range(0, geometry.wood.points.size(), 2):
		if roundi(geometry.wood.colors[i].r * 255.0) != Geometry.Stroke.SNOW:
			continue
		var ridge := geometry.wood.parameters[i]
		var top := geometry.wood.destinations[i].y
		assert(geometry.wood.points[i].y < top and geometry.wood.points[i + 1].y > top)
		if ridge.x > 0.0:
			ridges[int(ridge.w)] = true
	assert(ridges.size() == Geometry.BOUGH_COUNT)
	var sprays := 0
	for i in range(0, geometry.foliage.points.size(), 4):
		if roundi(geometry.foliage.colors[i].r * 255.0) == Geometry.Motif.WISTERIA:
			sprays += 1
			assert(absf(geometry.foliage.parameters[i].y) <= 1.0)
			for tip in geometry.flowers:
				assert(geometry.foliage.points[i].distance_to(tip) > 38.0)
	assert(sprays > 0)
	pass


func fast_tool_leap_starts_at_the_first_impact_test() -> void:
	var tree := ReasoningTree.new()
	tree.flowers = ReasoningTree.grow_tree().flowers
	var delay := ReasoningTree.LANDING_TIME + ReasoningTree.TOOL_GROWTH / ReasoningTree.INTRO_SPEED
	var hit := delay + ReasoningTree.MIN_TOOL_TIME + ReasoningTree.DROP_TIME
	for i in range(Geometry.BOUGH_COUNT):
		tree.on_agent_start(1)
		for j in range(i + 1):
			tree.on_tool_execution_start(1, str(j), "read", {})
		tree.on_tool_execution_end(1, str(i), "read", AgentToolResult.ok("ok"))
		tree._process(hit - 0.02)
		assert(tree.leap == Vector4.ZERO)
		tree._process(0.09)
		assert(is_equal_approx(tree.leap.x, hit))
		assert(tree.leap.y == tree.flowers[i].x and tree.leap.w == 1.0)
		assert(signf(tree.leap.z) == signf(tree.leap.y))
		assert(absf(tree.leap.z) > 70.0 and absf(tree.leap.z) < Geometry.SPAN.x * 0.46)
	tree.free()
	pass


func a_burst_has_one_leap_and_no_delayed_replays_test() -> void:
	var tree := ReasoningTree.new()
	tree.flowers = PackedVector2Array([Vector2(-550, -162), Vector2(480, -154), Vector2(-229, -270)])
	tree.on_agent_start(1)
	tree._process(2.0)
	for i in range(2):
		tree.on_tool_execution_start(1, str(i), "read", {})
		tree.on_tool_execution_end(1, str(i), "read", AgentToolResult.ok("ok"))
		tree._process(0.12)
	tree._process(1.0)
	var first := tree.leap
	assert(first.y == tree.flowers[0].x and first.w == 1.0)
	tree._process(ReasoningTree.LEAP_INTERVAL + 1.0)
	assert(tree.leap == first)
	tree.on_tool_execution_start(2, "2", "read", {})
	tree.on_tool_execution_end(2, "2", "read", AgentToolResult.ok("ok"))
	tree._process(1.5)
	assert(tree.leap.w == -1.0 and tree.leap.y == tree.flowers[2].x)
	tree.on_session_detached(1)
	assert(tree.koi_session == 2 and tree.leap.w == -1.0)
	tree.on_session_detached(2)
	assert(tree.leap == Vector4.ZERO)
	tree.free()
	pass


func failed_or_closing_calls_do_not_launch_fish_test() -> void:
	var tree := ReasoningTree.new()
	tree.flowers = PackedVector2Array([Vector2(-558, -168)])
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "a", "read", {})
	tree.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	tree._process(4.0)
	assert(tree.leap == Vector4.ZERO)
	tree.on_agent_start(2)
	tree.on_tool_execution_start(2, "b", "read", {})
	tree.on_tool_execution_end(2, "b", "read", AgentToolResult.ok("ok"))
	tree.on_agent_end(2, "")
	tree._process(4.0)
	assert(tree.leap == Vector4.ZERO)
	tree.free()
	pass


func first_turn_unfurls_without_tools_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_turn_start(1)
	tree._process(0.45)
	var early := tree.growth
	assert(early > 0.0 and early < 1.0)
	tree._process(2.0)
	assert(tree.growth > 1.0 and tree.branches.is_empty())
	assert(is_equal_approx(tree.season, sqrt(1.0 / AgentSetting.get_max_turns())))
	tree.free()
	pass


func configured_turn_progress_is_monotone_and_bounded_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	var limit := AgentSetting.get_max_turns()
	for index in range(limit + 2):
		var previous := tree.target_season
		tree.on_turn_start(1)
		assert(tree.target_season >= previous and tree.target_season <= 1.0)
		if index + 1 < limit:
			assert(tree.target_season < 1.0)
	assert(tree.target_season == 1.0)
	tree._process(3.0)
	assert(tree.season == 1.0)
	tree.free()
	pass


func streams_change_energy_without_advancing_turns_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_turn_start(1)
	tree._process(2.0)
	var target := tree.target_season
	var growth := tree.growth
	tree.on_message_update(1, "", OpenAiClient.STREAM_KIND_REASONING)
	assert(tree.reasoning == 0.0)
	for i in range(100):
		tree.on_message_update(1, "chunk", OpenAiClient.STREAM_KIND_REASONING)
	assert(tree.reasoning == 1.0 and tree.content == 0.0)
	tree.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(tree.content > 0.0)
	tree.on_message_complete(1, null)
	assert(tree.content == 1.0)
	assert(tree.turn_index == 1 and tree.target_season == target and tree.growth == growth)
	tree._process(2.0)
	assert(tree.reasoning == 0.0 and tree.content == 0.0)
	tree.free()
	pass


func public_tool_name_does_not_expose_arguments_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "private-id", "read_file", {"path": "secret"})
	var branch := tree.branches[0]
	assert(branch.state == ReasoningTree.BranchState.RUNNING)
	assert(branch.label == "Read File")
	tree.on_tool_execution_end(1, "private-id", "read_file", AgentToolResult.ok("secret result"))
	assert(branch.label == "Read File" and branch.state == ReasoningTree.BranchState.SUCCESS)
	assert(ReasoningTree.tool_label(WebSearchTool.NAME) == "Web Search")
	assert(ReasoningTree.tool_label("mcp__" + "long_tool_name".repeat(10)).length() <= 20)
	assert(not ReasoningTree.tool_label("").is_empty())
	tree.free()
	pass


func fast_result_waits_for_the_opening_branch_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "fast", "read", {})
	tree.on_tool_execution_end(1, "fast", "read", AgentToolResult.ok("done"))
	var branch := tree.branches[0]
	assert(branch.finished_at > branch.started_at)
	assert(tree.active_tools.is_empty())
	tree._process(1.0)
	assert(tree.branch_time == 0.0 and tree.growth < ReasoningTree.TOOL_GROWTH)
	tree._process(1.2)
	assert(tree.branch_time > branch.finished_at)
	tree.free()
	pass


func instant_run_finishes_blooming_before_fade_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "fast", "edit", {})
	tree.on_tool_execution_end(1, "fast", "edit", AgentToolResult.ok("done"))
	tree.on_agent_end(1, "")
	tree._process(tree.settle)
	assert(is_equal_approx(tree.branch_time, tree.branches[0].finished_at))
	assert(is_equal_approx(tree.finish, tree.settle))
	for i in range(floori(ReasoningTree.BLOOM_SECONDS * 60)):
		tree._process(1.0 / 60.0)
	assert(tree.branch_time > tree.branches[0].finished_at + 0.34)
	assert(tree.finish > 0.0)
	tree.free()
	pass


func gust_tracks_motion_then_decays_without_an_entry_jump_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1600, 1000)
	tree.on_agent_start(1)
	tree.update_gust(Geometry.ROOT, 0.02)
	assert(tree.pointer == Vector2.ZERO and tree.gust == Vector2.ZERO)
	tree.update_gust(Geometry.ROOT + Vector2(130, 0), 0.02)
	assert(tree.gust.x > 0.0 and tree.gust.length() <= 1.0)
	tree.update_gust(Geometry.ROOT + Vector2(130, 0), 1.1)
	assert(tree.gust.length() < 0.001)
	tree.update_gust(Vector2(-1.0, -1.0), 0.02)
	assert(not tree.pointer.is_finite() and tree.gust == Vector2.ZERO)
	tree.update_gust(Vector2(300.0, 400.0), 0.02)
	assert(tree.gust == Vector2.ZERO)
	tree.free()
	pass


func pond_wakes_are_rate_limited_and_survive_pointer_exit_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Geometry.SPAN
	tree.on_agent_start(1)
	tree._process(3.0)
	tree.update_gust(Geometry.ROOT, 0.02)
	assert(tree.next_wake == 0)
	tree.update_gust(Geometry.ROOT + Vector2(80, 40), 0.02)
	var first := tree.wakes[0]
	assert(tree.next_wake == 1 and first.w > 0.0)
	assert(Vector2(first.x, first.y).is_equal_approx(Vector2(80, 40)))
	tree.update_gust(Geometry.ROOT + Vector2(160, 80), 0.02)
	assert(tree.next_wake == 1)
	tree.update_gust(Vector2(-1, -1), 0.02)
	assert(tree.wakes[0] == first)
	tree.update_gust(Vector2(1480, 200), 1.0)
	assert(tree.gaze.x > 0.0 and tree.gaze.y < 0.0)
	tree.update_gust(Vector2(-1, -1), 3.0)
	assert(tree.gaze.length() < 0.001)
	tree.update_gust(Geometry.ROOT, 0.02)
	for i in range(ReasoningTree.MAX_WAKES):
		tree._process(0.20)
		tree.update_gust(Geometry.ROOT + Vector2(60 if i % 2 else -60, 34), 0.02)
	assert(tree.next_wake == 1 and tree.wakes[0].z > first.z)
	tree.on_agent_start(2)
	assert(tree.wakes.count(Vector4.ZERO) == ReasoningTree.MAX_WAKES)
	assert(tree.next_wake == 0 and tree.gaze == Vector2.ZERO)
	tree.free()
	pass


func duplicate_start_and_late_results_are_idempotent_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "tool", "grep", {})
	tree.on_tool_execution_start(1, "tool", "edit", {})
	assert(tree.branches.size() == 1 and tree.branches[0].label == "Grep")
	tree.on_tool_execution_end(1, "unknown", "grep", AgentToolResult.ok("done"))
	assert(tree.branches[0].state == ReasoningTree.BranchState.RUNNING)
	tree.on_tool_execution_end(1, "tool", "grep", AgentToolResult.error("failed"))
	tree.on_tool_execution_end(1, "tool", "grep", AgentToolResult.ok("late"))
	assert(tree.branches[0].state == ReasoningTree.BranchState.FAILED)
	assert(tree.active_tools.is_empty())
	tree.free()
	pass


func concurrent_sessions_with_the_same_call_id_are_independent_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(11)
	tree.on_tool_execution_start(11, "shared", "read", {})
	tree.on_tool_execution_start(12, "shared", "write", {})
	tree.on_tool_execution_end(12, "shared", "write", AgentToolResult.error("denied"))
	assert(tree.branches[0].state == ReasoningTree.BranchState.RUNNING)
	assert(tree.branches[1].state == ReasoningTree.BranchState.FAILED)
	tree.on_tool_execution_end(11, "shared", "read", AgentToolResult.ok("done"))
	assert(tree.branches[0].state == ReasoningTree.BranchState.SUCCESS)
	assert(tree.active_tools.is_empty())
	tree.free()
	pass


func detaching_a_session_only_removes_its_own_tips_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "a", "read", {})
	tree.on_tool_execution_start(2, "b", "edit", {})
	tree.on_tool_execution_start(1, "b", "glob", {})
	tree.on_session_detached(1)
	assert(tree.active_tools.size() == 1 and tree.branches[0] == null and tree.branches[2] == null)
	tree.on_tool_execution_end(1, "b", "glob", AgentToolResult.error("late"))
	tree.on_tool_execution_end(2, "b", "edit", AgentToolResult.ok("done"))
	assert(tree.branches[1].state == ReasoningTree.BranchState.SUCCESS)
	tree.on_tool_execution_start(2, "new", "read", {})
	assert(tree.branches.size() == 3 and tree.branches[0].session_id == 2 and tree.next_mark == 0)
	tree.free()
	pass


func sequential_calls_reuse_tips_but_preserve_a_running_tool_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_tool_execution_start(1, "slow", "bash", {})
	var running := tree.branches[0]
	for index in range(160):
		tree.on_tool_execution_start(2, str(index), "grep", {})
		tree.on_tool_execution_end(2, str(index), "grep", AgentToolResult.ok("done"))
	assert(tree.branches.size() == Geometry.BOUGH_COUNT)
	assert(tree.active_tools.size() == 1 and tree.branches[0] == running)
	assert(tree.moon_marks.size() == ReasoningTree.MOON_MARKS and tree.moon_marks.count(0.0) == 0)
	assert(tree.next_mark == (161 - Geometry.BOUGH_COUNT) % ReasoningTree.MOON_MARKS)
	tree.on_tool_execution_end(1, "slow", "bash", AgentToolResult.ok("done"))
	assert(running.state == ReasoningTree.BranchState.SUCCESS)
	tree.free()
	pass


func concurrent_calls_beyond_visible_tips_still_match_results_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	var count := Geometry.BOUGH_COUNT + 5
	for index in range(count):
		tree.on_tool_execution_start(1, str(index), "read", {})
	assert(tree.active_tools.size() == count)
	assert(tree.branches.size() == Geometry.BOUGH_COUNT)
	var last := tree.active_tools[ReasoningTree.tool_key(1, str(count - 1))]
	for index in range(count):
		tree.on_tool_execution_end(1, str(index), "read", AgentToolResult.ok("done"))
	assert(tree.active_tools.is_empty())
	assert(last in tree.branches and last.state == ReasoningTree.BranchState.SUCCESS)
	tree.free()
	pass


func retired_pendants_leave_session_scoped_marks_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree._process(2.0)
	for i in range(Geometry.BOUGH_COUNT + 2):
		var session := 1 if i == 0 else 2
		tree.on_tool_execution_start(session, str(i), "read", {})
		var result := AgentToolResult.error("failed") if i == 0 else AgentToolResult.ok("done")
		tree.on_tool_execution_end(session, str(i), "read", result)
		tree._process(2.0)
	assert(tree.next_mark == 2)
	assert(tree.moon_marks[0] < 0.0 and tree.moon_marks[1] > 0.0)
	assert(tree.flights[0] == Vector2(tree.moon_marks[0], 0))
	assert(tree.flights[1] == Vector2(tree.moon_marks[1], 1))
	tree.on_session_detached(1)
	assert(tree.moon_marks[0] == 0.0 and tree.flights[0] == Vector2.ZERO)
	assert(tree.moon_marks[1] > 0.0 and tree.flights[1] != Vector2.ZERO)
	tree.on_agent_start(3)
	assert(tree.next_mark == 0 and tree.moon_marks.count(0.0) == ReasoningTree.MOON_MARKS)
	assert(tree.flights.count(Vector2.ZERO) == Geometry.BOUGH_COUNT)
	tree.free()
	pass


func overflow_result_reaches_the_moon_when_all_tips_are_running_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	for i in range(Geometry.BOUGH_COUNT + 1):
		tree.on_tool_execution_start(1, str(i), "read", {})
	tree.on_tool_execution_end(1, str(Geometry.BOUGH_COUNT), "read", AgentToolResult.error("failed"))
	assert(tree.active_tools.size() == Geometry.BOUGH_COUNT)
	for branch in tree.branches:
		assert(branch.state == ReasoningTree.BranchState.RUNNING)
	assert(tree.next_mark == 1 and tree.moon_marks[0] < 0.0)
	assert(tree.flights.count(Vector2.ZERO) == Geometry.BOUGH_COUNT)
	tree.free()
	pass


func waiting_tools_take_vacated_tips_after_bloom_or_detach_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree._process(2.0)
	for index in range(Geometry.BOUGH_COUNT):
		tree.on_tool_execution_start(index + 1, str(index), "read", {})
	tree.on_tool_execution_start(101, "a", "edit", {})
	tree.on_tool_execution_start(102, "b", "write", {})
	var first := tree.active_tools[ReasoningTree.tool_key(101, "a")]
	var second := tree.active_tools[ReasoningTree.tool_key(102, "b")]
	assert(first not in tree.branches and second not in tree.branches)
	tree.on_session_detached(1)
	tree._process(0.1)
	assert(tree.branches[0] == first and first.started_at == tree.branch_time)
	tree.on_tool_execution_end(2, "1", "read", AgentToolResult.ok("done"))
	tree._process(1.0)
	assert(tree.branches[1].state == ReasoningTree.BranchState.SUCCESS)
	tree._process(1.1)
	assert(tree.branches[1] == second and second.started_at == tree.branch_time)
	assert(tree.active_tools.size() == Geometry.BOUGH_COUNT)
	tree.free()
	pass


func restart_clears_old_state_and_ignores_a_late_result_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_turn_start(1)
	tree.on_tool_execution_start(1, "one", "read", {})
	tree._process(1.0)
	tree.on_agent_end(1, "")
	tree._process(0.5)
	assert(tree.finish > 0.0)
	tree.on_agent_start(2)
	tree.on_tool_execution_end(1, "one", "read", AgentToolResult.ok("late"))
	assert(tree.active_tools.is_empty() and tree.branches.is_empty())
	assert(tree.finish < 0.0 and tree.visual_time == 0.0 and tree.branch_time == 0.0 and tree.growth == 0.0)
	assert(tree.turn_index == 0 and tree.season == 0.0 and tree.reasoning == 0.0)
	for state in tree.call_states:
		assert(state == Vector4.ZERO)
	tree.free()
	pass


func hidden_effect_stops_advancing_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.set_visual_visible(false, false)
	tree._process(3.0)
	assert(tree.visual_time == 0.0 and tree.growth == 0.0 and tree.year_phase == 0.0)
	tree.free()
	pass


func tool_labels_avoid_other_names_and_pendants_test() -> void:
	var tree := ReasoningTree.new()
	tree.flowers = ReasoningTree.grow_tree().flowers
	for bounds: Vector2 in [Vector2(640, 480), Vector2(1000, 800), Vector2(1920, 1080)]:
		tree.size = bounds
		tree.on_agent_start(1)
		tree._process(2.0)
		for i in range(Geometry.BOUGH_COUNT):
			tree.on_tool_execution_start(1, str(i), "mcp__very_long_service_name", {})
			tree._process(0.05)
		tree._process(0.6)
		assert(tree.labels_visible)
		var labels := tree.label_positions(Fonts.medium(), Typography.label_large)
		assert(not labels.is_empty() and labels.size() <= ReasoningTree.MAX_LABELS)
		for i: int in labels:
			assert(Rect2(Vector2.ZERO, bounds).encloses(labels[i]))
			for j: int in labels:
				assert(i == j or not labels[i].grow(2 * ControlSize.border_lg).intersects(labels[j]))
			for j in range(Geometry.BOUGH_COUNT):
				assert(not labels[i].has_point(tree.pendant_position(j)))
		for i in range(Geometry.BOUGH_COUNT):
			tree.on_tool_execution_end(1, str(i), "read", AgentToolResult.ok("done"))
		tree._process(2.5)
		assert(not tree.labels_visible and tree.label_positions(Fonts.medium(), Typography.label_large).is_empty())
	tree.free()
	pass


func closing_during_mesh_construction_releases_the_view_test() -> void:
	var scene := Engine.get_main_loop() as SceneTree
	var tree := ReasoningTree.new()
	var ref: WeakRef = weakref(tree)
	scene.root.add_child.call_deferred(tree)
	tree.queue_free.call_deferred()
	await scene.process_frame
	await scene.process_frame
	assert(ref.get_ref() == null)
	pass


func stage_handles_events_during_mesh_construction_test() -> void:
	var scene := Engine.get_main_loop() as SceneTree
	var tree := VisualControl.create_effect(VisualControl.Type.REASONING_TREE) as ReasoningTree
	scene.root.add_child.call_deferred(tree)
	await scene.process_frame
	tree.set_process(false)
	assert(tree.mouse_filter == Control.MOUSE_FILTER_IGNORE and tree.image.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(tree.stage.transparent_bg and tree.stage.disable_3d)
	assert(tree.stage.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	tree.size = Vector2(3840.0, 2160.0)
	tree.on_agent_start(1)
	tree.set_visual_visible(true, false)
	tree.on_turn_start(1)
	tree.on_tool_execution_start(1, "a", "read", {})
	tree.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	var deadline := Time.get_ticks_msec() + 5000
	while tree.flowers.is_empty() and Time.get_ticks_msec() < deadline:
		await scene.process_frame
	assert(tree.flowers.size() == Geometry.BOUGH_COUNT)
	assert(tree.stage.size.x <= 2560 and tree.stage.size.y <= 1600)
	assert(tree.image.texture == tree.stage.get_texture())
	assert(tree.phoenix.mesh != null and not tree.phoenix.visible)
	assert(tree.koi.mesh != null and not tree.koi.visible)
	tree._process(0.05)
	assert(tree.call_states[0].x == ReasoningTree.BranchState.RUNNING)
	tree._process(2.4)
	assert(tree.call_states[0].x == ReasoningTree.BranchState.FAILED)
	assert(tree.call_states[0].z > 0.0 and tree.call_states[0].w == tree.flowers[0].x)
	tree.on_tool_execution_start(1, "b", "read", {})
	tree.on_tool_execution_end(1, "b", "read", AgentToolResult.ok("ok"))
	tree._process(ReasoningTree.MIN_TOOL_TIME + ReasoningTree.DROP_TIME + 0.05)
	assert(tree.koi.visible and tree.water.get_shader_parameter("leap") == tree.leap)
	tree._process(ReasoningTree.LEAP_TIME * 2.0)
	assert(not tree.koi.visible)
	tree.on_agent_end(1, "")
	tree._process(0.31)
	assert(not tree.phoenix.visible)
	tree._process(1.37)
	assert(tree.phoenix.visible and not tree.labels_visible)
	var area := tree.framed_area
	tree.size = Vector2(640.0, 480.0)
	assert(tree.framed_area == area)
	tree.on_agent_start(2)
	assert(tree.framed_area != area and tree.call_states[0] == Vector4.ZERO)
	assert(tree.leap == Vector4.ZERO and tree.water.get_shader_parameter("leap") == Vector4.ZERO)
	assert(tree.image.get_rect() == tree.framed_area and not tree.phoenix.visible)
	await tree.on_agent_end(2, "Stopped")
	tree._process(ReasoningTree.BLOOM_SECONDS)
	assert(tree.finish < 0.0 and not tree.phoenix.visible)
	tree.queue_free()
	await scene.process_frame
	pass
