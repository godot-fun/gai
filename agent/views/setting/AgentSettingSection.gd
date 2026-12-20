class_name AgentSettingSection
extends SettingSection

var sandbox_toggle_button: CheckButton
var sandbox_label: Label
var max_turns_label: Label
var max_turns_spin: SpinBox
var max_context_images_label: Label
var max_context_images_spin: SpinBox
var auto_compact_label: Label
var auto_compact_toggle_button: CheckButton
var auto_compact_ratio_label: Label
var auto_compact_ratio_select: OptionButton
var compact_keep_rounds_label: Label
var compact_keep_rounds_spin: SpinBox
var external_editor_label: Label
var external_editor_edit: LineEdit
var external_editor_dialog: FileDialog
var editor_field_typing: bool = false
var local_model_service_label: Label
var local_model_service_button: Button
var restart_web_server_label: Label
var restart_web_server_button: Button


func set_up(p_ui: AgentSettingWindow, parent: VBoxContainer, window: Window) -> void:
	super.set_up(p_ui, parent, window)
	heading_label = ui.add_heading(parent, I18n.t("common.agent"))
	var sandbox_parts := ui.make_setting_row(parent)
	sandbox_label = ui.make_label(I18n.t("agent.settings.sandbox_mode"))
	sandbox_parts[0].add_child(sandbox_label)
	sandbox_toggle_button = ui.add_check_button(sandbox_parts[1], "", SandboxPolicy.is_enabled())
	sandbox_toggle_button.tooltip_text = I18n.t("agent.settings.sandbox_mode_help")
	sandbox_toggle_button.toggled.connect(on_sandbox_toggled)
	var max_turns_parts := ui.make_setting_row(parent)
	max_turns_label = ui.make_label(I18n.t("agent.settings.max_turns"))
	max_turns_label.tooltip_text = I18n.t("agent.settings.max_turns_help")
	max_turns_parts[0].add_child(max_turns_label)
	max_turns_spin = ui.make_spin_box()
	max_turns_spin.min_value = AgentSetting.MIN_MAX_TURNS
	max_turns_spin.max_value = AgentSetting.MAX_MAX_TURNS
	max_turns_spin.step = 1
	max_turns_spin.tooltip_text = I18n.t("agent.settings.max_turns_help")
	max_turns_spin.value = AgentSetting.get_max_turns()
	max_turns_spin.value_changed.connect(on_max_turns_changed)
	max_turns_parts[1].add_child(max_turns_spin)
	max_context_images_label = ui.make_label(I18n.t("agent.settings.max_context_images"))
	max_context_images_label.tooltip_text = I18n.t("agent.settings.max_context_images_help")
	var context_image_parts := ui.make_setting_row(parent)
	context_image_parts[0].add_child(max_context_images_label)
	max_context_images_spin = ui.make_spin_box()
	max_context_images_spin.min_value = AgentSetting.MIN_MAX_CONTEXT_IMAGES
	max_context_images_spin.max_value = AgentSetting.MAX_MAX_CONTEXT_IMAGES
	max_context_images_spin.step = 1
	max_context_images_spin.tooltip_text = I18n.t("agent.settings.max_context_images_help")
	max_context_images_spin.value = AgentSetting.get_max_context_images()
	max_context_images_spin.value_changed.connect(on_max_context_images_changed)
	context_image_parts[1].add_child(max_context_images_spin)
	# The toggle, threshold and kept rounds share one 6-column row, so the switch and both fields
	# line up with the sound-notification row above.
	var auto_compact_parts := ui.make_setting_row(parent, 6)
	auto_compact_label = ui.make_label(I18n.t("agent.settings.auto_compact"))
	auto_compact_label.tooltip_text = I18n.t("agent.settings.auto_compact_help")
	auto_compact_parts[0].add_child(auto_compact_label)
	auto_compact_toggle_button = ui.add_check_button(auto_compact_parts[1], "", AgentSetting.get_auto_compact_enabled())
	auto_compact_toggle_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	auto_compact_toggle_button.tooltip_text = I18n.t("agent.settings.auto_compact_help")
	auto_compact_toggle_button.toggled.connect(on_auto_compact_toggled)
	auto_compact_ratio_label = ui.make_label(I18n.t("agent.settings.auto_compact_ratio"))
	style_inline_row_label(auto_compact_ratio_label)
	auto_compact_ratio_label.tooltip_text = I18n.t("agent.settings.auto_compact_ratio_help")
	auto_compact_parts[2].add_child(auto_compact_ratio_label)
	auto_compact_ratio_select = OptionButton.new()
	auto_compact_ratio_select.custom_minimum_size = Vector2(0, ControlSize.md)
	auto_compact_ratio_select.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for ratio: float in AgentSetting.AUTO_COMPACT_RATIO_OPTIONS:
		auto_compact_ratio_select.add_item(StringUtils.format("{}%", roundi(ratio * 100.0)))
		auto_compact_ratio_select.set_item_metadata(auto_compact_ratio_select.item_count - 1, ratio)
	auto_compact_ratio_select.tooltip_text = I18n.t("agent.settings.auto_compact_ratio_help")
	auto_compact_ratio_select.item_selected.connect(on_auto_compact_ratio_selected)
	auto_compact_parts[3].add_child(auto_compact_ratio_select)
	select_auto_compact_ratio()
	compact_keep_rounds_label = ui.make_label(I18n.t("agent.settings.compact_keep_rounds"))
	style_inline_row_label(compact_keep_rounds_label)
	compact_keep_rounds_label.tooltip_text = I18n.t("agent.settings.compact_keep_rounds_help")
	auto_compact_parts[4].add_child(compact_keep_rounds_label)
	compact_keep_rounds_spin = ui.make_spin_box()
	compact_keep_rounds_spin.min_value = AgentSetting.MIN_COMPACT_KEEP_ROUNDS
	compact_keep_rounds_spin.max_value = AgentSetting.MAX_COMPACT_KEEP_ROUNDS
	compact_keep_rounds_spin.step = 1
	compact_keep_rounds_spin.tooltip_text = I18n.t("agent.settings.compact_keep_rounds_help")
	compact_keep_rounds_spin.value = AgentSetting.get_compact_keep_rounds()
	compact_keep_rounds_spin.value_changed.connect(on_compact_keep_rounds_changed)
	auto_compact_parts[5].add_child(compact_keep_rounds_spin)
	apply_auto_compact_controls(AgentSetting.get_auto_compact_enabled())
	var local_model_parts := ui.make_setting_row(parent, 6)
	local_model_service_label = ui.make_label(I18n.t("agent.settings.local_model_service"))
	style_browser_row_label(local_model_service_label)
	local_model_service_label.tooltip_text = I18n.t("agent.settings.local_model_service_help")
	local_model_parts[0].add_child(local_model_service_label)
	local_model_service_button = Button.new()
	local_model_service_button.focus_mode = Control.FOCUS_NONE
	local_model_service_button.custom_minimum_size.y = ControlSize.md
	local_model_service_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	local_model_service_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	local_model_service_button.tooltip_text = I18n.t("agent.settings.local_model_service_help")
	local_model_service_button.pressed.connect(on_local_model_service_pressed)
	local_model_parts[1].add_child(local_model_service_button)
	refresh_local_model_service_button()
	var browser_parts := ui.make_setting_row(parent, 6)
	# Column 1 — browser service label (label band).
	restart_web_server_label = ui.make_label(I18n.t("agent.settings.browser_service"))
	style_browser_row_label(restart_web_server_label)
	restart_web_server_label.tooltip_text = I18n.t("agent.settings.restart_browser_service_help")
	browser_parts[0].add_child(restart_web_server_label)
	# Column 2 — restart browser service button (control band, 1/5).
	restart_web_server_button = Button.new()
	restart_web_server_button.text = I18n.t("agent.settings.restart_browser_service")
	restart_web_server_button.tooltip_text = I18n.t("agent.settings.restart_browser_service_help")
	restart_web_server_button.focus_mode = Control.FOCUS_NONE
	restart_web_server_button.custom_minimum_size.y = ControlSize.md
	restart_web_server_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_web_server_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	restart_web_server_button.pressed.connect(on_restart_web_server_pressed)
	browser_parts[1].add_child(restart_web_server_button)
	# Columns 3–6 stay empty so the row keeps the 6-column shape used around it.
	# Last row — external editor path: the fallback for editors automatic discovery misses.
	var editor_parts := ui.make_setting_row(parent)
	external_editor_label = ui.make_label(I18n.t("agent.settings.external_editor"))
	external_editor_label.tooltip_text = I18n.t("agent.settings.external_editor_help")
	editor_parts[0].add_child(external_editor_label)
	external_editor_edit = ui.make_line_edit(I18n.t("agent.settings.external_editor_placeholder"))
	external_editor_edit.text = AgentSetting.get_custom_editor_path()
	external_editor_edit.tooltip_text = I18n.t("agent.settings.external_editor_help")
	external_editor_edit.text_submitted.connect(on_external_editor_submitted)
	external_editor_edit.gui_input.connect(on_external_editor_input)
	external_editor_edit.text_changed.connect(on_external_editor_text_changed)
	external_editor_edit.focus_exited.connect(save_external_editor)
	editor_parts[1].add_child(external_editor_edit)
	build_external_editor_dialog(window)
	pass


func build_external_editor_dialog(window: Window) -> void:
	external_editor_dialog = FileDialog.new()
	external_editor_dialog.title = I18n.t("agent.settings.external_editor_title")
	external_editor_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	external_editor_dialog.access = FileDialog.ACCESS_FILESYSTEM
	external_editor_dialog.ok_button_text = I18n.t("common.select")
	external_editor_dialog.get_cancel_button().text = I18n.t("common.cancel")
	if OSUtils.is_windows():
		external_editor_dialog.add_filter("*.exe,*.cmd,*.bat", "Executables")
	external_editor_dialog.file_selected.connect(on_external_editor_selected)
	window.add_child(external_editor_dialog)
	pass


func style_browser_row_label(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass


## Inline label of a grid sub-column: stays on one line so a field label never wraps inside its column.
func style_inline_row_label(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass


func refresh() -> void:
	ui.refresh_check_button(sandbox_toggle_button, SandboxPolicy.is_enabled())
	max_turns_spin.set_value_no_signal(AgentSetting.get_max_turns())
	max_context_images_spin.set_value_no_signal(AgentSetting.get_max_context_images())
	ui.refresh_check_button(auto_compact_toggle_button, AgentSetting.get_auto_compact_enabled())
	select_auto_compact_ratio()
	compact_keep_rounds_spin.set_value_no_signal(AgentSetting.get_compact_keep_rounds())
	apply_auto_compact_controls(AgentSetting.get_auto_compact_enabled())
	external_editor_edit.text = AgentSetting.get_custom_editor_path()
	editor_field_typing = false
	refresh_local_model_service_button()
	pass


func save() -> void:
	save_external_editor()
	pass


func on_sandbox_toggled(enabled: bool) -> void:
	SandboxPolicy.set_enabled(enabled)
	pass


func on_max_turns_changed(turns: float) -> void:
	AgentSetting.set_max_turns(roundi(turns))
	pass


func on_max_context_images_changed(images: float) -> void:
	AgentSetting.set_max_context_images(roundi(images))
	pass


func on_auto_compact_toggled(enabled: bool) -> void:
	AgentSetting.set_auto_compact_enabled(enabled)
	apply_auto_compact_controls(enabled)
	pass


## The threshold and kept rounds only matter while automatic compaction is on, so they hide with it off.
func apply_auto_compact_controls(enabled: bool) -> void:
	auto_compact_ratio_label.visible = enabled
	auto_compact_ratio_select.visible = enabled
	compact_keep_rounds_label.visible = enabled
	compact_keep_rounds_spin.visible = enabled
	pass


func select_auto_compact_ratio() -> void:
	auto_compact_ratio_select.select(AgentSetting.AUTO_COMPACT_RATIO_OPTIONS.find(AgentSetting.get_auto_compact_ratio()))
	pass


func on_auto_compact_ratio_selected(index: int) -> void:
	AgentSetting.set_auto_compact_ratio(float(auto_compact_ratio_select.get_item_metadata(index)))
	pass


func on_compact_keep_rounds_changed(rounds: float) -> void:
	AgentSetting.set_compact_keep_rounds(roundi(rounds))
	pass


func on_external_editor_submitted(_path: String) -> void:
	save_external_editor()
	pass


## Clicking the field opens the picker, the same way the sound folder field behaves; once the
## user starts typing, clicks place the caret instead so a hand-typed path stays editable.
func on_external_editor_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT or editor_field_typing:
		return
	open_external_editor_dialog()
	pass


func on_external_editor_text_changed(_text: String) -> void:
	editor_field_typing = true
	pass


func save_external_editor() -> void:
	AgentSetting.set_custom_editor_path(external_editor_edit.text)
	if FileAccess.file_exists(AgentSetting.get_custom_editor_path()):
		AgentSetting.set_workspace_editor("custom")
	pass


func open_external_editor_dialog() -> void:
	if external_editor_dialog.visible:
		return
	var path := external_editor_edit.text.strip_edges()
	if FileAccess.file_exists(path):
		external_editor_dialog.current_path = path
	FileDialogStyle.present_center_percent(external_editor_dialog, 60, 70, I18nHelper.file_dialog_label_texts())
	pass


func on_external_editor_selected(path: String) -> void:
	external_editor_edit.text = FileUtils.normalize_path(path)
	save_external_editor()
	pass


func on_local_model_service_pressed() -> void:
	if local_model_service_button.disabled:
		return
	if LlamServer.is_running():
		LlamServer.stop()
		refresh_local_model_service_button()
		Alert.alert(I18n.t("agent.settings.local_model_service_stopped"), Colors.success)
		return
	local_model_service_button.disabled = true
	local_model_service_button.text = I18n.t("common.starting")
	start_local_model_service.call_deferred()
	pass


func start_local_model_service() -> void:
	var error := await LlamServer.async_start()
	local_model_service_button.disabled = false
	refresh_local_model_service_button()
	if error == OK:
		Alert.alert(I18n.t("agent.settings.local_model_service_started"), Colors.success)
	else:
		Alert.alert(I18n.t("agent.settings.local_model_service_start_failed"), Colors.error)
	pass


func refresh_local_model_service_button() -> void:
	if local_model_service_button == null or local_model_service_button.disabled:
		return
	local_model_service_button.text = I18n.t("agent.settings.stop_local_model_service" if LlamServer.is_running() else "agent.settings.start_local_model_service")
	pass


func on_restart_web_server_pressed() -> void:
	if restart_web_server_button.disabled:
		return
	restart_web_server_button.disabled = true
	restart_web_server_button.text = I18n.t("agent.settings.restarting_browser_service")
	Alert.alert(I18n.t("agent.settings.restarting_browser_service"), Colors.info)
	restart_web_server.call_deferred()
	pass


func restart_web_server() -> void:
	var error := await WebServer.async_restart()
	restart_web_server_button.disabled = false
	restart_web_server_button.text = I18n.t("agent.settings.restart_browser_service")
	if error == OK:
		Alert.alert(I18n.t("agent.settings.browser_service_restarted"), Colors.success)
	else:
		Alert.alert(I18n.t("agent.settings.browser_service_restart_failed"), Colors.error)
	pass


func apply_locale() -> void:
	heading_label.text = I18n.t("common.agent")
	sandbox_label.text = I18n.t("agent.settings.sandbox_mode")
	sandbox_label.tooltip_text = I18n.t("agent.settings.sandbox_mode_help")
	sandbox_toggle_button.tooltip_text = I18n.t("agent.settings.sandbox_mode_help")
	max_turns_label.text = I18n.t("agent.settings.max_turns")
	max_turns_label.tooltip_text = I18n.t("agent.settings.max_turns_help")
	max_turns_spin.tooltip_text = I18n.t("agent.settings.max_turns_help")
	max_context_images_label.text = I18n.t("agent.settings.max_context_images")
	max_context_images_label.tooltip_text = I18n.t("agent.settings.max_context_images_help")
	max_context_images_spin.tooltip_text = I18n.t("agent.settings.max_context_images_help")
	auto_compact_label.text = I18n.t("agent.settings.auto_compact")
	auto_compact_label.tooltip_text = I18n.t("agent.settings.auto_compact_help")
	auto_compact_toggle_button.tooltip_text = I18n.t("agent.settings.auto_compact_help")
	auto_compact_ratio_label.text = I18n.t("agent.settings.auto_compact_ratio")
	auto_compact_ratio_label.tooltip_text = I18n.t("agent.settings.auto_compact_ratio_help")
	auto_compact_ratio_select.tooltip_text = I18n.t("agent.settings.auto_compact_ratio_help")
	compact_keep_rounds_label.text = I18n.t("agent.settings.compact_keep_rounds")
	compact_keep_rounds_label.tooltip_text = I18n.t("agent.settings.compact_keep_rounds_help")
	compact_keep_rounds_spin.tooltip_text = I18n.t("agent.settings.compact_keep_rounds_help")
	external_editor_label.text = I18n.t("agent.settings.external_editor")
	external_editor_label.tooltip_text = I18n.t("agent.settings.external_editor_help")
	external_editor_edit.placeholder_text = I18n.t("agent.settings.external_editor_placeholder")
	external_editor_edit.tooltip_text = I18n.t("agent.settings.external_editor_help")
	external_editor_dialog.title = I18n.t("agent.settings.external_editor_title")
	external_editor_dialog.ok_button_text = I18n.t("common.select")
	external_editor_dialog.get_cancel_button().text = I18n.t("common.cancel")
	FileDialogStyle.apply(external_editor_dialog, I18nHelper.file_dialog_label_texts())
	local_model_service_label.text = I18n.t("agent.settings.local_model_service")
	local_model_service_label.tooltip_text = I18n.t("agent.settings.local_model_service_help")
	local_model_service_button.tooltip_text = I18n.t("agent.settings.local_model_service_help")
	if local_model_service_button.disabled:
		local_model_service_button.text = I18n.t("common.starting")
	else:
		refresh_local_model_service_button()
	restart_web_server_label.text = I18n.t("agent.settings.browser_service")
	restart_web_server_label.tooltip_text = I18n.t("agent.settings.restart_browser_service_help")
	restart_web_server_button.tooltip_text = I18n.t("agent.settings.restart_browser_service_help")
	if not restart_web_server_button.disabled:
		restart_web_server_button.text = I18n.t("agent.settings.restart_browser_service")
	else:
		restart_web_server_button.text = I18n.t("agent.settings.restarting_browser_service")
	pass


func apply_theme() -> void:
	super.apply_theme()
	ui.style_field_label(sandbox_label)
	CheckButtonStyle.apply(sandbox_toggle_button)
	ui.style_field_label(max_turns_label)
	ui.style_spin_box(max_turns_spin)
	ui.style_field_label(max_context_images_label)
	ui.style_spin_box(max_context_images_spin)
	ui.style_field_label(auto_compact_label)
	CheckButtonStyle.apply(auto_compact_toggle_button)
	ui.style_field_label(auto_compact_ratio_label)
	ButtonStyle.apply_option_button(auto_compact_ratio_select)
	auto_compact_ratio_select.get_popup().add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(
		ThemeColor.card_surface, ControlSize.radius_lg, Margin.ma_1, Margin.ma_1,
		Colors.outline_variant, ControlSize.border_xs))
	ui.style_field_label(compact_keep_rounds_label)
	ui.style_spin_box(compact_keep_rounds_spin)
	ui.style_field_label(external_editor_label)
	LineEditStyle.apply(external_editor_edit)
	FileDialogStyle.apply(external_editor_dialog, I18nHelper.file_dialog_label_texts())
	ui.style_field_label(local_model_service_label)
	ButtonStyle.apply_action_button(local_model_service_button)
	ui.style_field_label(restart_web_server_label)
	ButtonStyle.apply_action_button(restart_web_server_button)
	pass
