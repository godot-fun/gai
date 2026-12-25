class_name ThemeToggle
extends Button

## Toolbar button for switching dark / light color schemes.

func setup() -> void:
	AgentToolbarButton.bind_theme(apply_theme)
	pass


func apply_theme() -> void:
	var dark := ThemeColor.is_dark_theme()
	var tooltip := I18n.t("agent.toolbar.light_theme" if dark else "agent.toolbar.dark_theme")
	AgentToolbarButton.style_tool(self, tooltip, Icons.MDI_LIGHT_MODE if dark else Icons.MDI_DARK_MODE)
	pass


func _pressed() -> void:
	if RateLimitUtils.limit_second_5():
		return
	ThemeColor.toggle_theme()
	pass
