extends Node

## Unit tests for the composer context ring ([CompactionButton]). Loaded with the other UI scripts by
## [code]agent/test/views/UiTest.tscn[/code] ([UnitTest]).


## A cancelled stream emits an empty usage block after a partial response; it must not clear the
## token count from the last completed request.
func CompactionButton_empty_usage_preserves_last_count_test() -> void:
	var button := CompactionButton.new()
	button.usage_ratio = 0.42
	var empty_usage := OpenAiUsage.new()
	button.on_message_complete(AgentSessionManager.active_session_id, empty_usage)
	assert(is_equal_approx(button.usage_ratio, 0.42))
	button.free()
	pass


## The collapsed ring only displays the context length; it must not take the bubble's clicks,
## hover cursor or tooltip. Expanding the composer switches interaction back on.
func CompactionButton_passive_ring_ignores_mouse_test() -> void:
	var button := CompactionButton.new()
	button.setup()
	button.set_passive(true)
	assert(button.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(button.mouse_default_cursor_shape == Control.CURSOR_ARROW)
	assert(button.tooltip_text == "")
	# A display-only ring swallows nothing, even if a click reaches it directly.
	button._gui_input(left_press())

	button.set_passive(false)
	assert(button.mouse_filter == Control.MOUSE_FILTER_STOP)
	assert(button.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND)
	# Leaving interaction must not have started a compaction.
	assert(not CompactionManager.is_compacting(AgentSessionManager.active_session_id))
	button.free()
	pass


static func left_press() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event
