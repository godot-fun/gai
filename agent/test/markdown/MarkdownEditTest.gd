func common_editor_text_and_view_mode_test() -> void:
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	assert(not editor.text_edit.gutters_draw_line_numbers)
	var edits: Array[String] = []
	editor.text_changed.connect(func() -> void: edits.append(editor.text))
	editor.set_document("# Hello\n\nbody", "md")
	assert(editor.markdown_label.document_path.is_empty())
	assert(editor.text == "# Hello\n\nbody")
	assert(edits.size() == 1)
	assert(edits[0] == "# Hello\n\nbody")
	assert("Hello" in editor.markdown_label.text)
	assert(editor.mode_bar.visible)
	assert(editor.view_mode == CommonEditor.ViewMode.SPLIT)
	assert(editor.text_edit.visible)
	assert(editor.preview_panel.visible)
	assert(editor.markdown_label.clip_contents)
	assert(editor.preview_panel.clip_contents)
	# The body keeps its own inset so a table border is not drawn on the label's clip edge.
	var body_style := editor.markdown_label.get_theme_stylebox("normal")
	assert(body_style.get_margin(SIDE_LEFT) > 0)
	assert(body_style.get_margin(SIDE_RIGHT) > 0)
	assert(editor.text_edit.get_theme_font_size("font_size") == Typography.body_large)
	var editor_style := editor.text_edit.get_theme_stylebox("normal")
	assert(editor_style.get_margin(SIDE_LEFT) == Margin.ma_4)
	assert(editor_style.get_margin(SIDE_RIGHT) == 0)
	assert(editor.text_edit.get_theme_font_size("font_size") == editor.markdown_label.get_theme_font_size("normal_font_size"))
	assert(editor.markdown_label.get_theme_font_size("bold_font_size") == Typography.body_large)
	assert(editor.markdown_label.get_theme_font_size("italics_font_size") == Typography.body_large)
	assert(editor.markdown_label.get_theme_font_size("bold_italics_font_size") == Typography.body_large)
	assert(editor.markdown_label.get_theme_font_size("mono_font_size") == Typography.body_large)
	assert(editor.split_mode_button.button_pressed)

	var modes: Array[int] = []
	editor.view_mode_changed.connect(func(mode: CommonEditor.ViewMode) -> void: modes.append(mode))
	editor.set_view_mode(CommonEditor.ViewMode.EDIT)
	assert(editor.text_edit.visible)
	assert(not editor.preview_panel.visible)
	assert(editor.edit_mode_button.button_pressed)
	editor.set_view_mode(CommonEditor.ViewMode.PREVIEW)
	assert(not editor.text_edit.visible)
	assert(editor.preview_panel.visible)
	assert(editor.preview_mode_button.button_pressed)
	assert(modes.size() == 2)
	assert(modes[0] == CommonEditor.ViewMode.EDIT)
	assert(modes[1] == CommonEditor.ViewMode.PREVIEW)

	editor.placeholder_text = "write here"
	assert(editor.text_edit.placeholder_text == "write here")
	editor.set_split_ratio(0.25)
	assert(is_equal_approx(editor.split_ratio, 0.25))

	editor.set_document("func ready() -> void:\n\tpass\n", "gd")
	assert(not editor.mode_bar.visible)
	assert(editor.text_edit.visible)
	assert(not editor.preview_panel.visible)
	assert(editor.text_edit.gutters_draw_line_numbers)
	assert(editor.text_edit.syntax_highlighter is GdScriptHighlighter)

	editor.set_document("", "")
	assert(not editor.text_edit.gutters_draw_line_numbers)
	var readme := FileUtils.normalize_path(FileUtils.get_project_root_path().path_join("AGENTS.md"))
	editor.set_document("# Hello", readme)
	assert(editor.markdown_label.document_path == readme)

	editor.free()
	pass


func common_editor_preview_follows_editor_scroll_test() -> void:
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	editor.set_document("# Hello\n\nbody\n", "md")
	var source := editor.text_edit.get_v_scroll_bar()
	var target := editor.markdown_label.get_v_scroll_bar()
	source.min_value = 0.0
	source.max_value = 100.0
	source.page = 20.0
	target.min_value = 0.0
	target.max_value = 200.0
	target.page = 40.0
	source.value = 40.0
	assert(is_equal_approx(target.value, 80.0))
	source.value = 80.0
	assert(is_equal_approx(target.value, 160.0))
	editor.set_view_mode(CommonEditor.ViewMode.EDIT)
	source.value = 0.0
	assert(is_equal_approx(target.value, 160.0))
	editor.free()
	pass


func preview_reflows_below_mode_bar_test() -> void:
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	editor.set_document("~~~gdscript\nprint(42)\n~~~\n\n" + "中英文 Markdown ".repeat(35), "md")
	editor.set_view_mode(CommonEditor.ViewMode.PREVIEW)
	var label := editor.markdown_label
	for width: int in [1600, 420, 1100]:
		editor.size = Vector2(width, 540)
		for frame in 4:
			await editor.get_tree().process_frame
		var style := label.get_theme_stylebox("normal")
		var available := label.size.x - style.get_minimum_size().x
		assert(editor.mode_bar.get_global_rect().end.y <= label.global_position.y)
		assert(style.get_margin(SIDE_LEFT) == style.get_margin(SIDE_RIGHT))
		var expected := minf(label.size.x - 2 * Margin.ma_2, Typography.body_large * MarkdownHelper.READING_WIDTH_EM)
		assert(absf(available - expected) <= 1.0)
		assert(label.get_content_width() <= available)
		assert(label.code_blocks == ["print(42)"])
	editor.free()
	pass


## At the initial split the square image just fits if the scrollbar gutter is reserved.
## Keep dragging the same pane through the scrollbar threshold without reloading its body.
func preview_image_follows_split_test() -> void:
	var editor := CommonEditor.new()
	editor.size = Vector2(1200, 600)
	gdf.gdf_node.add_child(editor)
	var path := "res://.agents/skills/fixtures/image/tank1.jpg"
	editor.set_document("![Tank](%s)" % path, "md")
	var label := editor.markdown_label
	for frame in 120:
		await editor.get_tree().process_frame
		if label.image_textures.get(path) != null:
			break
	assert(label.image_textures[path].get_width() > ControlSize.image_xl)
	for ratio: float in [0.5, 0.7, 0.35, 0.2, 0.5]:
		editor.set_split_ratio(ratio)
		for frame in 4:
			await editor.get_tree().process_frame
		var available := label.size.x - label.get_theme_stylebox("normal").get_minimum_size().x
		available -= label.get_v_scroll_bar().get_combined_minimum_size().x
		var expected := mini(floori(available), ControlSize.image_xl)
		assert(label.get_content_width() == expected)
		assert(label.get_content_height() == expected + label.get_theme_constant("line_separation"))
	editor.free()
	pass


## Reusing a completed code block after a theme switch must also switch its syntax colors.
func preview_follows_theme_test() -> void:
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	editor.set_document("~~~gdscript\nvar value := 42\n~~~\n\nRead `value`", "md")
	var label := editor.markdown_label
	var original := ThemeColor.current_theme
	var before := MarkdownParser.to_bbcode(label.raw_text).bbcode
	var before_header := label.backgrounds[0]
	var before_panel := label.backgrounds[1]
	var before_chip: Color = label.get_instance_shader_parameter(&"code_fill")
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_change_ready.emit()
	AgentEvents.events.theme_changed.emit()
	var after := MarkdownParser.to_bbcode(label.raw_text).bbcode
	var after_header := label.backgrounds[0]
	var after_panel := label.backgrounds[1]
	var after_chip: Color = label.get_instance_shader_parameter(&"code_fill")
	var chip := MarkdownStyle.inline_code_surface()
	var surface := Colors.surface_container
	var header := Colors.surface_container_high
	ThemeColor.current_theme = original
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_change_ready.emit()
	AgentEvents.events.theme_changed.emit()
	assert(before_panel.bg_color != after_panel.bg_color and after_panel.bg_color == surface)
	assert(before_header.bg_color != after_header.bg_color and after_header.bg_color == header)
	assert(before_chip != after_chip and after_chip.is_equal_approx(chip))
	assert(before_chip.is_equal_approx(label.get_instance_shader_parameter(&"code_fill")))
	assert(label.backgrounds[0].bg_color == before_header.bg_color and label.backgrounds[1].bg_color == before_panel.bg_color)
	assert(before.get_slice("[code]", 1).get_slice("[/code]", 0) != after.get_slice("[code]", 1).get_slice("[/code]", 0))
	assert(MarkdownParser.strip_layout_spacing(label.get_parsed_text()).ends_with("var value := 42\n\nRead value"))
	assert(label.code_blocks == ["var value := 42"])
	editor.free()
	pass


func common_editor_find_navigation_test() -> void:
	I18nHelper.init_i18n()
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	editor.set_document("cat\ndog cat\nCat", "txt")
	editor.open_find(false)
	assert(editor.find_bar.visible)
	assert(not editor.replace_row.visible)
	editor.set_find_query("c")
	assert(editor.text_edit.get_selected_text() == "c")
	assert(editor.text_edit.get_caret_line() == 0)
	editor.set_find_query("cat")
	assert(editor.text_edit.get_selected_text() == "cat")
	assert(editor.text_edit.get_caret_line() == 0)
	assert(editor.text_edit.get_selection_from_column() == 0)
	assert(editor.find_count_label.text == StringUtils.format(I18n.t("markdown.find_count"), 1, 2))

	editor.find_next()
	assert(editor.text_edit.get_caret_line() == 1)
	assert(editor.text_edit.get_selection_from_column() == 4)
	assert(editor.find_count_label.text == StringUtils.format(I18n.t("markdown.find_count"), 2, 2))
	editor.find_next()
	assert(editor.text_edit.get_caret_line() == 0)
	assert(editor.text_edit.get_selection_from_column() == 0)
	editor.find_previous()
	assert(editor.text_edit.get_caret_line() == 1)
	editor.text_edit.deselect()
	editor.text_edit.set_caret_line(0)
	editor.text_edit.set_caret_column(0)
	editor.find_previous()
	assert(editor.text_edit.get_caret_line() == 0)
	assert(editor.text_edit.get_selected_text() == "cat")

	editor.set_find_query("")
	editor.find_next()
	assert(editor.find_count_label.text == "")

	editor.text_edit.select(0, 0, 0, 3)
	editor.close_find()
	assert(not editor.find_bar.visible)
	editor.open_find(false)
	assert(editor.find_edit.text == "cat")
	assert(editor.text_edit.get_caret_line() == 0)
	assert(editor.text_edit.get_selection_from_column() == 0)
	editor.set_find_query("dog")
	editor.open_find(false)
	assert(editor.find_edit.text == "dog")
	assert(not editor.replace_row.visible)

	editor.set_document("# cat", "md")
	editor.set_view_mode(CommonEditor.ViewMode.PREVIEW)
	editor.close_find()
	editor.open_find(false)
	assert(editor.view_mode == CommonEditor.ViewMode.SPLIT)
	assert(editor.text_edit.visible)

	var find_key := InputEventKey.new()
	find_key.pressed = true
	find_key.keycode = KEY_R
	find_key.ctrl_pressed = true
	editor._unhandled_input(find_key)
	assert(editor.replace_row.visible)
	var close_key := InputEventKey.new()
	close_key.pressed = true
	close_key.keycode = KEY_ESCAPE
	editor._unhandled_input(close_key)
	assert(not editor.find_bar.visible)
	assert(editor.find_count_label.text == "")

	editor.free()
	pass


func common_editor_find_anchor_test() -> void:
	I18nHelper.init_i18n()
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	editor.set_document("  cat cat\nother\ncat", "md")
	editor.text_edit.set_caret_column(6)
	editor.open_find(false)
	editor.set_find_query("cat")
	assert(editor.text_edit.get_selection_from_column() == 6)
	editor.text_edit.deselect()
	editor.find_previous()
	assert(editor.text_edit.get_selection_from_column() == 6)

	var enter := InputEventKey.new()
	enter.pressed = true
	enter.keycode = KEY_KP_ENTER
	enter.shift_pressed = true
	editor.find_edit.gui_input.emit(enter)
	assert(editor.text_edit.get_selection_from_column() == 2)
	editor.find_previous()
	assert(editor.text_edit.get_selection_from_line() == 2)
	assert(editor.find_count_label.text == StringUtils.format(I18n.t("markdown.find_count"), 3, 3))
	editor.free()
	pass


func common_editor_replace_test() -> void:
	I18nHelper.init_i18n()
	var editor := CommonEditor.new()
	gdf.gdf_node.add_child(editor)
	editor.set_document("xx cat", "txt")
	editor.open_find(true)
	assert(editor.replace_row.visible)
	assert(editor.replace_edit.visible)
	assert(editor.find_edit.get_parent() == editor.replace_edit.get_parent())
	assert(editor.find_edit.custom_minimum_size.x == ControlSize.image_md)
	assert(editor.replace_edit.custom_minimum_size.x == ControlSize.image_md)
	assert(editor.replace_button.icon == IconStyle.tinted(Icons.MDI_FIND_REPLACE, Colors.primary_text))
	assert(editor.replace_all_button.icon == IconStyle.tinted(Icons.MDI_DONE_ALL, Colors.primary_text))
	assert(editor.replace_button.text == "")
	assert(editor.replace_all_button.text == "")
	editor.set_find_query("cat")
	editor.replace_edit.text = "dog"
	editor.text_edit.deselect()
	editor.text_edit.set_caret_line(0)
	editor.text_edit.set_caret_column(0)
	editor.replace_current()
	assert(editor.text == "xx cat")
	assert(editor.text_edit.get_selected_text() == "cat")
	editor.replace_current()
	assert(editor.text == "xx dog")

	editor.set_document("cat and cat", "txt")
	editor.find_anchor = Vector2i.ZERO
	editor.set_find_query("")
	editor.set_find_query("cat")
	editor.replace_edit.text = "dog"
	assert(editor.text_edit.get_selected_text() == "cat")
	editor.replace_current()
	assert(editor.text == "dog and cat")
	assert(editor.text_edit.get_selected_text() == "cat")
	editor.replace_current()
	assert(editor.text == "dog and dog")
	editor.text_edit.undo()
	assert(editor.text == "dog and cat")
	editor.text_edit.undo()
	assert(editor.text == "cat and cat")

	editor.set_find_query("cat")
	editor.replace_edit.text = "dog"
	editor.replace_all_matches()
	assert(editor.text == "dog and dog")
	assert(editor.find_count_label.text == StringUtils.format(I18n.t("markdown.replaced_count"), 2))
	editor.text_edit.undo()
	assert(editor.text == "cat and cat")

	editor.editable = false
	editor.set_find_query("cat")
	assert(editor.replace_button.disabled)
	assert(editor.replace_all_button.disabled)
	editor.replace_current()
	editor.replace_all_matches()
	assert(editor.text == "cat and cat")

	editor.free()
	pass
