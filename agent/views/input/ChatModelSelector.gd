class_name ChatModelSelector
extends RefCounted

## Owns the model and reasoning-effort controls shown in the expanded chat composer.

var model_button: MenuButton
var reasoning_effort_button: MenuButton
var expanded: bool = false


func setup(parent: Control) -> void:
	model_button = create_button(parent, "ModelSelector", on_model_selected)
	reasoning_effort_button = create_button(parent, "ReasoningEffortSelector", on_reasoning_effort_selected)
	AgentEvents.events.model_settings_changed.connect(refresh)
	refresh()
	apply_theme()
	layout(false)
	pass


func create_button(parent: Control, button_name: String, on_selected: Callable) -> MenuButton:
	var button := MenuButton.new()
	button.name = button_name
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = false
	button.get_popup().id_pressed.connect(on_selected)
	parent.add_child(button)
	return button


func refresh() -> void:
	if model_button == null or reasoning_effort_button == null:
		return
	refresh_model()
	refresh_reasoning_effort()
	if expanded:
		layout(true)
	pass


func refresh_model() -> void:
	var models := ModelSetting.get_models()
	var session_model := get_session_model()
	model_button.text = session_model + "  ▾"
	model_button.tooltip_text = I18n.t("agent.input.select_model") + ": " + session_model
	var popup := model_button.get_popup()
	popup.clear()
	for index in range(models.size()):
		popup.add_radio_check_item(models[index], index)
		popup.set_item_checked(index, models[index] == session_model)
	pass


func refresh_reasoning_effort() -> void:
	var effort := get_session_reasoning_effort()
	var effort_text := I18n.t("agent.reasoning_effort." + effort)
	reasoning_effort_button.text = effort_text + "  ▾"
	reasoning_effort_button.tooltip_text = I18n.t("agent.input.reasoning_effort") + ": " + effort_text
	var popup := reasoning_effort_button.get_popup()
	popup.clear()
	for index in range(ModelSetting.REASONING_EFFORTS.size()):
		var item_effort := ModelSetting.REASONING_EFFORTS[index]
		popup.add_radio_check_item(I18n.t("agent.reasoning_effort." + item_effort), index)
		popup.set_item_checked(index, item_effort == effort)
	pass


func on_model_selected(index: int) -> void:
	var models := ModelSetting.get_models()
	if index < 0 or index >= models.size():
		return
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null or session.model == models[index]:
		return
	session.model = models[index]
	AgentSessionManager.persist_session(session.id)
	refresh()
	pass


func on_reasoning_effort_selected(index: int) -> void:
	if index < 0 or index >= ModelSetting.REASONING_EFFORTS.size():
		return
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null or session.reasoning_effort == ModelSetting.REASONING_EFFORTS[index]:
		return
	session.reasoning_effort = ModelSetting.REASONING_EFFORTS[index]
	if session.reasoning_effort == ModelSetting.REASONING_EFFORT_GOAL and StringUtils.is_blank(session.goal.status):
		session.goal.status = GoalManager.STATUS_ACTIVE
	AgentSessionManager.persist_session(session.id)
	refresh()
	pass


func get_session_model() -> String:
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	var models := ModelSetting.get_models()
	if session == null:
		return ModelSetting.get_active_profile().model
	if session.model in models:
		return session.model
	session.model = ModelSetting.get_active_profile().model
	AgentSessionManager.persist_session(session.id)
	return session.model


func get_session_reasoning_effort() -> String:
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	return session.reasoning_effort if session != null else ModelSetting.get_reasoning_effort()


func apply_theme() -> void:
	if model_button == null or reasoning_effort_button == null:
		return
	apply_button_theme(model_button)
	apply_button_theme(reasoning_effort_button)
	pass


func apply_button_theme(button: MenuButton) -> void:
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.primary_text, Colors.primary_text)
	var normal := StyleBoxHelper.create_style_box_flat(Colors.surface_container_high,
		ControlSize.radius_md, Margin.ma_2, Margin.ma_1)
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Colors.hover(Colors.surface_container_high))
	ButtonStyle.apply_style(button, normal, hover, normal.duplicate() as StyleBoxFlat)
	PopupMenuStyle.apply(button.get_popup())
	pass


func layout(is_expanded: bool) -> void:
	expanded = is_expanded
	model_button.visible = expanded
	reasoning_effort_button.visible = expanded
	if not expanded:
		return
	place_button(reasoning_effort_button, ControlSize.md + Margin.ma_2)
	var effort_width := reasoning_effort_button.get_combined_minimum_size().x
	place_button(model_button, effort_width + ControlSize.md + Margin.ma_3)
	pass


## Right offset from the composer's inner bottom-right corner for a control placed left of both
## selectors, keeping the same gap they leave between each other.
func get_leading_right_offset() -> float:
	var effort_width := reasoning_effort_button.get_combined_minimum_size().x
	var model_width := model_button.get_combined_minimum_size().x
	return effort_width + model_width + ControlSize.md + Margin.ma_3 + Margin.ma_1


func place_button(button: MenuButton, right_offset: float) -> void:
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.grow_vertical = Control.GROW_DIRECTION_BOTH
	button.custom_minimum_size = Vector2(0, ControlSize.md)
	var button_width := button.get_combined_minimum_size().x
	button.offset_left = -button_width - right_offset
	button.offset_top = -ControlSize.md - Margin.ma_1
	button.offset_right = -right_offset
	button.offset_bottom = -Margin.ma_1
	button.z_index = 2
	pass


func is_popup_visible() -> bool:
	return model_button.get_popup().visible or reasoning_effort_button.get_popup().visible
