class_name SystemPromptToggle
extends RefCounted

## Toolbar toggle for the system prompt (SYSTEM.md).

var button: Button


func setup(p_button: Button) -> void:
	button = p_button
	button.toggled.connect(on_toggled)
	AgentEvents.events.theme_changed.connect(refresh_toggle_button)
	AgentEvents.events.theme_color_changed.connect(refresh_toggle_button)
	AgentEvents.events.locale_changed.connect(refresh_toggle_button)
	refresh_toggle_button()
	pass


func refresh_toggle_button() -> void:
	var enabled := AgentSetting.get_system_prompt_in_prompt_enabled()
	var tooltip := I18n.t("agent.toolbar.add_system") if not enabled else I18n.t("agent.toolbar.remove_system")
	AgentToolbarButton.style(button, tooltip)
	button.set_block_signals(true)
	button.button_pressed = enabled
	button.set_block_signals(false)
	pass


func on_toggled(enabled: bool) -> void:
	AgentSetting.set_system_prompt_in_prompt_enabled(enabled)
	refresh_toggle_button()
	pass
