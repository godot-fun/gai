class_name BrowserButton
extends Button

## Toolbar toggle for the real browser window: hidden during agent work unless it is shown here.

func setup() -> void:
	toggled.connect(on_toggled)
	AgentToolbarButton.bind_theme(apply_theme)
	pass


func on_toggled(show_browser: bool) -> void:
	# Restoring a minimized window consumes the click and leaves the toggle on.
	if show_browser or not WebServer.restore_browser_window():
		WebServer.set_browser_window_visible(show_browser)
	sync_button()
	pass


func sync_button() -> void:
	set_pressed_no_signal(WebServer.browser_window_visible)
	tooltip_text = I18n.t("browser.hide") if button_pressed else I18n.t("browser.show")
	pass


func apply_theme() -> void:
	sync_button()
	AgentToolbarButton.style_tool(self, tooltip_text, Icons.MDI_LANGUAGE)
	pass
