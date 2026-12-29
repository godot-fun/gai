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
## Manual compaction replaces the entire conversation with a summary and keeps the system context.
## Automatic compaction also keeps the newest user rounds that fit
## [constant KEEP_TAIL_BUDGET_SHARE] of the auto-compact threshold verbatim while the summary replaces
## everything older. The tail is sized in tokens rather than in rounds because a single round of a long run
## — one question and dozens of tool turns — may need to split at an assistant message.
## Automatic compaction runs between turns of a long run once the last request reached
## [method AgentSetting.get_auto_compact_ratio] of the model context window.

const ERROR_RUNNING := "running"
const ERROR_EMPTY := "empty"
const ERROR_REQUEST := "request"
## Share of the auto-compact threshold the verbatim tail may take. Half of the threshold leaves the other
## half for the summary, the system contexts, and the turns after the compaction, so a filled context drops
## to about half the trigger instead of landing back on it and compacting again at the next turn.
const KEEP_TAIL_BUDGET_SHARE := 0.5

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

## Whether the session should compact before its next model request: over the configured share and holding
## conversation a compaction would actually replace.
static func should_auto_compact(session: AgentSession) -> bool:
	if session == null or not AgentSetting.get_auto_compact_enabled():
		return false
	if is_compacting(session.id) or session.get_usage_ratio() < AgentSetting.get_auto_compact_ratio():
		return false
	return find_compaction_boundary(session) >= 0


## Returns the first kept index, or -1 if there is no conversation to summarize.
static func find_compaction_boundary(session: AgentSession) -> int:
	if session == null:
		return -1
	var budget := int(ModelSetting.get_context_window(session.model) * AgentSetting.get_auto_compact_ratio() * KEEP_TAIL_BUDGET_SHARE)
	var messages := session.messages
	# Prefer complete rounds. Only split the newest round, before an assistant and all its tool results.
	var keep_start := messages.size()
	var partial_start := messages.size()
	var tokens := 0
	for index in range(messages.size() - 1, -1, -1):
		var message: ChatMessage = messages[index]
		tokens += AgentSession.estimate_message_tokens(message)
		if budget <= 0 or tokens > budget:
			break
		if ChatHelper.is_user_turn(message):
			keep_start = index
		elif message is AssistantChatMessage:
			partial_start = index
	if keep_start == messages.size():
		keep_start = partial_start

	# Skip system context and previous summaries.
	for index in keep_start:
		var message := messages[index]
		if not (message is SystemChatMessage) and not CompactionPrompt.is_compaction_message(message):
			return keep_start
	return -1


# ---------------------------------------------------------------------------
# Compaction run
# ---------------------------------------------------------------------------

## A manual request includes every round and merges any previous summary with the new conversation.
static func find_manual_compaction_boundary(session: AgentSession) -> int:
	if session == null:
		return -1
	for message: ChatMessage in session.messages:
		if ChatHelper.is_user_turn(message) or message is AssistantChatMessage or message is ToolResultChatMessage:
			return session.messages.size()
	return -1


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
	var keep_start := find_compaction_boundary(session) if auto else find_manual_compaction_boundary(session)
	if keep_start < 0:
		AgentEvents.events.compaction_end.emit(session_id, false)
		return ERROR_EMPTY
	var state := CompactionState.new()
	var summary_deadline := Time.get_ticks_msec() + OpenAiClient.REQUEST_TIMEOUT_MILLIS + TimeUtils.MILLIS_PER_SECOND
	async_run_context_summary(session, state, keep_start)

	compacting_sessions[session_id] = state
	AgentEvents.events.compaction_start.emit(session_id)
	# Memory tools edit the app dir's memory, which is a workspace change only when the app dir is also the
	# workspace. The baseline keeps such an edit in an immutable Git Diff bubble of its own, apart from the
	# diff of the agent run before it.
	var checkpoint := await GitCheckpointManager.async_snapshot(session_id)
	await MemoryManager.update_memory(session_id)

	while not state.summary_finished and Time.get_ticks_msec() < summary_deadline:
		await Engine.get_main_loop().process_frame
	# A timed-out request never fills the summary, so a timeout and an empty reply share the code.
	var summary := state.summary
	if StringUtils.is_blank(summary):
		finish_compaction(session_id, false)
		return ERROR_REQUEST

	# The session may have been removed while the request was in flight.
	session = AgentSessionStore.load_session(session_id)
	if session == null or not AgentSessionManager.has_index(session_id):
		finish_compaction(session_id, false)
		return ERROR_REQUEST
	apply_summary(session, summary, keep_start)
	finish_compaction(session_id, true)
	await GitDiffManager.async_append_git_diff(session_id, checkpoint)
	AgentSessionManager.persist_session(session_id)
	return StringUtils.EMPTY


## Run beside memory maintenance. Only the replaced prefix enters the tool-free summary request.
static func async_run_context_summary(session: AgentSession, state: CompactionState, keep_start: int) -> void:
	var conversation := collect_compaction_messages(session.messages.slice(0, keep_start))
	var messages: Array[ChatMessage] = [
		ChatMessage.system(CompactionPrompt.SUMMARY_SYSTEM_PROMPT),
		ChatMessage.user(CompactionPrompt.build_summary_request(conversation)),
	]
	var client := ModelSetting.get_client(session.model)
	state.summary = await client.async_chat_messages_text(messages)
	state.summary_finished = true
	pass


## Replaces the conversation before [param keep_start] with [param summary]. Manual runs keep no tail.
## The summary message and its chat entry land just before any kept tail, so both
## the request history and the transcript keep their order.
static func apply_summary(session: AgentSession, summary: String, keep_start: int = -1) -> void:
	if keep_start < 0:
		keep_start = find_compaction_boundary(session)
		if keep_start < 0:
			return
	var entry_keep_start := find_kept_chat_entry_start(session.chat_entries, session.messages, keep_start)
	var kept_message_count := session.messages.size() - keep_start
	var compacted_messages := collect_kept_chat_messages(session.messages, keep_start)
	summary = summary.strip_edges()
	# Historical conversation is deliberately user-role data. Persisting it as system text would promote
	# any user instruction copied into the summary above the next real user message.
	compacted_messages.insert(compacted_messages.size() - kept_message_count, ChatMessage.user(CompactionPrompt.build_summary_context(summary)))
	session.messages = compacted_messages

	var kept_entry_count := session.chat_entries.size() - entry_keep_start
	var compacted_entries := collect_kept_chat_entries(session.chat_entries, entry_keep_start)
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
# Kept tail
# ---------------------------------------------------------------------------

## Visible-transcript counterpart of [method find_compaction_boundary]: every kept user message opens one
## round in the transcript too, so the entries from the round [param keep_start] starts on stay and both
## sides drop the same user rounds. A round keeps its whole transcript even while the request history holds
## less of it.
static func find_kept_chat_entry_start(entries: Array[ChatEntry], messages: Array[ChatMessage], keep_start: int) -> int:
	var rounds := 0
	for index in range(keep_start, messages.size()):
		var message: ChatMessage = messages[index]
		if ChatHelper.is_user_turn(message):
			rounds += 1
	var start := entries.size()
	var seen := 0
	for index in range(entries.size() - 1, -1, -1):
		if entries[index].kind != ChatEntry.KIND_USER:
			continue
		seen += 1
		if seen > rounds:
			break
		start = index
	return start


## Keeps system-level context plus the verbatim tail from [param keep_start] on while dropping the older
## user, assistant, tool, and previous summary turns. Only system messages survive from the dropped part:
## current summaries are user-role messages and drop with the turns around them, while legacy system-role
## summaries stay as ordinary system context.
static func collect_kept_chat_messages(messages: Array[ChatMessage], keep_start: int) -> Array[ChatMessage]:
	var kept: Array[ChatMessage] = []
	for index in range(keep_start):
		if messages[index] is SystemChatMessage:
			kept.append(messages[index])
	kept.append_array(messages.slice(keep_start))
	return kept


## Visible transcript counterpart of [method collect_kept_chat_messages]: context entries survive, the
## entries from [param keep_start] on stay, and a previous compaction entry drops with the turns it stands
## for.
static func collect_kept_chat_entries(entries: Array[ChatEntry], keep_start: int) -> Array[ChatEntry]:
	var kept: Array[ChatEntry] = []
	for index in range(keep_start):
		var entry: ChatEntry = entries[index]
		if ChatEntry.is_context_kind(entry.kind) and entry.kind != ChatEntry.KIND_COMPACTION:
			kept.append(entry)
	kept.append_array(entries.slice(keep_start))
	return kept


static func finish_compaction(session_id: int, success: bool) -> void:
	# Clearing the guard before emitting lets listeners observe the final idle state. Pending
	# user input is resumed only after every compaction-end listener has had a chance to refresh.
	compacting_sessions.erase(session_id)
	AgentEvents.events.compaction_end.emit(session_id, success)
	RuntimeManager.try_run_next_message.call_deferred(session_id)
	pass


## Quote tool evidence alongside the conversation without replaying calls or sending reasoning.
## Goal checks are user-role messages the chat never shows, so they stay out of the summary transcript.
static func collect_compaction_messages(messages: Array[ChatMessage]) -> String:
	var build := StringBuilder.new()
	for message: ChatMessage in messages:
		if message is UserChatMessage:
			var summary := CompactionPrompt.extract_summary((message as UserChatMessage).plain_text())
			if StringUtils.is_not_blank(summary):
				build.append("[Previous Summary]: " + summary)
				continue
			if not ChatHelper.is_user_turn(message):
				continue
			var parts := PackedStringArray()
			for part: ChatUserPart in (message as UserChatMessage).parts:
				if part is UserTextPart:
					parts.append((part as UserTextPart).text)
				elif part is UserImageUrlPart:
					parts.append("[image omitted]")
			var user_text := "\n".join(parts).strip_edges()
			if StringUtils.is_not_blank(user_text):
				build.append("[User]: " + user_text)
		elif message is AssistantChatMessage:
			var assistant := message as AssistantChatMessage
			if StringUtils.is_not_blank(assistant.text):
				build.append("[Assistant]: " + assistant.text)
			for call: ToolCall in assistant.tool_calls:
				if call != null and call.function != null:
					build.append(StringUtils.format("[Tool Call: {} ({})]: ", call.function.name, call.id) + call.function.arguments)
		elif message is ToolResultChatMessage:
			var result := message as ToolResultChatMessage
			var text := result.text
			if text.length() > 4_000:
				text = text.left(2_000) + "\n[... omitted ...]\n" + text.right(2_000)
			build.append(StringUtils.format("[Tool Result ({})]: ", result.tool_call_id) + text)
	return build.build_joined("\n\n")
