extends RefCounted


static func source_entries_use_type_labels_test() -> void:
	var effect := ContextMemoryRiver.new()
	var entry := ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "Detailed user prompt that must not become river text.")
	effect.on_chat_entry_add(1, entry)
	assert(effect.items.size() == 1)
	assert(effect.items[0].stream_type == ContextMemoryRiver.StreamType.USER)
	assert(effect.items[0].label == ContextMemoryRiver.label_for_type(ContextMemoryRiver.StreamType.USER))
	effect.free()
	pass


static func tool_results_keep_result_labels_even_when_titled_like_a_tool_test() -> void:
	var effect := ContextMemoryRiver.new()
	for kind: String in [ChatEntry.KIND_RESULT, ChatEntry.KIND_WEB_RESULT, ChatEntry.KIND_COMPUTER_RESULT]:
		effect.on_chat_entry_add(1, ChatEntry.new(kind, ReadTool.NAME, "private body"))
		assert(effect.items[-1].label == I18n.t("agent.visuals.result"))
	assert(effect.items[0].stream_type == ContextMemoryRiver.StreamType.TOOL)
	assert(effect.items[1].stream_type == ContextMemoryRiver.StreamType.WEB)
	assert(effect.items[2].stream_type == ContextMemoryRiver.StreamType.TOOL)
	effect.free()
	pass


static func streamed_entries_wait_for_transcript_cursor_test() -> void:
	var effect := ContextMemoryRiver.new()
	var thinking := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "follow")
	var agent := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "answer")
	effect.on_chat_entry_add(1, thinking)
	effect.on_chat_entry_add(1, agent)
	assert(effect.items.is_empty())
	effect.free()
	pass
