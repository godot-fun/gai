extends RefCounted


static func semantic_black_hole_factory_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SEMANTIC_BLACK_HOLE)
	assert(effect is SemanticBlackHole)
	effect.free()
	pass


static func semantic_black_hole_tool_mapping_test() -> void:
	assert(ToolVisualDisplay.upper_name(WebSearchTool.NAME) == "WEB SEARCH")
	assert(ToolVisualDisplay.upper_name("") == "TOOL")
	assert(SemanticBlackHole.angle_for_tool("read") == SemanticBlackHole.angle_for_tool("read"))
	pass


static func semantic_black_hole_follower_test() -> void:
	var first := SemanticBlackHole.follow(0.0, 1.0, 0.1, 3.0)
	var second := SemanticBlackHole.follow(first, 1.0, 0.1, 3.0)
	assert(first > 0.0 and first < 1.0)
	assert(second > first and second < 1.0)
	pass


static func turn_start_deepens_whirlpool_without_reversal_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_agent_start(1)
	var gravity_before := effect.target_gravity
	var disk_before := effect.target_disk_energy
	effect.on_turn_start(1)
	assert(effect.target_gravity > gravity_before)
	assert(effect.target_disk_energy > disk_before)
	effect.on_turn_start(1)
	assert(effect.target_gravity >= 0.9)
	assert(effect.target_disk_energy >= 0.72)
	effect.free()
	pass


static func success_return_reaches_horizon_before_fading_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.success_return = 1.0
	for step in range(12):
		effect.advance_success_return(0.1)
	assert(effect.success_return_progress == 1.0)
	assert(effect.success_return == 1.0)
	effect.advance_success_return(SemanticBlackHole.SUCCESS_ABSORB_SECONDS)
	effect.advance_success_return(0.2)
	assert(effect.success_return < 1.0)
	effect.free()
	pass


static func tool_badge_follows_visual_lifecycle_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.tool_badge = PanelContainer.new()
	effect.tool_name_label = Label.new()
	effect.tool_status_label = Label.new()
	effect.on_tool_execution_start(1, "call", "web_search", {})
	assert(effect.tool_name_label.text == "WEB SEARCH")
	assert(effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.CONNECTING)
	assert(effect.target_tool_badge_alpha == 1.0)
	effect.on_tool_execution_end(1, "call", "web_search", AgentToolResult.ok("ok"))
	assert(effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.RETURNING)
	effect.success_return_progress = 1.0
	effect.success_absorb_time = SemanticBlackHole.SUCCESS_ABSORB_SECONDS
	effect.advance_success_return(0.2)
	assert(effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.COMPLETE)
	assert(effect.tool_badge_hold_seconds == SemanticBlackHole.COMPLETE_LABEL_SECONDS)
	effect.tool_badge.free()
	effect.tool_name_label.free()
	effect.tool_status_label.free()
	effect.free()
	pass


static func black_hole_ray_table_test() -> void:
	var table := SemanticBlackHole.BlackHoleField.trace_rays()
	var middle := table.get_width() >> 1
	var half_turn := SemanticBlackHole.BlackHoleField.HALF_TURN_STEPS
	assert(table.get_format() == Image.FORMAT_RF)
	assert(table.get_height() == 3 * half_turn + 1)
	# A captured ray reaches the horizon. A grazing ray spends a full turn
	# near the photon sphere at r = 1.5. A wider ray escapes to infinity.
	assert(table.get_pixel(middle, 0).r == 0.0)
	assert(table.get_pixel(middle - 32, half_turn * 2).r == 1.0)
	assert(absf(table.get_pixel(middle, half_turn * 2).r - 2.0 / 3.0) < 0.01)
	assert(table.get_pixel(middle + 64, half_turn).r > 0.0)
	assert(table.get_pixel(middle + 64, half_turn * 2).r == 0.0)
	pass


static func orbital_phase_and_jet_are_frame_rate_independent_test() -> void:
	var fine := SemanticBlackHole.new()
	var coarse := SemanticBlackHole.new()
	for effect: SemanticBlackHole in [fine, coarse]:
		effect.on_agent_start(1)
		effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
		effect.advance_motion(0.65)
		effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	var phase := fine.orbit_time
	for i in 72:
		fine.advance_motion(1.0 / 120.0)
	coarse.advance_motion(0.6)
	assert(coarse.orbit_time > phase and coarse.jet_energy > 0.0)
	assert(is_equal_approx(fine.orbit_time, coarse.orbit_time))
	assert(is_equal_approx(fine.jet_energy, coarse.jet_energy))
	assert(is_equal_approx(fine.reasoning_density, coarse.reasoning_density))
	fine.free()
	coarse.free()
	pass


static func overlapping_tool_results_keep_their_own_paths_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "same", ReadTool.NAME, {})
	effect.on_tool_execution_start(2, "same", WebSearchTool.NAME, {})
	effect.on_tool_execution_end(1, "same", ReadTool.NAME, AgentToolResult.ok("ok"))
	assert(effect.echoes.size() == 1 and effect.echoes[0].session == 1)
	assert(effect.focus.session == 2 and effect.active_calls.size() == 1)
	assert(effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.CONNECTING)
	effect.on_tool_execution_end(2, "same", WebSearchTool.NAME, AgentToolResult.ok("ok"))
	effect.advance_motion(0.39)
	effect.on_tool_execution_start(2, "next", EditTool.NAME, {})
	assert(effect.echoes.size() == 2 and is_equal_approx(effect.echoes.back().return_time, 0.39))
	effect.on_session_detached(1)
	assert(effect.echoes.size() == 1 and effect.echoes[0].session == 2)
	effect.advance_motion(1.4)
	assert(effect.echoes.is_empty() and effect.focus.id == "next")
	effect.free()
	pass


static func old_failure_preserves_foreground_call_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_tool_execution_start(1, "a", ReadTool.NAME, {})
	effect.on_tool_execution_start(1, "b", WebSearchTool.NAME, {})
	effect.on_tool_execution_end(1, "a", ReadTool.NAME, AgentToolResult.error("unavailable"))
	assert(effect.failure_shock > 0.0)
	assert(effect.focus.id == "b" and effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.CONNECTING)
	effect.on_tool_execution_end(1, "b", WebSearchTool.NAME, AgentToolResult.error("unavailable"))
	effect.advance_motion(SemanticBlackHole.FAILED_LABEL_SECONDS * 0.9)
	assert(effect.has_pending_result() and effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.FAILED)
	effect.advance_motion(1.4)
	assert(not effect.has_pending_result() and effect.focus == null)
	effect.free()
	pass


static func pending_invocation_resumes_after_success_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_tool_execution_start(1, "slow", ReadTool.NAME, {})
	effect.on_tool_execution_start(1, "fast", WebSearchTool.NAME, {})
	effect.on_tool_execution_end(1, "fast", WebSearchTool.NAME, AgentToolResult.ok("done"))
	effect.advance_motion(1.6)
	assert(effect.tool_badge_state == SemanticBlackHole.ToolBadgeState.COMPLETE)
	effect.advance_motion(SemanticBlackHole.COMPLETE_LABEL_SECONDS)
	assert(effect.focus.id == "slow" and effect.target_tool_badge_alpha == 1.0)
	effect.free()
	pass


static func cancellation_and_replay_clear_old_results_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "call", ReadTool.NAME, {})
	effect.on_tool_execution_end(1, "call", ReadTool.NAME, AgentToolResult.ok("done"))
	effect.on_agent_end(1, "Stop..")
	assert(not effect.has_pending_result() and not effect.completing and not effect.ended_with_error)
	effect.on_agent_start(2)
	effect.on_agent_end(2, "timeout")
	effect.advance_motion(1.0)
	assert(effect.completing and effect.ended_with_error and effect.completion > 0.0)
	effect.on_agent_start(3)
	assert(not effect.completing and not effect.ended_with_error)
	assert(effect.completion == 0.0 and effect.age == 0.0 and effect.failure_shock == 0.0)
	effect.free()
	pass


static func entries_feed_the_current_stream_without_rewinding_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_agent_start(1)
	effect.advance_motion(SemanticBlackHole.INFALL_SECONDS * 0.5)
	var entry := ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "context".repeat(1200))
	effect.on_chat_entry_add(1, entry)
	assert(effect.context_density == 1.0 and is_equal_approx(effect.infall_progress, 0.5))
	effect.advance_motion(SemanticBlackHole.INFALL_SECONDS)
	assert(effect.infall_progress == 1.0)
	effect.on_chat_entry_add(1, entry)
	assert(effect.infall_progress == 0.0)
	effect.free()
	pass


static func tool_burst_keeps_only_two_previous_returns_test() -> void:
	var effect := SemanticBlackHole.new()
	effect.on_agent_start(1)
	for i in 10:
		effect.on_tool_execution_start(1, str(i), ReadTool.NAME, {})
		effect.on_tool_execution_end(1, str(i), ReadTool.NAME, AgentToolResult.ok("ok"))
		effect.advance_motion(0.01)
	assert(effect.active_calls.is_empty() and effect.focus.id == "9")
	assert(effect.echoes.size() == 2 and effect.echoes[0].id == "7" and effect.echoes[1].id == "8")
	effect.advance_motion(1.6)
	assert(not effect.has_pending_result())
	effect.free()
	pass
