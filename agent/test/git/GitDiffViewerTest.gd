## Side-by-side Git diff viewer tests.

func builds_test() -> void:
	var viewer := GitDiffViewer.new()
	assert(viewer.left_edit != null)
	assert(viewer.connector != null)
	assert(viewer.heading_spacer != null)
	# The connector fill reaches into the split grabber gap, so it clips vertically by hand instead.
	assert(not viewer.connector.clip_contents)
	assert(viewer.previous_change_button.focus_mode == Control.FOCUS_NONE)
	assert(viewer.next_change_button.focus_mode == Control.FOCUS_NONE)
	assert(viewer.revert_button.custom_minimum_size.y == viewer.previous_change_button.custom_minimum_size.y)
	assert((viewer.container.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == Colors.chrome_surface)
	assert((viewer.left_heading_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == Colors.chrome_surface)
	var expected_left_background := ThemeColor.demote(Colors.surface, Weights.w_1)
	assert((viewer.left_edit.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == expected_left_background)
	assert((viewer.left_edit.get_theme_stylebox("read_only") as StyleBoxFlat).bg_color == expected_left_background)
	var editor_style := viewer.right_edit.get_theme_stylebox("normal") as StyleBoxFlat
	assert(editor_style.content_margin_top == Margin.ma_2)
	assert(editor_style.content_margin_bottom == 0)
	assert(viewer.left_edit.get_theme_color("font_readonly_color") == Colors.primary_text)
	assert((viewer.right_edit.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Colors.surface)
	# Toolbar buttons share the settings action-button chrome: filled surface, no outline.
	var button_normal := viewer.revert_button.get_theme_stylebox("normal") as StyleBoxFlat
	assert(button_normal.bg_color == Colors.blue_grey_surface)
	assert(button_normal.border_width_left == 0)
	assert(button_normal.corner_radius_top_left == ControlSize.radius_lg)
	assert((viewer.revert_button.get_theme_stylebox("hover") as StyleBoxFlat).bg_color == Colors.hover(Colors.blue_grey_surface))
	# Glyph buttons keep their square footprint: wide text padding would stretch them sideways.
	var nav_normal := viewer.previous_button.get_theme_stylebox("normal") as StyleBoxFlat
	assert(nav_normal.content_margin_left == Margin.ma_1)
	assert(nav_normal.content_margin_top == Margin.ma_1)
	assert(button_normal.content_margin_left == Margin.ma_3)
	assert(not viewer.left_edit.editable)
	assert(not viewer.right_edit.highlight_current_line)
	assert(viewer.left_edit.get_v_scroll_bar().custom_minimum_size.x == 0.0)
	assert(viewer.left_edit.get_v_scroll_bar().get_theme_constant("width") == 0)
	assert(viewer.right_edit.editable)
	assert(GitDiffViewer.initial_split_offset(1000.0) == -50)
	assert(viewer.container.offset_left == 0.0)
	assert(viewer.container.offset_top == 0.0)
	assert(viewer.container.offset_right == 0.0)
	assert(viewer.container.offset_bottom == 0.0)
	viewer.free()
	pass


func applies_file_highlighter_test() -> void:
	var file := GitDiffFile.new()
	file.old_path = "demo.gd"
	file.new_path = "demo.gd"
	file.old_text = "func old() -> void:\n\tpass"
	file.new_text = "func current() -> void:\n\tpass"
	var viewer := GitDiffViewer.new()
	viewer.files = [file]
	viewer.load_selected_file()
	assert(viewer.left_edit.syntax_highlighter is GdScriptHighlighter)
	assert(viewer.right_edit.syntax_highlighter is GdScriptHighlighter)
	assert(viewer.left_edit.get_v_scroll_bar().get_theme_stylebox("grabber") is StyleBoxEmpty)
	assert(viewer.left_edit.syntax_highlighter != viewer.right_edit.syntax_highlighter)
	viewer.free()
	pass


func maps_lines_across_hunks_test() -> void:
	var viewer := GitDiffViewer.new()
	var hunk := GitDiffParser.DiffHunk.new(3, 2, 3, 4)
	viewer.displayed_hunks = [hunk]
	assert(viewer.map_diff_line(1.0, true) == 1.0)
	assert(viewer.map_diff_line(2.0, true) == 2.0)
	assert(viewer.map_diff_line(4.0, true) == 6.0)
	assert(viewer.map_diff_line(6.0, false) == 4.0)
	viewer.free()
	pass


func maps_lines_across_multiple_hunks_test() -> void:
	var viewer := GitDiffViewer.new()
	viewer.displayed_hunks = [
		GitDiffParser.DiffHunk.new(2, 1, 2, 3),
		GitDiffParser.DiffHunk.new(8, 2, 10, 1),
	]
	assert(viewer.map_diff_line(0.0, true) == 0.0)
	assert(viewer.map_diff_line(4.0, true) == 6.0)
	assert(viewer.map_diff_line(10.0, true) == 11.0)
	assert(viewer.map_diff_line(6.0, false) == 4.0)
	assert(viewer.map_diff_line(11.0, false) == 10.0)
	viewer.free()
	pass


func maps_lines_inside_expanded_and_collapsed_hunks_test() -> void:
	var viewer := GitDiffViewer.new()
	viewer.displayed_hunks = [GitDiffParser.DiffHunk.new(3, 2, 3, 4)]
	assert(viewer.map_diff_line(2.0, true) == 2.0)
	assert(viewer.map_diff_line(3.0, true) == 4.0)
	assert(viewer.map_diff_line(2.0, false) == 2.0)
	assert(viewer.map_diff_line(4.0, false) == 3.0)
	viewer.free()
	pass


func maps_lines_around_pure_insertion_test() -> void:
	var viewer := GitDiffViewer.new()
	# "-5,0 +6,2": two lines inserted after old line 5; old line 5 (index 4) is still before it.
	viewer.displayed_hunks = [GitDiffParser.DiffHunk.new(5, 0, 6, 2)]
	assert(viewer.map_diff_line(4.0, true) == 4.0)
	assert(viewer.map_diff_line(5.0, true) == 7.0)
	assert(viewer.map_diff_line(7.0, false) == 5.0)
	viewer.free()
	pass


func pending_diff_blocks_hunk_revert_test() -> void:
	var file := GitDiffFile.new()
	file.old_path = "demo.gd"
	file.new_path = "demo.gd"
	file.old_text = "a\nold\nc"
	file.new_text = "a\nnew\nc"
	var viewer := GitDiffViewer.new()
	viewer.files = [file]
	viewer.load_selected_file()
	viewer.displayed_hunks = [GitDiffParser.DiffHunk.new(2, 1, 2, 1)]
	viewer.diff_pending = true
	viewer.revert_hunk(0)
	assert(viewer.right_edit.text == file.new_text)
	viewer.diff_pending = false
	viewer.revert_hunk(0)
	assert(viewer.right_edit.text == file.old_text)
	viewer.free()
	pass


func colors_lines_by_hunk_kind_test() -> void:
	var viewer := GitDiffViewer.new()
	viewer.left_edit.text = "a\nold\nc\ngone\ne"
	viewer.right_edit.text = "a\nnew\nc\ne\nadded"
	viewer.displayed_hunks = [
		GitDiffParser.DiffHunk.new(2, 1, 2, 1),
		GitDiffParser.DiffHunk.new(4, 1, 3, 0),
		GitDiffParser.DiffHunk.new(5, 0, 5, 1),
	]
	viewer.apply_changed_lines(GitDiffParser.ChangedLines.new([2, 4], [2, 5]))
	assert(viewer.left_edit.get_line_background_color(1) == Colors.info_surface)
	assert(viewer.right_edit.get_line_background_color(1) == Colors.info_surface)
	assert(viewer.left_edit.get_line_background_color(3) == Colors.error_surface)
	assert(viewer.right_edit.get_line_background_color(4) == Colors.success_surface)
	assert(viewer.left_edit.get_line_background_color(0).a == 0.0)
	viewer.free()
	pass


func hunk_navigation_moves_caret_test() -> void:
	var viewer := GitDiffViewer.new()
	viewer.right_edit.text = "one\ntwo\nthree\nfour\nfive"
	viewer.displayed_hunks = [GitDiffParser.DiffHunk.new(2, 1, 4, 1)]
	viewer.select_relative_hunk(1)
	assert(viewer.right_edit.get_caret_line() == 3)
	assert(viewer.right_edit.get_caret_column() == 0)
	viewer.free()
	pass


static func reverts_one_hunk_test() -> void:
	var old_text := "same\nold one\nold two\ntail\nlater old\nend"
	var new_text := "same\nnew one\nnew two\nnew three\ntail\nlater new\nend"
	var first_hunk := GitDiffParser.DiffHunk.new(2, 2, 2, 3)
	var reverted := GitDiffViewer.revert_hunk_text(old_text, new_text, first_hunk)
	assert(reverted == "same\nold one\nold two\ntail\nlater new\nend")
	pass


static func reverts_insert_and_delete_hunks_test() -> void:
	var insertion := GitDiffParser.DiffHunk.new(1, 0, 2, 1)
	assert(GitDiffViewer.revert_hunk_text("a\nb", "a\ninserted\nb", insertion) == "a\nb")
	var deletion := GitDiffParser.DiffHunk.new(2, 1, 1, 0)
	assert(GitDiffViewer.revert_hunk_text("a\nrestored\nb", "a\nb", deletion) == "a\nrestored\nb")
	pass


static func reverts_changes_at_file_boundaries_test() -> void:
	var replace_first := GitDiffParser.DiffHunk.new(1, 1, 1, 1)
	assert(GitDiffViewer.revert_hunk_text("old\ntail", "new\ntail", replace_first) == "old\ntail")
	var append_last := GitDiffParser.DiffHunk.new(2, 0, 3, 1)
	assert(GitDiffViewer.revert_hunk_text("a\nb", "a\nb\nextra", append_last) == "a\nb")
	var delete_last := GitDiffParser.DiffHunk.new(3, 1, 2, 0)
	assert(GitDiffViewer.revert_hunk_text("a\nb\nrestored", "a\nb", delete_last) == "a\nb\nrestored")
	pass


func revert_restores_left_snapshot_test() -> void:
	var file := GitDiffFile.new()
	file.old_path = "demo.gd"
	file.new_path = "demo.gd"
	file.old_text = "left version"
	file.new_text = "right version"
	file.new_exists = true
	var viewer := GitDiffViewer.new()
	viewer.files = [file]
	viewer.load_selected_file()
	assert(not viewer.revert_button.disabled)
	viewer.revert_current()
	assert(viewer.right_edit.text == file.old_text)
	assert(viewer.revert_button.disabled)
	viewer.free()
	pass


func collapses_unchanged_fragments_test() -> void:
	var file := GitDiffFile.new()
	file.old_path = "demo.gd"
	file.new_path = "demo.gd"
	file.old_text = "one\ntwo\nthree\nfour\nchanged\nsix\nseven\neight\nnine\nten\neleven"
	file.new_text = "one\ntwo\nthree\nfour\nupdated\nsix\nseven\neight\nnine\nten\neleven"
	var viewer := GitDiffViewer.new()
	viewer.files = [file]
	viewer.left_edit.text = file.old_text
	viewer.right_edit.text = file.new_text
	viewer.displayed_hunks = [GitDiffParser.DiffHunk.new(5, 1, 5, 1)]
	viewer.displayed_changed = GitDiffParser.ChangedLines.new([5], [5])
	viewer.set_collapse_unchanged(true)
	assert(viewer.collapse_unchanged)
	assert(viewer.left_edit.get_line_count() < file.old_text.split("\n", true).size())
	assert(viewer.collapsed_left_line_map.has(-1))
	assert(viewer.right_edit.editable)
	# "one" is hidden; the first visible line is source line 2 and shows that number.
	assert(viewer.collapsed_right_line_map[1] == 1)
	assert(viewer.right_edit.get_line_gutter_text(1, GitDiffViewer.SOURCE_LINE_GUTTER) == "2")
	assert(viewer.display_hunks()[0].new_start == 5)
	# TextEdit emits text_changed deferred, so drive the handler directly.
	viewer.right_edit.set_line(1, "TWO")
	viewer.on_right_text_changed()
	assert(viewer.collapsed_right_source == file.new_text.replace("two", "TWO"))
	assert(viewer.is_dirty())
	# Damaging a marker line is discarded and the view is rebuilt from the last valid source.
	viewer.right_edit.set_line(0, "broken")
	viewer.on_right_text_changed()
	assert(viewer.collapsed_right_source == file.new_text.replace("two", "TWO"))
	assert(viewer.collapsed_gap_at(viewer.right_edit, 0) == 0)
	viewer.expand_collapsed_gap(0)
	assert(viewer.left_edit.get_line(0) == "one")
	assert(viewer.right_edit.get_line(0) == "one")
	var collapsed_line_count := viewer.left_edit.get_line_count()
	viewer.expand_collapsed_gap(1)
	assert(viewer.left_edit.get_line_count() > collapsed_line_count)
	assert(viewer.right_edit.get_line_gutter_text(10, GitDiffViewer.SOURCE_LINE_GUTTER) == "11")
	assert(viewer.collapsed_right_source == file.new_text.replace("two", "TWO"))
	viewer.set_collapse_unchanged(false)
	assert(viewer.left_edit.text == file.old_text)
	assert(viewer.right_edit.text == file.new_text.replace("two", "TWO"))
	assert(viewer.right_edit.editable)
	viewer.free()
	pass
