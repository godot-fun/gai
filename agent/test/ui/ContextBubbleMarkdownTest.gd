extends Object

## Regression guard: context bubbles (system / skills / memory / AGENTS.md / compaction) follow the
## Render Markdown switch like every other bubble. They used to hard-code markdown on, so turning the
## switch off left the system prompt rendered while the rest of the chat fell back to raw text.

func context_bubble_follows_markdown_setting_test() -> void:
	var previous := AgentSetting.get_markdown_enabled()
	var entry := ChatEntry.new(ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, "## Heading\n\n**bold** text")
	var bubble := ContextBubble.new()
	bubble.apply(1, entry)

	AgentSetting.set_markdown_enabled(false)
	bubble.refresh(entry)
	assert(not bubble.markdown_label.bbcode_enabled)
	assert(bubble.markdown_label.text == entry.body)

	AgentSetting.set_markdown_enabled(true)
	bubble.refresh(entry)
	assert(bubble.markdown_label.bbcode_enabled)
	assert(not bubble.markdown_label.text.contains("**bold**"))

	AgentSetting.set_markdown_enabled(previous)
	bubble.free()
	pass
