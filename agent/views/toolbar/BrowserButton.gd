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
	# Restoring a minimized window consumes the click and leaves the toggle on.
	if visible or not WebServer.restore_browser_window():
		WebServer.set_browser_window_visible(visible)
	sync_button()
	pass


func sync_button() -> void:
	var visible := WebServer.browser_window_visible
	button.set_pressed_no_signal(visible)
	button.tooltip_text = I18n.t("browser.hide") if visible else I18n.t("browser.show")
	pass


func apply_theme() -> void:
	sync_button()
	AgentToolbarButton.style(button, button.tooltip_text)
	button.text = I18n.t("browser.title")
	pass
