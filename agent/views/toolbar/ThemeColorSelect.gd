class_name ThemeColorSelect
extends Button

## Toolbar button with an SVG paintbrush icon and ColorPicker popup.

var popup: PopupPanel
var color_picker: ColorPicker


func setup() -> void:
	popup = PopupPanel.new()
	color_picker = ColorPicker.new()
	color_picker.color_changed.connect(ThemeColor.set_theme_color)
	popup.add_child(color_picker)
	add_child(popup)
	AgentToolbarButton.bind_theme(apply_theme)
	pass


func apply_theme() -> void:
	color_picker.custom_minimum_size = Vector2(ControlSize.image_md, ControlSize.image_md)
	color_picker.color = ThemeColor.theme_color
	AgentToolbarButton.style_tool(self, I18n.t("agent.toolbar.theme_color"), Icons.MDI_BRUSH, true)
	pass


func _pressed() -> void:
	popup.position = Vector2i(global_position.x - color_picker.custom_minimum_size.x * 0.5, global_position.y + size.y + Margin.ma_2)
	popup.popup()
	popup.oversampling_override = DisplayScale.compute_ui_scale()
	pass
