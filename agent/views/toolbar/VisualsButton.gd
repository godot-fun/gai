class_name VisualsButton
extends Button

## Toolbar button for selecting the visual presentation used during agent runs.

@onready var popup: PopupMenu = $PopupMenu


func setup() -> void:
	popup.id_pressed.connect(on_visual_selected)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(update_icon)
	apply_theme()
	pass


func apply_theme() -> void:
	update_icon()
	PopupMenuStyle.apply(popup)
	var panel := popup.get_child(0, true) as PanelContainer
	if panel == null:
		return
	var scroll_container := panel.get_child(0, true) as ScrollContainer
	if scroll_container == null:
		return
	ScrollBarStyle.apply_custom(scroll_container.get_v_scroll_bar(), ScrollBarStyle.Thickness.MD,
		ThemeColor.body_color, ThemeColor.promote(ThemeColor.theme_color, Weights.w_7), ThemeColor.promote(ThemeColor.theme_color, Weights.w_4), true)
	pass


func update_icon() -> void:
	var active := AgentSetting.get_visual_type() != VisualControl.Type.NONE
	AgentToolbarButton.style_tool(self, I18n.t("agent.toolbar.visuals"), Icons.MDI_WAND_STARS, active)
	pass


func _pressed() -> void:
	var selected := AgentSetting.get_visual_type()
	popup.clear()
	for visual_name: String in VisualControl.Type:
		var id: int = VisualControl.Type[visual_name]
		popup.add_radio_check_item(I18n.t("agent.toolbar.visual_" + visual_name.to_lower()), id)
		popup.set_item_checked(popup.item_count - 1, id == selected)
	var content_size := popup.get_contents_minimum_size()
	var popup_min_width := ControlSize.image_xs + Margin.ma_8
	var popup_size := Vector2i(maxi(int(content_size.x), popup_min_width), int(content_size.y))
	var rect := get_global_rect()
	var popup_position := Vector2i(rect.get_center().x - popup_size.x * 0.5, rect.end.y + Margin.ma_1)
	popup.popup(Rect2i(popup_position, popup_size))
	popup.oversampling_override = DisplayScale.compute_ui_scale()
	pass


func on_visual_selected(id: int) -> void:
	AgentSetting.set_visual_type(id)
	update_icon()
	pass
