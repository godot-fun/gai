static func session_model_round_trip_test() -> void:
	var session := AgentSession.new(42)
	assert(session.model.is_empty())
	assert(session.reasoning_effort == ModelSetting.DEFAULT_REASONING_EFFORT)
	assert(not session.is_goal_mode())
	session.model = "deepseek-chat"
	session.reasoning_effort = "max"
	session.goal.status = GoalManager.STATUS_BLOCKED
	session.goal.replies_without_tools = 3
	var json := JsonUtils.object_to_json(session)
	var restored: AgentSession = JsonUtils.json_to_object(json, AgentSession)

	assert(restored != null)
	assert(restored.id == 42)
	assert(restored.model == "deepseek-chat")
	assert(restored.reasoning_effort == "max")
	assert(restored.goal.status == GoalManager.STATUS_BLOCKED)
	assert(restored.goal.replies_without_tools == 3)
	assert(session.deep_clone().model == "deepseek-chat")
	assert(session.deep_clone().reasoning_effort == "max")
	assert(session.deep_clone().goal.status == GoalManager.STATUS_BLOCKED)
	session.reasoning_effort = ModelSetting.REASONING_EFFORT_GOAL
	assert(session.is_goal_mode())
	pass
