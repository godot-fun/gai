class_name CompactionManager
extends Object

## Coordinates context compaction for one session, manual or automatic.
##
## A compaction has two deliberately isolated model requests:
## 1. [MemoryManager] reviews the original conversation and may update the app's `.memory/` with tools.
## 2. A tool-free request summarizes the same original conversation.
##
## Both requests start from [member AgentSession.messages]. The memory agent's prompt, tool calls,
## tool results, and final confirmation never enter the summary request or persisted chat history.
##
## Compaction keeps the system context and the newest [method AgentSetting.get_compact_keep_rounds]
## user rounds verbatim while the summary replaces everything older. Automatic compaction runs between
## turns of a long run once the last request reached [method AgentSetting.get_auto_compact_ratio] of
## the model context window.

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


# ---------------------------------------------------------------------------
# Automatic compaction
# ---------------------------------------------------------------------------

## Whether the session should compact before its next model request: over the configured share and with
## conversation older than the kept rounds to summarize.
static func should_auto_compact(session: AgentSession) -> bool:
	if session == null or not AgentSetting.get_auto_compact_enabled():
		return false
	if is_compacting(session.id) or session.get_usage_ratio() < AgentSetting.get_auto_compact_ratio():
		return false
	return has_older_conversation(session)


## Whether the session holds a user round older than the kept rounds, so a compaction has conversation
## to summarize. Kept rounds stay verbatim beside the summary.
static func has_older_conversation(session: AgentSession) -> bool:
	if session == null:
		return false
	var keep_rounds := AgentSetting.get_compact_keep_rounds()
	var rounds := 0
	for message: ChatMessage in session.messages:
		if message is UserChatMessage and not CompactionPrompt.is_compaction_message(message):
			rounds += 1
			if rounds > keep_rounds:
				return true
	return false


# ---------------------------------------------------------------------------
# Compaction run
# ---------------------------------------------------------------------------

## Runs memory maintenance and continuation summarization concurrently, then persists the summary.
## Returns an empty string when the context was replaced, otherwise one of the [code]ERROR_*[/code]
## codes for the caller to report. [param auto] marks an automatic trigger: the busy check is skipped
## because it runs inside the agent loop itself.
static func async_compact_session(session_id: int, auto: bool = false) -> String:
	# A compaction already holding the session makes a second trigger as unwelcome as a busy run.
	if is_compacting(session_id):
		return ERROR_RUNNING
	if not auto and RuntimeManager.is_running(session_id):
		AgentEvents.events.compaction_end.emit(session_id, false)
		return ERROR_RUNNING
	var session := AgentSessionStore.load_session(session_id)
	# No request goes out: the session holds no conversation older than the kept rounds to compact.
	if not has_older_conversation(session):
		AgentEvents.events.compaction_end.emit(session_id, false)
		return ERROR_EMPTY
	var state := CompactionState.new()
	var summary_deadline := Time.get_ticks_msec() + OpenAiClient.REQUEST_TIMEOUT_MILLIS + TimeUtils.MILLIS_PER_SECOND
	async_run_context_summary(session, state)

	compacting_sessions[session_id] = state
	AgentEvents.events.compaction_start.emit(session_id)
	# Memory tools edit the app dir's memory, which is a workspace change only when the app dir is also the
	# workspace. The baseline keeps such an edit in an immutable Git Diff bubble of its own, apart from the
	# diff of the agent run before it.
	var checkpoint := await GitCheckpointManager.async_snapshot(session_id)
	await MemoryManager.update_memory(session_id)

	while not state.summary_finished and Time.get_ticks_msec() < summary_deadline:
		await Engine.get_main_loop().process_frame
	if not state.summary_finished:
		finish_compaction(session_id, false)
		return ERROR_REQUEST
	var summary := state.summary
	if StringUtils.is_blank(summary):
		finish_compaction(session_id, false)
		return ERROR_REQUEST

	# The session may have been removed while the request was in flight.
	session = AgentSessionStore.load_session(session_id)
	if session == null or not AgentSessionManager.has_index(session_id):
		finish_compaction(session_id, false)
		return ERROR_REQUEST
	apply_summary(session, summary)
	finish_compaction(session_id, true)
	await GitDiffManager.async_append_git_diff(session_id, checkpoint)
	AgentSessionManager.persist_session(session_id)
	return StringUtils.EMPTY


## Runs the summary request and returns at its first await so it runs beside the memory maintenance
## call that follows. Assembles the request from [param session]: only the conversation older
## than the kept rounds is summarized — those kept rounds stay verbatim beside the summary, and the
## memory prompt, its tool calls, and its confirmation never enter it — always at the cheapest reasoning
## level. The caller checks [method has_older_conversation] first, so there is always something to
## summarize. A GDScript coroutine cannot be stored and awaited later, so the result is handed back
## through [param state] instead of a return value.
static func async_run_context_summary(session: AgentSession, state: CompactionState) -> void:
	var replaced: Array[ChatMessage] = []
	replaced.assign(session.messages.slice(0, find_keep_chat_message_start(session.messages, AgentSetting.get_compact_keep_rounds())))
	var messages := MemoryManager.collect_memory_messages(replaced)
	messages.insert(0, ChatMessage.system(CompactionPrompt.SUMMARY_SYSTEM_PROMPT))
	messages.append(ChatMessage.user(CompactionPrompt.SUMMARY_REQUEST))
	var client := ModelSetting.get_client(session.model)
	# Compaction is housekeeping: summarizing at the session's reasoning effort would stall a running
	# turn for as long as high effort thinks, so the request always runs at the cheapest level.
	client.reasoning_effort = ModelSetting.REASONING_EFFORT_LOW
	client.cancel_scope = CancelScope.new()
	state.summary = await client.async_chat_messages_text(messages)
	state.summary_finished = true
	pass


## Replaces the session's older context with [param summary] while keeping the newest configured user
## rounds verbatim. The summary message and its chat entry land just before the kept tail, so both the
## request history and the transcript keep their order.
static func apply_summary(session: AgentSession, summary: String) -> void:
	var keep_rounds := AgentSetting.get_compact_keep_rounds()
	var keep_start := find_keep_chat_message_start(session.messages, keep_rounds)
	var kept_message_count := session.messages.size() - keep_start
	var compacted_messages := collect_kept_chat_messages(session.messages, keep_rounds)
	summary = summary.strip_edges()
	# Historical conversation is deliberately user-role data. Persisting it as system text would promote
	# any user instruction copied into the summary above the next real user message.
	compacted_messages.insert(compacted_messages.size() - kept_message_count, ChatMessage.user(CompactionPrompt.build_summary_context(summary)))
	session.messages = compacted_messages

	var entry_keep_start := find_keep_chat_entry_start(session.chat_entries, keep_rounds)
	var kept_entry_count := session.chat_entries.size() - entry_keep_start
	var compacted_entries := collect_kept_chat_entries(session.chat_entries, keep_rounds)
	compacted_entries.insert(compacted_entries.size() - kept_entry_count, ChatEntry.new(
		ChatEntry.KIND_COMPACTION,
		ChatEntry.TITLE_COMPACTION,
		summary
	))
	session.chat_entries = compacted_entries
	ContextInjectionManager.refresh_memory_after_compaction(session)
	# The last request's usage measured the old, larger context; a fresh block lets
	# [method AgentSession.get_prompt_tokens] estimate the compacted one until the next response.
	session.usage = OpenAiUsage.new()
	pass


# ---------------------------------------------------------------------------
# Kept recent rounds
# ---------------------------------------------------------------------------

## Index of the oldest message in the newest [param keep_rounds] user rounds, or the message count when
## nothing is kept. A round starts at a user message and owns every message after it until the next
## user message, so a kept round never splits an assistant tool call from its results; compaction
## summaries do not count as rounds. Fewer user rounds than requested are all kept.
static func find_keep_chat_message_start(messages: Array[ChatMessage], keep_rounds: int) -> int:
	if keep_rounds <= 0:
		return messages.size()
	var seen := 0
	var start := messages.size()
	for index in range(messages.size() - 1, -1, -1):
		var message: ChatMessage = messages[index]
		if not (message is UserChatMessage) or CompactionPrompt.is_compaction_message(message):
			continue
		seen += 1
		if seen > keep_rounds:
			break
		start = index
	return start


## Visible-transcript counterpart of [method find_keep_chat_message_start]: each user round opens with
## a [constant ChatEntry.KIND_USER] entry.
static func find_keep_chat_entry_start(entries: Array[ChatEntry], keep_rounds: int) -> int:
	if keep_rounds <= 0:
		return entries.size()
	var seen := 0
	var start := entries.size()
	for index in range(entries.size() - 1, -1, -1):
		if entries[index].kind != ChatEntry.KIND_USER:
			continue
		seen += 1
		if seen > keep_rounds:
			break
		start = index
	return start


# ---------------------------------------------------------------------------
# Compacted context
# ---------------------------------------------------------------------------

## Keeps system-level context plus the newest [param keep_rounds] user rounds verbatim while dropping
## older user, assistant, tool, and previous summary turns.
static func collect_kept_chat_messages(messages: Array[ChatMessage], keep_rounds: int = 0) -> Array[ChatMessage]:
	var kept: Array[ChatMessage] = []
	var keep_start := find_keep_chat_message_start(messages, keep_rounds)
	for index in range(messages.size()):
		var message: ChatMessage = messages[index]
		if index >= keep_start:
			kept.append(message)
			continue
		# Current summaries are user messages. Legacy system-role summaries are intentionally unsupported.
		if CompactionPrompt.is_compaction_message(message):
			continue
		if not message is SystemChatMessage:
			continue
		kept.append(message)
	return kept


## Visible transcript counterpart of [method collect_kept_chat_messages].
static func collect_kept_chat_entries(entries: Array[ChatEntry], keep_rounds: int = 0) -> Array[ChatEntry]:
	var kept: Array[ChatEntry] = []
	var keep_start := find_keep_chat_entry_start(entries, keep_rounds)
	for index in range(entries.size()):
		var entry: ChatEntry = entries[index]
		if index >= keep_start:
			kept.append(entry)
			continue
		if ChatEntry.is_context_kind(entry.kind) and entry.kind != ChatEntry.KIND_COMPACTION:
			kept.append(entry)
	return kept


static func finish_compaction(session_id: int, success: bool) -> void:
	# Clearing the guard before emitting lets listeners observe the final idle state. Pending
	# user input is resumed only after every compaction-end listener has had a chance to refresh.
	compacting_sessions.erase(session_id)
	AgentEvents.events.compaction_end.emit(session_id, success)
	RuntimeManager.try_run_next_message.call_deferred(session_id)
	pass
