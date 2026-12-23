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


func cache_usage_tooltip_test() -> void:
	var translation := I18n.create_translation(LocaleData.parse_json_file("res://agent/i18n/locale/zh.json"))
	var previous_locale := TranslationServer.get_locale()
	TranslationServer.add_translation(translation)
	TranslationServer.set_locale(translation.locale)
	var usage := OpenAiUsage.new()
	usage.prompt_tokens = 3
	usage.prompt_cache_hit_tokens = 1
	usage.prompt_cache_miss_tokens = 2
	var partial := CompactionButton.format_cache_usage(usage)
	usage.prompt_cache_hit_tokens = 0
	usage.prompt_cache_miss_tokens = 3
	var zero := CompactionButton.format_cache_usage(usage)
	TranslationServer.set_locale(previous_locale)
	TranslationServer.remove_translation(translation)
	assert(partial == "缓存命中率 · 33.33%\n  命中：1 Token\n  未命中：2 Token")
	assert(usage.has_cache_usage())
	assert(zero.contains("0.00%"))
	pass


static func left_press() -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event
