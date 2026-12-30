class_name RuntimeManager
extends Object

## Owns transient per-session state. Runtime data must never be persisted with session indexes.

static var runtimes: Dictionary[int, RuntimeState] = {}


# ---------------------------------------------------------------------------
# Event wiring
# ---------------------------------------------------------------------------

static func _static_init() -> void:
	# Pending message queue and agent run lifecycle
	AgentEvents.events.session_queue_changed.connect(on_session_queue_changed)
	AgentEvents.events.agent_end.connect(on_agent_end)
	# Turn streaming and tool entries
	AgentEvents.events.turn_start.connect(on_turn_start)
	AgentEvents.events.message_update.connect(on_message_update)
	AgentEvents.events.tool_execution_start.connect(on_tool_execution_start)
	AgentEvents.events.tool_execution_end.connect(on_tool_execution_end)
	# Session invalidation
	AgentEvents.events.session_removed.connect(on_session_removed)
	AgentEvents.events.chat_entry_delete.connect(on_chat_entry_delete)
	pass


# ---------------------------------------------------------------------------
# Runtime state
# ---------------------------------------------------------------------------

static func get_runtime(session_id: int) -> RuntimeState:
	return runtimes.get(session_id)


static func get_or_create_runtime(session_id: int) -> RuntimeState:
	var runtime := get_runtime(session_id)
	if runtime == null:
		runtime = RuntimeState.new()
		runtimes[session_id] = runtime
	return runtime


static func is_running(session_id: int) -> bool:
	return runtimes.has(session_id)


static func has_running_sessions() -> bool:
	return not runtimes.is_empty()


static func request_stop(session_id: int) -> void:
	var runtime := get_runtime(session_id)
	if runtime == null or runtime.stop_requested:
		return
	runtime.stop_requested = true
	runtime.cancel_scope.cancel()
	pass


static func is_stop_requested(session_id: int) -> bool:
	var runtime := get_runtime(session_id)
	return runtime == null or runtime.stop_requested


static func remove_runtime(session_id: int) -> void:
	runtimes.erase(session_id)
	pass


static func clear() -> void:
	for runtime: RuntimeState in runtimes.values():
		runtime.cancel_scope.cancel()
	runtimes.clear()
	pass


# ---------------------------------------------------------------------------
# Pending message queue
# ---------------------------------------------------------------------------

## Starts the FIFO head when the session is idle. Errors and manual stops leave later items queued.
static func try_run_next_message(session_id: int) -> void:
	if not AgentSessionManager.has_index(session_id) or is_running(session_id) or CompactionManager.is_compacting(session_id):
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null or session.pending_messages.is_empty():
		return
	get_or_create_runtime(session_id)
	AgentEvents.events.session_queue_changed.emit(session_id)
	var queued: String = session.pending_messages[0]
	var checkpoint := await GitCheckpointManager.async_snapshot(session_id)
	session = AgentSessionStore.load_session(session_id)
	if not AgentSessionManager.has_index(session_id) or session == null or session.pending_messages.is_empty():
		remove_runtime(session_id)
		if AgentSessionManager.has_index(session_id):
			AgentEvents.events.session_stop.emit(session_id, "")
		return
	if session.pending_messages[0] != queued:
		remove_runtime(session_id)
		AgentEvents.events.session_stop.emit(session_id, "")
		try_run_next_message.call_deferred(session_id)
		return
	session.pending_messages.pop_front()
	AgentEvents.events.session_queue_changed.emit(session_id)
	# Before the dependency prompt: it lands in the history as a user entry too.
	if not AgentSessionManager.has_chat_history(session):
		AgentSessionManager.set_title(session_id, queued)
	ChatInputDependencyGuard.append_python_install_message(session)
	session.messages.append(ChatMessage.user(queued))
	var details: Dictionary[String, String] = {}
	if StringUtils.is_not_blank(checkpoint):
		details[ChatEntry.DETAIL_CHECKPOINT] = checkpoint
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_USER, ChatEntry.TITLE_USER, queued, details)
	AgentEvents.events.before_agent_start.emit(session_id, queued)
	AgentSessionManager.persist_session(session_id)
	await run_agent(session)
	pass


static func on_session_queue_changed(session_id: int) -> void:
	try_run_next_message.call_deferred(session_id)
	pass


# ---------------------------------------------------------------------------
# Agent run lifecycle
# ---------------------------------------------------------------------------

static func run_agent(session: AgentSession) -> void:
	if not AgentSessionManager.has_index(session.id):
		return
	ChatHelper.sanitize(session.messages)
	var runtime := get_or_create_runtime(session.id)
	var ai_client := ModelSetting.get_client(session.model)
	ai_client.reasoning_effort = ModelSetting.get_api_reasoning_effort(session.reasoning_effort)
	ai_client.cancel_scope = runtime.cancel_scope
	await AgentLoop.run(session, ai_client)
	pass


## Resumes agent execution after the UI has prepared an idle session's chat history.
static func resume_agent(session_id: int) -> void:
	if not AgentSessionManager.has_index(session_id):
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	await run_agent(session)
	pass


static func on_agent_end(session_id: int, error_message: String) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		remove_runtime(session_id)
		return
	if StringUtils.is_not_blank(error_message):
		AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_ERROR, ChatEntry.TITLE_ERROR, error_message)
	await GitDiffManager.async_append_git_diff(session_id, get_latest_user_checkpoint(session))
	AgentSessionManager.persist_session(session_id)

	# Read after the diff, since the stop button still works meanwhile; a missing runtime is treated as stop requested.
	var stop_requested := is_stop_requested(session_id)
	remove_runtime(session_id)
	AgentEvents.events.session_stop.emit(session_id, error_message)
	if stop_requested:
		return
	if AgentSessionManager.has_index(session_id) and StringUtils.is_blank(error_message):
		try_run_next_message.call_deferred(session_id)
	AgentEvents.events.after_agent_end.emit(session_id, error_message)
	pass


## Returns the baseline captured immediately before the latest user turn started.
static func get_latest_user_checkpoint(session: AgentSession) -> String:
	for i in range(session.chat_entries.size() - 1, -1, -1):
		var entry: ChatEntry = session.chat_entries[i]
		if entry.kind == ChatEntry.KIND_USER:
			return entry.details.get(ChatEntry.DETAIL_CHECKPOINT, "")
	return StringUtils.EMPTY


# ---------------------------------------------------------------------------
# Turn streaming
# ---------------------------------------------------------------------------

static func on_turn_start(session_id: int) -> void:
	var runtime := get_runtime(session_id)
	if runtime == null:
		return
	runtime.step_entry = null
	pass


static func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if not AgentSessionManager.has_index(session_id):
		return
	var runtime := get_runtime(session_id)
	if runtime == null:
		return
	var is_reasoning := stream_kind == OpenAiClient.STREAM_KIND_REASONING
	var entry_kind := ChatEntry.KIND_THINKING if is_reasoning else ChatEntry.KIND_AGENT
	var entry_title := ChatEntry.TITLE_THINKING if is_reasoning else ChatEntry.TITLE_AGENT
	if runtime.step_entry == null or runtime.step_entry.kind != entry_kind:
		var session := AgentSessionStore.load_session(session_id)
		runtime.step_entry = AgentSessionManager.add_chat_entry(session, entry_kind, entry_title, chunk)
	else:
		runtime.step_entry.body += chunk
		AgentEvents.events.chat_entry_update.emit(session_id, runtime.step_entry, stream_kind)
	pass


# ---------------------------------------------------------------------------
# Tool execution entries
# ---------------------------------------------------------------------------

## Skip trailing thinking bubbles in place. Only the nearest complete call/result pair can continue.
static func find_action_group_start(entries: Array[ChatEntry], tool_name: String) -> int:
	if tool_name != BrowserTool.NAME and tool_name != ComputerTool.NAME:
		return -1
	var result_idx := entries.size() - 1
	while result_idx >= 0 and entries[result_idx].kind == ChatEntry.KIND_THINKING:
		result_idx -= 1
	if result_idx < 1:
		return -1
	var call_idx := result_idx - 1
	var call := entries[call_idx]
	var result := entries[result_idx]
	if call.title != tool_name:
		return -1
	if tool_name == BrowserTool.NAME:
		if call.kind == ChatEntry.KIND_WEB_TOOL and result.kind == ChatEntry.KIND_WEB_RESULT:
			return call_idx
	elif call.kind == ChatEntry.KIND_COMPUTER_TOOL and result.kind == ChatEntry.KIND_COMPUTER_RESULT:
		return call_idx
	return -1


static func on_tool_execution_start(session_id: int, _tool_call_id: String, tool_name: String, args: Dictionary[String, Variant]) -> void:
	if ToolHelper.is_file_tool(tool_name):
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	var summary := ToolHelper.get_tool_call_summary(tool_name, args)
	var entries := session.chat_entries
	var runtime := get_runtime(session_id)
	var group_start := find_action_group_start(entries, tool_name)
	if group_start >= 0 and (runtime == null or not runtime.stop_requested):
		var call := entries[group_start]
		var body := ToolHelper.join_action_summaries(tool_name, [call.body, summary])
		if body != call.body:
			call.body = body
			AgentEvents.events.chat_entry_update.emit(session.id, call, StringUtils.EMPTY)
		return

	var kind := ChatEntry.KIND_TOOL
	if ToolHelper.is_bash_tool(tool_name):
		kind = ChatEntry.KIND_BASH_TOOL
	elif ToolHelper.is_explorer_tool(tool_name):
		kind = ChatEntry.KIND_EXPLORER_TOOL
	elif ToolHelper.is_web_tool(tool_name):
		kind = ChatEntry.KIND_WEB_TOOL
	elif tool_name == ComputerTool.NAME:
		kind = ChatEntry.KIND_COMPUTER_TOOL
	AgentSessionManager.add_chat_entry(session, kind, tool_name, summary)
	pass


static func on_tool_execution_end(session_id: int, _tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	var entries := session.chat_entries
	var details := agent_tool_result.details

	# Consecutive read_image results share a bubble only when they show the same error badge.
	# A duplicate path stays in the group without triggering another refresh.
	if tool_name == ReadImageTool.NAME:
		var image_path: String = details.get(ChatEntry.DETAIL_IMAGE_PATHS, "")
		var message: String = details.get(ChatEntry.DETAIL_FILE_MESSAGE, "")
		var previous: ChatEntry = entries.back() if not entries.is_empty() else null
		if (
			previous != null
			and previous.kind == ChatEntry.KIND_FILE_IMAGE_TOOL
			and previous.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "") == message
			and StringUtils.is_not_blank(image_path)
		):
			if previous.append_image_path(image_path):
				AgentEvents.events.chat_entry_update.emit(session_id, previous, StringUtils.EMPTY)
			return
		AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_FILE_IMAGE_TOOL, tool_name, StringUtils.EMPTY, details)
		return

	if ToolHelper.is_file_tool(tool_name):
		var path: String = details.get(ChatEntry.DETAIL_FILE_PATH, "")
		AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_FILE_TOOL, tool_name, path, details)
		return

	# A merged call precedes its result. A new call is still the last entry.
	var group_start := find_action_group_start(entries, tool_name)
	var merge := group_start >= 0
	if tool_name == BrowserTool.NAME:
		var actions := str(details.get(ChatEntry.DETAIL_SUMMARY, "")).split("\n", false)
		details.erase(ChatEntry.DETAIL_SUMMARY)
		if not actions.is_empty() and not entries.is_empty():
			var call := entries[group_start] if merge else entries[-1]
			if call.kind == ChatEntry.KIND_WEB_TOOL and call.title == tool_name:
				var summary := ToolHelper.BROWSER_SEPARATOR.join(actions)
				if merge:
					var parts := call.body.rsplit(ToolHelper.BROWSER_SEPARATOR, true, actions.size())
					if parts.size() > actions.size():
						summary = parts[0] + ToolHelper.BROWSER_SEPARATOR + summary
				if call.body != summary:
					call.body = summary
					AgentEvents.events.chat_entry_update.emit(session_id, call, StringUtils.EMPTY)

	var body: String = details.get(ChatEntry.DETAIL_BODY, "")
	if merge:
		var result := entries[group_start + 1]
		result.append_action_result(body, details.get(ChatEntry.DETAIL_IMAGE_PATHS, ""))
		AgentEvents.events.chat_entry_update.emit(session.id, result, StringUtils.EMPTY)
		return

	var kind := ChatEntry.KIND_RESULT
	if ToolHelper.is_web_tool(tool_name):
		kind = ChatEntry.KIND_WEB_RESULT
	elif tool_name == ComputerTool.NAME:
		kind = ChatEntry.KIND_COMPUTER_RESULT
	var title: String = details.get(ChatEntry.DETAIL_TITLE, "")
	AgentSessionManager.add_chat_entry(session, kind, title, body, details)
	pass


# ---------------------------------------------------------------------------
# Session invalidation
# ---------------------------------------------------------------------------

static func on_session_removed(session_id: int) -> void:
	request_stop(session_id)
	pass


static func on_chat_entry_delete(session_id: int, _entry_idx: int, _delete_from_here: bool) -> void:
	request_stop(session_id)
	pass
