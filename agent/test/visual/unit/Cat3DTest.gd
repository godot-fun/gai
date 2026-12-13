extends RefCounted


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
