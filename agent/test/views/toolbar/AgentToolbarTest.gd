extends Node

## The GAI wordmark is painted from the accent color, so an accent change must repaint it —
## a dark/light switch alone is not enough.


## Changing the accent from the color picker at runtime must recolor the logo.
func AgentToolbar_accent_color_repaint_test() -> void:
	var original := ThemeColor.theme_color
	var panel := PanelContainer.new()
	var logo := Label.new()
	var workspace := Button.new()
	panel.add_child(logo)
	panel.add_child(workspace)
	add_child(panel)

	var toolbar := AgentToolbar.new()
	toolbar.setup(panel, logo, workspace)
	assert(AgentEvents.events.theme_color_changed.is_connected(toolbar.apply_theme))

	ThemeColor.set_theme_color(Color("#ff5c8a"))
	assert(logo.get_theme_color("font_color") == expected_logo_color())
	assert(toolbar.workspace_button.get_theme_color("font_color") == Colors.secondary_text)

	ThemeColor.set_theme_color(Color("#35c2a0"))
	assert(logo.get_theme_color("font_color") == expected_logo_color())

	ThemeColor.set_theme_color(original)
	remove_child(panel)
	panel.queue_free()
	pass


## A cancelled stream emits an empty usage block after a partial response; it must not clear the
## token count from the last completed request.
func CompactionButton_empty_usage_preserves_last_count_test() -> void:
	var button := CompactionButton.new()
	button.usage_ratio = 0.42
	var empty_usage := OpenAiUsage.new()
	button.on_message_complete(AgentSessionManager.active_session_id, empty_usage)
	assert(is_equal_approx(button.usage_ratio, 0.42))
	pass


static func expected_logo_color() -> Color:
	var accent := ThemeColor.accent_theme_color()
	return accent if ThemeColor.is_dark_theme() else accent.darkened(0.08)
