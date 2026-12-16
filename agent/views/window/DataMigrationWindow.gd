class_name DataMigrationWindow
extends CommonWindow

## Migration UI: asks once about a previous installation.
##
## The window only gathers the previous app folder; copying `cloud/`, the marker and the restore on
## the next start all live in [DataMigrationManager]. Closing the window is "not now" — the same
## folder is offered again next start; only [b]Don't migrate[/b] records a refusal.
##
## Layout: a header that states the intent, the source picker, one card summarizing what travels and
## where it lands, a status line, and the actions in the footer. Validation runs on every source edit,
## so [member start_button] only lights up when the migration can actually run. The window takes the
## height its content needs ([method CommonWindow.present_center_and_fit]), so scaled fonts or a wrapped hint
## never push the footer out of view.

const ERROR_NO_SOURCE := "agent.data_migration.error_no_source"
const ERROR_NO_ITEMS := "agent.data_migration.error_no_items"
const ERROR_SAME_PATH := "agent.data_migration.error_same_path"
const ERROR_NESTED := "agent.data_migration.error_nested"

const GROUP_NAME: StringName = &"data_migration_window"
const WINDOW_WIDTH_PERCENT := 40

const ICON_HEADER := "res://agent/asset/mdi/cloud_sync.svg"
const ICON_SOURCE := "res://agent/asset/mdi/folder_open.svg"
const ICON_SOURCE_MISSING := "res://agent/asset/mdi/folder_off.svg"
const ICON_TARGET := "res://agent/asset/mdi/cloud.svg"
const ICON_HINT := "res://agent/asset/mdi/info.svg"
const ICON_HINT_WARNING := "res://agent/asset/mdi/warning.svg"

var header_badge: PanelContainer
var header_icon: TextureRect
var title_label: Label
var subtitle_label: Label
var source_section_label: Label
var source_edit: LineEdit
var browse_button: Button
var detected_row: HBoxContainer
var detected_icon: TextureRect
var detected_label: Label
var summary_card: PanelContainer
var summary_label: Label
var files_caption_label: Label
var size_label: Label
var size_caption_label: Label
var stats_divider: ColorRect
var card_divider: ColorRect
var target_icon: TextureRect
var target_caption_label: Label
var target_label: Label
var hint_icon: TextureRect
var status_label: Label
var start_button: Button
var reject_button: Button
var picker: FileDialog

var migrating := false
## Files found under the source `cloud/`, cached from the last [method refresh_source] so a theme or
## locale refresh does not walk the folder again.
var cloud_file_count := 0
## Error key of the last failed run; shown in the status line until the source changes.
var action_error := StringUtils.EMPTY


## One stat of the summary card: the number over its caption, sharing an expanding column.
class StatColumn:
	extends VBoxContainer

	var value: Label
	var caption: Label

	func _init() -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 0)
		value = Label.new()
		value.add_theme_font_size_override("font_size", Typography.headline_small)
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(value)
		caption = Label.new()
		caption.add_theme_font_size_override("font_size", Typography.label_medium)
		add_child(caption)
		pass


func _init() -> void:
	super()
	add_to_group(GROUP_NAME)
	# The only application window that owns its input: the question decides which data folder the app
	# uses, so the toolbar behind it must not react to clicks meant for the window.
	exclusive = true
	AgentEvents.events.locale_changed.connect(apply_locale)
	container.add_child(build_root_margin())
	build_picker()
	apply_locale()
	pass


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func build_root_margin() -> MarginContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", Margin.ma_6)
	margin.add_theme_constant_override("margin_right", Margin.ma_6)
	margin.add_theme_constant_override("margin_top", Margin.ma_5)
	margin.add_theme_constant_override("margin_bottom", Margin.ma_5)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", Margin.ma_4)
	margin.add_child(content)
	build_header(content)
	build_source_section(content)
	build_summary_card(content)
	build_status_line(content)
	build_footer(content)
	return margin


## Intent first: what the window does and what happens when it finishes.
func build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_4)
	parent.add_child(header)
	header_badge = PanelContainer.new()
	header_badge.custom_minimum_size = ControlSize.square(ControlSize.xl)
	header_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(header_badge)
	var badge_center := CenterContainer.new()
	header_badge.add_child(badge_center)
	header_icon = create_icon(ControlSize.icon_lg)
	badge_center.add_child(header_icon)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	titles.add_theme_constant_override("separation", Margin.ma_1)
	header.add_child(titles)
	title_label = create_label(Typography.title_large)
	titles.add_child(title_label)
	subtitle_label = create_label(Typography.body_small)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(subtitle_label)
	pass


func build_source_section(parent: VBoxContainer) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", Margin.ma_2)
	parent.add_child(section)
	source_section_label = create_label(Typography.label_large)
	section.add_child(source_section_label)
	var source_row := HBoxContainer.new()
	source_row.add_theme_constant_override("separation", Margin.ma_2)
	section.add_child(source_row)
	source_edit = LineEdit.new()
	source_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	source_edit.custom_minimum_size.y = ControlSize.lg
	source_edit.text_submitted.connect(refresh_source)
	source_edit.focus_exited.connect(on_source_focus_exited)
	source_row.add_child(source_edit)
	browse_button = Button.new()
	browse_button.custom_minimum_size.y = ControlSize.lg
	browse_button.focus_mode = Control.FOCUS_NONE
	browse_button.pressed.connect(on_browse_pressed)
	source_row.add_child(browse_button)
	detected_row = HBoxContainer.new()
	detected_row.add_theme_constant_override("separation", Margin.ma_1)
	section.add_child(detected_row)
	detected_icon = create_icon(ControlSize.icon_sm)
	detected_row.add_child(detected_icon)
	detected_label = create_label(Typography.label_medium)
	detected_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detected_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detected_row.add_child(detected_label)
	pass


## One card for the payload and its destination: the numbers that justify the action, then the path
## it lands in.
func build_summary_card(parent: VBoxContainer) -> void:
	summary_card = PanelContainer.new()
	summary_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(summary_card)
	var card_content := VBoxContainer.new()
	card_content.add_theme_constant_override("separation", Margin.ma_3)
	summary_card.add_child(card_content)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", Margin.ma_5)
	card_content.add_child(stats)
	var files_stat := StatColumn.new()
	stats.add_child(files_stat)
	summary_label = files_stat.value
	files_caption_label = files_stat.caption
	stats_divider = make_vertical_divider()
	stats.add_child(stats_divider)
	var size_stat := StatColumn.new()
	stats.add_child(size_stat)
	size_label = size_stat.value
	size_caption_label = size_stat.caption
	card_divider = make_horizontal_divider()
	card_content.add_child(card_divider)
	var target_row := HBoxContainer.new()
	target_row.add_theme_constant_override("separation", Margin.ma_2)
	card_content.add_child(target_row)
	target_icon = create_icon(ControlSize.icon_md)
	target_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	target_row.add_child(target_icon)
	var target_text := VBoxContainer.new()
	target_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_text.add_theme_constant_override("separation", 0)
	target_row.add_child(target_text)
	target_caption_label = create_label(Typography.label_small)
	target_text.add_child(target_caption_label)
	target_label = create_label(Typography.body_medium)
	target_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	target_text.add_child(target_label)
	pass


func build_status_line(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", Margin.ma_2)
	parent.add_child(row)
	hint_icon = create_icon(ControlSize.icon_sm)
	hint_icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(hint_icon)
	status_label = create_label(Typography.body_small)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(status_label)
	pass


## Actions sit in the footer, primary on the right: reading order reaches "start" last, and the
## destructive-ish "never ask again" stays away from the accent button.
func build_footer(parent: VBoxContainer) -> void:
	parent.add_child(make_horizontal_divider())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", Margin.ma_2)
	parent.add_child(buttons)
	buttons.add_child(make_spacer())
	reject_button = Button.new()
	reject_button.custom_minimum_size.y = ControlSize.md
	reject_button.focus_mode = Control.FOCUS_NONE
	reject_button.pressed.connect(on_reject_pressed)
	buttons.add_child(reject_button)
	start_button = Button.new()
	start_button.custom_minimum_size.y = ControlSize.md
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.pressed.connect(on_start_pressed)
	buttons.add_child(start_button)
	pass


func build_picker() -> void:
	picker = FileDialog.new()
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.dir_selected.connect(on_picker_selected)
	add_child(picker)
	pass


func create_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	return label


func create_icon(icon_size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = ControlSize.square(icon_size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return icon


func make_spacer() -> Control:
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer


func make_horizontal_divider() -> ColorRect:
	var divider := ColorRect.new()
	divider.custom_minimum_size.y = ControlSize.border_xs
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


func make_vertical_divider() -> ColorRect:
	var divider := ColorRect.new()
	divider.custom_minimum_size.x = ControlSize.border_xs
	divider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


# ---------------------------------------------------------------------------
# Theme & locale
# ---------------------------------------------------------------------------

func apply_theme() -> void:
	super()
	container.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(ThemeColor.inset_surface))
	header_badge.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(
		ThemeColor.alpha_theme_color(Weights.w_3), ControlSize.radius_lg, Margin.ma_3, Margin.ma_3))
	summary_card.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(ThemeColor.card_surface,
		ControlSize.radius_lg, Margin.ma_4, Margin.ma_4, Colors.outline_variant, ControlSize.border_xs))
	title_label.add_theme_color_override("font_color", ThemeColor.title_color)
	subtitle_label.add_theme_color_override("font_color", Colors.secondary_text)
	source_section_label.add_theme_color_override("font_color", Colors.secondary_text)
	summary_label.add_theme_color_override("font_color", ThemeColor.accent_theme_color())
	size_label.add_theme_color_override("font_color", ThemeColor.accent_theme_color())
	files_caption_label.add_theme_color_override("font_color", Colors.secondary_text)
	size_caption_label.add_theme_color_override("font_color", Colors.secondary_text)
	target_caption_label.add_theme_color_override("font_color", Colors.secondary_text)
	target_label.add_theme_color_override("font_color", ThemeColor.title_color)
	stats_divider.color = Colors.outline_variant
	card_divider.color = Colors.outline_variant
	header_icon.texture = IconStyle.tinted(ICON_HEADER, ThemeColor.accent_theme_color(), ControlSize.icon_lg)
	target_icon.texture = IconStyle.tinted(ICON_TARGET, Colors.secondary_text, ControlSize.icon_md)
	LineEditStyle.apply(source_edit)
	ButtonStyle.apply_action_button(start_button)
	var secondary_buttons: Array[Button] = [browse_button, reject_button]
	for button: Button in secondary_buttons:
		style_secondary_button(button)
	FileDialogStyle.apply(picker, I18nHelper.file_dialog_label_texts())
	refresh_state()
	pass


func style_secondary_button(button: Button) -> void:
	ButtonStyle.apply_font_colors(button, Colors.primary_text, Colors.primary_text, Colors.primary_text)
	var normal := StyleBoxHelper.create_style_box_flat(ThemeColor.card_surface, ControlSize.radius_md, Margin.ma_3, Margin.ma_1,
		Colors.outline_variant, ControlSize.border_xs)
	ButtonStyle.apply_style(button, normal)
	pass


func apply_locale() -> void:
	var window_title := I18n.t("agent.data_migration.title")
	title = window_title
	title_label.text = window_title
	subtitle_label.text = I18n.t("agent.data_migration.subtitle")
	source_section_label.text = I18n.t("agent.data_migration.source_section")
	source_edit.placeholder_text = I18n.t("agent.data_migration.source_placeholder")
	browse_button.text = I18n.t("agent.data_migration.browse")
	start_button.text = I18n.t("agent.data_migration.start")
	reject_button.text = I18n.t("agent.data_migration.reject")
	files_caption_label.text = I18n.t("agent.data_migration.stat_files_caption")
	size_caption_label.text = I18n.t("agent.data_migration.stat_size_caption")
	target_caption_label.text = I18n.t("agent.data_migration.target_caption")
	var target := Workspace.get_shared_data_dir()
	target_label.text = target
	target_label.tooltip_text = target
	apply_theme()
	refresh_source(source_edit.text)
	pass


# ---------------------------------------------------------------------------
# Source
# ---------------------------------------------------------------------------

## Resolves [param raw] to a data folder and shows how much `cloud/` data it holds.
func refresh_source(raw: String) -> void:
	action_error = StringUtils.EMPTY
	var root := DataMigrationManager.resolve_source_root(raw)
	if root.is_empty():
		# An untouched field is not an error yet: it shows the same guidance as the placeholder
		# instead of a warning for a path the user has not typed.
		var raw_path := raw.strip_edges()
		detected_label.text = I18n.t("agent.data_migration.source_placeholder" if raw_path.is_empty() else "agent.data_migration.source_missing")
		detected_label.tooltip_text = raw_path
		cloud_file_count = 0
		set_stats(0, 0)
	else:
		detected_label.text = StringUtils.format(I18n.t("agent.data_migration.detected"), root)
		detected_label.tooltip_text = root
		var file_stats := FileUtils.get_file_count_and_size(root.path_join(Workspace.CLOUD_SUBDIR))
		cloud_file_count = file_stats.key
		set_stats(file_stats.key, file_stats.value)
	refresh_state()
	pass


func set_stats(file_count: int, total_bytes: int) -> void:
	summary_label.text = str(file_count)
	size_label.text = FileUtils.humanize_bytes(total_bytes)
	pass


func on_source_focus_exited() -> void:
	refresh_source(source_edit.text)
	pass


func on_browse_pressed() -> void:
	var start_dir := DataMigrationManager.resolve_source_root(source_edit.text)
	if start_dir.is_empty():
		start_dir = Workspace.get_app_dir()
	picker.current_dir = start_dir
	FileDialogStyle.present_center_percent(picker, 60, 70, I18nHelper.file_dialog_label_texts())
	pass


func on_picker_selected(path: String) -> void:
	source_edit.text = path
	refresh_source(path)
	pass


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## Keeps the actions, the status line and the icon states in sync with the source and the running
## migration. A source that cannot be migrated disables [member start_button] and explains why in the
## status line instead of letting the click fail through an alert.
func refresh_state() -> void:
	start_button.visible = not migrating
	reject_button.visible = not migrating
	source_edit.editable = not migrating
	browse_button.disabled = migrating
	if migrating:
		return
	var root := DataMigrationManager.resolve_source_root(source_edit.text)
	var blank := source_edit.text.strip_edges().is_empty()
	style_detected_row(root, blank)
	# The count comes from the last scan, so only the cheap path checks run on every refresh.
	var error := StringUtils.EMPTY
	if not root.is_empty():
		error = ERROR_NO_ITEMS if cloud_file_count == 0 else validate_paths(root)
	start_button.disabled = root.is_empty() or not error.is_empty()
	var message := "agent.data_migration.hint"
	if not error.is_empty():
		message = error
	elif not action_error.is_empty():
		message = action_error
	var warning := message != "agent.data_migration.hint"
	status_label.text = I18n.t(message)
	status_label.add_theme_color_override("font_color", Colors.warning if warning else Colors.secondary_text)
	hint_icon.texture = IconStyle.tinted(ICON_HINT_WARNING if warning else ICON_HINT,
		Colors.warning if warning else Colors.secondary_text, ControlSize.icon_sm)
	# An empty source reads as information, not as a result: hold the numbers back to secondary text.
	summary_label.add_theme_color_override("font_color",
		ThemeColor.accent_theme_color() if cloud_file_count > 0 else Colors.secondary_text)
	pass


## Source line state: neutral while the field is empty, a warning when the path does not resolve,
## and the accent once a data folder was found. Hidden entirely for an untouched field, where it
## would only repeat the placeholder above it.
func style_detected_row(root: String, blank: bool) -> void:
	detected_row.visible = not root.is_empty() or not blank
	var icon_path := ICON_SOURCE
	var icon_color: Color = ThemeColor.accent_theme_color()
	if root.is_empty():
		icon_path = ICON_SOURCE if blank else ICON_SOURCE_MISSING
		icon_color = Colors.secondary_text if blank else Colors.warning
	detected_icon.texture = IconStyle.tinted(icon_path, icon_color, ControlSize.icon_sm)
	detected_label.add_theme_color_override("font_color",
		Colors.secondary_text if not root.is_empty() or blank else Colors.warning)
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
	action_error = StringUtils.EMPTY
	migrating = true
	status_label.text = I18n.t("agent.data_migration.copying")
	refresh_state()
	error = await DataMigrationManager.async_migrate(source)
	migrating = false
	if not error.is_empty():
		Alert.alert(I18n.t(error), Colors.error)
		action_error = error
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
	return validate_paths(source)


## Same-or-nested check only: no folder scan, so the UI can run it on every refresh.
static func validate_paths(source: String) -> String:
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
	window.present_center_and_fit(WINDOW_WIDTH_PERCENT)
	pass
