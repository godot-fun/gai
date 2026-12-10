class_name GitDiffViewer
extends CommonWindow

## Side-by-side source comparison. The left CodeEdit is an immutable snapshot; the right CodeEdit
## loads the current workspace file and saves only if it has not changed again while being edited.

const SCREEN_SIZE_RATIO := 0.80
## Give the editable current-file pane slightly more room than the read-only original pane.
const INITIAL_LEFT_PANE_RATIO := 0.45
const COLLAPSED_CONTEXT_LINES := 3
const OPEN_IN_EDITOR_ICON_PATH := "res://agent/asset/mdi/open_in_new.svg"
const COLLAPSE_UNCHANGED_ICON_PATH := "res://agent/asset/mdi/unfold_less.svg"
const EXPAND_UNCHANGED_ICON_PATH := "res://agent/asset/mdi/unfold_more.svg"
## Rasterize UI SVGs oversized; icon_max_width trims them back to the icon token so they stay crisp.
const ICON_RASTER_SCALE := 2.0
## Custom gutter showing real source line numbers while collapsed; marker lines carry their gap
## index as gutter metadata, which TextEdit keeps attached to the line as text is edited around it.
const SOURCE_LINE_GUTTER := 0
## Collapsed rows repeat "hidden lines" (⋯) and "click to expand" (↕). Both glyphs ship in the
## bundled JetBrains Mono, so no platform depends on a system emoji font. The repeat count spans
## any realistic editor width.
const FOLD_WAVE_TEXT := "︵‿"
const FOLD_WAVE_LENGTH := 100
## Typing restarts this delay so a burst of keystrokes spawns one git process, not one per key.
const LIVE_DIFF_DEBOUNCE_SECONDS := 0.2

# ---------------------------------------------------------------- session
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
# ---------------------------------------------------------------- live diff
var displayed_changed := GitDiffParser.ChangedLines.new()
## True from an edit until its live diff lands; hunk line numbers are stale meanwhile, so hunk
## revert waits.
var diff_pending := false
var live_diff_timer: Timer
## Tinted SVG rasters keyed by path + color; refresh paths run after every live diff.
var icon_cache: Dictionary[String, Texture2D] = {}

# ---------------------------------------------------------------- widgets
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
# ---------------------------------------------------------------- collapsed view
var displayed_hunks: Array[GitDiffParser.DiffHunk] = []
var selected_hunk := -1
var collapse_unchanged := false
## Applied after the first live diff finishes so the initial state can be restored without
## collapsing before the hunk list exists.
var initial_collapse_pending := false
## Full source text of each side while collapsed; the right one follows every valid edit.
var collapsed_left_source := ""
var collapsed_right_source := ""
## Display line to zero-based source line; -1 for a collapsed marker line. Empty when not collapsed.
var collapsed_left_line_map: Array[int] = []
var collapsed_right_line_map: Array[int] = []
## Hidden source lines of each still-collapsed gap, keyed by gap index.
var collapsed_left_gaps: Dictionary[int, PackedStringArray] = {}
var collapsed_right_gaps: Dictionary[int, PackedStringArray] = {}


# ---------------------------------------------------------------- window
func _init() -> void:
	super()
	title = I18n.t("git.title")
	AgentEvents.events.locale_changed.connect(apply_locale)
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


## Puts both carets and both scrollbars back at the first line.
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


# ---------------------------------------------------------------- layout
## Toolbar, pane headings, and the split that holds left editor | connector | right editor.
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
	left_edit = make_code_edit(false, true)
	right_edit = make_code_edit(true)
	connector = GitDiffConnector.new()
	connector.set_editors(left_edit, right_edit)
	connector.revert_requested.connect(revert_hunk)
	live_diff_timer = Timer.new()
	live_diff_timer.one_shot = true
	live_diff_timer.wait_time = LIVE_DIFF_DEBOUNCE_SECONDS
	live_diff_timer.timeout.connect(run_current_git_diff)
	add_child(live_diff_timer)
	left_edit.get_v_scroll_bar().value_changed.connect(on_vertical_scroll_changed.bind(left_edit, right_edit))
	right_edit.get_v_scroll_bar().value_changed.connect(on_vertical_scroll_changed.bind(right_edit, left_edit))
	right_edit.text_changed.connect(on_right_text_changed)
	left_edit.gui_input.connect(on_collapsed_edit_gui_input.bind(left_edit))
	right_edit.gui_input.connect(on_collapsed_edit_gui_input.bind(right_edit))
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


## Rewrites every user-facing string; the window stays open across a locale change.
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
		status_label.text = status_text(files[selected_index])
		refresh_hunk_controls()
	pass


static func status_text(file: GitDiffFile) -> String:
	return I18n.t("git.binary_file") if file.binary else I18n.t("git.status_" + file.status)


## Applies the initial 45/55 split once the window has its real width.
func reset_split() -> void:
	# Split offset is relative to the center. Run after popup layout so the initial 45/55 balance
	# uses the final window width; users can still drag the separator afterward.
	split_container.split_offset = initial_split_offset(split_container.size.x)
	sync_heading_widths()
	pass


## Converts the desired left-pane ratio into HSplitContainer's center-relative pixel offset.
static func initial_split_offset(split_width: float) -> int:
	return roundi(split_width * (INITIAL_LEFT_PANE_RATIO - 0.5))


## One heading cell. The label is kept so a locale change can rewrite it.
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


## Keeps the heading row aligned with the editors underneath the split grabber.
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


## A diff pane: no current-line tint, plus an overlay so changed-line colors reach both editor
## edges without drawing over the source text.
func make_code_edit(editable: bool, fill_trailing_margin: bool = false) -> CodeEdit:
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
	edit.add_gutter(SOURCE_LINE_GUTTER)
	edit.set_gutter_name(SOURCE_LINE_GUTTER, "source_line")
	edit.set_gutter_type(SOURCE_LINE_GUTTER, TextEdit.GUTTER_TYPE_STRING)
	edit.set_gutter_draw(SOURCE_LINE_GUTTER, false)
	# TextEdit paints line backgrounds across the content area but leaves the line-number gutter
	# uncolored. The overlay fills only that gutter without drawing over the source text.
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The partly scrolled top row starts above the overlay; keep its fill out of the pane heading.
	overlay.clip_contents = true
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.draw.connect(draw_line_backgrounds.bind(edit, overlay, fill_trailing_margin))
	edit.add_child(overlay)
	edit.draw.connect(overlay.queue_redraw)
	return edit


## Paints each changed line's background across the areas TextEdit leaves uncolored.
func draw_line_backgrounds(edit: CodeEdit, overlay: Control, fill_trailing_margin: bool) -> void:
	var line_height := float(edit.get_line_height())
	var first := edit.get_first_visible_line()
	var last := mini(first + edit.get_visible_line_count() + 1, edit.get_line_count() - 1)
	var style := edit.get_theme_stylebox("normal")
	# From the gutter math, not the column-0 rect: that rect is missing for a partly scrolled top row
	# and shifts with horizontal scroll, which left unpainted notches at both ends of the band.
	var gutter_end := (style.get_margin(SIDE_LEFT) if style != null else 0.0) + float(edit.get_total_gutter_width())
	var trailing_width := style.get_margin(SIDE_RIGHT) if fill_trailing_margin and style != null else 0.0
	var trailing_start := overlay.size.x - trailing_width
	for line in range(first, last + 1):
		var color := edit.get_line_background_color(line)
		if color.a <= 0.0:
			continue
		var top := GitDiffConnector.line_top(edit, line)
		overlay.draw_rect(Rect2(0.0, top, gutter_end, line_height), color)
		if trailing_width > 0.0:
			overlay.draw_rect(Rect2(trailing_start, top, trailing_width, line_height), color)
	pass


## Hides the left scrollbar; the right one drives both panes.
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


## Toolbar button with the shared label font; callers size it afterwards.
func make_button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.custom_minimum_size.y = ControlSize.xs
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_override("font", Fonts.medium())
	button.add_theme_font_size_override("font_size", Typography.label_medium)
	return button


## Square footprint for a glyph button, so wide text padding cannot stretch it.
func style_navigation_button_size(button: Button) -> void:
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", Typography.label_medium)
	pass


# ---------------------------------------------------------------- file
## Loads the selected snapshot. The right pane reads the live workspace file when one exists.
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
	baseline_text = current_text
	suppress_text_changed = false
	right_edit.editable = file.can_edit()
	reset_editor_view()
	live_diff_timer.stop()
	diff_pending = false
	refresh_revert_enabled()
	collapse_left_scroll_bar()
	path_label.text = file.old_path + " → " + file.new_path if file.old_path != file.new_path and not file.old_path.is_empty() and not file.new_path.is_empty() else file.display_path()
	position_label.text = str(selected_index + 1) + " / " + str(files.size())
	status_label.text = status_text(file)
	previous_button.disabled = files.size() <= 1
	next_button.disabled = files.size() <= 1
	displayed_hunks.clear()
	selected_hunk = -1
	refresh_hunk_controls()
	connector.set_hunks(displayed_hunks)
	refresh_actions()
	paint_changed_lines()
	pass


# ---------------------------------------------------------------- collapse
## Flips the collapse mode and remembers the choice for the next viewer.
func toggle_collapse_unchanged() -> void:
	var enabled := not collapse_unchanged
	if enabled and displayed_hunks.is_empty():
		return
	set_collapse_unchanged(enabled)
	GitSetting.set_collapse_unchanged(enabled)
	pass


## Switches between full text and the folded view, keeping the caret on the same source line.
func set_collapse_unchanged(enabled: bool) -> void:
	if enabled == collapse_unchanged:
		return
	if enabled and displayed_hunks.is_empty():
		return
	if enabled:
		var caret_source := right_edit.get_caret_line()
		collapsed_left_source = left_edit.text
		collapsed_right_source = right_edit.text
		collapse_unchanged = true
		build_collapsed_view()
		right_edit.set_caret_line(source_to_display_nearest(collapsed_right_line_map, caret_source))
		right_edit.set_caret_column(0)
		right_edit.adjust_viewport_to_caret()
	else:
		var caret_source := display_to_source_line(collapsed_right_line_map, right_edit.get_caret_line())
		collapse_unchanged = false
		suppress_text_changed = true
		left_edit.text = collapsed_left_source
		right_edit.text = collapsed_right_source
		suppress_text_changed = false
		collapsed_left_source = StringUtils.EMPTY
		collapsed_right_source = StringUtils.EMPTY
		collapsed_left_line_map.clear()
		collapsed_right_line_map.clear()
		collapsed_left_gaps.clear()
		collapsed_right_gaps.clear()
		connector.set_fold_lines(true, {})
		connector.set_fold_lines(false, {})
		show_source_line_gutter(false)
		right_edit.set_caret_line(clampi(caret_source, 0, right_edit.get_line_count() - 1))
		right_edit.set_caret_column(0)
		right_edit.adjust_viewport_to_caret()
		apply_syntax_highlighting(files[selected_index].display_path())
		# Folding never changes the sources, so the current hunks stay valid; only repaint them.
		apply_changed_lines(displayed_changed)
	connector.set_hunks(display_hunks())
	refresh_actions()
	refresh_collapse_button()
	sync_heading_widths()
	pass


## Rebuilds both panes from the full sources: changed regions plus context stay real, editable
## lines; every other run of lines becomes one marker line that maps back to its hidden source.
func build_collapsed_view() -> void:
	collapsed_left_gaps.clear()
	collapsed_right_gaps.clear()
	var left_markers: Dictionary[int, int] = {}
	var right_markers: Dictionary[int, int] = {}
	var left_text := build_collapsed_text(collapsed_left_source, true, collapsed_left_gaps, left_markers)
	var right_text := build_collapsed_text(collapsed_right_source, false, collapsed_right_gaps, right_markers)
	suppress_text_changed = true
	left_edit.text = left_text
	right_edit.text = right_text
	suppress_text_changed = false
	for line: int in left_markers:
		left_edit.set_line_gutter_metadata(line, SOURCE_LINE_GUTTER, left_markers[line])
	for line: int in right_markers:
		right_edit.set_line_gutter_metadata(line, SOURCE_LINE_GUTTER, right_markers[line])
	# Undo must never resurrect a marker line without its metadata; it would be saved as code.
	left_edit.clear_undo_history()
	right_edit.clear_undo_history()
	refresh_collapsed_lines(left_edit, collapsed_left_gaps, collapsed_left_line_map)
	refresh_collapsed_lines(right_edit, collapsed_right_gaps, collapsed_right_line_map)
	show_source_line_gutter(true)
	syncing_scroll = true
	left_edit.scroll_vertical = 0.0
	right_edit.scroll_vertical = 0.0
	syncing_scroll = false
	apply_syntax_highlighting(files[selected_index].display_path())
	apply_changed_lines(displayed_changed)
	connector.set_hunks(display_hunks())
	refresh_actions()
	refresh_collapse_button()
	sync_heading_widths()
	pass


## One side's folded text: hunks plus a few context lines, with one marker line per hidden run.
func build_collapsed_text(source_text: String, old_side: bool, gaps: Dictionary[int, PackedStringArray], markers: Dictionary[int, int]) -> String:
	var source_lines := source_text.split(FileUtils.NEWLINE_LF, true)
	var result := PackedStringArray()
	var cursor := 0
	for hunk_index in displayed_hunks.size():
		var hunk := displayed_hunks[hunk_index]
		var start := hunk.old_anchor() if old_side else hunk.new_anchor()
		var count := hunk.old_count if old_side else hunk.new_count
		var visible_start := clampi(start - COLLAPSED_CONTEXT_LINES, 0, source_lines.size())
		var visible_end := clampi(start + maxi(count, 1) + COLLAPSED_CONTEXT_LINES, 0, source_lines.size())
		if visible_start > cursor:
			append_collapsed_gap(result, gaps, markers, source_lines, cursor, visible_start, hunk_index)
		cursor = maxi(cursor, visible_start)
		for line_index in range(cursor, maxi(cursor, visible_end)):
			result.append(source_lines[line_index])
		cursor = maxi(cursor, visible_end)
	if cursor < source_lines.size():
		append_collapsed_gap(result, gaps, markers, source_lines, cursor, source_lines.size(), displayed_hunks.size())
	return FileUtils.NEWLINE_LF.join(result)


## Records one hidden run and appends its marker line.
func append_collapsed_gap(result: PackedStringArray, gaps: Dictionary[int, PackedStringArray], markers: Dictionary[int, int], source_lines: PackedStringArray, gap_start: int, gap_end: int, gap_index: int) -> void:
	markers[result.size()] = gap_index
	gaps[gap_index] = source_lines.slice(gap_start, gap_end)
	result.append(collapsed_gap_text())
	pass


## Every marker shares this text; gutter metadata, not the text, identifies which gap it hides.
func collapsed_gap_text() -> String:
	return FOLD_WAVE_TEXT.repeat(FOLD_WAVE_LENGTH)


## Gap index stored on a marker line, or -1 for a real source line.
func collapsed_gap_at(edit: CodeEdit, line: int) -> int:
	var metadata: Variant = edit.get_line_gutter_metadata(line, SOURCE_LINE_GUTTER)
	return metadata if typeof(metadata) == TYPE_INT else -1


## Recomputes the display-to-source map and the source line-number gutter after any edit. Returns
## false when an edit damaged a marker line, so the caller can discard that edit.
func refresh_collapsed_lines(edit: CodeEdit, gaps: Dictionary[int, PackedStringArray], line_map: Array[int]) -> bool:
	line_map.clear()
	var seen: Dictionary[int, int] = {}
	var source_line := 0
	var number_color := edit.get_theme_color("line_number_color")
	for line in edit.get_line_count():
		var gap := collapsed_gap_at(edit, line)
		edit.set_line_gutter_item_color(line, SOURCE_LINE_GUTTER, number_color)
		if gap < 0:
			line_map.append(source_line)
			edit.set_line_gutter_text(line, SOURCE_LINE_GUTTER, str(source_line + 1))
			source_line += 1
			continue
		if seen.has(gap) or not gaps.has(gap) or edit.get_line(line) != collapsed_gap_text():
			return false
		seen[gap] = line
		line_map.append(-1)
		edit.set_line_gutter_text(line, SOURCE_LINE_GUTTER, "⋯")
		source_line += gaps[gap].size()
	var font := edit.get_theme_font("font")
	var digits := str(maxi(source_line, 1)).length()
	edit.set_gutter_width(SOURCE_LINE_GUTTER, ceili(font.get_string_size("0".repeat(digits), HORIZONTAL_ALIGNMENT_LEFT, -1, edit.get_theme_font_size("font_size")).x) + Margin.ma_2)
	if seen.size() != gaps.size():
		return false
	connector.set_fold_lines(edit == left_edit, seen)
	return true


## Full source text of a collapsed pane: marker lines expand back to the lines they hide.
func collapsed_source_text(edit: CodeEdit, gaps: Dictionary[int, PackedStringArray]) -> String:
	var lines := PackedStringArray()
	for line in edit.get_line_count():
		var gap := collapsed_gap_at(edit, line)
		if gap >= 0:
			lines.append_array(gaps[gap])
		else:
			lines.append(edit.get_line(line))
	return FileUtils.NEWLINE_LF.join(lines)


## Swaps the built-in line numbers for the custom gutter that knows about hidden lines.
func show_source_line_gutter(collapsed: bool) -> void:
	for edit in [left_edit, right_edit]:
		edit.gutters_draw_line_numbers = not collapsed
		edit.set_gutter_draw(SOURCE_LINE_GUTTER, collapsed)
	pass


## Full left text, including lines hidden behind markers.
func left_source_text() -> String:
	return collapsed_left_source if collapse_unchanged else left_edit.text


## Full right text, including lines hidden behind markers.
func right_source_text() -> String:
	return collapsed_right_source if collapse_unchanged else right_edit.text


## Expands one gap in place on both sides so edits and the caret survive.
func expand_collapsed_gap(gap_index: int) -> void:
	if not collapse_unchanged:
		return
	expand_gap_in_edit(left_edit, collapsed_left_gaps, gap_index)
	expand_gap_in_edit(right_edit, collapsed_right_gaps, gap_index)
	refresh_collapsed_lines(left_edit, collapsed_left_gaps, collapsed_left_line_map)
	refresh_collapsed_lines(right_edit, collapsed_right_gaps, collapsed_right_line_map)
	apply_changed_lines(displayed_changed)
	connector.set_hunks(display_hunks())
	pass


## Replaces one marker line with the source lines it was hiding.
func expand_gap_in_edit(edit: CodeEdit, gaps: Dictionary[int, PackedStringArray], gap_index: int) -> void:
	if not gaps.has(gap_index):
		return
	for line in edit.get_line_count():
		if collapsed_gap_at(edit, line) != gap_index:
			continue
		var was_editable := edit.editable
		edit.editable = true
		suppress_text_changed = true
		edit.set_line_gutter_metadata(line, SOURCE_LINE_GUTTER, null)
		edit.set_line(line, FileUtils.NEWLINE_LF.join(gaps[gap_index]))
		suppress_text_changed = false
		edit.editable = was_editable
		edit.clear_undo_history()
		break
	gaps.erase(gap_index)
	pass


## A click on a marker line expands that gap on both sides.
func on_collapsed_edit_gui_input(event: InputEvent, edit: CodeEdit) -> void:
	if not collapse_unchanged or not event is InputEventMouseButton:
		return
	var mouse_event := event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	var gap := collapsed_gap_at(edit, edit.get_line_column_at_pos(Vector2i(mouse_event.position)).y)
	if gap >= 0:
		expand_collapsed_gap(gap)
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
	replace_syntax_highlighter(left_edit, CommonHighlighter.create(file_path))
	replace_syntax_highlighter(right_edit, CommonHighlighter.create(file_path))
	pass


## Replaces a pane highlighter.
func replace_syntax_highlighter(edit: CodeEdit, highlighter: SyntaxHighlighter) -> void:
	edit.syntax_highlighter = highlighter
	pass


## Full text snapshots are compared by Git; binary entries keep their cached changed-line metadata.
func paint_changed_lines() -> void:
	var file := files[selected_index]
	if file.binary:
		displayed_changed = file.changed_lines
		apply_changed_lines(displayed_changed)
		return
	run_current_git_diff()
	pass


# ---------------------------------------------------------------- highlighting
## Paints changed lines: blue where text was replaced, red for deletions, green for additions.
func apply_changed_lines(changed: GitDiffParser.ChangedLines) -> void:
	for line in left_edit.get_line_count():
		left_edit.set_line_background_color(line, Color(0, 0, 0, 0))
	for line in right_edit.get_line_count():
		right_edit.set_line_background_color(line, Color(0, 0, 0, 0))
	if collapse_unchanged:
		for edit in [left_edit, right_edit]:
			for line in edit.get_line_count():
				if collapsed_gap_at(edit, line) >= 0:
					edit.set_line_background_color(line, Colors.surface_container_high)
	var left_index := invert_line_map(collapsed_left_line_map)
	var right_index := invert_line_map(collapsed_right_line_map)
	var modified_old := modified_lines(true)
	var modified_new := modified_lines(false)
	for line_number: int in changed.old_lines:
		var index: int = left_index.get(line_number - 1, -1) if not collapsed_left_line_map.is_empty() else line_number - 1
		if index >= 0 and index < left_edit.get_line_count():
			left_edit.set_line_background_color(index, Colors.info_surface if modified_old.has(line_number) else Colors.error_surface)
	for line_number: int in changed.new_lines:
		var index: int = right_index.get(line_number - 1, -1) if not collapsed_right_line_map.is_empty() else line_number - 1
		if index >= 0 and index < right_edit.get_line_count():
			right_edit.set_line_background_color(index, Colors.info_surface if modified_new.has(line_number) else Colors.success_surface)
	pass


## One-based lines of hunks that replace text (both sides non-empty). The live diff runs with
## `--unified=0`, so a hunk's range is exactly its changed lines.
func modified_lines(old_side: bool) -> Dictionary[int, bool]:
	var result: Dictionary[int, bool] = {}
	for hunk in displayed_hunks:
		if not hunk.is_modified():
			continue
		var start := hunk.old_start if old_side else hunk.new_start
		for offset in hunk.old_count if old_side else hunk.new_count:
			result[start + offset] = true
	return result


static func invert_line_map(line_map: Array[int]) -> Dictionary[int, int]:
	var result: Dictionary[int, int] = {}
	for display_line in line_map.size():
		if line_map[display_line] >= 0:
			result[line_map[display_line]] = display_line
	return result


## Display line for a zero-based source line; a hidden line resolves to the marker hiding it.
static func source_to_display_nearest(line_map: Array[int], source_line: int) -> int:
	if line_map.is_empty():
		return maxi(source_line, 0)
	
	for display_line in line_map.size():
		var mapped := line_map[display_line]
		if mapped < 0 or mapped < source_line:
			continue
		if mapped > source_line and display_line > 0 and line_map[display_line - 1] < 0:
			return display_line - 1
		return display_line
	return line_map.size() - 1


## Zero-based source line for a display line; a marker resolves to the next visible source line.
static func display_to_source_line(line_map: Array[int], display_line: int) -> int:
	if line_map.is_empty():
		return display_line
	for index in range(clampi(display_line, 0, line_map.size() - 1), line_map.size()):
		if line_map[index] >= 0:
			return line_map[index]
	for index in range(mini(display_line, line_map.size() - 1), -1, -1):
		if line_map[index] >= 0:
			return line_map[index]
	return 0


## Hunks in display-line space for the connector; identical to the source hunks when expanded.
func display_hunks() -> Array[GitDiffParser.DiffHunk]:
	if not collapse_unchanged:
		return displayed_hunks
	var result: Array[GitDiffParser.DiffHunk] = []
	var left_index := invert_line_map(collapsed_left_line_map)
	var right_index := invert_line_map(collapsed_right_line_map)
	for hunk in displayed_hunks:
		var old_start := source_to_display(collapsed_left_line_map, left_index, hunk.old_start - 1) + 1 if hunk.old_start > 0 else 0
		var new_start := source_to_display(collapsed_right_line_map, right_index, hunk.new_start - 1) + 1 if hunk.new_start > 0 else 0
		result.append(GitDiffParser.DiffHunk.new(old_start, hunk.old_count, new_start, hunk.new_count))
	return result


## Hunk starts are visible context lines, so the inverted map almost always answers in O(1).
static func source_to_display(line_map: Array[int], index: Dictionary[int, int], source_line: int) -> int:
	return index[source_line] if index.has(source_line) else source_to_display_nearest(line_map, source_line)


## Diffs the two full sources through git and republishes hunks, colors, and the connector.
func run_current_git_diff() -> void:
	if not is_inside_tree():
		return
	live_diff_timer.stop()
	var old_text := left_source_text()
	var new_text := right_source_text()
	var result := await GitHelper.async_diff_texts(old_text, new_text)
	if not is_inside_tree() or old_text != left_source_text() or new_text != right_source_text():
		return
	if result.exit_code != 0 and result.exit_code != 1:
		Log.error("live git diff failed exit:[{}] output:[{}]", result.exit_code, result.output.build_string())
		return
	diff_pending = false
	refresh_revert_enabled()
	var parsed_diff := GitDiffParser.parse(result.output.build_string())
	displayed_changed = parsed_diff.changed_lines
	displayed_hunks = parsed_diff.hunks
	selected_hunk = -1 if displayed_hunks.is_empty() else clampi(selected_hunk, 0, displayed_hunks.size() - 1)
	apply_changed_lines(displayed_changed)
	refresh_hunk_controls()
	connector.set_hunks(display_hunks())
	if initial_collapse_pending:
		initial_collapse_pending = false
		if GitSetting.get_collapse_unchanged():
			set_collapse_unchanged(true)
	pass


# ---------------------------------------------------------------- navigation
## Enables the difference buttons and writes "difference i / n".
func refresh_hunk_controls() -> void:
	var has_hunks := not displayed_hunks.is_empty()
	previous_change_button.disabled = not has_hunks
	next_change_button.disabled = not has_hunks
	change_position_label.text = I18n.t("git.no_differences") if not has_hunks else StringUtils.format(I18n.t("git.difference_position"), selected_hunk + 1, displayed_hunks.size())
	collapse_unchanged_button.disabled = not has_hunks
	refresh_collapse_button()
	pass


## Icon and tooltip follow the current collapse mode.
func refresh_collapse_button() -> void:
	if collapse_unchanged_button == null:
		return
	collapse_unchanged_button.tooltip_text = I18n.t("git.expand_unchanged") if collapse_unchanged else I18n.t("git.collapse_unchanged")
	var icon_path := EXPAND_UNCHANGED_ICON_PATH if collapse_unchanged else COLLAPSE_UNCHANGED_ICON_PATH
	collapse_unchanged_button.icon = tinted_icon(icon_path, Colors.primary_text)
	pass


## Rasterizes an SVG once per path and color; the toolbar refreshes far more often than the theme.
func tinted_icon(path: String, color: Color) -> Texture2D:
	var key := path + "#" + color.to_html()
	if not icon_cache.has(key):
		icon_cache[key] = ImageHelper.tint_svg(path, color, ICON_RASTER_SCALE)
	return icon_cache[key]


## Steps to the next or previous difference and scrolls both panes to it.
func select_relative_hunk(offset: int) -> void:
	if displayed_hunks.is_empty():
		return
	selected_hunk = posmod(selected_hunk + offset, displayed_hunks.size())
	var hunk := displayed_hunks[selected_hunk]
	var target_line := clampi(source_to_display_nearest(collapsed_right_line_map, hunk.new_start - 1), 0, right_edit.get_line_count() - 1)
	right_edit.set_caret_line(target_line)
	right_edit.set_caret_column(0)
	syncing_scroll = true
	left_edit.scroll_vertical = maxf(float(source_to_display_nearest(collapsed_left_line_map, hunk.old_start - 1)) - 3.0, 0.0)
	right_edit.scroll_vertical = maxf(float(target_line) - 3.0, 0.0)
	syncing_scroll = false
	refresh_hunk_controls()
	connector.set_hunks(display_hunks())
	# Button clicks must hand keyboard input straight back to the editable pane.
	right_edit.grab_focus.call_deferred()
	pass


## The right pane differs from the text it was loaded with.
func is_dirty() -> bool:
	return right_source_text() != baseline_text


## Enables revert only when there is something to restore, and open-in-editor only for a real file.
func refresh_actions() -> void:
	var editable := files[selected_index].can_edit()
	revert_button.disabled = not editable or right_source_text() == left_source_text()
	open_editor_button.disabled = current_file_path.is_empty()
	pass


## Hides the per-hunk revert buttons while a live diff is still in flight.
func refresh_revert_enabled() -> void:
	connector.set_revert_enabled(not files.is_empty() and files[selected_index].can_edit() and not diff_pending)
	pass


## An edit in the right pane: keep the collapsed map valid, then debounce a fresh diff.
func on_right_text_changed() -> void:
	if suppress_text_changed:
		return
	if collapse_unchanged:
		if not refresh_collapsed_lines(right_edit, collapsed_right_gaps, collapsed_right_line_map):
			# The edit touched a marker line; discard it by rebuilding from the last valid source.
			var caret_source := display_to_source_line(collapsed_right_line_map, right_edit.get_caret_line())
			build_collapsed_view()
			right_edit.set_caret_line(source_to_display_nearest(collapsed_right_line_map, caret_source))
			right_edit.adjust_viewport_to_caret()
			return
		collapsed_right_source = collapsed_source_text(right_edit, collapsed_right_gaps)
	var line := right_edit.get_caret_line()
	# Provisional tint until the live diff lands; keep a modified line blue instead of flashing green.
	if line >= 0 and line < right_edit.get_line_count() and right_edit.get_line_background_color(line).a <= 0.0:
		right_edit.set_line_background_color(line, Colors.success_surface)
	refresh_actions()
	if not diff_pending:
		diff_pending = true
		refresh_revert_enabled()
	if live_diff_timer.is_inside_tree():
		live_diff_timer.start()
	pass


## Saves the current file, then moves to the previous or next one.
func select_relative(offset: int) -> void:
	if save_current() != OK:
		return
	selected_index = posmod(selected_index + offset, files.size())
	load_selected_file()
	pass


# ---------------------------------------------------------------- revert and save
## Copies the whole left snapshot over the right pane.
func revert_current() -> void:
	replace_right_source(left_source_text(), 0)
	pass


## Restores only one right-side hunk from the immutable left snapshot.
func revert_hunk(hunk_index: int) -> void:
	if diff_pending or hunk_index < 0 or hunk_index >= displayed_hunks.size() or not files[selected_index].can_edit():
		return
	var hunk := displayed_hunks[hunk_index]
	replace_right_source(revert_hunk_text(left_source_text(), right_source_text(), hunk), hunk.new_anchor())
	pass


## Replaces the whole right source; a collapsed view is rebuilt around the refreshed hunks.
func replace_right_source(text: String, caret_source_line: int) -> void:
	var was_collapsed := collapse_unchanged
	if was_collapsed:
		set_collapse_unchanged(false)
	suppress_text_changed = true
	right_edit.text = text
	suppress_text_changed = false
	diff_pending = true
	refresh_revert_enabled()
	right_edit.set_caret_line(clampi(caret_source_line, 0, right_edit.get_line_count() - 1))
	right_edit.set_caret_column(0)
	refresh_actions()
	if not was_collapsed:
		paint_changed_lines()
		return
	await run_current_git_diff()
	if is_inside_tree() and not collapse_unchanged:
		set_collapse_unchanged(true)
	pass


static func revert_hunk_text(old_text: String, new_text: String, hunk: GitDiffParser.DiffHunk) -> String:
	var old_lines := old_text.split(FileUtils.NEWLINE_LF, true)
	var new_lines := new_text.split(FileUtils.NEWLINE_LF, true)
	var old_count := hunk.old_count
	var new_count := hunk.new_count
	var old_start := hunk.old_anchor()
	var new_start := hunk.new_anchor()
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
	var write_error := FileUtils.write_string_to_file(target, right_source_text())
	if write_error != OK:
		Alert.alert(StringUtils.format(I18n.t("git.save_failed"), file.new_path), Colors.error)
		return write_error
	baseline_text = right_source_text()
	file.new_text = baseline_text
	file.new_hash = baseline_text.sha256_text()
	file.new_exists = true
	current_file_path = resolve_current_path(file)
	refresh_actions()
	Alert.alert(I18n.t("git.saved"), Colors.success)
	return OK


# ---------------------------------------------------------------- scroll
## Follows the other pane by source line, so a hunk stays level instead of a file percentage.
func on_vertical_scroll_changed(value: float, source: CodeEdit, target: CodeEdit) -> void:
	if syncing_scroll:
		return
	syncing_scroll = true
	var from_left := source == left_edit
	var source_map := collapsed_left_line_map if from_left else collapsed_right_line_map
	var target_map := collapsed_right_line_map if from_left else collapsed_left_line_map
	var fraction := value - floorf(value)
	var source_line := float(display_to_source_line(source_map, floori(value))) + fraction
	var target_line := map_diff_line(source_line, from_left)
	target.scroll_vertical = float(source_to_display_nearest(target_map, floori(target_line))) + (target_line - floorf(target_line))
	syncing_scroll = false
	connector.queue_redraw()
	pass


## Maps a visible source line through each hunk instead of syncing unrelated file percentages.
func map_diff_line(source_line: float, old_to_new: bool) -> float:
	var delta := 0.0
	for hunk: GitDiffParser.DiffHunk in displayed_hunks:
		var source_start := float(hunk.old_anchor() if old_to_new else hunk.new_anchor())
		var source_count := float(hunk.old_count if old_to_new else hunk.new_count)
		var target_start := float(hunk.new_anchor() if old_to_new else hunk.old_anchor())
		var target_count := float(hunk.new_count if old_to_new else hunk.old_count)
		if source_line < source_start:
			return maxf(source_line + delta, 0.0)
		if source_count > 0.0 and source_line < source_start + source_count:
			var progress := (source_line - source_start) / source_count
			return maxf(target_start + progress * target_count, 0.0)
		delta = target_start + target_count - (source_start + source_count)
	return maxf(source_line + delta, 0.0)


# ---------------------------------------------------------------- close and theme
## Saves, then closes. A failed save leaves the window open.
func request_close() -> void:
	if save_current() != OK:
		return
	super.on_close_requested()
	pass


## Title-bar close goes through the same save-then-close path as Escape.
func on_close_requested() -> void:
	request_close()
	pass


## Escape closes; Ctrl+S saves without closing.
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
	open_editor_button.icon = tinted_icon(OPEN_IN_EDITOR_ICON_PATH, Colors.primary_text)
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
	CodeEditStyle.apply_diff_editor(left_edit, ThemeColor.demote(Colors.surface, Weights.w_1))
	CodeEditStyle.apply_diff_editor(right_edit)
	collapse_left_scroll_bar()
	if not files.is_empty():
		apply_syntax_highlighting(files[selected_index].display_path())
		apply_changed_lines(displayed_changed)
	connector.queue_redraw()
	pass


## A 1px clear grabber, so the split stays draggable without a visible handle.
func make_transparent_grabber() -> ImageTexture:
	# SplitContainer's stock grabber has its own minimum width. A 1px transparent icon leaves only
	# the configured separation visible while preserving the native drag interaction.
	var image := Image.create(ControlSize.border_xs, ControlSize.border_xs, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	return ImageTexture.create_from_image(image)


## Frame fill behind the window chrome.
func window_background_color() -> Color:
	return Colors.deep_surface


## Title text on the window frame.
func window_title_color() -> Color:
	return Colors.primary_text
