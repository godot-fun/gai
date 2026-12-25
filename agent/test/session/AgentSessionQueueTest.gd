## Unit coverage for persisted per-session drafts and pending message order.

static func session_total_usage_test() -> void:
	var session := AgentSessionStore.create_session()
	# Loads PriceManager's static event wiring before the events fire.
	assert(PriceManager.format_total_cost(session).is_empty())
	var usage := OpenAiUsage.new()
	usage.prompt_tokens = 100
	usage.completion_tokens = 10
	usage.prompt_cache_hit_tokens = 75
	usage.prompt_cache_miss_tokens = 25
	AgentEvents.events.message_complete.emit(session.id, usage)
	var second := OpenAiUsage.new()
	second.prompt_tokens = 200
	second.completion_tokens = 20
	second.total_tokens = 220
	AgentEvents.events.message_complete.emit(session.id, second)
	AgentEvents.events.message_complete.emit(session.id, OpenAiUsage.new())
	AgentSessionStore.sessions.remove(session.id)
	assert(session.usage.prompt_tokens == 200)
	var snapshot := session.deep_clone()
	session.total_usage.add(usage)
	var restored: AgentSession = JsonUtils.json_to_object(JsonUtils.object_to_json(snapshot), AgentSession)
	assert(restored.total_usage.prompt_tokens == 300)
	assert(restored.total_usage.completion_tokens == 30)
	assert(restored.total_usage.total_tokens == 330)
	assert(is_equal_approx(restored.total_usage.get_cache_hit_rate(), 0.75))
	var legacy: AgentSession = JsonUtils.json_to_object('{"id":42,"usage":{"prompt_tokens":123}}', AgentSession)
	assert(legacy.usage.prompt_tokens == 123 and not legacy.total_usage.has_data())
	pass


## One round sums every main-agent request while session usage keeps only the newest request.
static func session_round_usage_test() -> void:
	var session := AgentSessionStore.create_session()
	assert(PriceManager.format_total_cost(session).is_empty())
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "question")
	var first := OpenAiUsage.new()
	first.prompt_tokens = 100
	first.completion_tokens = 10
	first.total_tokens = 110
	first.prompt_cache_hit_tokens = 75
	first.prompt_cache_miss_tokens = 25
	AgentEvents.events.message_complete.emit(session.id, first)
	var second := OpenAiUsage.new()
	second.prompt_tokens = 200
	second.completion_tokens = 20
	second.total_tokens = 220
	second.prompt_cache_hit_tokens = 150
	second.prompt_cache_miss_tokens = 50
	AgentEvents.events.message_complete.emit(session.id, second)
	assert(session.usage.prompt_tokens == 200)
	assert(session.round_usage.prompt_tokens == 300)
	assert(session.round_usage.completion_tokens == 30)
	assert(session.total_usage.prompt_tokens == 300)
	var restored: AgentSession = JsonUtils.json_to_object(JsonUtils.object_to_json(session.deep_clone()), AgentSession)
	assert(restored.round_usage.prompt_tokens == 300)
	assert(restored.round_usage.prompt_cache_miss_tokens == 75)
	AgentSessionStore.sessions.remove(session.id)
	pass


## Deleting a user entry truncates the chat and clears all usage totals.
static func delete_chat_entry_clears_session_usage_test() -> void:
	var session := AgentSessionStore.create_session()
	assert(PriceManager.format_total_cost(session).is_empty())
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user("first"))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "first")
	var first := OpenAiUsage.new()
	first.prompt_tokens = 100
	first.completion_tokens = 10
	first.total_tokens = 110
	AgentEvents.events.message_complete.emit(session.id, first)
	session.messages.append(ChatMessage.user("second"))
	var second_entry := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "second")
	var second := OpenAiUsage.new()
	second.prompt_tokens = 200
	second.completion_tokens = 20
	second.total_tokens = 220
	AgentEvents.events.message_complete.emit(session.id, second)
	assert(session.total_usage.prompt_tokens == 300)
	assert(session.round_usage.prompt_tokens == 200)
	AgentSessionManager.delete_chat_from_entry(session.id, second_entry)
	assert(session.chat_entries.size() == 1)
	assert(session.messages.size() == 2)
	assert(not session.total_usage.has_data())
	assert(not session.round_usage.has_data())
	assert(not session.usage.has_data())
	AgentSessionStore.sessions.remove(session.id)
	pass


## Deleting a single non-user entry leaves the session's usage totals alone.
static func delete_other_entry_keeps_session_usage_test() -> void:
	var session := AgentSessionStore.create_session()
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user("question"))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "question")
	var error_entry := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_ERROR, ChatEntry.TITLE_ERROR, "boom")
	var usage := OpenAiUsage.new()
	usage.prompt_tokens = 60
	usage.completion_tokens = 6
	usage.total_tokens = 66
	AgentEvents.events.message_complete.emit(session.id, usage)
	AgentSessionManager.delete_chat_from_entry(session.id, error_entry)
	assert(session.chat_entries.size() == 1)
	assert(session.total_usage.prompt_tokens == 60)
	assert(session.round_usage.prompt_tokens == 60)
	assert(session.usage.prompt_tokens == 60)
	AgentSessionStore.sessions.remove(session.id)
	pass


static func session_messages_save_shape_roundtrip_test() -> void:
	var tool_call := ToolCall.new()
	tool_call.id = "call-1"
	tool_call.function.name = "read"
	tool_call.function.arguments = "{}"
	var session := AgentSession.new(99)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(UserChatMessage.with_text_and_data_url("see image", "data:image/png;base64,QQ=="))
	session.messages.append(ChatMessage.assistant_tool_calls([tool_call], "hi", "think"))
	session.messages.append(ChatMessage.tool_result("call-1", "ok"))
	var json := JsonUtils.object_to_json(session)
	var restored: AgentSession = JsonUtils.json_to_object(json, AgentSession)
	assert(restored != null)
	assert(restored.messages.size() == session.messages.size())
	assert((restored.messages[0] as SystemChatMessage).text == "system")
	assert((restored.messages[1] as UserChatMessage).first_image_data_url().begins_with("data:image/png;base64,"))
	assert((restored.messages[2] as AssistantChatMessage).tool_calls.size() == 1)
	assert((restored.messages[3] as ToolResultChatMessage).text == "ok")
	pass


static func context_images_trim_on_turn_start_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.get_or_create_runtime(session.id)
	var messages := session.messages
	for i in 36:
		messages.append(UserChatMessage.with_text_and_data_url(str(i), "data:image/png;base64,QQ=="))
	AgentEvents.events.turn_start.emit(session.id)
	assert(not (messages[0] as UserChatMessage).first_image_data_url().is_empty())
	for i in range(36, 40):
		messages.append(UserChatMessage.with_text_and_data_url(str(i), "data:image/png;base64,QQ=="))
	AgentEvents.events.turn_start.emit(session.id)
	assert(messages.size() == 40)
	for i in messages.size():
		var user := messages[i] as UserChatMessage
		assert(user.first_image_data_url().is_empty() == (i < 36))
		assert((user.parts[0] as UserTextPart).text == str(i))
	AgentEvents.events.turn_start.emit(session.id)
	assert(not (messages[36] as UserChatMessage).first_image_data_url().is_empty())
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.sessions.remove(session.id)
	pass


static func session_queue_json_round_trip_test() -> void:
	var session := AgentSession.new(42)
	session.draft_text = "unfinished draft"
	session.pending_messages.append("second turn")
	session.pending_messages.append("third turn")
	var json := JsonUtils.object_to_json(session)
	var restored: AgentSession = JsonUtils.json_to_object(json, AgentSession)
	assert(restored != null)
	assert(restored.draft_text == "unfinished draft")
	assert(restored.pending_messages.size() == 2)
	assert(restored.pending_messages[0] == "second turn")
	assert(restored.pending_messages[1] == "third turn")
	pass


static func pending_message_delete_keeps_fifo_order_test() -> void:
	var session := AgentSession.new(42)
	session.pending_messages.append("one")
	session.pending_messages.append("two")
	session.pending_messages.append("three")
	session.pending_messages.remove_at(session.pending_messages.find("two"))
	assert(session.pending_messages.size() == 2)
	assert(session.pending_messages[0] == "one")
	assert(session.pending_messages[1] == "three")
	pass


static func duplicate_message_delete_removes_first_match_test() -> void:
	var pending: Array[String] = ["same", "middle", "same"]
	pending.remove_at(pending.find("same"))
	assert(pending == ["middle", "same"])
	pass


static func chat_list_cache_removes_one_entry_test() -> void:
	var cache := ChatListCache.new()
	var container := MarginContainer.new()
	var chat_list := cache.show(42, container)
	for index in range(4):
		var bubble := Control.new()
		bubble.name = "Bubble%d" % index
		chat_list.add_child(bubble)
	cache.remove_entries(42, 1, false)
	assert(chat_list.get_child_count() == 3)
	assert(chat_list.get_child(0).name == "Bubble0")
	assert(chat_list.get_child(1).name == "Bubble2")
	assert(chat_list.get_child(2).name == "Bubble3")
	container.free()
	pass


static func chat_list_cache_removes_entries_from_index_test() -> void:
	var cache := ChatListCache.new()
	var container := MarginContainer.new()
	var chat_list := cache.show(42, container)
	for index in range(4):
		var bubble := Control.new()
		bubble.name = "Bubble%d" % index
		chat_list.add_child(bubble)
	cache.remove_entries(42, 1, true)
	assert(chat_list.get_child_count() == 1)
	assert(chat_list.get_child(0).name == "Bubble0")
	container.free()
	pass


## Memory is the app's, not the workspace's: the index is generated from the `.memory/` folder in the app
## dir, and every row links the absolute file there, since tool paths resolve against the workspace.
static func memory_prompt_reads_app_memory_test() -> void:
	MemoryManager.ensure_memory_files()
	var summaries := MemoryManager.get_summaries()
	assert(summaries.size() > 0)
	var context := MemoryPrompt.get_memory_context()
	assert(StringUtils.is_not_blank(context))
	assert(context.contains(summaries[0].path))
	pass


static func compaction_keeps_only_context_entries_test() -> void:
	var entries: Array[ChatEntry] = [
		ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"),
		ChatEntry.new(ChatEntry.KIND_MEMORY, ChatEntry.TITLE_MEMORY, "memory"),
		ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "question"),
		ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "answer"),
		ChatEntry.new(ChatEntry.KIND_COMPACTION, ChatEntry.TITLE_COMPACTION, "old summary"),
	]
	var compacted := CompactionManager.collect_kept_chat_entries(entries, entries.size())
	assert(compacted.size() == 2)
	assert(compacted[0].kind == ChatEntry.KIND_SYSTEM)
	assert(compacted[1].kind == ChatEntry.KIND_MEMORY)
	pass


static func compaction_replaces_previous_summary_message_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		# Legacy system-role summaries are ordinary system context now; only the current user-role protocol
		# is recognized and replaced.
		ChatMessage.system(CompactionPrompt.build_summary_context("old summary")),
		ChatMessage.user(CompactionPrompt.build_summary_context("newer summary")),
		ChatMessage.user("new question"),
	]
	var kept := CompactionManager.collect_kept_chat_messages(messages, messages.size())
	assert(kept.size() == 2)
	assert((kept[0] as SystemChatMessage).text == "system")
	assert((kept[1] as SystemChatMessage).text == CompactionPrompt.build_summary_context("old summary"))
	pass


static func compaction_entry_resolves_to_summary_message_test() -> void:
	var session := AgentSession.new(42)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user(CompactionPrompt.build_summary_context("summary")))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_COMPACTION, ChatEntry.TITLE_COMPACTION, "summary"))
	assert(AgentSessionManager.message_index_for_chat_entry(session, 1) == 1)
	pass


## After compaction the summary is user-role history without a user entry; the first user entry of the
## kept tail must resolve to its own message, not to the summary slot.
static func user_entry_after_compaction_resolves_to_its_message_test() -> void:
	var session := AgentSession.new(42)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user(CompactionPrompt.build_summary_context("summary")))
	session.messages.append(ChatMessage.user("question"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_COMPACTION, ChatEntry.TITLE_COMPACTION, "summary"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "question"))
	assert(AgentSessionManager.message_index_for_chat_entry(session, 2) == 2)
	pass


## A context entry keeps the text it injected, so a prompt that has since been regenerated — a skill
## index after a workspace switch or a skill edit — still resolves to its message instead of orphaning it.
static func stale_context_prompt_still_resolves_its_message_test() -> void:
	var session := AgentSession.new(42)
	session.messages.append(ChatMessage.system("skill index of the old workspace"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SKILL, ChatEntry.TITLE_SKILL, "skill index of the old workspace"))
	assert(SkillPrompt.get_skill_context() != session.chat_entries[0].body)
	assert(AgentSessionManager.message_index_for_chat_entry(session, 0) == 0)
	pass


static func system_entry_resolves_to_system_message_test() -> void:
	var session := AgentSession.new(42)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.system("memory"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"))
	assert(AgentSessionManager.message_index_for_chat_entry(session, 0) == 0)
	pass


static func compaction_message_identification_test() -> void:
	# Only the current, complete user-role wrapper is internal compaction context.
	assert(not CompactionPrompt.is_compaction_message(ChatMessage.system(CompactionPrompt.build_summary_context("summary"))))
	assert(CompactionPrompt.is_compaction_message(ChatMessage.user(CompactionPrompt.build_summary_context("summary"))))
	assert(not CompactionPrompt.is_compaction_message(ChatMessage.user(CompactionPrompt.SUMMARY_PREFIX + "\nsummary")))
	assert(not CompactionPrompt.is_compaction_message(ChatMessage.user(CompactionPrompt.SUMMARY_CONTEXT_PREFIX + "summary")))
	assert(not CompactionPrompt.is_compaction_message(ChatMessage.system("normal system context")))
	assert(not CompactionPrompt.is_compaction_message(ChatMessage.user("normal user message")))
	pass


static func compaction_extract_summary_test() -> void:
	var summary := "previous work with an internal </summary> marker"
	assert(CompactionPrompt.extract_summary(CompactionPrompt.build_summary_context(summary)) == summary)
	assert(CompactionPrompt.extract_summary(CompactionPrompt.SUMMARY_PREFIX + "\nlegacy summary") == StringUtils.EMPTY)
	assert(CompactionPrompt.extract_summary(CompactionPrompt.SUMMARY_CONTEXT_PREFIX + summary) == StringUtils.EMPTY)
	assert(CompactionPrompt.extract_summary(summary + CompactionPrompt.SUMMARY_CONTEXT_SUFFIX) == StringUtils.EMPTY)
	pass


## Compaction replaces the stale memory message with the index the app's `.memory/` folder yields now, and
## it does so before the session-change notification — so observers rebuild the transcript from fresh text.
static func compaction_refreshes_memory_before_notification_test() -> void:
	MemoryManager.ensure_memory_files()
	var refreshed_context := MemoryPrompt.get_memory_context()
	var previous_context := "stale memory snapshot"
	var session := AgentSession.new(42)
	session.messages.append(ChatMessage.system(previous_context))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_MEMORY, ChatEntry.TITLE_MEMORY, previous_context))
	ContextInjectionManager.refresh_memory_after_compaction(session)
	assert((session.messages[0] as SystemChatMessage).text == refreshed_context)
	assert(session.chat_entries[0].body == refreshed_context)
	pass


static func memory_messages_drop_thinking_and_tool_protocol_test() -> void:
	var tool_call := ToolCall.new()
	tool_call.id = "call-1"
	tool_call.function.name = "read"
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user(CompactionPrompt.build_summary_context("previous work")),
		ChatMessage.user("   "),
		ChatMessage.user(" question "),
		ChatMessage.assistant_tool_calls([tool_call], "", "private thinking"),
		ChatMessage.tool_result("call-1", "test passed"),
		ChatMessage.assistant("answer", "more private thinking"),
	]
	var memory_messages := MemoryManager.collect_memory_messages(messages)
	assert(memory_messages.size() == 3)
	assert(memory_messages[0].role == ChatMessage.ROLE_USER)
	assert(((memory_messages[0] as UserChatMessage).parts[0] as UserTextPart).text == MemoryPrompt.build_previous_context("previous work"))
	assert(memory_messages[1].role == ChatMessage.ROLE_USER and ((memory_messages[1] as UserChatMessage).parts[0] as UserTextPart).text == "question")
	assert(memory_messages[2] is AssistantChatMessage)
	var answer := memory_messages[2] as AssistantChatMessage
	assert(answer.text == "answer")
	assert(answer.reasoning_content.is_empty())
	assert(answer.tool_calls.is_empty())
	pass
