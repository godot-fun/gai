## Persistent mode: the loop checks the goal before it stops. The real [AgentLoop] runs with scripted replies.


## Plays [member replies] in order and repeats the last one. "tool" stands for a broken tool call.
## "complete" and "blocked" call update_goal.
class ScriptedClient extends OpenAiClient:
	var replies: Array[String] = []
	var requests := 0
	var on_request := Callable()
	var offered_goal_tool := false

	func _init(p_replies: Array[String]) -> void:
		super("", "", "")
		replies = p_replies
		pass


	func async_chat_messages_stream(_messages: Array[ChatMessage], tools: Array[ToolDef] = [], _on_delta: Callable = Callable()) -> OpenAiCompletion:
		await Engine.get_main_loop().process_frame
		offered_goal_tool = tools.any(func(tool: ToolDef) -> bool: return tool is FunctionToolDef and (tool as FunctionToolDef).function.name == UpdateGoalTool.NAME)
		var reply := replies[mini(requests, replies.size() - 1)]
		requests += 1
		if on_request.is_valid():
			on_request.call()
		var completion := OpenAiCompletion.new()
		if reply == "tool" or reply == GoalManager.STATUS_COMPLETE or reply == GoalManager.STATUS_BLOCKED:
			var tool_call := ToolCall.new()
			tool_call.id = "call-" + str(requests)
			if reply == "tool":
				tool_call.function.name = BashTool.NAME
				# Broken arguments are answered inside the loop, so no real tool runs.
				tool_call.function.arguments = "{"
			else:
				tool_call.function.name = UpdateGoalTool.NAME
				tool_call.function.arguments = JSON.stringify({"status": reply})
			completion.tool_calls = [tool_call]
		else:
			completion.content = reply
		return completion


static func create_session(effort: String) -> AgentSession:
	var session := AgentSessionStore.create_session()
	session.reasoning_effort = effort
	session.messages.append(ChatMessage.user("task"))
	AgentEvents.events.before_agent_start.emit(session.id, "task")
	return session


## Returns the error text of every agent_end.
static func async_run(session: AgentSession, client: ScriptedClient) -> Array[String]:
	var ends: Array[String] = []
	var on_end := func(_session_id: int, error_message: String) -> void: ends.append(error_message)
	RuntimeManager.get_or_create_runtime(session.id)
	AgentEvents.events.agent_end.disconnect(RuntimeManager.on_agent_end)
	# Loop tests do not need the workspace asset scan.
	if AgentEvents.events.agent_start.is_connected(AssetTracker.on_agent_start):
		AgentEvents.events.agent_start.disconnect(AssetTracker.on_agent_start)
	AgentEvents.events.agent_end.connect(on_end)
	await AgentLoop.run(session, client)
	AgentEvents.events.agent_end.disconnect(on_end)
	AgentEvents.events.agent_end.connect(RuntimeManager.on_agent_end)
	if not AgentEvents.events.agent_start.is_connected(AssetTracker.on_agent_start):
		AgentEvents.events.agent_start.connect(AssetTracker.on_agent_start)
	AssetTracker.assets.clear()
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.sessions.remove(session.id)
	return ends


static func run_continues_until_update_goal_test() -> void:
	var session := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	var client := ScriptedClient.new(["part one", "tool", "part two", GoalManager.STATUS_COMPLETE, "all done"])
	# A text reply does not end the run. The goal tool does, and the reply after it is the last one.
	assert(await async_run(session, client) == [""] and client.requests == 5)
	assert(session.goal.status == GoalManager.STATUS_COMPLETE and client.offered_goal_tool)
	var checks := session.messages.filter(func(message: ChatMessage) -> bool: return GoalManager.is_check_message(message)).map(func(message: ChatMessage) -> String: return (message as UserChatMessage).plain_text())
	assert(checks == [GoalManager.CHECK_MESSAGE, GoalManager.CHECK_MESSAGE])
	assert((session.messages.back() as AssistantChatMessage).text == "all done")
	# The chat never shows a check.
	assert(not session.chat_entries.any(func(entry: ChatEntry) -> bool: return entry.kind == ChatEntry.KIND_USER))
	pass


## A normal run is not checked. Switching off or queueing a message while the agent works also ends the run.
static func run_ends_without_a_check_test() -> void:
	var normal := create_session(ModelSetting.REASONING_EFFORT_HIGH)
	var switched_off := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	var queued := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	var actions: Dictionary[AgentSession, Callable] = {
		normal: Callable(),
		switched_off: func() -> void: switched_off.reasoning_effort = ModelSetting.REASONING_EFFORT_LOW,
		queued: func() -> void: queued.pending_messages.append("also this"),
	}
	for session: AgentSession in actions:
		var client := ScriptedClient.new(["done"])
		client.on_request = actions[session]
		assert(await async_run(session, client) == [""] and client.requests == 1)
		assert(client.offered_goal_tool == (session != normal))
	pass


## Switching persistent mode on while the agent works continues the current run.
static func switching_on_continues_the_run_test() -> void:
	var session := create_session(ModelSetting.REASONING_EFFORT_HIGH)
	var client := ScriptedClient.new(["part one", GoalManager.STATUS_COMPLETE, "all done"])
	client.on_request = func() -> void: session.reasoning_effort = ModelSetting.REASONING_EFFORT_GOAL
	assert(await async_run(session, client) == [""] and client.requests == 3)
	assert(session.goal.status == GoalManager.STATUS_COMPLETE and client.offered_goal_tool)
	pass


## Empty replies also count toward the limit.
static func replies_without_tools_block_the_goal_test() -> void:
	var session := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	var client := ScriptedClient.new([""])
	assert(await async_run(session, client) == [""] and client.requests == 3)
	assert(session.goal.status == GoalManager.STATUS_BLOCKED)
	pass


## Persistent mode keeps going after the turn budget; the goal tool still ends the run.
static func persistent_mode_ignores_max_turns_test() -> void:
	var original := AgentSetting.get_max_turns()
	AgentSetting.set_max_turns(64)
	var session := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	var replies: Array[String] = []
	for _index in range(AgentSetting.get_max_turns()):
		replies.append("tool")
	replies.append(GoalManager.STATUS_COMPLETE)
	replies.append("all done")
	var client := ScriptedClient.new(replies)
	assert(await async_run(session, client) == [""] and client.requests == AgentSetting.get_max_turns() + 2)
	assert(session.goal.status == GoalManager.STATUS_COMPLETE)
	AgentSetting.set_max_turns(original)
	pass


## A check has no user entry in the chat, so deleting, compaction and memory must not count it.
static func check_does_not_shift_user_entries_test() -> void:
	var session := AgentSession.new(42)
	session.messages = [
		ChatMessage.user("first"),
		ChatMessage.assistant("part one"),
		ChatMessage.user(GoalManager.CHECK_MESSAGE),
		ChatMessage.assistant("done"),
		ChatMessage.user("second"),
	]
	for text: String in ["first", "second"]:
		session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, text))
	assert(AgentSessionManager.message_index_for_chat_entry(session, 1) == 4)
	assert(CompactionManager.find_kept_chat_entry_start(session.chat_entries, session.messages, 1) == 1)
	assert(MemoryManager.collect_memory_messages(session.messages).size() == 4)
	assert(not CompactionManager.collect_compaction_messages(session.messages).contains(GoalManager.CHECK_PREFIX))
	pass


static func repeated_summaries_stop_after_tool_reset_test() -> void:
	var session := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	var client := ScriptedClient.new(["done", "tool", "verified", "nothing left", "done", GoalManager.STATUS_COMPLETE, "unexpected"])
	assert(await async_run(session, client) == [""] and client.requests == 5)
	assert(session.goal.status == GoalManager.STATUS_BLOCKED)
	assert((session.messages.back() as AssistantChatMessage).text == "done")
	pass


static func update_goal_wire_schema_test() -> void:
	var session := AgentSession.new(42)
	session.reasoning_effort = ModelSetting.REASONING_EFFORT_GOAL
	var request := OpenAiRequest.new("model", [ChatMessage.user(GoalManager.CHECK_MESSAGE)], true)
	request.tools = AgentToolRegistry.get_session_schemas(session)
	var body: Dictionary = JSON.parse_string(request.to_json())
	var goals: Array = body.tools.filter(func(tool: Dictionary) -> bool: return tool.function.name == "update_goal")
	assert(goals.size() == 1)
	assert(goals[0].function.parameters.properties.status["enum"] == ["complete", "blocked"])
	pass


static func interleaved_stream_cards_test() -> void:
	var session := create_session(ModelSetting.REASONING_EFFORT_GOAL)
	AgentSessionManager.add_session_index(session)
	var client := ScriptedClient.new(["part one", GoalManager.STATUS_COMPLETE, "Body is clean."])
	client.on_request = func() -> void:
		var reply := "The search dropdown" if client.requests == 2 else client.replies[client.requests - 1]
		var split := reply.find(" ")
		AgentEvents.events.message_update.emit(session.id, reply.left(split), OpenAiClient.STREAM_KIND_CONTENT)
		AgentEvents.events.message_update.emit(session.id, "plan", OpenAiClient.STREAM_KIND_REASONING)
		AgentEvents.events.message_update.emit(session.id, reply.substr(split), OpenAiClient.STREAM_KIND_CONTENT)
		AgentEvents.events.message_update.emit(session.id, "ning", OpenAiClient.STREAM_KIND_REASONING)
	var ends := await async_run(session, client)
	AgentSessionManager.remove_session_index(session.id)
	assert(ends == [""])
	var texts := session.chat_entries.filter(func(entry: ChatEntry) -> bool: return entry.kind == ChatEntry.KIND_AGENT)
	assert(texts.size() == 3)
	assert(texts[0].body == "part one")
	assert(texts[1].body == "The search dropdown")
	assert(texts[2].body == "Body is clean.")
	var thoughts := session.chat_entries.filter(func(entry: ChatEntry) -> bool: return entry.kind == ChatEntry.KIND_THINKING)
	assert(thoughts.size() == 3)
	assert(thoughts.all(func(entry: ChatEntry) -> bool: return entry.body == "planning"))
	pass
