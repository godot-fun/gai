class_name NoteButton
extends RefCounted

## Toolbar entry point for the Note app.

var button: Button


func setup(p_button: Button) -> void:
	button = p_button
	button.pressed.connect(on_button_pressed)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_theme)
	apply_theme()
	if NoteSetting.get_open_on_startup() and NoteSetting.has_note():
		await ThreadUtils.async_sleep(TimeUtils.MILLIS_PER_SECOND)
		on_button_pressed()
	pass


func on_button_pressed() -> void:
	NoteWindow.show_note()
	pass


func apply_theme() -> void:
	AgentToolbarButton.style(button, I18n.t("note.tooltip"))
	button.text = I18n.t("note.title")
	pass
