static func prompt_token_estimate_per_image_test() -> void:
	var message := UserChatMessage.new([ChatUserPart.image_url_part("a"), ChatUserPart.image_url_part("b".repeat(40))])
	var session := AgentSession.new(1)
	session.messages.append(message)
	assert(session.get_prompt_tokens() == 2_000)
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
	var original_window := shrink_context_window(1_000)
	AgentSetting.set_auto_compact_enabled(true)
	AgentSetting.set_auto_compact_ratio(0.8)
	var session := AgentSession.new(1)
	# One round over the tail budget — half of the 800-token threshold — gives the summary something to read.
	session.messages.append(ChatMessage.user("question"))
	session.messages.append(ChatMessage.assistant("x".repeat(2_000)))
	var context_window := ModelSetting.get_context_window(session.model)
	session.usage.prompt_tokens = int(context_window * 0.79)
	assert(not CompactionManager.should_auto_compact(session))
	session.usage.prompt_tokens = int(context_window * 0.8)
	assert(CompactionManager.should_auto_compact(session))
	AgentSetting.set_auto_compact_enabled(false)
	assert(not CompactionManager.should_auto_compact(session))
	AgentSetting.set_auto_compact_enabled(original_enabled)
	AgentSetting.set_auto_compact_ratio(original_ratio)
	ModelSetting.get_active_profile().context_window = original_window
	pass


static func auto_compact_needs_droppable_conversation_test() -> void:
	var original_enabled := AgentSetting.get_auto_compact_enabled()
	var original_ratio := AgentSetting.get_auto_compact_ratio()
	var original_window := shrink_context_window(1_000)
	AgentSetting.set_auto_compact_enabled(true)
	AgentSetting.set_auto_compact_ratio(0.7)
	var session := AgentSession.new(1)
	# No conversation and no usage yet.
	assert(not CompactionManager.should_auto_compact(session))
	session.usage.prompt_tokens = ModelSetting.get_context_window(session.model)
	# The whole conversation fits the tail budget, so nothing is left to replace with a summary.
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user("question"))
	assert(not CompactionManager.should_auto_compact(session))
	# An answer over that budget is what makes the session compactable.
	session.messages.append(ChatMessage.assistant("x".repeat(2_000)))
	assert(CompactionManager.should_auto_compact(session))
	# A stored summary is not a user round, and replacing it with another summary would drop nothing the
	# model could not already read, so it never makes a compaction worth running.
	var summarized := AgentSession.new(2)
	summarized.usage.prompt_tokens = ModelSetting.get_context_window(summarized.model)
	summarized.messages.append(ChatMessage.system("system"))
	summarized.messages.append(ChatMessage.user(CompactionPrompt.build_summary_context("old summary")))
	summarized.messages.append(ChatMessage.user("question"))
	assert(not CompactionManager.should_auto_compact(summarized))
	AgentSetting.set_auto_compact_enabled(original_enabled)
	AgentSetting.set_auto_compact_ratio(original_ratio)
	ModelSetting.get_active_profile().context_window = original_window
	pass


static func manual_compaction_below_tail_budget_test() -> void:
	var session := AgentSession.new(1)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user(CompactionPrompt.build_summary_context("previous")))
	session.messages.append(ChatMessage.user(GoalManager.CHECK_MESSAGE))
	assert(CompactionManager.find_manual_compaction_boundary(session) == -1)
	session.messages.pop_back()
	session.messages.append(ChatMessage.user("question"))
	session.messages.append(ChatMessage.assistant("answer"))
	assert(CompactionManager.find_compaction_boundary(session) == -1)
	assert(CompactionManager.find_manual_compaction_boundary(session) == session.messages.size())
	session.messages.append(ChatMessage.user("follow-up"))
	session.messages.append(ChatMessage.assistant("reply"))
	assert(CompactionManager.find_compaction_boundary(session) == -1)
	assert(CompactionManager.find_manual_compaction_boundary(session) == session.messages.size())
	pass


static func manual_compaction_replaces_all_rounds_and_previous_summary_test() -> void:
	var session := AgentSession.new(1)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user(CompactionPrompt.build_summary_context("previous")))
	session.messages.append(ChatMessage.user("first"))
	session.messages.append(ChatMessage.assistant("x".repeat(4_000)))
	session.messages.append(ChatMessage.user("latest"))
	session.messages.append(ChatMessage.assistant("reply"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_COMPACTION, ChatEntry.TITLE_COMPACTION, "previous"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "first"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "x".repeat(4_000)))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "latest"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "reply"))
	var original_window := shrink_context_window(1_000)
	var automatic := CompactionManager.find_compaction_boundary(session)
	var manual := CompactionManager.find_manual_compaction_boundary(session)
	ModelSetting.get_active_profile().context_window = original_window
	assert(automatic == 4)
	assert(manual == session.messages.size())
	var original_memory := AgentSetting.get_memory_in_prompt_enabled()
	AgentSetting.set_memory_in_prompt_enabled(false)
	CompactionManager.apply_summary(session, "merged", manual)
	AgentSetting.set_memory_in_prompt_enabled(original_memory)
	assert(session.messages.size() == 2)
	assert(session.messages[0] is SystemChatMessage)
	assert(CompactionPrompt.extract_summary((session.messages[1] as UserChatMessage).plain_text()) == "merged")
	assert(session.chat_entries.size() == 2)
	assert(session.chat_entries[0].kind == ChatEntry.KIND_SYSTEM)
	assert(session.chat_entries[1].kind == ChatEntry.KIND_COMPACTION)
	assert(session.chat_entries[1].body == "merged")
	assert(CompactionManager.find_manual_compaction_boundary(session) == -1)
	pass


static func boundary_for_budget(messages: Array[ChatMessage], budget: int) -> int:
	var share := AgentSetting.get_auto_compact_ratio() * CompactionManager.KEEP_TAIL_BUDGET_SHARE
	var original_window := shrink_context_window(maxi(1, ceili(budget / share)))
	var session := AgentSession.new(1)
	session.messages = messages
	var boundary := CompactionManager.find_compaction_boundary(session)
	ModelSetting.get_active_profile().context_window = original_window
	return boundary


## The verbatim tail starts at the newest user round whose messages fit the budget, so the rounds before it
## are what the summary replaces.
static func compaction_boundary_keeps_rounds_that_fit_the_budget_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user("old question"),
		ChatMessage.assistant("old answer"),
		ChatMessage.user("new question"),
		ChatMessage.assistant("new answer"),
	]
	# Each round costs 6 tokens, and the system message never counts as a round.
	assert(boundary_for_budget(messages, 6) == 3)
	assert(boundary_for_budget(messages, 12) == -1)
	assert(boundary_for_budget(messages, 0) == messages.size())
	var kept := CompactionManager.collect_kept_chat_messages(messages, 3)
	assert(kept.size() == 3)
	assert((kept[0] as SystemChatMessage).text == "system")
	assert(((kept[1] as UserChatMessage).parts[0] as UserTextPart).text == "new question")
	assert((kept[2] as AssistantChatMessage).text == "new answer")
	# A tail starting at the message count keeps the system context alone.
	assert(CompactionManager.collect_kept_chat_messages(messages, messages.size()).size() == 1)
	pass


## Goal checks are hidden user-role messages, so the summary transcript must not quote them as user speech.
static func collect_compaction_messages_skips_goal_checks_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.user("task"),
		ChatMessage.assistant("part one"),
		ChatMessage.user(GoalManager.CHECK_MESSAGE),
		ChatMessage.assistant("part two"),
	]
	var conversation := CompactionManager.collect_compaction_messages(messages)
	assert(conversation.contains("[User]: task"))
	assert(not conversation.contains(GoalManager.CHECK_PREFIX))
	assert(conversation.contains("[Assistant]: part one"))
	assert(conversation.contains("[Assistant]: part two"))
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
	# The tail starts at the round's user message, so the tool call and its result stay together.
	var kept := CompactionManager.collect_kept_chat_messages(messages, 3)
	assert(kept.size() == 4)
	assert(kept[0] is SystemChatMessage)
	assert(kept[1] is UserChatMessage)
	assert(kept[2] is AssistantChatMessage)
	assert(kept[3] is ToolResultChatMessage)
	pass


## A previous summary is replaced, not kept: it is no round, so the tail starts at the newest real user
## message whatever the budget.
static func collect_kept_chat_messages_keeps_rounds_past_compaction_summary_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user(CompactionPrompt.build_summary_context("old summary")),
		ChatMessage.user("new question"),
		ChatMessage.assistant("new answer"),
	]
	assert(boundary_for_budget(messages, 1_000) == -1)
	var kept := CompactionManager.collect_kept_chat_messages(messages, 2)
	assert(kept.size() == 3)
	assert((kept[0] as SystemChatMessage).text == "system")
	assert(((kept[1] as UserChatMessage).parts[0] as UserTextPart).text == "new question")
	pass


## The transcript trims the same user rounds the messages keep, and a kept round keeps its whole transcript.
static func find_kept_chat_entry_start_matches_kept_rounds_test() -> void:
	var entries: Array[ChatEntry] = [
		ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"),
		ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "old question"),
		ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "old answer"),
		ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "new question"),
		ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "new answer"),
	]
	var messages: Array[ChatMessage] = [
		ChatMessage.user("old question"),
		ChatMessage.assistant("old answer"),
		ChatMessage.user("new question"),
		ChatMessage.assistant("new answer"),
	]
	# Only the newest round's messages are kept, so only its entries stay beside the system context.
	assert(CompactionManager.find_kept_chat_entry_start(entries, messages, 2) == 3)
	var compacted := CompactionManager.collect_kept_chat_entries(entries, 3)
	assert(compacted.size() == 3)
	assert(compacted[0].kind == ChatEntry.KIND_SYSTEM)
	assert(compacted[1].body == "new question")
	assert(compacted[2].body == "new answer")
	pass


## The newest rounds are kept whole and verbatim while they fit the tail budget, which is a share of the
## context window rather than a round count.
static func apply_summary_keeps_rounds_that_fit_the_tail_test() -> void:
	var original_memory := AgentSetting.get_memory_in_prompt_enabled()
	var original_ratio := AgentSetting.get_auto_compact_ratio()
	var original_window := shrink_context_window(1_000)
	AgentSetting.set_memory_in_prompt_enabled(false)
	AgentSetting.set_auto_compact_ratio(0.7)
	var session := AgentSession.new(8)
	session.messages.append(ChatMessage.user("a".repeat(500)))
	session.messages.append(ChatMessage.assistant("a".repeat(500)))
	session.messages.append(ChatMessage.user("b".repeat(400)))
	session.messages.append(ChatMessage.assistant("b".repeat(400)))
	session.messages.append(ChatMessage.user("c".repeat(150)))
	session.messages.append(ChatMessage.assistant("c".repeat(150)))
	session.total_usage.prompt_tokens = 12345
	CompactionManager.apply_summary(session, "summary")
	assert(session.total_usage.prompt_tokens == 12345)
	assert(not session.usage.has_data())
	AgentSetting.set_memory_in_prompt_enabled(original_memory)
	AgentSetting.set_auto_compact_ratio(original_ratio)
	ModelSetting.get_active_profile().context_window = original_window
	assert(session.messages.size() == 5)
	assert(CompactionPrompt.is_compaction_message(session.messages[0]))
	assert(((session.messages[1] as UserChatMessage).parts[0] as UserTextPart).text == "b".repeat(400))
	assert(((session.messages[3] as UserChatMessage).parts[0] as UserTextPart).text == "c".repeat(150))
	pass


static func apply_summary_keeps_recent_round_and_orders_summary_test() -> void:
	var original_memory := AgentSetting.get_memory_in_prompt_enabled()
	var original_ratio := AgentSetting.get_auto_compact_ratio()
	var original_window := shrink_context_window(1_000)
	AgentSetting.set_memory_in_prompt_enabled(false)
	AgentSetting.set_auto_compact_ratio(0.7)
	var session := AgentSession.new(7)
	session.messages.append(ChatMessage.system("system"))
	session.messages.append(ChatMessage.user("old question"))
	session.messages.append(ChatMessage.assistant("o".repeat(2_000)))
	session.messages.append(ChatMessage.user("new question"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "system"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "old question"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "old answer"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "new question"))
	CompactionManager.apply_summary(session, "summary")
	AgentSetting.set_memory_in_prompt_enabled(original_memory)
	AgentSetting.set_auto_compact_ratio(original_ratio)
	ModelSetting.get_active_profile().context_window = original_window
	assert(session.messages.size() == 3)
	assert((session.messages[0] as SystemChatMessage).text == "system")
	assert(CompactionPrompt.is_compaction_message(session.messages[1]))
	assert(session.messages[2] is UserChatMessage)
	assert(session.chat_entries.size() == 3)
	assert(session.chat_entries[0].kind == ChatEntry.KIND_SYSTEM)
	assert(session.chat_entries[1].kind == ChatEntry.KIND_COMPACTION)
	assert(session.chat_entries[2].kind == ChatEntry.KIND_USER)
	pass


## Over the tail budget the kept rounds shrink whole: the older round joins the summary, and one round over
## the budget alone is summarized whole so the run continues from the summary.
static func kept_tail_budget_drops_whole_rounds_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user("a".repeat(4000)),
		ChatMessage.assistant("b".repeat(4000)),
		ChatMessage.user("c".repeat(40)),
		ChatMessage.assistant("d".repeat(40)),
	]
	# 100 tokens fit the newest round alone; 3000 tokens fit both rounds.
	assert(boundary_for_budget(messages, 100) == 3)
	assert(boundary_for_budget(messages, 3_000) == -1)
	var kept := CompactionManager.collect_kept_chat_messages(messages, 3)
	assert(kept.size() == 3)
	assert(kept[0] is SystemChatMessage)
	assert(((kept[1] as UserChatMessage).parts[0] as UserTextPart).text == "c".repeat(40))
	assert((kept[2] as AssistantChatMessage).text == "d".repeat(40))
	var single: Array[ChatMessage] = [
		ChatMessage.system("system"),
		ChatMessage.user("question"),
		ChatMessage.assistant("x".repeat(4_000)),
	]
	assert(boundary_for_budget(single, 100) == single.size())
	assert(CompactionManager.collect_kept_chat_messages(single, single.size()).size() == 1)
	pass


static func split_only_oversized_latest_round_test() -> void:
	var messages: Array[ChatMessage] = [
		ChatMessage.user("old"),
		ChatMessage.assistant("old answer"),
		ChatMessage.user("new"),
		ChatMessage.assistant_tool_calls([read_tool_call("a"), read_tool_call("b")]),
		ChatMessage.tool_result("a", "x".repeat(4_000)),
		ChatMessage.tool_result("b", "done"),
		ChatMessage.assistant_tool_calls([read_tool_call("c")]),
		ChatMessage.tool_result("c", "done"),
	]
	assert(boundary_for_budget(messages, 100) == 6)
	pass


## A long run keeps recent tool turns and can compact again without another user message.
static func auto_compact_compacts_a_single_long_round_test() -> void:
	var original_enabled := AgentSetting.get_auto_compact_enabled()
	var original_ratio := AgentSetting.get_auto_compact_ratio()
	var original_memory := AgentSetting.get_memory_in_prompt_enabled()
	var original_window := shrink_context_window(32_000)
	AgentSetting.set_auto_compact_enabled(true)
	AgentSetting.set_auto_compact_ratio(0.7)
	AgentSetting.set_memory_in_prompt_enabled(false)
	var session := AgentSession.new(1)
	# 12,000 tokens exceed the 11,200-token tail budget.
	var oversized := "x".repeat(12_000 * 4)
	session.messages.append(ChatMessage.user("question"))
	session.messages.append(ChatMessage.assistant_tool_calls([read_tool_call("call-1")]))
	session.messages.append(ChatMessage.tool_result("call-1", oversized))
	session.messages.append(ChatMessage.assistant_tool_calls([read_tool_call("call-2")]))
	session.messages.append(ChatMessage.tool_result("call-2", "done"))
	session.usage.prompt_tokens = ModelSetting.get_context_window(session.model)
	assert(CompactionManager.should_auto_compact(session))
	CompactionManager.apply_summary(session, "summary")
	assert(session.messages.size() == 3)
	assert(CompactionPrompt.is_compaction_message(session.messages[0]))
	assert((session.messages[1] as AssistantChatMessage).tool_calls[0].id == "call-2")
	assert((session.messages[2] as ToolResultChatMessage).tool_call_id == "call-2")
	# The compaction reset the usage, so the run goes on until the window fills again — and then compacts again.
	assert(not CompactionManager.should_auto_compact(session))
	session.messages.append(ChatMessage.assistant_tool_calls([read_tool_call("call-3")]))
	session.messages.append(ChatMessage.tool_result("call-3", oversized))
	session.usage.prompt_tokens = ModelSetting.get_context_window(session.model)
	assert(CompactionManager.should_auto_compact(session))
	ModelSetting.get_active_profile().context_window = original_window
	AgentSetting.set_auto_compact_enabled(original_enabled)
	AgentSetting.set_auto_compact_ratio(original_ratio)
	AgentSetting.set_memory_in_prompt_enabled(original_memory)
	pass


## Shrinks the active profile's context window so a test stays short: both the tail budget and the
## auto-compact threshold are shares of it. Callers restore the returned window at the end.
static func shrink_context_window(tokens: int) -> int:
	var profile := ModelSetting.get_active_profile()
	var original := profile.context_window
	profile.context_window = tokens
	return original


static func read_tool_call(call_id: String) -> ToolCall:
	var tool_call := ToolCall.new()
	tool_call.id = call_id
	tool_call.function.name = "read"
	tool_call.function.arguments = "{}"
	return tool_call
