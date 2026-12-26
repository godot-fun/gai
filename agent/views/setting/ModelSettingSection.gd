class_name ModelSettingSection
extends SettingSection

var models_label: Label
var default_model_label: Label
var default_model_select: OptionButton
var reasoning_effort_label: Label
var reasoning_effort_select: OptionButton
var model_label: Label
var api_url_label: Label
var api_token_label: Label
var context_window_label: Label
var model_edit: LineEdit
var api_url_edit: LineEdit
var api_token_edit: LineEdit
var context_window_select: OptionButton
var add_model_button: Button
var confirm_add_button: Button
var cancel_add_button: Button
var model_list: VBoxContainer
var add_form: VBoxContainer
var api_url_help_label: Label
var api_token_help_label: Label
var context_window_help_label: Label
## Model ID currently loaded in the form for editing; empty while adding a new profile.
var editing_model: String = ""


func set_up(p_ui: AgentSettingWindow, parent: VBoxContainer, window: Window) -> void:
	super.set_up(p_ui, parent, window)
	heading_label = ui.add_heading(parent, I18n.t("agent.settings.models"))
	set_up_default_model(parent)
	set_up_models(parent)
	set_up_add_form(parent)
	AgentEvents.events.model_settings_changed.connect(refresh_models)
	pass


func set_up_default_model(parent: VBoxContainer) -> void:
	var group := ui.make_field_group(parent)
	var parts := ui.make_setting_row(group, 6)
	# Match the Appearance section's two-field grid exactly.
	parts[1].size_flags_stretch_ratio = 2.0
	parts[2].size_flags_stretch_ratio = 0.0
	parts[3].size_flags_stretch_ratio = 1.0
	parts[4].size_flags_stretch_ratio = 2.0
	parts[5].size_flags_stretch_ratio = 0.0
	default_model_label = ui.make_label(I18n.t("agent.settings.default_model"))
	style_default_grid_label(default_model_label)
	parts[0].add_child(default_model_label)
	default_model_select = OptionButton.new()
	default_model_select.custom_minimum_size = Vector2(0, ControlSize.md)
	default_model_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	default_model_select.item_selected.connect(on_default_model_selected)
	parts[1].add_child(default_model_select)
	reasoning_effort_label = ui.make_label(I18n.t("agent.settings.reasoning_effort"))
	style_default_grid_label(reasoning_effort_label)
	parts[3].add_child(reasoning_effort_label)
	reasoning_effort_select = OptionButton.new()
	reasoning_effort_select.custom_minimum_size = Vector2(0, ControlSize.md)
	reasoning_effort_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reasoning_effort_select.item_selected.connect(on_reasoning_effort_selected)
	parts[4].add_child(reasoning_effort_select)
	pass


func style_default_grid_label(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass


func set_up_models(parent: VBoxContainer) -> void:
	var group := ui.make_field_group(parent)
	var parts := ui.make_setting_row(group)
	models_label = ui.make_label(I18n.t("agent.settings.added_models"))
	# Align the section label with the first model row instead of centering it across
	# the combined height of the model list and the add button below.
	models_label.custom_minimum_size.y = ControlSize.sm
	models_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parts[0].add_child(models_label)
	var model_controls := VBoxContainer.new()
	model_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_controls.add_theme_constant_override("separation", Margin.ma_2)
	parts[1].add_child(model_controls)
	model_list = VBoxContainer.new()
	model_list.add_theme_constant_override("separation", Margin.ma_1)
	model_controls.add_child(model_list)
	add_model_button = Button.new()
	add_model_button.text = I18n.t("agent.settings.add_model")
	add_model_button.custom_minimum_size.y = ControlSize.md
	add_model_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	add_model_button.pressed.connect(show_add_form)
	model_controls.add_child(add_model_button)
	pass


func set_up_add_form(parent: VBoxContainer) -> void:
	add_form = VBoxContainer.new()
	add_form.add_theme_constant_override("separation", Margin.ma_3)
	add_form.visible = false
	parent.add_child(add_form)
	var model_result := add_form_field(add_form, I18n.t("agent.settings.model_id"),
		ui.make_line_edit(I18n.t("agent.settings.model_placeholder")), "")
	model_edit = model_result[0]
	model_label = model_result[1]
	var api_result := add_form_field(add_form, I18n.t("agent.settings.api_url"),
		ui.make_line_edit("https://api.example.com/v1/chat/completions"), I18n.t("agent.settings.api_url_help"))
	api_url_edit = api_result[0]
	api_url_label = api_result[1]
	api_url_help_label = api_result[2]
	var token_result := add_form_field(add_form, I18n.t("agent.settings.api_token"),
		ui.make_line_edit("sk-..."), I18n.t("agent.settings.token_help"))
	api_token_edit = token_result[0]
	api_token_label = token_result[1]
	api_token_help_label = token_result[2]
	api_token_edit.secret = true
	api_token_edit.secret_character = "*"
	context_window_select = OptionButton.new()
	context_window_select.custom_minimum_size = Vector2(0, ControlSize.md)
	context_window_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var context_window_result := add_form_field(add_form, I18n.t("agent.settings.context_window"),
		context_window_select, I18n.t("agent.settings.context_window_help"))
	context_window_label = context_window_result[1]
	context_window_help_label = context_window_result[2]
	model_edit.text_submitted.connect(func(_text: String) -> void: confirm_model_form())
	api_url_edit.text_submitted.connect(func(_text: String) -> void: confirm_model_form())
	api_token_edit.text_submitted.connect(func(_text: String) -> void: confirm_model_form())
	var action_parts := ui.make_setting_row(add_form)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", Margin.ma_2)
	actions.size_flags_horizontal = Control.SIZE_SHRINK_END
	action_parts[1].add_child(actions)
	cancel_add_button = Button.new()
	cancel_add_button.text = I18n.t("common.cancel")
	cancel_add_button.custom_minimum_size.y = ControlSize.md
	cancel_add_button.pressed.connect(hide_add_form)
	actions.add_child(cancel_add_button)
	confirm_add_button = Button.new()
	confirm_add_button.text = I18n.t("agent.settings.add_model")
	confirm_add_button.custom_minimum_size.y = ControlSize.md
	confirm_add_button.pressed.connect(confirm_model_form)
	actions.add_child(confirm_add_button)
	pass


func add_form_field(parent: VBoxContainer, label_text: String, control: Control, help_text: String) -> Array:
	var group := ui.make_field_group(parent)
	var parts := ui.make_setting_row(group)
	var label := ui.make_label(label_text)
	parts[0].add_child(label)
	parts[1].add_child(control)
	var help: Label = null
	if not help_text.is_empty():
		help = ui.add_help_label(group, help_text)
	return [control, label, help]


func refresh() -> void:
	hide_add_form()
	refresh_models()
	pass


func show_add_form() -> void:
	editing_model = ""
	var active := ModelSetting.get_active_profile()
	model_edit.clear()
	api_url_edit.text = active.api_url
	api_token_edit.text = active.api_token
	select_context_window(ModelSetting.profile_context_window(active))
	show_model_form()
	pass


func show_edit_form(model: String) -> void:
	var profile := ModelSetting.get_profile(model)
	if profile == null:
		return
	editing_model = profile.model
	model_edit.text = profile.model
	api_url_edit.text = profile.api_url
	api_token_edit.text = profile.api_token
	select_context_window(ModelSetting.profile_context_window(profile))
	show_model_form()
	pass


func show_model_form() -> void:
	confirm_add_button.text = I18n.t("common.save" if not editing_model.is_empty() else "agent.settings.add_model")
	add_form.visible = true
	add_model_button.visible = false
	model_edit.grab_focus()
	pass


## Fills the window select with the shared options plus [param tokens] when a saved profile holds a
## window none of them lists, then selects it.
func select_context_window(tokens: int) -> void:
	context_window_select.clear()
	var options: Array[int] = ModelSetting.CONTEXT_WINDOW_OPTIONS.duplicate()
	if not options.has(tokens):
		options.append(tokens)
	for index in range(options.size()):
		context_window_select.add_item(ModelSetting.context_window_text(options[index]))
		context_window_select.set_item_metadata(index, options[index])
		if options[index] == tokens:
			context_window_select.select(index)
	pass


func hide_add_form() -> void:
	add_form.visible = false
	add_model_button.visible = true
	editing_model = ""
	model_edit.clear()
	pass


func confirm_model_form() -> void:
	var model := model_edit.text.strip_edges()
	var api_url := api_url_edit.text.strip_edges()
	if model.is_empty():
		model_edit.grab_focus()
		return
	if not HttpUtils.is_valid_http_url(api_url):
		Alert.alert(I18n.t("agent.settings.invalid_api_url"), Colors.error)
		api_url_edit.grab_focus()
		return
	var context_window := int(context_window_select.get_item_metadata(context_window_select.selected))
	var saved := (ModelSetting.update_model(editing_model, model, api_url, api_token_edit.text, context_window)
		if not editing_model.is_empty()
		else ModelSetting.add_model(model, api_url, api_token_edit.text, context_window))
	if not saved:
		Alert.alert(I18n.t("agent.settings.model_duplicate"), Colors.error)
		model_edit.grab_focus()
		return
	hide_add_form()
	pass


func refresh_models() -> void:
	if model_list == null:
		return
	for child in model_list.get_children():
		model_list.remove_child(child)
		child.queue_free()
	var active_model := ModelSetting.get_active_profile().model
	var profiles := ModelSetting.get_profiles()
	default_model_select.clear()
	reasoning_effort_select.clear()
	var active_effort := ModelSetting.get_reasoning_effort()
	for effort: String in ModelSetting.REASONING_EFFORTS:
		reasoning_effort_select.add_item(I18n.t("agent.reasoning_effort." + effort))
		if effort == active_effort:
			reasoning_effort_select.select(reasoning_effort_select.item_count - 1)
	for index in range(profiles.size()):
		var profile := profiles[index]
		default_model_select.add_item(profile.model)
		default_model_select.set_item_metadata(index, profile.model)
		default_model_select.get_popup().set_item_tooltip(index, profile.api_url)
		if profile.model == active_model:
			default_model_select.select(index)
			default_model_select.tooltip_text = profile.api_url
	for index in range(profiles.size()):
		var profile := profiles[index]
		var row := PanelContainer.new()
		row.tooltip_text = profile.api_url
		model_list.add_child(row)
		var content := HBoxContainer.new()
		content.tooltip_text = profile.api_url
		content.add_theme_constant_override("separation", Margin.ma_1)
		row.add_child(content)
		var model_name := Label.new()
		model_name.text = profile.model
		model_name.tooltip_text = profile.api_url
		model_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		model_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		model_name.custom_minimum_size.y = ControlSize.sm
		content.add_child(model_name)
		var edit_button := Button.new()
		edit_button.text = ""
		edit_button.tooltip_text = I18n.t("agent.settings.edit_model")
		edit_button.focus_mode = Control.FOCUS_NONE
		edit_button.expand_icon = false
		edit_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		edit_button.custom_minimum_size = ControlSize.square(ControlSize.sm)
		edit_button.add_theme_constant_override("icon_max_width", ControlSize.icon_sm)
		edit_button.add_theme_constant_override("icon_max_height", ControlSize.icon_sm)
		edit_button.set_meta("edit_icon_path", Icons.MDI_EDIT)
		edit_button.pressed.connect(show_edit_form.bind(profile.model))
		content.add_child(edit_button)
		var move_up_button := Button.new()
		move_up_button.text = ""
		move_up_button.tooltip_text = I18n.t("agent.settings.move_up")
		move_up_button.disabled = index == 0
		move_up_button.focus_mode = Control.FOCUS_NONE
		move_up_button.expand_icon = false
		move_up_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		move_up_button.custom_minimum_size = ControlSize.square(ControlSize.sm)
		move_up_button.add_theme_constant_override("icon_max_width", ControlSize.icon_sm)
		move_up_button.add_theme_constant_override("icon_max_height", ControlSize.icon_sm)
		move_up_button.set_meta("move_icon_path", Icons.MDI_ARROW_UPWARD)
		move_up_button.pressed.connect(ModelSetting.move_model.bind(profile.model, -1))
		content.add_child(move_up_button)
		var move_down_button := Button.new()
		move_down_button.text = ""
		move_down_button.tooltip_text = I18n.t("agent.settings.move_down")
		move_down_button.disabled = index == profiles.size() - 1
		move_down_button.focus_mode = Control.FOCUS_NONE
		move_down_button.expand_icon = false
		move_down_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		move_down_button.custom_minimum_size = ControlSize.square(ControlSize.sm)
		move_down_button.add_theme_constant_override("icon_max_width", ControlSize.icon_sm)
		move_down_button.add_theme_constant_override("icon_max_height", ControlSize.icon_sm)
		move_down_button.set_meta("move_icon_path", Icons.MDI_ARROW_DOWNWARD)
		move_down_button.pressed.connect(ModelSetting.move_model.bind(profile.model, 1))
		content.add_child(move_down_button)
		var delete_button := Button.new()
		delete_button.text = ""
		delete_button.tooltip_text = (I18n.t("agent.settings.keep_one_model")
			if profiles.size() == 1 else I18n.t("common.delete"))
		delete_button.disabled = profiles.size() == 1
		delete_button.focus_mode = Control.FOCUS_NONE
		delete_button.expand_icon = false
		delete_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		delete_button.custom_minimum_size = ControlSize.square(ControlSize.sm)
		delete_button.add_theme_constant_override("icon_max_width", ControlSize.icon_sm)
		delete_button.add_theme_constant_override("icon_max_height", ControlSize.icon_sm)
		delete_button.set_meta("delete_icon_path", Icons.MDI_CLOSE)
		delete_button.pressed.connect(ModelSetting.remove_model.bind(profile.model))
		content.add_child(delete_button)
		style_model_row(row)
		style_model_name(model_name)
		style_edit_button(edit_button)
		style_move_button(move_up_button)
		style_move_button(move_down_button)
		style_delete_button(delete_button)
	pass


func on_default_model_selected(index: int) -> void:
	if index < 0 or index >= default_model_select.item_count:
		return
	ModelSetting.set_active_model(str(default_model_select.get_item_metadata(index)))
	pass


func on_reasoning_effort_selected(index: int) -> void:
	if index < 0 or index >= ModelSetting.REASONING_EFFORTS.size():
		return
	ModelSetting.set_reasoning_effort(ModelSetting.REASONING_EFFORTS[index])
	pass


func apply_locale() -> void:
	heading_label.text = I18n.t("agent.settings.models")
	default_model_label.text = I18n.t("agent.settings.default_model")
	reasoning_effort_label.text = I18n.t("agent.settings.reasoning_effort")
	models_label.text = I18n.t("agent.settings.added_models")
	model_label.text = I18n.t("agent.settings.model_id")
	api_url_label.text = I18n.t("agent.settings.api_url")
	api_token_label.text = I18n.t("agent.settings.api_token")
	context_window_label.text = I18n.t("agent.settings.context_window")
	context_window_help_label.text = I18n.t("agent.settings.context_window_help")
	model_edit.placeholder_text = I18n.t("agent.settings.model_placeholder")
	api_url_help_label.text = I18n.t("agent.settings.api_url_help")
	api_token_help_label.text = I18n.t("agent.settings.token_help")
	add_model_button.text = I18n.t("agent.settings.add_model")
	confirm_add_button.text = I18n.t("common.save" if not editing_model.is_empty() else "agent.settings.add_model")
	cancel_add_button.text = I18n.t("common.cancel")
	refresh_models()
	pass


func apply_theme() -> void:
	super.apply_theme()
	for label in [default_model_label, reasoning_effort_label, models_label, model_label, api_url_label, api_token_label, context_window_label]:
		ui.style_field_label(label)
	for select in [default_model_select, reasoning_effort_select, context_window_select]:
		ButtonStyle.apply_option_button(select)
		select.get_popup().add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(
			ThemeColor.card_surface, ControlSize.radius_lg, Margin.ma_1, Margin.ma_1,
			Colors.outline_variant, ControlSize.border_xs))
	ui.style_help_label(api_url_help_label)
	ui.style_help_label(api_token_help_label)
	ui.style_help_label(context_window_help_label)
	for edit in [model_edit, api_url_edit, api_token_edit]:
		LineEditStyle.apply(edit)
	ButtonStyle.apply_action_button(add_model_button)
	ButtonStyle.apply_action_button(confirm_add_button)
	ButtonStyle.apply_action_button(cancel_add_button)
	for row: PanelContainer in model_list.get_children():
		var content := row.get_child(0) as HBoxContainer
		style_model_row(row)
		style_model_name(content.get_child(0) as Label)
		style_edit_button(content.get_child(1) as Button)
		style_move_button(content.get_child(2) as Button)
		style_move_button(content.get_child(3) as Button)
		style_delete_button(content.get_child(4) as Button)
	pass


func style_model_row(row: PanelContainer) -> void:
	var background := Color(Colors.disabled_text, 0.16)
	row.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(
		background, ControlSize.radius_md, Margin.ma_2, Margin.ma_1))
	pass


func style_model_name(label: Label) -> void:
	label.add_theme_color_override("font_color", Colors.primary_text)
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.body_medium)
	pass


func style_edit_button(button: Button) -> void:
	button.flat = true
	var icon_path := str(button.get_meta("edit_icon_path", ""))
	button.icon = ImageHelper.tint_svg(icon_path, Color.WHITE, ButtonStyle.ICON_RASTER_SCALE)
	ButtonStyle.apply_flat_icon_button(button)
	pass


func style_move_button(button: Button) -> void:
	button.flat = true
	var icon_path := str(button.get_meta("move_icon_path", ""))
	button.icon = ImageHelper.tint_svg(icon_path, Color.WHITE, ButtonStyle.ICON_RASTER_SCALE)
	ButtonStyle.apply_flat_icon_button(button)
	pass


func style_delete_button(button: Button) -> void:
	button.flat = true
	var icon_path := str(button.get_meta("delete_icon_path", ""))
	button.icon = ImageHelper.tint_svg(icon_path, Color.WHITE, ButtonStyle.ICON_RASTER_SCALE)
	ButtonStyle.apply_flat_icon_button(button, Colors.secondary_text, Colors.error, Colors.error)
	pass
