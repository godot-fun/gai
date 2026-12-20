static func prompt_token_estimate_includes_image_data_url_test() -> void:
	var message := UserChatMessage.new([ChatUserPart.image_url_part("a".repeat(40))])
	var session := AgentSession.new(1)
	session.messages.append(message)
	assert(session.get_prompt_tokens() == 10)
	pass


static func prompt_token_estimate_includes_assistant_text_test() -> void:
	var session := AgentSession.new(1)
	session.messages.append(ChatMessage.assistant("hello"))
	assert(session.get_prompt_tokens() == int(ceil(5.0 / 4.0)))
	pass


static func prompt_token_estimate_includes_tool_call_test() -> void:
	var tool_call := ToolCall.new()
	tool_call.id = "call-1"
	tool_call.function.name = "read"
	tool_call.function.arguments = "{}"
	var session := AgentSession.new(1)
	session.messages.append(ChatMessage.assistant_tool_calls([tool_call]))
	var characters := tool_call.function.name.length() + tool_call.function.arguments.length()
	assert(session.get_prompt_tokens() == int(ceil(float(characters) / 4.0)))
	pass


static func usage_ratio_uses_model_context_window_test() -> void:
	var session := AgentSession.new(1)
	var context_window := ModelSetting.get_context_window(session.model)
	session.usage.prompt_tokens = context_window / 2
	assert(is_equal_approx(session.get_usage_ratio(), 0.5))
	pass


## A provider that reports no usage still gets a ratio: the messages' character estimate stands in until
## an API response supplies authoritative tokens.
static func usage_ratio_estimates_without_reported_usage_test() -> void:
	var session := AgentSession.new(1)
	session.messages.append(ChatMessage.user("a".repeat(400)))
	assert(session.get_prompt_tokens() == 100)
	var context_window := ModelSetting.get_context_window(session.model)
	assert(is_equal_approx(session.get_usage_ratio(), 100.0 / float(context_window)))
	session.usage.prompt_tokens = context_window / 2
	assert(session.get_prompt_tokens() == context_window / 2)
	assert(is_equal_approx(session.get_usage_ratio(), 0.5))
	# A provider that reports only the response total still has its prompt tokens inferred from it.
	session.usage.prompt_tokens = 0
	session.usage.completion_tokens = 400
	session.usage.total_tokens = 1_000
	assert(session.get_prompt_tokens() == 600)
	pass


static func auto_compact_triggers_at_threshold_test() -> void:
	var original_enabled := AgentSetting.get_auto_compact_enabled()
	var original_ratio := AgentSetting.get_auto_compact_ratio()
	var original_rounds := AgentSetting.get_compact_keep_rounds()
	AgentSetting.set_auto_compact_enabled(true)
	AgentSetting.set_auto_compact_ratio(0.75)
	AgentSetting.set_compact_keep_rounds(1)
	var session := AgentSession.new(1)
	session.messages.append(ChatMessage.user("older question"))
	session.messages.append(ChatMessage.assistant("older answer"))
	session.messages.append(ChatMessage.user("question"))
	var context_window := ModelSetting.get_context_window(session.model)
	session.usage.prompt_tokens = int(context_window * 0.74)
	assert(not CompactionManager.should_auto_compact(session))
	session.usage.prompt_tokens = int(context_window * 0.75)
	assert(CompactionManager.should_auto_compact(session))
	AgentSetting.set_auto_compact_enabled(false)
	assert(not CompactionManager.should_auto_compact(session))
	AgentSetting.set_auto_compact_enabled(original_enabled)
	AgentSetting.set_auto_compact_ratio(original_ratio)
	AgentSetting.set_compact_keep_rounds(original_rounds)
	pass


static func auto_compact_needs_history_and_usage_test() -> void:
	var original_enabled := AgentSetting.get_auto_compact_enabled()
	var original_rounds := AgentSetting.get_compact_keep_rounds()
	AgentSetting.set_auto_compact_enabled(true)
	AgentSetting.set_compact_keep_rounds(1)
	var session := AgentSession.new(1)
	# No conversation and no usage yet.
	assert(not CompactionManager.should_auto_compact(session))
	session.usage.prompt_tokens = ModelSetting.get_context_window(session.model)
	# Only the kept round: nothing older for the summary to read.
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user("question"))
	assert(not CompactionManager.should_auto_compact(session))
	# One older round beside the kept one.
	session.messages.insert(1, ChatMessage.user("older question"))
	assert(CompactionManager.should_auto_compact(session))
	# Two kept rounds swallow both of them; a third round is what makes a history older than the kept ones.
	AgentSetting.set_compact_keep_rounds(2)
	assert(not CompactionManager.should_auto_compact(session))
	session.messages.insert(1, ChatMessage.user("oldest question"))
	assert(CompactionManager.should_auto_compact(session))
	# A stored summary is not a user round, so it never counts as older conversation.
	var summarized := AgentSession.new(2)
	summarized.usage.prompt_tokens = ModelSetting.get_context_window(summarized.model)
	summarized.messages.append(ChatMessage.system("system"))
	summarized.messages.append(ChatMessage.user(CompactionPrompt.build_summary_context("old summary")))
	summarized.messages.append(ChatMessage.user("question"))
	AgentSetting.set_compact_keep_rounds(1)
	assert(not CompactionManager.should_auto_compact(summarized))
	AgentSetting.set_auto_compact_enabled(original_enabled)
	AgentSetting.set_compact_keep_rounds(original_rounds)
	pass


static func collect_kept_chat_messages_keeps_recent_rounds_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user("old question"),
		ChatMessage.assistant("old answer"),
		ChatMessage.user("new question"),
		ChatMessage.assistant("new answer"),
	]
	var kept := CompactionManager.collect_kept_chat_messages(messages, 1)
	assert(kept.size() == 3)
	assert((kept[0] as SystemChatMessage).text == "system")
	assert(((kept[1] as UserChatMessage).parts[0] as UserTextPart).text == "new question")
	assert((kept[2] as AssistantChatMessage).text == "new answer")
	assert(CompactionManager.collect_kept_chat_messages(messages, 0).size() == 1)
	assert(CompactionManager.collect_kept_chat_messages(messages, 2).size() == 5)
	pass


static func collect_kept_chat_messages_keeps_tool_round_whole_test() -> void:
	var tool_call := ToolCall.new()
	tool_call.id = "call-1"
	tool_call.function.name = "read"
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user("first"),
		ChatMessage.assistant("first answer"),
		ChatMessage.user("second"),
		ChatMessage.assistant_tool_calls([tool_call]),
		ChatMessage.tool_result("call-1", "ok"),
	]
	var kept := CompactionManager.collect_kept_chat_messages(messages, 1)
	assert(kept.size() == 4)
	assert(kept[0] is SystemChatMessage)
	assert(kept[1] is UserChatMessage)
	assert(kept[2] is AssistantChatMessage)
	assert(kept[3] is ToolResultChatMessage)
	pass


## A previous summary is replaced, not kept: the newest rounds still start at a real user message.
static func collect_kept_chat_messages_keeps_rounds_past_compaction_summary_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user(CompactionPrompt.build_summary_context("old summary")),
		ChatMessage.user("new question"),
		ChatMessage.assistant("new answer"),
	]
	var kept := CompactionManager.collect_kept_chat_messages(messages, 1)
	assert(kept.size() == 3)
	assert((kept[0] as SystemChatMessage).text == "system")
	assert(((kept[1] as UserChatMessage).parts[0] as UserTextPart).text == "new question")
	pass


static func collect_kept_chat_entries_keeps_recent_rounds_test() -> void:
	var entries: Array[ChatEntry] = [
		ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"),
		ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "old question"),
		ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "old answer"),
		ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "new question"),
		ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "new answer"),
	]
	var compacted := CompactionManager.collect_kept_chat_entries(entries, 1)
	assert(compacted.size() == 3)
	assert(compacted[0].kind == ChatEntry.KIND_SYSTEM)
	assert(compacted[1].body == "new question")
	assert(compacted[2].body == "new answer")
	pass


## The configured rounds are kept verbatim whatever their size: no context share trims the tail.
static func apply_summary_keeps_configured_rounds_verbatim_test() -> void:
	var original_rounds := AgentSetting.get_compact_keep_rounds()
	var original_memory := AgentSetting.get_memory_in_prompt_enabled()
	AgentSetting.set_compact_keep_rounds(2)
	AgentSetting.set_memory_in_prompt_enabled(false)
	var session := AgentSession.new(8)
	session.messages.append(ChatMessage.user("a".repeat(500)))
	session.messages.append(ChatMessage.assistant("a".repeat(500)))
	session.messages.append(ChatMessage.user("b".repeat(400)))
	session.messages.append(ChatMessage.assistant("b".repeat(400)))
	session.messages.append(ChatMessage.user("c".repeat(150)))
	session.messages.append(ChatMessage.assistant("c".repeat(150)))
	CompactionManager.apply_summary(session, "summary")
	AgentSetting.set_compact_keep_rounds(original_rounds)
	AgentSetting.set_memory_in_prompt_enabled(original_memory)
	assert(session.messages.size() == 5)
	assert(CompactionPrompt.is_compaction_message(session.messages[0]))
	assert(((session.messages[1] as UserChatMessage).parts[0] as UserTextPart).text == "b".repeat(400))
	assert(((session.messages[3] as UserChatMessage).parts[0] as UserTextPart).text == "c".repeat(150))
	pass


static func apply_summary_keeps_recent_round_and_orders_summary_test() -> void:
	var original_rounds := AgentSetting.get_compact_keep_rounds()
	var original_memory := AgentSetting.get_memory_in_prompt_enabled()
	AgentSetting.set_compact_keep_rounds(1)
	AgentSetting.set_memory_in_prompt_enabled(false)
	var session := AgentSession.new(7)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user("old question"))
	session.messages.append(ChatMessage.assistant("old answer"))
	session.messages.append(ChatMessage.user("new question"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "old question"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "old answer"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "new question"))
	CompactionManager.apply_summary(session, "summary")
	AgentSetting.set_compact_keep_rounds(original_rounds)
	AgentSetting.set_memory_in_prompt_enabled(original_memory)
	assert(session.messages.size() == 3)
	assert((session.messages[0] as SystemChatMessage).text == "system")
	assert(CompactionPrompt.is_compaction_message(session.messages[1]))
	assert(session.messages[2] is UserChatMessage)
	assert(session.chat_entries.size() == 3)
	assert(session.chat_entries[0].kind == ChatEntry.KIND_SYSTEM)
	assert(session.chat_entries[1].kind == ChatEntry.KIND_COMPACTION)
	assert(session.chat_entries[2].kind == ChatEntry.KIND_USER)
	pass
