class_name PromptToggle
extends Button

## Include one source of context in new chats.

@export var prompt: String


func setup(enabled: bool, save: Callable) -> void:
	set_pressed_no_signal(enabled)
	toggled.connect(save)
	AgentEvents.events.locale_changed.connect(update_tooltip)
	update_tooltip()
	pass


func _toggled(_pressed: bool) -> void:
	update_tooltip()
	pass


func update_tooltip() -> void:
	tooltip_text = I18n.t(("agent.toolbar.remove_" if button_pressed else "agent.toolbar.add_") + prompt)
	pass


## A filled bead and an empty ring distinguish enabled and disabled even in monochrome.
func _draw() -> void:
	var center := Vector2(Margin.ma_2, size.y * 0.5)
	var radius := float(ControlSize.radius_xs)
	if button_pressed:
		var color := get_theme_color("font_pressed_color")
		draw_circle(center, radius * 2.1, Color(color, 0.15), true, -1.0, true)
		draw_circle(center, radius, color, true, -1.0, true)
	else:
		draw_circle(center, radius, Colors.secondary_text, false, ControlSize.border_xs, true)
	pass
