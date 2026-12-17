class_name BrowserButton
extends RefCounted

## Toolbar toggle for the real browser window: hidden during agent work unless it is shown here.

var button: Button


func setup(p_button: Button) -> void:
	button = p_button
	button.toggled.connect(on_toggled)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_theme)
	apply_theme()
	pass


func on_toggled(visible: bool) -> void:
	# A minimized browser is counted as visible by the toggle but is nowhere on screen: that click
	# restores it to the front instead of hiding it.
	if visible or not WebServer.restore_browser_window():
		WebServer.set_browser_window_visible(visible)
	apply_theme()
	pass


func apply_theme() -> void:
	var visible := WebServer.browser_window_visible
	var tooltip := I18n.t("browser.hide") if visible else I18n.t("browser.show")
	AgentToolbarButton.style(button, tooltip)
	button.text = I18n.t("browser.title")
	button.set_block_signals(true)
	button.button_pressed = visible
	button.set_block_signals(false)
	pass
