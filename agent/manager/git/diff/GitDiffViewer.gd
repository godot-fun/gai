class_name GitDiffViewer
extends CommonWindow

## Side-by-side source comparison. The left CodeEdit is an immutable snapshot; the right CodeEdit
## loads the current workspace file and saves only if it has not changed again while being edited.

const SCREEN_SIZE_RATIO := 0.80
## Give the editable current-file pane slightly more room than the read-only original pane.
const INITIAL_LEFT_PANE_RATIO := 0.45
const CHANGED_LINE_ALPHA := 0.22
const COLLAPSED_CONTEXT_LINES := 3
const OPEN_IN_EDITOR_ICON_PATH := "res://agent/asset/image/ui/open_in_new.svg"
const COLLAPSE_UNCHANGED_ICON_PATH := "res://agent/asset/image/ui/unfold_less.svg"
const EXPAND_UNCHANGED_ICON_PATH := "res://agent/asset/image/ui/unfold_more.svg"
## Rasterize UI SVGs oversized; icon_max_width trims them back to the icon token so they stay crisp.
const ICON_RASTER_SCALE := 2.0

var files: Array[GitDiffFile] = []
var workspace: String = ""
var selected_index := 0
## Exact workspace text loaded when the current file was selected.
var baseline_text := ""
## Absolute path of the right pane's file, or empty when it does not exist on disk.
var current_file_path := ""
## Programmatic text replacement emits CodeEdit.text_changed too; suppress it while loading/reverting.
var suppress_text_changed := false
## Both scrollbars emit when assigned, so this guard prevents left/right signal recursion.
var syncing_scroll := false
var displayed_changed := GitDiffParser.ChangedLines.new()

var path_label: Label
var position_label: Label
var status_label: Label
var previous_button: Button
var next_button: Button
var previous_change_button: Button
var next_change_button: Button
var collapse_unchanged_button: Button
var change_position_label: Label
var revert_button: Button
var open_editor_button: Button
var toolbar_panel: PanelContainer
var heading_container: HBoxContainer
var split_container: HSplitContainer
var left_edit: CodeEdit
var right_edit: CodeEdit
var connector: GitDiffConnector
var heading_labels: Array[Label] = []
var left_heading_panel: PanelContainer
var heading_spacer: PanelContainer
var right_heading_panel: PanelContainer
var displayed_hunks: Array[GitDiffParser.DiffHunk] = []
var selected_hunk := -1
var collapse_unchanged := false
## Applied after the first live diff finishes so the initial state can be restored without
## collapsing before the hunk list exists.
var initial_collapse_pending := false
var collapsed_left_source := ""
var collapsed_right_source := ""
var collapsed_left_line_map: Array[int] = []
var collapsed_right_line_map: Array[int] = []
## Display-line index to collapsed-gap index for the left editor.
var collapsed_left_markers: Dictionary[int, int] = {}
## Display-line index to collapsed-gap index for the right editor.
var collapsed_right_markers: Dictionary[int, int] = {}
## Set-like map of collapsed-gap indices that the user has expanded.
var expanded_collapsed_gaps: Dictionary[int, bool] = {}


func _init() -> void:
	super()
	title = I18n.t("git.title")
	gdf.events.locale_changed.connect(apply_locale)
	build_ui()
	pass


## Opens one viewer for a cached run. There is deliberately no file sidebar: navigation stays in
## the compact toolbar, while [param selected_path] lets a clicked chat-bubble path open directly.
static func show_files(diff_files: Array[GitDiffFile], working_dir: String, selected_path: String = "") -> void:
	if diff_files.is_empty():
		return
	var viewer := GitDiffViewer.new()
	viewer.files = diff_files
	viewer.workspace = FileUtils.normalize_path(working_dir)
	for index in diff_files.size():
		if diff_files[index].display_path() == selected_path.replace("\\", "/"):
			viewer.selected_index = index
			break
	gdf.gdf_node.add_child(viewer)
	var viewport_size := gdf.gdf_node.get_tree().root.get_visible_rect().size
	viewer.size = Vector2i(int(viewport_size.x * SCREEN_SIZE_RATIO), int(viewport_size.y * SCREEN_SIZE_RATIO))
	viewer.load_selected_file()
	viewer.popup_centered()
	# Embedded Window fonts need the main-window stretch ratio; set once after popup embeds.
	viewer.oversampling_override = DisplayScale.compute_ui_scale()
	viewer.reset_split.call_deferred()
	viewer.right_edit.grab_focus()
	viewer.reset_editor_view.call_deferred()
	pass


func reset_editor_view() -> void:
	left_edit.set_caret_line(0)
	right_edit.set_caret_line(0)
	left_edit.set_caret_column(0)
	right_edit.set_caret_column(0)
	syncing_scroll = true
	left_edit.scroll_vertical = 0.0
	right_edit.scroll_vertical = 0.0
	syncing_scroll = false
	connector.queue_redraw()
	pass


func build_ui() -> void:
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 0)
	container.add_child(root)

	toolbar_panel = PanelContainer.new()
	toolbar_panel.custom_minimum_size.y = ControlSize.md
	root.add_child(toolbar_panel)
	var toolbar := HBoxContainer.new()
	toolbar.custom_minimum_size.y = ControlSize.md
	toolbar.add_theme_constant_override("separation", Margin.ma_2)
	toolbar_panel.add_child(toolbar)
	previous_button = make_button("◀", I18n.t("git.previous_file"))
	style_navigation_button_size(previous_button)
	previous_button.pressed.connect(select_relative.bind(-1))
	toolbar.add_child(previous_button)
	next_button = make_button("▶", I18n.t("git.next_file"))
	style_navigation_button_size(next_button)
	next_button.pressed.connect(select_relative.bind(1))
	toolbar.add_child(next_button)
	path_label = Label.new()
	path_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	toolbar.add_child(path_label)
	previous_change_button = make_button("↑", I18n.t("git.previous_difference"))
	style_navigation_button_size(previous_change_button)
	previous_change_button.pressed.connect(select_relative_hunk.bind(-1))
	toolbar.add_child(previous_change_button)
	next_change_button = make_button("↓", I18n.t("git.next_difference"))
	style_navigation_button_size(next_change_button)
	next_change_button.pressed.connect(select_relative_hunk.bind(1))
	toolbar.add_child(next_change_button)
	collapse_unchanged_button = make_button(StringUtils.EMPTY, I18n.t("git.collapse_unchanged"))
	style_navigation_button_size(collapse_unchanged_button)
	collapse_unchanged_button.pressed.connect(toggle_collapse_unchanged)
	toolbar.add_child(collapse_unchanged_button)
	change_position_label = Label.new()
	toolbar.add_child(change_position_label)
	status_label = Label.new()
	toolbar.add_child(status_label)
	position_label = Label.new()
	toolbar.add_child(position_label)
	revert_button = make_button(I18n.t("git.revert"), I18n.t("git.revert_file"))
	revert_button.custom_minimum_size.y = ControlSize.sm
	revert_button.pressed.connect(revert_current)
	toolbar.add_child(revert_button)
	open_editor_button = make_button(StringUtils.EMPTY, I18n.t("git.open_in_editor"))
	style_navigation_button_size(open_editor_button)
	open_editor_button.disabled = true
	# The workspace editor selection, the OS fallback and the error alerts all live in EditorDiscovery.
	open_editor_button.pressed.connect(func() -> void: await EditorDiscovery.async_open_file(current_file_path))
	toolbar.add_child(open_editor_button)

	# Headings must not be children of the editor SplitContainer. Otherwise its grabber extends up
	# through the heading row; a plain HBox mirrors left edit | connector | right edit widths.
	heading_container = HBoxContainer.new()
	heading_container.add_theme_constant_override("separation", 0)
	root.add_child(heading_container)
	left_heading_panel = add_heading_panel(heading_container, I18n.t("git.original_read_only"))
	heading_spacer = PanelContainer.new()
	heading_spacer.custom_minimum_size.y = ControlSize.md
	heading_spacer.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN # width set in sync_heading_widths()
	heading_container.add_child(heading_spacer)
	right_heading_panel = add_heading_panel(heading_container, I18n.t("git.current_editable"))

	split_container = HSplitContainer.new()
	split_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_container.split_offset = 0
	# No gap between left edit and connector; drag still works via the transparent grabber.
	split_container.add_theme_constant_override("separation", 0)
	# resized covers both window resize and split dragging once child sizes have settled.
	split_container.resized.connect(sync_heading_widths)
	root.add_child(split_container)
	left_edit = make_code_edit(false)
	right_edit = make_code_edit(true)
	connector = GitDiffConnector.new()
	connector.set_editors(left_edit, right_edit)
	connector.revert_requested.connect(revert_hunk)
	left_edit.get_v_scroll_bar().value_changed.connect(on_left_scroll)
	right_edit.get_v_scroll_bar().value_changed.connect(on_right_scroll)
	right_edit.text_changed.connect(on_right_text_changed)
	left_edit.gui_input.connect(on_left_edit_gui_input)
	right_edit.gui_input.connect(on_right_edit_gui_input)
	split_container.add_child(left_edit)
	var right_side := HBoxContainer.new()
	right_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Match left CodeEdit height in the split; HBox children then fill that height by default.
	right_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_side.add_theme_constant_override("separation", 0)
	right_side.add_child(connector)
	right_side.add_child(right_edit)
	split_container.add_child(right_side)

	apply_theme()
	pass


func apply_locale() -> void:
	title = I18n.t("git.title")
	previous_button.tooltip_text = I18n.t("git.previous_file")
	next_button.tooltip_text = I18n.t("git.next_file")
	previous_change_button.tooltip_text = I18n.t("git.previous_difference")
	next_change_button.tooltip_text = I18n.t("git.next_difference")
	refresh_collapse_button()
	revert_button.text = I18n.t("git.revert")
	revert_button.tooltip_text = I18n.t("git.revert_file")
	open_editor_button.tooltip_text = I18n.t("git.open_in_editor")
	heading_labels[0].text = I18n.t("git.original_read_only")
	heading_labels[1].text = I18n.t("git.current_editable")
	if not files.is_empty():
		var file := files[selected_index]
		status_label.text = I18n.t("git.binary_file") if file.binary else I18n.t("git.status_" + file.status)
		refresh_hunk_controls()
	pass


func reset_split() -> void:
	# Split offset is relative to the center. Run after popup layout so the initial 45/55 balance
	# uses the final window width; users can still drag the separator afterward.
	split_container.split_offset = initial_split_offset(split_container.size.x)
	sync_heading_widths()
	pass


## Converts the desired left-pane ratio into HSplitContainer's center-relative pixel offset.
static func initial_split_offset(split_width: float) -> int:
	return roundi(split_width * (INITIAL_LEFT_PANE_RATIO - 0.5))


func add_heading_panel(parent: Container, heading: String) -> PanelContainer:
	var heading_panel := PanelContainer.new()
	heading_panel.custom_minimum_size.y = ControlSize.md
	heading_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(heading_panel)
	var label := Label.new()
	label.text = heading
	label.custom_minimum_size.y = ControlSize.md
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", ThemeColor.body_color)
	label.add_theme_font_override("font", Fonts.medium())
	label.add_theme_font_size_override("font_size", Typography.label_large)
	heading_labels.append(label)
	heading_panel.add_child(label)
	return heading_panel


func sync_heading_widths() -> void:
	# Mirror left edit | split separation + connector | right edit so "Current" starts on the
	# right editor, not over the connector lane.
	var left_width := left_edit.size.x
	var middle_width := float(split_container.get_theme_constant("separation")) + connector.size.x
	var right_width := right_edit.size.x
	if left_width <= 0.0 or right_width <= 0.0:
		return
	heading_spacer.custom_minimum_size.x = middle_width
	left_heading_panel.size_flags_stretch_ratio = left_width
	right_heading_panel.size_flags_stretch_ratio = right_width
	pass


func make_code_edit(editable: bool) -> CodeEdit:
	var edit := CodeEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.editable = editable
	edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	edit.gutters_draw_line_numbers = true
	# Diff colors already identify changed lines; a caret-line tint would make the focused row
	# look selected and compete with those colors in the editable pane.
	edit.highlight_current_line = false
	edit.caret_blink = editable
	return edit


func collapse_left_scroll_bar() -> void:
	if left_edit == null:
		return
	var scroll_bar := left_edit.get_v_scroll_bar()
	# CodeEdit owns this internal bar, so removing the node breaks TextEdit layout updates.
	# Collapse its width and replace every visual state with an empty style instead.
	scroll_bar.custom_minimum_size.x = 0.0
	scroll_bar.add_theme_constant_override("width", 0)
	scroll_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for state in ["scroll", "scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
		scroll_bar.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	pass


func make_button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.custom_minimum_size.y = ControlSize.xs
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_override("font", Fonts.medium())
	button.add_theme_font_size_override("font_size", Typography.label_medium)
	return button


func style_navigation_button_size(button: Button) -> void:
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", Typography.label_medium)
	pass


func load_selected_file() -> void:
	if files.is_empty():
		return
	if collapse_unchanged:
		set_collapse_unchanged(false)
	initial_collapse_pending = GitSetting.get_collapse_unchanged()
	var file := files[selected_index]
	apply_syntax_highlighting(file.display_path())
	current_file_path = resolve_current_path(file)
	# The left side remains the historical pre-run snapshot. For editable entries, the right
	# side follows the live workspace so reopening an old chat diff never presents stale file content.
	var current_text := file.new_text
	if not file.binary and not file.new_path.is_empty():
		var target := FileUtils.normalize_path(workspace.path_join(file.new_path))
		if FileUtils.is_relative_to(target, workspace):
			file.new_exists = FileAccess.file_exists(target)
			current_text = FileUtils.read_file_to_string(target) if file.new_exists else StringUtils.EMPTY
			file.new_text = current_text
			file.new_hash = current_text.sha256_text()
	suppress_text_changed = true
	left_edit.text = file.old_text
	right_edit.text = current_text
	left_edit.set_caret_line(0)
	right_edit.set_caret_line(0)
	left_edit.set_caret_column(0)
	right_edit.set_caret_column(0)
	baseline_text = current_text
	suppress_text_changed = false
	left_edit.editable = false
	right_edit.editable = file.can_edit()
	connector.set_revert_enabled(file.can_edit())
	left_edit.scroll_vertical = 0
	right_edit.scroll_vertical = 0
	collapse_left_scroll_bar()
	path_label.text = file.old_path + " → " + file.new_path if file.old_path != file.new_path and not file.old_path.is_empty() and not file.new_path.is_empty() else file.display_path()
	position_label.text = str(selected_index + 1) + " / " + str(files.size())
	status_label.text = I18n.t("git.status_" + file.status)
	if file.binary:
		status_label.text = I18n.t("git.binary_file")
	previous_button.disabled = files.size() <= 1
	next_button.disabled = files.size() <= 1
	displayed_hunks.clear()
	selected_hunk = -1
	refresh_hunk_controls()
	connector.set_hunks(displayed_hunks, selected_hunk)
	refresh_actions()
	paint_changed_lines()
	pass


func toggle_collapse_unchanged() -> void:
	var enabled := not collapse_unchanged
	if enabled and displayed_hunks.is_empty():
		return
	set_collapse_unchanged(enabled)
	GitSetting.set_collapse_unchanged(enabled)
	pass


func set_collapse_unchanged(enabled: bool) -> void:
	if enabled == collapse_unchanged:
		return
	if enabled and displayed_hunks.is_empty():
		return
	if enabled:
		collapsed_left_source = left_edit.text
		collapsed_right_source = right_edit.text
		expanded_collapsed_gaps.clear()
		collapse_unchanged = true
		build_collapsed_view()
	else:
		collapse_unchanged = false
		suppress_text_changed = true
		left_edit.text = collapsed_left_source
		right_edit.text = collapsed_right_source
		suppress_text_changed = false
		left_edit.editable = false
		right_edit.editable = files[selected_index].can_edit()
		collapsed_left_source = StringUtils.EMPTY
		collapsed_right_source = StringUtils.EMPTY
		collapsed_left_line_map.clear()
		collapsed_right_line_map.clear()
		collapsed_left_markers.clear()
		collapsed_right_markers.clear()
		expanded_collapsed_gaps.clear()
		connector.visible = true
		connector.custom_minimum_size.x = ControlSize.lg
		apply_syntax_highlighting(files[selected_index].display_path())
		paint_changed_lines()
	connector.queue_redraw()
	refresh_actions()
	refresh_collapse_button()
	sync_heading_widths()
	pass


func build_collapsed_view() -> void:
	collapsed_left_line_map.clear()
	collapsed_right_line_map.clear()
	collapsed_left_markers.clear()
	collapsed_right_markers.clear()
	var left_text := build_collapsed_text(collapsed_left_source, true, collapsed_left_line_map, collapsed_left_markers)
	var right_text := build_collapsed_text(collapsed_right_source, false, collapsed_right_line_map, collapsed_right_markers)
	suppress_text_changed = true
	left_edit.text = left_text
	right_edit.text = right_text
	suppress_text_changed = false
	left_edit.editable = false
	right_edit.editable = false
	left_edit.scroll_vertical = 0.0
	right_edit.scroll_vertical = 0.0
	connector.visible = false
	connector.custom_minimum_size.x = 0
	apply_syntax_highlighting(files[selected_index].display_path())
	paint_changed_lines()
	refresh_actions()
	refresh_collapse_button()
	sync_heading_widths()
	pass


func build_collapsed_text(source_text: String, old_side: bool, line_map: Array[int], markers: Dictionary[int, int]) -> String:
	var source_lines := source_text.split(FileUtils.NEWLINE_LF, true)
	var result := PackedStringArray()
	var cursor := 0
	if displayed_hunks.is_empty():
		if not source_lines.is_empty():
			result.append(StringUtils.format(I18n.t("git.unchanged_fragment"), source_lines.size()))
			line_map.append(-1)
			markers[0] = 0
		return FileUtils.NEWLINE_LF.join(result)
	for hunk_index in displayed_hunks.size():
		var hunk := displayed_hunks[hunk_index]
		var start := hunk.old_start - 1 if old_side else hunk.new_start - 1
		var count := hunk.old_count if old_side else hunk.new_count
		var visible_start := clampi(start - COLLAPSED_CONTEXT_LINES, 0, source_lines.size())
		var visible_end := clampi(start + maxi(count, 1) + COLLAPSED_CONTEXT_LINES, 0, source_lines.size())
		if visible_start > cursor:
			append_collapsed_gap(result, line_map, markers, source_lines, cursor, visible_start, hunk_index)
		cursor = visible_start
		for line_index in range(cursor, maxi(cursor, visible_end)):
			result.append(source_lines[line_index])
			line_map.append(line_index)
		cursor = maxi(cursor, visible_end)
	if cursor < source_lines.size():
		append_collapsed_gap(result, line_map, markers, source_lines, cursor, source_lines.size(), displayed_hunks.size())
	return FileUtils.NEWLINE_LF.join(result)


func append_collapsed_gap(result: PackedStringArray, line_map: Array[int], markers: Dictionary[int, int], source_lines: PackedStringArray, gap_start: int, gap_end: int, gap_index: int) -> void:
	if expanded_collapsed_gaps.has(gap_index):
		for line_index in range(gap_start, gap_end):
			result.append(source_lines[line_index])
			line_map.append(line_index)
		return
	var display_line := result.size()
	result.append(StringUtils.format(I18n.t("git.unchanged_fragment"), gap_end - gap_start))
	line_map.append(-1)
	markers[display_line] = gap_index
	pass


func expand_collapsed_gap(gap_index: int) -> void:
	if not collapse_unchanged:
		return
	expanded_collapsed_gaps[gap_index] = true
	build_collapsed_view()
	pass


func on_left_edit_gui_input(event: InputEvent) -> void:
	on_collapsed_edit_gui_input(left_edit, event)
	pass


func on_right_edit_gui_input(event: InputEvent) -> void:
	on_collapsed_edit_gui_input(right_edit, event)
	pass


func on_collapsed_edit_gui_input(edit: CodeEdit, event: InputEvent) -> void:
	if not collapse_unchanged or not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	var line := edit.get_line_column_at_pos(Vector2i(mouse_event.position)).y
	var markers: Dictionary[int, int] = collapsed_left_markers if edit == left_edit else collapsed_right_markers
	if markers.has(line):
		expand_collapsed_gap(int(markers[line]))
		edit.accept_event()
	pass


## Absolute workspace path of the right pane's file; empty when the diff has no such file on disk,
## which happens for deleted entries so "open in editor" stays disabled.
func resolve_current_path(file: GitDiffFile) -> String:
	if file.new_path.is_empty():
		return StringUtils.EMPTY
	var target := FileUtils.normalize_path(workspace.path_join(file.new_path))
	if not FileUtils.is_relative_to(target, workspace) or not FileAccess.file_exists(target):
		return StringUtils.EMPTY
	return target


## Both panes use independently-owned highlighters because a SyntaxHighlighter can belong to only
## one TextEdit. Rebuilding on theme changes also refreshes every syntax color.
func apply_syntax_highlighting(file_path: String) -> void:
	left_edit.syntax_highlighter = CommonHighlighter.create(file_path)
	right_edit.syntax_highlighter = CommonHighlighter.create(file_path)
	pass


## Full text snapshots are compared by Git; binary entries keep their cached changed-line metadata.
func paint_changed_lines() -> void:
	var file := files[selected_index]
	if collapse_unchanged:
		apply_changed_lines(displayed_changed)
	elif not file.binary:
		run_current_git_diff()
	else:
		displayed_changed = file.changed_lines
		apply_changed_lines(displayed_changed)
	pass


func apply_changed_lines(changed: GitDiffParser.ChangedLines) -> void:
	for line in left_edit.get_line_count():
		left_edit.set_line_background_color(line, Color(0, 0, 0, 0))
	for line in right_edit.get_line_count():
		right_edit.set_line_background_color(line, Color(0, 0, 0, 0))
	for line_number: int in changed.old_lines:
		var index := source_to_display_line(collapsed_left_line_map, line_number - 1)
		if index >= 0 and index < left_edit.get_line_count():
			left_edit.set_line_background_color(index, Color(Colors.error, CHANGED_LINE_ALPHA))
	for line_number: int in changed.new_lines:
		var index := source_to_display_line(collapsed_right_line_map, line_number - 1)
		if index >= 0 and index < right_edit.get_line_count():
			right_edit.set_line_background_color(index, Color(Colors.success, CHANGED_LINE_ALPHA))
	pass


func source_to_display_line(line_map: Array[int], source_line: int) -> int:
	if line_map.is_empty():
		return source_line
	for display_line in line_map.size():
		if line_map[display_line] == source_line:
			return display_line
	return -1


func run_current_git_diff() -> void:
	if not is_inside_tree() or collapse_unchanged:
		return
	var old_text := left_edit.text
	var new_text := right_edit.text
	var result := await GitHelper.async_diff_texts(old_text, new_text)
	if not is_inside_tree() or old_text != left_edit.text or new_text != right_edit.text:
		return
	if result.exit_code != 0 and result.exit_code != 1:
		Log.error("live git diff failed exit:[{}] output:[{}]", result.exit_code, result.output.build_string())
		return
	var parsed_diff := GitDiffParser.parse(result.output.build_string())
	displayed_changed = parsed_diff.changed_lines
	displayed_hunks = parsed_diff.hunks
	selected_hunk = -1 if displayed_hunks.is_empty() else clampi(selected_hunk, 0, displayed_hunks.size() - 1)
	apply_changed_lines(displayed_changed)
	refresh_hunk_controls()
	connector.set_hunks(displayed_hunks, selected_hunk)
	if initial_collapse_pending:
		initial_collapse_pending = false
		if GitSetting.get_collapse_unchanged():
			set_collapse_unchanged(true)
	pass


func refresh_hunk_controls() -> void:
	var has_hunks := not displayed_hunks.is_empty()
	previous_change_button.disabled = not has_hunks
	next_change_button.disabled = not has_hunks
	change_position_label.text = I18n.t("git.no_differences") if not has_hunks else StringUtils.format(I18n.t("git.difference_position"), selected_hunk + 1, displayed_hunks.size())
	collapse_unchanged_button.disabled = not has_hunks
	refresh_collapse_button()
	pass


func refresh_collapse_button() -> void:
	if collapse_unchanged_button == null:
		return
	collapse_unchanged_button.tooltip_text = I18n.t("git.expand_unchanged") if collapse_unchanged else I18n.t("git.collapse_unchanged")
	var icon_path := EXPAND_UNCHANGED_ICON_PATH if collapse_unchanged else COLLAPSE_UNCHANGED_ICON_PATH
	collapse_unchanged_button.icon = ImageHelper.tint_svg(icon_path, Colors.primary_text, ICON_RASTER_SCALE)
	pass


func select_relative_hunk(offset: int) -> void:
	if displayed_hunks.is_empty():
		return
	selected_hunk = posmod(selected_hunk + offset, displayed_hunks.size())
	var hunk := displayed_hunks[selected_hunk]
	var target_line := clampi(source_to_display_line(collapsed_right_line_map, hunk.new_start - 1), 0, right_edit.get_line_count() - 1)
	right_edit.set_caret_line(target_line)
	right_edit.set_caret_column(0)
	syncing_scroll = true
	left_edit.scroll_vertical = maxf(float(source_to_display_line(collapsed_left_line_map, hunk.old_start - 1)) - 3.0, 0.0)
	right_edit.scroll_vertical = maxf(float(target_line) - 3.0, 0.0)
	syncing_scroll = false
	refresh_hunk_controls()
	connector.set_hunks(displayed_hunks, selected_hunk)
	# Button clicks must hand keyboard input straight back to the editable pane.
	right_edit.grab_focus.call_deferred()
	pass


func is_dirty() -> bool:
	return right_edit.text != baseline_text


func refresh_actions() -> void:
	var editable := files[selected_index].can_edit()
	revert_button.disabled = collapse_unchanged or not editable or right_edit.text == left_edit.text
	open_editor_button.disabled = current_file_path.is_empty()
	pass


func on_right_text_changed() -> void:
	if not suppress_text_changed and not collapse_unchanged:
		var line := right_edit.get_caret_line()
		if line >= 0 and line < right_edit.get_line_count():
			right_edit.set_line_background_color(line, Color(Colors.success, CHANGED_LINE_ALPHA))
		refresh_actions()
		run_current_git_diff()
	pass


func select_relative(offset: int) -> void:
	if save_current() != OK:
		return
	selected_index = posmod(selected_index + offset, files.size())
	load_selected_file()
	pass


func revert_current() -> void:
	if collapse_unchanged:
		set_collapse_unchanged(false)
	suppress_text_changed = true
	right_edit.text = left_edit.text
	suppress_text_changed = false
	refresh_actions()
	paint_changed_lines()
	pass


## Restores only one right-side hunk from the immutable left snapshot.
func revert_hunk(hunk_index: int) -> void:
	if hunk_index < 0 or hunk_index >= displayed_hunks.size() or not files[selected_index].can_edit():
		return
	if collapse_unchanged:
		set_collapse_unchanged(false)
	var hunk := displayed_hunks[hunk_index]
	suppress_text_changed = true
	right_edit.text = revert_hunk_text(left_edit.text, right_edit.text, hunk)
	suppress_text_changed = false
	var caret_line := maxi(hunk.new_start - 1, 0)
	right_edit.set_caret_line(mini(caret_line, right_edit.get_line_count() - 1))
	right_edit.set_caret_column(0)
	refresh_actions()
	paint_changed_lines()
	pass


static func revert_hunk_text(old_text: String, new_text: String, hunk: GitDiffParser.DiffHunk) -> String:
	var old_lines := old_text.split(FileUtils.NEWLINE_LF, true)
	var new_lines := new_text.split(FileUtils.NEWLINE_LF, true)
	var old_count := hunk.old_count
	var new_count := hunk.new_count
	var old_start := hunk.old_start - 1 if old_count > 0 else hunk.old_start
	var new_start := hunk.new_start - 1 if new_count > 0 else hunk.new_start
	var result := PackedStringArray()
	for index in clampi(new_start, 0, new_lines.size()):
		result.append(new_lines[index])
	for offset in old_count:
		var index := old_start + offset
		if index >= 0 and index < old_lines.size():
			result.append(old_lines[index])
	for index in range(clampi(new_start + new_count, 0, new_lines.size()), new_lines.size()):
		result.append(new_lines[index])
	return FileUtils.NEWLINE_LF.join(result)


## Writes the editable snapshot only when the workspace still matches the post-run cache. This is
## optimistic concurrency control: an older chat diff must never overwrite a later agent/user edit.
func save_current() -> Error:
	if collapse_unchanged:
		set_collapse_unchanged(false)
	var file := files[selected_index]
	if not file.can_edit() or not is_dirty():
		return OK
	var target := FileUtils.normalize_path(workspace.path_join(file.new_path))
	if not FileUtils.is_relative_to(target, workspace):
		Alert.alert(I18n.t("git.save_outside_workspace"), Colors.error)
		return ERR_FILE_NO_PERMISSION
	var exists_now := FileAccess.file_exists(target)
	var current_text := FileUtils.read_file_to_string(target) if exists_now else StringUtils.EMPTY
	if exists_now != file.new_exists or current_text.sha256_text() != file.new_hash:
		Alert.alert(I18n.t("git.save_conflict"), Colors.warning)
		return ERR_BUSY
	var write_error := FileUtils.write_string_to_file(target, right_edit.text)
	if write_error != OK:
		Alert.alert(StringUtils.format(I18n.t("git.save_failed"), file.new_path), Colors.error)
		return write_error
	baseline_text = right_edit.text
	file.new_text = baseline_text
	file.new_hash = baseline_text.sha256_text()
	file.new_exists = true
	current_file_path = resolve_current_path(file)
	refresh_actions()
	Alert.alert(I18n.t("git.saved"), Colors.success)
	return OK


func on_left_scroll(value: float) -> void:
	sync_vertical_scroll(left_edit, right_edit, value)
	pass


func on_right_scroll(value: float) -> void:
	sync_vertical_scroll(right_edit, left_edit, value)
	pass


func sync_vertical_scroll(source: CodeEdit, target: CodeEdit, value: float) -> void:
	if syncing_scroll:
		return
	syncing_scroll = true
	target.scroll_vertical = value if collapse_unchanged else map_diff_line(value, source == left_edit)
	syncing_scroll = false
	connector.queue_redraw()
	pass


## Maps a visible source line through each hunk instead of syncing unrelated file percentages.
func map_diff_line(source_line: float, old_to_new: bool) -> float:
	var delta := 0.0
	for hunk: GitDiffParser.DiffHunk in displayed_hunks:
		var source_start := float(hunk.old_start if old_to_new else hunk.new_start) - 1.0
		var source_count := float(hunk.old_count if old_to_new else hunk.new_count)
		var target_start := float(hunk.new_start if old_to_new else hunk.old_start) - 1.0
		var target_count := float(hunk.new_count if old_to_new else hunk.old_count)
		if source_line < source_start:
			return maxf(source_line + delta, 0.0)
		if source_count > 0.0 and source_line < source_start + source_count:
			var progress := (source_line - source_start) / source_count
			return maxf(target_start + progress * target_count, 0.0)
		delta = target_start + target_count - (source_start + source_count)
	return maxf(source_line + delta, 0.0)


func request_close() -> void:
	if save_current() != OK:
		return
	super.on_close_requested()
	pass


func on_close_requested() -> void:
	request_close()
	pass


func on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		request_close()
		set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_S and event.ctrl_pressed:
		save_current()
		set_input_as_handled()
	pass


## Repaints every native Window/CodeEdit/Dialog surface. Theme changes happen while the viewer is
## open, so no control should retain a color captured only during construction.
func apply_theme() -> void:
	super()
	container.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Colors.chrome_surface))
	split_container.add_theme_icon_override("grabber", make_transparent_grabber())
	var toolbar_style := StyleBoxHelper.create_style_box_flat(Colors.chrome_surface, 0, Margin.ma_1, Margin.ma_0)
	toolbar_panel.add_theme_stylebox_override("panel", toolbar_style)
	var heading_style := StyleBoxHelper.create_style_box_flat(Colors.chrome_surface, 0, Margin.ma_1, Margin.ma_0)
	for panel in [left_heading_panel, heading_spacer, right_heading_panel]:
		panel.add_theme_stylebox_override("panel", heading_style.duplicate())
	for label in [path_label, position_label, status_label, change_position_label]:
		label.add_theme_color_override("font_color", Colors.primary_text)
		label.add_theme_font_override("font", Fonts.regular())
	for label in heading_labels:
		label.add_theme_color_override("font_color", Colors.secondary_text)
	open_editor_button.icon = ImageHelper.tint_svg(OPEN_IN_EDITOR_ICON_PATH, Colors.primary_text, ICON_RASTER_SCALE)
	# The artwork fills ~70% of this SVG's 24px canvas, so icon_md lands between the too-thin
	# icon_sm and the too-heavy icon_lg inside a sm button; the square texture means icon_max_width
	# limits both edges.
	open_editor_button.add_theme_constant_override("icon_max_width", ControlSize.icon_md)
	# Glyph buttons keep their square footprint; only the text action button takes wide padding.
	for button in [previous_button, next_button, previous_change_button, next_change_button, collapse_unchanged_button, open_editor_button]:
		ButtonStyle.apply_action_button(button, true)
	collapse_unchanged_button.expand_icon = false
	collapse_unchanged_button.add_theme_constant_override("icon_max_width", ControlSize.icon_md)
	collapse_unchanged_button.add_theme_constant_override("icon_max_height", ControlSize.icon_md)
	refresh_collapse_button()
	ButtonStyle.apply_action_button(revert_button)
	for edit in [left_edit, right_edit]:
		CodeEditStyle.apply_diff_editor(edit)
	collapse_left_scroll_bar()
	if not files.is_empty():
		apply_syntax_highlighting(files[selected_index].display_path())
	if not files.is_empty():
		apply_changed_lines(displayed_changed)
	connector.queue_redraw()
	pass


func make_transparent_grabber() -> ImageTexture:
	# SplitContainer's stock grabber has its own minimum width. A 1px transparent icon leaves only
	# the configured separation visible while preserving the native drag interaction.
	var image := Image.create(ControlSize.border_xs, ControlSize.border_xs, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	return ImageTexture.create_from_image(image)


func window_background_color() -> Color:
	return Colors.deep_surface


func window_title_color() -> Color:
	return Colors.primary_text
