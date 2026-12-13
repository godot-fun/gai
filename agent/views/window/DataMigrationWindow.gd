class_name DataMigrationWindow
extends CommonWindow

## Migration UI: asks once about a previous installation.
##
## The window only gathers the previous app folder; copying `cloud/`, the marker and the restore on
## the next start all live in [DataMigrationManager]. Closing the window is "not now" — the same
## folder is offered again next start; only [b]Don't migrate[/b] records a refusal.

const ERROR_NO_SOURCE := "agent.data_migration.error_no_source"
const ERROR_NO_ITEMS := "agent.data_migration.error_no_items"
const ERROR_SAME_PATH := "agent.data_migration.error_same_path"
const ERROR_NESTED := "agent.data_migration.error_nested"

const GROUP_NAME: StringName = &"data_migration_window"
const WINDOW_WIDTH_PERCENT := 48
const WINDOW_HEIGHT_PERCENT := 46

var source_edit: LineEdit
var browse_button: Button
var detected_label: Label
var summary_label: Label
var target_label: Label
var status_label: Label
var start_button: Button
var reject_button: Button
var picker: FileDialog

var migrating := false


func _init() -> void:
	super()
	add_to_group(GROUP_NAME)
	# The only application window that owns its input: the question decides which data folder the app
	# uses, so the toolbar behind it must not react to clicks meant for the window.
	exclusive = true
	AgentEvents.events.locale_changed.connect(apply_locale)
	build_window()
	apply_locale()
	pass


func build_window() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", Margin.ma_4)
	margin.add_theme_constant_override("margin_right", Margin.ma_4)
	margin.add_theme_constant_override("margin_top", Margin.ma_3)
	margin.add_theme_constant_override("margin_bottom", Margin.ma_3)
	container.add_child(margin)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", Margin.ma_2)
	margin.add_child(content)

	var source_row := HBoxContainer.new()
	source_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source_row.add_theme_constant_override("separation", Margin.ma_2)
	content.add_child(source_row)
	source_edit = LineEdit.new()
	source_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source_edit.custom_minimum_size.y = ControlSize.md
	source_edit.text_submitted.connect(refresh_source)
	source_row.add_child(source_edit)
	browse_button = Button.new()
	browse_button.custom_minimum_size.y = ControlSize.md
	browse_button.focus_mode = Control.FOCUS_NONE
	browse_button.pressed.connect(on_browse_pressed)
	source_row.add_child(browse_button)

	detected_label = Label.new()
	detected_label.add_theme_font_size_override("font_size", Typography.label_small)
	detected_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(detected_label)

	summary_label = Label.new()
	summary_label.add_theme_font_size_override("font_size", Typography.title_medium)
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(summary_label)

	target_label = Label.new()
	target_label.add_theme_font_size_override("font_size", Typography.label_small)
	target_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	content.add_child(target_label)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", Typography.label_large)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(status_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", Margin.ma_2)
	content.add_child(buttons)
	start_button = Button.new()
	start_button.custom_minimum_size.y = ControlSize.md
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.pressed.connect(on_start_pressed)
	buttons.add_child(start_button)
	reject_button = Button.new()
	reject_button.custom_minimum_size.y = ControlSize.md
	reject_button.focus_mode = Control.FOCUS_NONE
	reject_button.pressed.connect(on_reject_pressed)
	buttons.add_child(reject_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)

	picker = FileDialog.new()
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.dir_selected.connect(on_picker_selected)
	add_child(picker)
	pass


func apply_theme() -> void:
	super()
	container.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(ThemeColor.inset_surface))
	LineEditStyle.apply(source_edit)
	detected_label.add_theme_color_override("font_color", Colors.secondary_text)
	target_label.add_theme_color_override("font_color", Colors.secondary_text)
	status_label.add_theme_color_override("font_color", Colors.secondary_text)
	summary_label.add_theme_color_override("font_color", Colors.primary_text)
	ButtonStyle.apply_action_button(start_button)
	var secondary_buttons: Array[Button] = [browse_button, reject_button]
	for button: Button in secondary_buttons:
		style_secondary_button(button)
	FileDialogStyle.apply(picker, I18nHelper.file_dialog_label_texts())
	pass


func style_secondary_button(button: Button) -> void:
	ButtonStyle.apply_font_colors(button, Colors.primary_text, Colors.primary_text, Colors.primary_text)
	var normal := StyleBoxHelper.create_style_box_flat(ThemeColor.card_surface, ControlSize.radius_md, Margin.ma_3, Margin.ma_1,
		Colors.outline_variant, ControlSize.border_xs)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ThemeColor.selected_surface
	hover.border_color = ThemeColor.accent_theme_color()
	ButtonStyle.apply_style(button, normal, hover, hover.duplicate())
	button.add_theme_stylebox_override("hover_pressed", normal.duplicate())
	pass


func apply_locale() -> void:
	title = I18n.t("agent.data_migration.title")
	source_edit.placeholder_text = I18n.t("agent.data_migration.source_placeholder")
	browse_button.text = I18n.t("agent.data_migration.browse")
	start_button.text = I18n.t("agent.data_migration.start")
	reject_button.text = I18n.t("agent.data_migration.reject")
	target_label.text = StringUtils.format(I18n.t("agent.data_migration.target"), Workspace.get_shared_data_dir())
	refresh_source(source_edit.text)
	apply_theme()
	pass


# ---------------------------------------------------------------------------
# Source
# ---------------------------------------------------------------------------

## Resolves [param raw] to a data folder and shows how much `cloud/` data it holds.
func refresh_source(raw: String) -> void:
	var root := DataMigrationManager.resolve_source_root(raw)
	if root.is_empty():
		detected_label.text = I18n.t("agent.data_migration.source_missing")
		summary_label.text = StringUtils.EMPTY
		refresh_state()
		return
	detected_label.text = StringUtils.format(I18n.t("agent.data_migration.detected"), root)
	var file_stats := FileUtils.get_file_count_and_size(root.path_join(Workspace.CLOUD_SUBDIR))
	if file_stats.key == 0:
		summary_label.text = I18n.t("agent.data_migration.summary_empty")
	else:
		summary_label.text = StringUtils.format(I18n.t("agent.data_migration.summary"),
			file_stats.key, FileUtils.humanize_bytes(file_stats.value))
	refresh_state()
	pass


func on_browse_pressed() -> void:
	var start_dir := DataMigrationManager.resolve_source_root(source_edit.text)
	if start_dir.is_empty():
		start_dir = Workspace.get_app_dir()
	picker.current_dir = start_dir
	FileDialogStyle.present_centered(picker, 60, 70, I18nHelper.file_dialog_label_texts())
	pass


func on_picker_selected(path: String) -> void:
	source_edit.text = path
	refresh_source(path)
	pass


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## Keeps the buttons and the status line in sync with the running migration.
func refresh_state() -> void:
	start_button.visible = not migrating
	reject_button.visible = not migrating
	source_edit.editable = not migrating
	browse_button.disabled = migrating
	if migrating:
		return
	status_label.text = I18n.t("agent.data_migration.hint")
	pass


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func on_start_pressed() -> void:
	if migrating:
		return
	var source := DataMigrationManager.resolve_source_root(source_edit.text)
	var error := validate_source(source)
	if not error.is_empty():
		Alert.alert(I18n.t(error), Colors.error)
		return
	# The note window saves its editor text on application end; close it first so an empty note loaded
	# from the previous cloud folder can never overwrite the migrated note.md.
	NoteWindow.close_open_notes()
	migrating = true
	status_label.text = I18n.t("agent.data_migration.copying")
	refresh_state()
	error = await DataMigrationManager.async_migrate(source)
	migrating = false
	if not error.is_empty():
		Alert.alert(I18n.t(error), Colors.error)
		status_label.text = I18n.t(error)
	else:
		# The replace is done; quit right away so nothing writes the old in-memory settings over it.
		gdf.shutdown()
		return
	refresh_state()
	pass


func on_reject_pressed() -> void:
	DataMigrationManager.reject()
	on_close_requested()
	pass


func on_close_requested() -> void:
	# Copying cannot be interrupted; keep the window alive until the replace finishes.
	if migrating:
		return
	super()
	pass


func dismiss_on_focus_out() -> bool:
	return false


# ---------------------------------------------------------------------------
# Static methods
# ---------------------------------------------------------------------------

## Error key that blocks a migration from the data folder [param source]; empty means runnable.
static func validate_source(source: String) -> String:
	if source.is_empty():
		return ERROR_NO_SOURCE
	if FileUtils.get_file_count_and_size(source.path_join(Workspace.CLOUD_SUBDIR)).key == 0:
		return ERROR_NO_ITEMS
	var target := Workspace.get_shared_data_dir()
	if FileUtils.is_same_path(source, target):
		return ERROR_SAME_PATH
	if FileUtils.is_relative_to(target, source) or FileUtils.is_relative_to(source, target):
		return ERROR_NESTED
	return StringUtils.EMPTY


static func is_open() -> bool:
	return gdf.is_ready() and not gdf.gdf_node.get_tree().get_nodes_in_group(GROUP_NAME).is_empty()


## Opened one idle frame after [method DataMigrationManager.bootstrap] found a previous folder worth
## asking about.
static func show_window() -> void:
	var app_dir := DataMigrationManager.marker.current
	if is_open() or app_dir.is_empty():
		return
	var window := DataMigrationWindow.new()
	gdf.gdf_node.add_child(window)
	window.source_edit.text = app_dir
	window.refresh_source(app_dir)
	window.present_centered(WINDOW_WIDTH_PERCENT, WINDOW_HEIGHT_PERCENT)
	pass
