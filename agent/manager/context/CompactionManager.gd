class_name CompactionManager
extends Object

## Coordinates manual context compaction for one session.
##
## A compaction has two deliberately isolated model requests:
## 1. [MemoryManager] reviews the original conversation and may update the app's `.memory/` with tools.
## 2. A tool-free request summarizes the same original conversation.
##
## Both requests start from [member AgentSession.messages]. The memory agent's prompt, tool calls,
## tool results, and final confirmation never enter the summary request or persisted chat history.

const ERROR_RUNNING := "running"
const ERROR_EMPTY := "empty"
const ERROR_REQUEST := "request"

class CompactionState:
	var summary := StringUtils.EMPTY
	var summary_finished := false
pass


## The value keeps per-session work shared by the concurrently running memory and summary tasks.
static var compacting_sessions: Dictionary[int, CompactionState] = {}


static func is_compacting(session_id: int) -> bool:
	return compacting_sessions.has(session_id)


static func has_compacting_sessions() -> bool:
	return not compacting_sessions.is_empty()


## Runs memory maintenance and continuation summarization concurrently, then persists the summary.
## The session is reloaded after both network requests because it may be deleted while awaiting.
static func compact_session(session_id: int) -> void:
	if is_compacting(session_id):
		return
	if RuntimeManager.is_running(session_id):
		AgentEvents.events.compaction_end.emit(session_id, false, ERROR_RUNNING)
		return
	var session := AgentSessionStore.load_session(session_id)
	if (session == null or not AgentSessionManager.has_chat_history(session_id)):
		AgentEvents.events.compaction_end.emit(session_id, false, ERROR_EMPTY)
		return

	var state := CompactionState.new()
	compacting_sessions[session_id] = state
	AgentEvents.events.compaction_start.emit(session_id)
	# Memory tools edit the app dir's memory, which is a workspace change only when the app dir is also the
	# workspace. The baseline keeps such an edit in an immutable Git Diff bubble of its own, apart from the
	# diff of the agent run before it.
	var checkpoint := await GitCheckpointManager.async_snapshot(session_id)
	var original_messages: Array[ChatMessage] = []
	original_messages.assign(session.messages)
	var client := ModelSetting.get_client(session.model)
	client.reasoning_effort = session.reasoning_effort
	client.cancel_scope = CancelScope.new()

	# Build the summary request again from the original conversation. The memory prompt,
	# its tool calls, and its confirmation must never become part of the compacted context.
	var summary_messages := MemoryManager.collect_memory_messages(original_messages)
	summary_messages.insert(0, ChatMessage.system(CompactionPrompt.SUMMARY_SYSTEM_PROMPT))
	summary_messages.append(ChatMessage.user(CompactionPrompt.SUMMARY_REQUEST))
	var summary_deadline := Time.get_ticks_msec() + OpenAiClient.REQUEST_TIMEOUT_MILLIS + TimeUtils.MILLIS_PER_SECOND

	async_generate_summary(client, summary_messages, state)
	await MemoryManager.update_memory(session_id)

	while not state.summary_finished and Time.get_ticks_msec() < summary_deadline:
		await Engine.get_main_loop().process_frame
	if not state.summary_finished:
		finish(session_id, false, ERROR_REQUEST)
		return
	var summary := state.summary
	if StringUtils.is_blank(summary):
		finish(session_id, false, ERROR_REQUEST)
		return

	# The session may have been removed while the request was in flight.
	session = AgentSessionStore.load_session(session_id)
	if session == null or not AgentSessionManager.has_index(session_id):
		finish(session_id, false, ERROR_REQUEST)
		return
	var compacted_messages := collect_context_messages(session.messages)
	summary = summary.strip_edges()
	# Historical conversation is deliberately user-role data. Persisting it as system text would promote
	# any user instruction copied into the summary above the next real user message.
	compacted_messages.append(ChatMessage.user(CompactionPrompt.build_summary_context(summary)))
	session.messages = compacted_messages
	session.chat_entries = collect_context_entries(session.chat_entries)
	session.chat_entries.append(ChatEntry.new(
		ChatEntry.KIND_COMPACTION,
		ChatEntry.TITLE_COMPACTION,
		summary
	))
	ContextInjectionManager.refresh_memory_after_compaction(session)
	update_estimated_usage(session)
	finish(session_id, true, StringUtils.EMPTY)
	await GitDiffManager.async_append_git_diff(session_id, checkpoint)
	AgentSessionManager.persist_session(session_id)
	pass


## Starts before memory maintenance is awaited and publishes its result through [param state].
static func async_generate_summary(client: OpenAiClient, messages: Array[ChatMessage], state: CompactionState) -> void:
	state.summary = await client.async_chat_messages_text(messages, NetworkSetting.get_proxy_address())
	state.summary_finished = true
	pass

## Keeps system-level context while dropping user, assistant, tool, and previous summary turns.
static func collect_context_messages(messages: Array[ChatMessage]) -> Array[ChatMessage]:
	var context: Array[ChatMessage] = []
	for message: ChatMessage in messages:
		# Current summaries are user messages and older sessions may still contain system summaries.
		# Remove either form before filtering for durable system contexts.
		if CompactionPrompt.is_compaction_message(message):
			continue
		if not message is SystemChatMessage:
			continue
		context.append(message)
	return context


## Visible transcript counterpart of [method collect_context_messages].
static func collect_context_entries(entries: Array[ChatEntry]) -> Array[ChatEntry]:
	var context: Array[ChatEntry] = []
	for entry: ChatEntry in entries:
		if ChatEntry.is_context_kind(entry.kind) and entry.kind != ChatEntry.KIND_COMPACTION:
			context.append(entry)
	return context


static func update_estimated_usage(session: AgentSession) -> void:
	var character_count := 0
	for message: ChatMessage in session.messages:
		if message == null:
			continue
		if message is SystemChatMessage:
			character_count += (message as SystemChatMessage).text.length()
		elif message is UserChatMessage:
			var user := message as UserChatMessage
			for part: ChatUserPart in user.parts:
				if part is UserTextPart:
					character_count += (part as UserTextPart).text.length()
				elif part is UserImageUrlPart:
					character_count += (part as UserImageUrlPart).image_url.length()
		elif message is AssistantChatMessage:
			var assistant := message as AssistantChatMessage
			character_count += assistant.text.length() + assistant.reasoning_content.length()
			for tool_call: ToolCall in assistant.tool_calls:
				if tool_call != null:
					character_count += JsonUtils.object_to_json(tool_call).length()
		elif message is ToolResultChatMessage:
			var tool_message := message as ToolResultChatMessage
			character_count += tool_message.text.length() + tool_message.tool_call_id.length()
	# A stable UI estimate until the next API response supplies authoritative usage.
	session.usage.prompt_tokens = maxi(1, int(ceil(float(character_count) / 4.0)))
	session.usage.completion_tokens = 0
	session.usage.total_tokens = session.usage.prompt_tokens
	pass


static func finish(session_id: int, success: bool, error_code: String) -> void:
	# Clearing the guard before emitting lets listeners observe the final idle state. Pending
	# user input is resumed only after every compaction-end listener has had a chance to refresh.
	compacting_sessions.erase(session_id)
	AgentEvents.events.compaction_end.emit(session_id, success, error_code)
	RuntimeManager.try_run_next_message.call_deferred(session_id)
	pass
