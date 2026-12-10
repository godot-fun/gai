extends Node


func visual_type_is_registered_test() -> void:
	var effect := ReasoningTree.new()
	effect.free()
	pass


func branch_defaults_to_running_test() -> void:
	var branch := ReasoningTree.make_branch("call-1", "read_file", 0, 2.8)
	assert(branch["state"] == ReasoningTree.BranchState.RUNNING)
	assert(is_equal_approx(float(branch["anchor"]), 2.8))
	assert(branch["direction"] == -1.0)
	assert(branch["label"] == "Read File")
	assert(int(branch["leaf_count"]) >= 1 and int(branch["leaf_count"]) <= 3)
	pass


func branches_alternate_direction_test() -> void:
	var left := ReasoningTree.make_branch("a", "read", 0, 1.0)
	var right := ReasoningTree.make_branch("b", "write", 1, 1.0)
	assert(left["direction"] == -1.0)
	assert(right["direction"] == 1.0)
	assert(left["angle"] != right["angle"])
	pass


func visible_branch_angles_are_unique_test() -> void:
	var angles: Dictionary[float, bool] = {}
	for index in range(ReasoningTree.MAX_BRANCHES):
		var angle := ReasoningTree.branch_angle(index + 20)
		assert(not angles.has(angle))
		angles[angle] = true
	pass


func later_branch_tips_are_always_higher_test() -> void:
	const BRANCH_LENGTH := 180.0
	const COMPLETION_LENGTH := 64.0
	const SEGMENT_HEIGHT := 96.0
	var previous_parent_y := INF
	var previous_completed_y := INF
	for index in range(ReasoningTree.MAX_BRANCHES * 2):
		var turn_growth := ReasoningTree.trunk_growth_for_turn(mini(index / 3 + 1, AgentSetting.DEFAULT_MAX_TURNS))
		var branch := ReasoningTree.make_branch("call-%d" % index, "tool", index, turn_growth)
		var anchor_y := -ReasoningTree.branch_anchor_segment(branch) * SEGMENT_HEIGHT
		var parent_y := anchor_y + Vector2.from_angle(float(branch["angle"])).y * BRANCH_LENGTH
		var completed_y := parent_y + Vector2.from_angle(float(branch["completion_angle"])).y * COMPLETION_LENGTH
		assert(parent_y < previous_parent_y)
		assert(completed_y < previous_completed_y)
		previous_parent_y = parent_y
		previous_completed_y = completed_y
	pass


func branch_elevation_starts_shallow_and_opens_slowly_test() -> void:
	assert(ReasoningTree.branch_elevation_degrees(0) <= 12.0)
	assert(ReasoningTree.branch_elevation_degrees(12) < 40.0)
	assert(ReasoningTree.branch_elevation_degrees(24) < 52.0)
	assert(ReasoningTree.branch_elevation_degrees(36) < 58.0)
	pass


func upper_branches_are_longer_than_lower_branches_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1920.0, 1080.0)
	var segment_height := tree.get_segment_height()
	var lower_length := tree.get_branch_length(segment_height, ReasoningTree.ANCHOR_MIN)
	var upper_length := tree.get_branch_length(segment_height, ReasoningTree.ANCHOR_MAX)
	assert(lower_length < upper_length)
	assert(is_equal_approx(upper_length, minf(tree.size.x * ReasoningTree.MAX_BRANCH_WIDTH_RATIO,
		maxf(ReasoningTree.MIN_BRANCH_LENGTH, segment_height * ReasoningTree.BRANCH_LENGTH_PER_SEGMENT))))
	tree.free()
	pass


func curved_branch_preserves_endpoints_and_bows_upward_test() -> void:
	var from := Vector2(100.0, 300.0)
	var to := Vector2(300.0, 180.0)
	var control := ReasoningTree.branch_curve_control(from, to, 200.0)
	var points := ReasoningTree.quadratic_curve_points(from, control, to, 1.0)
	assert(points[0].is_equal_approx(from))
	assert(points[-1].is_equal_approx(to))
	assert(control.y < from.lerp(to, 0.5).y)
	pass


func running_pulse_is_subtle_and_changes_over_time_test() -> void:
	var first := ReasoningTree.running_pulse(0.0, 0.0)
	var second := ReasoningTree.running_pulse(0.25, 0.0)
	assert(first >= 0.84 and first <= 1.0)
	assert(second >= 0.84 and second <= 1.0)
	assert(not is_equal_approx(first, second))
	pass


func growing_tree_does_not_move_pulse_backward_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1920.0, 1080.0)
	tree.trunk_growth = 2.0
	tree.update_tree_pulses(0.1)
	var distance := tree.pulse_travel_distances[0]
	tree.trunk_growth = 6.0
	tree.update_tree_pulses(0.1)
	assert(tree.pulse_travel_distances[0] > distance)
	tree.free()
	pass


func tree_emits_overlapping_pulses_every_two_seconds_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1920.0, 1080.0)
	tree.trunk_growth = 5.0
	tree.update_tree_pulses(0.1)
	assert(tree.pulse_travel_distances.size() == 1)
	tree.update_tree_pulses(ReasoningTree.TREE_PULSE_INTERVAL)
	assert(tree.pulse_travel_distances.size() == 2)
	assert(tree.pulse_travel_distances[0] > tree.pulse_travel_distances[1])
	tree.free()
	pass


func pulse_path_keeps_full_length_budget_when_lower_branches_are_short_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1920.0, 1080.0)
	tree.trunk_growth = 1.0
	var segment_height := tree.get_segment_height()
	var longest_branch := tree.get_branch_length(segment_height, ReasoningTree.ANCHOR_MAX)
	var expected_length := tree.trunk_growth * segment_height + longest_branch + ReasoningTree.get_completion_length(longest_branch)
	assert(is_equal_approx(tree.get_tree_pulse_path_length(), expected_length))
	tree.free()
	pass


func single_curve_point_matches_sampled_curve_test() -> void:
	var from := Vector2(20.0, 80.0)
	var control := Vector2(50.0, 20.0)
	var to := Vector2(100.0, 40.0)
	var points := ReasoningTree.quadratic_curve_points(from, control, to, 0.5)
	assert(points[-1].is_equal_approx(ReasoningTree.quadratic_curve_point(from, control, to, 0.5)))
	pass


func success_leaf_opens_late_and_reaches_full_size_test() -> void:
	assert(is_equal_approx(ReasoningTree.leaf_visual_growth(0.5), 0.0))
	assert(ReasoningTree.leaf_visual_growth(0.75) > 0.0)
	assert(ReasoningTree.leaf_visual_growth(0.75) < 1.0)
	assert(is_equal_approx(ReasoningTree.leaf_visual_growth(1.0), 1.0))
	pass


func leaf_polygon_has_pointed_base_and_tip_test() -> void:
	var origin := Vector2(30.0, 50.0)
	var length := 20.0
	var polygon := ReasoningTree.make_leaf_polygon(origin, 0.0, length, 8.0)
	assert(polygon[0].is_equal_approx(origin))
	assert(polygon[6].is_equal_approx(origin + Vector2(length, 0.0)))
	assert(polygon.size() == 14)
	pass


func zero_scale_leaf_can_be_skipped_without_drawing_error_test() -> void:
	var tree := ReasoningTree.new()
	tree.draw_leaf(Vector2.ZERO, 0.0, 0.0, 0.0, Color.WHITE, 1.0)
	tree.free()
	pass


func paired_leaves_have_a_wide_v_shaped_gap_test() -> void:
	var left := ReasoningTree.leaf_fan_angle(0, 2)
	var right := ReasoningTree.leaf_fan_angle(1, 2)
	assert(right - left > 1.2)
	assert(right - left < PI)
	pass


func one_to_three_leaf_clusters_are_evenly_fanned_test() -> void:
	assert(is_equal_approx(ReasoningTree.leaf_fan_angle(0, 1), 0.0))
	for leaf_count in range(2, 4):
		var previous_angle := -INF
		for leaf_index in range(leaf_count):
			var angle := ReasoningTree.leaf_fan_angle(leaf_index, leaf_count)
			assert(angle > previous_angle)
			previous_angle = angle
	pass


func branches_are_never_discarded_test() -> void:
	var tree := ReasoningTree.new()
	for index in range(ReasoningTree.MAX_BRANCHES + 3):
		tree.on_tool_execution_start(1, "call-%d" % index, "read", {})
	assert(tree.branches.size() == ReasoningTree.MAX_BRANCHES + 3)
	assert(String(tree.branches[0]["id"]) == "call-0")
	tree.free()
	pass


func completion_branch_has_distinct_angle_and_minimum_length_test() -> void:
	for index in range(ReasoningTree.MAX_BRANCHES):
		var branch := ReasoningTree.make_branch("call-%d" % index, "tool", index, 2.0)
		assert(not is_equal_approx(float(branch["angle"]), float(branch["completion_angle"])))
	pass


func failed_completion_droops_and_stays_full_length_test() -> void:
	var branch := ReasoningTree.make_branch("failed", "read", 3, 2.0)
	var vector := ReasoningTree.get_completion_vector(branch, ReasoningTree.BranchState.FAILED, 80.0)
	assert(vector.y > 0.0)
	assert(is_equal_approx(vector.length(), 80.0))
	pass


func branch_anchor_matches_growth_origin_test() -> void:
	var branch := ReasoningTree.make_branch("call", "tool", 3, 2.4)
	assert(is_equal_approx(ReasoningTree.branch_anchor_segment(branch), 2.4))
	pass


func branch_waits_until_trunk_reaches_anchor_test() -> void:
	var branch := ReasoningTree.make_branch("waiting", "read", 1, 3.0)
	var anchor := ReasoningTree.branch_anchor_segment(branch)
	assert(not ReasoningTree.can_branch_grow(anchor - 0.01, branch))
	assert(ReasoningTree.can_branch_grow(anchor, branch))
	assert(ReasoningTree.can_branch_grow(anchor + 0.01, branch))
	pass


func live_branch_starts_at_current_trunk_tip_test() -> void:
	var tree := ReasoningTree.new()
	tree.trunk_growth = 2.4
	tree.target_trunk_growth = 5.8
	tree.on_tool_execution_start(1, "live", "read", {})
	assert(tree.branches.size() == 1)
	assert(is_equal_approx(ReasoningTree.branch_anchor_segment(tree.branches[0]), tree.trunk_growth))
	tree.free()
	pass


func first_turn_tool_completion_reaches_branch_anchor_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_turn_start(1)
	tree.on_tool_execution_start(1, "first-turn", "read", {})
	var anchor := ReasoningTree.branch_anchor_segment(tree.branches[0])
	assert(tree.target_trunk_growth >= anchor)
	for _frame in range(6):
		tree._process(0.1)
	assert(float(tree.branches[0]["growth"]) > 0.0)
	tree.on_tool_execution_end(1, "first-turn", "read", AgentToolResult.ok("done"))
	assert(tree.branches[0]["state"] == ReasoningTree.BranchState.SUCCESS)
	assert(tree.branches[0]["label"] == ToolVisualDisplay.title_name("read", I18n.t("agent.visuals.tool")))
	assert(tree.target_trunk_growth >= anchor)
	for _frame in range(12):
		tree._process(0.1)
	assert(is_equal_approx(float(tree.branches[0]["growth"]), 1.0))
	assert(float(tree.branches[0]["completion_growth"]) > 0.72)
	assert(ReasoningTree.leaf_visual_growth(float(tree.branches[0]["completion_growth"])) > 0.0)
	tree.free()
	pass


func trunk_progress_never_moves_backward_after_tool_event_test() -> void:
	var tree := ReasoningTree.new()
	tree.trunk_growth = 2.0
	tree.target_trunk_growth = 4.0
	tree._process(0.5)
	var peak_growth := tree.trunk_growth
	tree.target_trunk_growth = 1.0
	tree._process(0.5)
	assert(tree.target_trunk_growth >= peak_growth)
	assert(tree.trunk_growth >= peak_growth)
	tree.free()
	pass


func fractional_branch_anchor_lies_on_drawn_trunk_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1920.0, 1080.0)
	var base := Vector2(960.0, 1048.0)
	var segment_height := 96.0
	var fractional_segment := 2.4
	var anchor := tree.trunk_point(base, segment_height, fractional_segment)
	var segment_start := tree.trunk_point(base, segment_height, 2.0)
	var segment_end := tree.trunk_point(base, segment_height, 3.0)
	assert(anchor.is_equal_approx(segment_start.lerp(segment_end, 0.4)))
	tree.free()
	pass


func branch_anchor_stays_on_visible_trunk_test() -> void:
	assert(is_equal_approx(float(ReasoningTree.make_branch("low", "read", 0, -2.0)["anchor"]), ReasoningTree.ANCHOR_MIN))
	assert(is_equal_approx(float(ReasoningTree.make_branch("high", "read", 0, 99.0)["anchor"]), ReasoningTree.ANCHOR_MAX))
	pass


func public_tool_name_does_not_expose_arguments_test() -> void:
	assert(ToolVisualDisplay.title_name(WebSearchTool.NAME, "工具") == "Web Search")
	assert(ToolVisualDisplay.title_name("", "工具") == "工具")
	pass


func tall_viewport_uses_nearly_full_height_test() -> void:
	var tree := ReasoningTree.new()
	tree.size = Vector2(1920.0, 1080.0)
	var radius := tree.get_crown_radius()
	var base_y := tree.size.y - Margin.ma_8
	var crown_center_y := Margin.ma_8 + radius
	var segment_height := (base_y - crown_center_y) / float(ReasoningTree.MAX_TRUNK_SEGMENTS)
	assert(segment_height > 90.0)
	assert(is_equal_approx(base_y - segment_height * ReasoningTree.MAX_TRUNK_SEGMENTS, crown_center_y))
	tree.free()
	pass


func crown_stays_anchored_to_current_trunk_tip_test() -> void:
	var tree := ReasoningTree.new()
	tree.trunk_growth = 0.12
	assert(is_equal_approx(tree.crown_anchor_segment(), tree.trunk_growth))
	tree.trunk_growth = float(ReasoningTree.MAX_TRUNK_SEGMENTS) + 1.0
	assert(is_equal_approx(tree.crown_anchor_segment(), float(ReasoningTree.MAX_TRUNK_SEGMENTS)))
	tree.free()
	pass


func reasoning_chunks_do_not_accumulate_tree_height_test() -> void:
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	tree.on_turn_start(1)
	var turn_height := tree.target_trunk_growth
	for index in range(100):
		tree.on_message_update(1, "chunk %d" % index, OpenAiClient.STREAM_KIND_REASONING)
	assert(tree.target_trunk_growth == turn_height)
	# The tree maps turns with the configured limit, not the default one.
	assert(is_equal_approx(tree.target_trunk_growth, ReasoningTree.trunk_growth_for_turn(1, AgentSetting.get_max_turns())))
	tree.free()
	pass


func turns_ease_out_across_trunk_test() -> void:
	var max_turns := AgentSetting.DEFAULT_MAX_TURNS
	assert(is_equal_approx(ReasoningTree.trunk_growth_for_turn(0), 0.0))
	assert(is_equal_approx(ReasoningTree.trunk_growth_for_turn(max_turns), float(ReasoningTree.MAX_TRUNK_SEGMENTS)))
	var midpoint := ReasoningTree.trunk_growth_for_turn(max_turns / 2)
	assert(midpoint > float(ReasoningTree.MAX_TRUNK_SEGMENTS) * 0.5)
	assert(midpoint < float(ReasoningTree.MAX_TRUNK_SEGMENTS) * 0.65)
	var early_step := ReasoningTree.trunk_growth_for_turn(2) - ReasoningTree.trunk_growth_for_turn(1)
	var late_step := ReasoningTree.trunk_growth_for_turn(max_turns) - ReasoningTree.trunk_growth_for_turn(max_turns - 1)
	assert(early_step > late_step)
	var tree := ReasoningTree.new()
	tree.on_agent_start(1)
	var previous_growth := 0.0
	for expected_turn in range(1, 5):
		tree.on_turn_start(1)
		assert(is_equal_approx(tree.target_trunk_growth, ReasoningTree.trunk_growth_for_turn(expected_turn, AgentSetting.get_max_turns())))
		assert(tree.target_trunk_growth > previous_growth)
		assert(tree.target_trunk_growth <= float(ReasoningTree.MAX_TRUNK_SEGMENTS))
		previous_growth = tree.target_trunk_growth
	tree.free()
	pass


func late_turn_branches_stay_below_tip_until_max_turns_test() -> void:
	var max_turns := AgentSetting.DEFAULT_MAX_TURNS
	var mid := ReasoningTree.trunk_growth_for_turn(max_turns / 2)
	var late := ReasoningTree.trunk_growth_for_turn(max_turns - 1)
	assert(mid < float(ReasoningTree.MAX_TRUNK_SEGMENTS) * 0.65)
	assert(late < float(ReasoningTree.MAX_TRUNK_SEGMENTS))
	assert(late > mid)
	var branch := ReasoningTree.make_branch("mid", "read", 0, mid)
	assert(is_equal_approx(float(branch["anchor"]), mid))
	pass


func completion_particle_texture_has_soft_center_test() -> void:
	var texture := ReasoningTree.make_particle_texture()
	var image := texture.get_image()
	assert(image.get_width() == 16)
	assert(image.get_pixel(8, 8).a > 0.8)
	assert(image.get_pixel(0, 0).a == 0.0)
	pass


func fluid_background_is_integrated_test() -> void:
	var tree := ReasoningTree.new()
	tree._ready()
	# The unit object is outside SceneTree, so its newly added child does not receive _ready automatically.
	tree.fluid_background._ready()
	assert(tree.fluid_background is ReasoningTreeFluidBackground)
	assert(tree.fluid_background.get_parent() == tree)
	assert(tree.fluid_background.show_behind_parent)
	assert(tree.fluid_background.z_index < 0)
	assert(tree.fluid_background.agent_chain.pass_count() == 2)
	assert(tree.fluid_background.density_chain.pass_count() == 2)
	assert(tree.fluid_background.particle_instances.multimesh.instance_count == ReasoningTreeFluidBackground.PARTICLE_COUNT)
	tree.free()
	pass


func fluid_background_gpu_capacity_test() -> void:
	var mesh := ReasoningTreeFluidBackground.build_point_mesh(ReasoningTreeFluidBackground.AGENT_SIDE)
	assert(mesh.get_surface_count() == 1)
	assert(mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_POINTS)
	pass
