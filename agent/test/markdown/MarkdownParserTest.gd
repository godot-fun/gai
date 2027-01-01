
func heading_and_inline_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("# Title\n\n**bold** and *italic*").bbcode
	assert("# Title" not in bbcode)
	assert("[b]bold[/b]" in bbcode)
	assert("[i]italic[/i]" in bbcode)
	assert("[font_size=%d]" % MarkdownParser.heading_font_sizes()[0] in bbcode)
	assert("[b]Title[/b]" in bbcode)
	pass


func heading_hierarchy_test() -> void:
	var sizes := MarkdownParser.heading_font_sizes()
	assert(sizes.size() == 6)
	for level in sizes.size():
		if level > 0:
			assert(sizes[level - 1] > sizes[level])
		var heading := MarkdownParser.to_bbcode("#".repeat(level + 1) + " 标题").bbcode
		assert("[font_size=%d]" % sizes[level] in heading)
		assert("[b]标题[/b]" in heading)
	var with_code := MarkdownParser.to_bbcode("# 运行 `project.godot`").bbcode
	assert(with_code.count("[font_size=") == 1 and "[code]project.godot[/code]" in with_code)
	pass


func heading_scale_test() -> void:
	# Standalone tests start with design sizes even when the saved desktop preset is larger.
	var original := 1.0 if Typography.display_large == Typography.DISPLAY_LARGE else DisplayScale.get_ui_scale()
	var sizes: Array[PackedInt32Array] = []
	for scale in DisplayScale.UI_SCALE_PRESETS:
		Typography.apply_scale(scale)
		sizes.append(MarkdownParser.heading_font_sizes())
	Typography.apply_scale(original)
	for steps in sizes:
		for index in range(1, steps.size()):
			assert(steps[index - 1] > steps[index])
	pass


## Compact replies frequently have no blank lines. Visual spacing must not become
## extra characters in a selection, even when a streaming update ends at a heading.
func heading_spacing_and_alerts_test() -> void:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "# Title\nBody\n## End", true)
	label.size.x = 420
	gdf.gdf_node.add_child(label)
	await label.get_tree().process_frame
	label.select_all()
	assert(label.get_selected_text() == "Title\nBody\nEnd")
	MarkdownHelper.update_rich_text_label_text(label, "> [!TIP]\n> Try it.", true)
	assert("\n" not in label.get_parsed_text())
	MarkdownHelper.update_rich_text_label_text(label, "> [!TIP]\n> First\n> Second", true)
	assert(label.get_parsed_text().ends_with("\nFirst\nSecond"))
	label.free()
	pass


## A compact reply needs air between panels without adding line breaks to a selection.
func adjacent_panels_test() -> void:
	var blocks := ["正文", "~~~gdscript\n    var x := 1\n~~~", "> [!TIP]\n> Check", "| A | B |\n|---|---|\n| `a`、`b` | 中文 |", "end"]
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "\n".join(blocks), true)
	label.size.x = 420
	gdf.gdf_node.add_child(label)
	await label.get_tree().process_frame
	assert(label.backgrounds.keys() == [1, 2, 3, 4])
	assert(label.backgrounds[1].expand_margin_top == -Margin.ma_1)
	assert(label.backgrounds[1].expand_margin_bottom == MarkdownStyle.line_spacing())
	assert(label.backgrounds[2].expand_margin_bottom == -Margin.ma_1)
	label.select_all()
	var selected := MarkdownParser.strip_layout_spacing(label.get_selected_text())
	assert(selected.count("\n") == 5 and "\n    var x := 1\n" in selected)
	assert(selected.ends_with("Check\nA B a、b 中文\nend"))
	var spaced := MarkdownParser.to_bbcode("\n\n".join(blocks))
	assert(spaced.backgrounds[2].expand_margin_top == 0 and spaced.backgrounds[3].expand_margin_bottom == 0)
	label.free()
	pass


func ordered_list_test() -> void:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "1. first\n12. second", true)
	assert(label.get_parsed_text() == "1. first\n12. second")
	label.free()
	pass


func task_list_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("- [ ] todo\n- [x] done").bbcode
	assert("☐" in bbcode)
	assert("🗹" in bbcode)
	assert(MarkdownParser.to_bbcode_color(Colors.success) in bbcode)
	pass


## Probe actual link positions after wrapping, including the nested list's extra inset.
func list_hanging_indent_test() -> void:
	var text := "- [这是一段会在窄窗口里自动换行的列表文字，用来检查换行后是否仍然对齐](first)\n  - [子项](child)"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, text, true)
	label.size = Vector2(240, 140)
	gdf.gdf_node.add_child(label)
	await label.get_tree().process_frame
	var starts: Array[int] = []
	var child_start := 0
	var step := Fonts.regular().get_height(Typography.body_large) + label.get_theme_constant("line_separation")
	for row in label.get_content_height() / step:
		for x in int(label.size.x):
			var link := label.get_tooltip(Vector2(x, step * (row + 0.5)))
			if link == "first":
				starts.append(x)
				break
			if link == "child":
				child_start = x
				break
	assert(starts.size() > 1 and starts.min() == starts.max())
	assert(starts[0] > 0 and child_start > starts[0])
	label.free()
	pass


## Measure the text itself. A two-digit number or a wider checkbox must not move it.
func mixed_list_alignment_test() -> void:
	var source := "- [A](item)\n- [x] [A](item)\n- [ ] [A](item)\n9. [A](item)\n10. [A](item)"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	label.size = Vector2(320, 200)
	gdf.gdf_node.add_child(label)
	await label.get_tree().process_frame
	assert(label.get_line_count() == 5)
	for row in label.get_line_count():
		var y := label.get_line_offset(row) + label.get_line_height(row) / 2
		assert(label.get_tooltip(Vector2(Margin.ma_7 - 2, y)) != "item")
		assert(label.get_tooltip(Vector2(Margin.ma_7 + 1, y)) == "item")
	label.free()
	pass


func blockquote_multiline_test() -> void:
	var result := MarkdownParser.to_bbcode("> line one\n> line two")
	var bbcode := result.bbcode
	assert(result.backgrounds.keys() == [0])
	assert(result.backgrounds[0].border_width_left == ControlSize.border_md)
	assert(result.backgrounds[0].border_color == MarkdownStyle.marker_color())
	assert(bbcode.count("[/cell]") == 1)
	assert("[color=%s]" % MarkdownParser.to_bbcode_color(MarkdownStyle.quote_color()) in bbcode)
	assert(bbcode.ends_with("[/table]"))
	assert("[bgcolor=" not in bbcode)
	assert("line one\nline two" in bbcode)
	pass


func blockquote_single_line_test() -> void:
	var result := MarkdownParser.to_bbcode("> 快乐韭菜网使用的 chatgpt 3.5 模型")
	var bbcode := result.bbcode
	assert("[table=1]" in bbcode)
	assert(result.backgrounds[0] == MarkdownStyle.quote_panel())
	assert("快乐韭菜网" in bbcode)
	pass


func github_admonition_test() -> void:
	var cases := {
		"NOTE": [Icons.MDI_INFO, Colors.info_surface],
		"WARNING": [Icons.MDI_WARNING, Colors.warning_surface],
		"TIP": [Icons.MDI_CHECK_CIRCLE, Colors.success_surface],
		"IMPORTANT": [Icons.MDI_STAR, Colors.purple_surface],
		"CAUTION": [Icons.MDI_ERROR, Colors.error_surface],
	}
	for kind: String in cases:
		var result := MarkdownParser.to_bbcode("> [!%s]\n> **body**" % kind)
		var expectation: Array = cases[kind]
		assert(I18n.t("markdown." + kind.to_lower()) in result.bbcode)
		assert("[b]body[/b]" in result.bbcode)
		assert(result.images[0].url == expectation[0] and result.images[0].icon != null)
		assert(result.backgrounds[0].bg_color == MarkdownStyle.alert_surface(expectation[1]))
		assert(result.image_urls.is_empty())
	assert("[!NOTE]" not in MarkdownParser.to_bbcode("> [!NOTE]\n> body").bbcode)
	pass


func horizontal_rule_test() -> void:
	assert(MarkdownParser.is_horizontal_rule_line("---"))
	assert(MarkdownParser.is_horizontal_rule_line("- - -"))
	assert(not MarkdownParser.is_horizontal_rule_line("-_*-"))
	var bbcode := MarkdownParser.to_bbcode("---").bbcode
	assert(MarkdownParser.format_horizontal_rule_line() in bbcode)
	assert("#" in MarkdownParser.format_horizontal_rule_line())
	pass


func snake_case_underscore_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("my_var_name stays plain")
	assert("[i]" not in bbcode)
	assert("my_var_name" in bbcode)
	pass


func bold_italic_triple_asterisk_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("***both***")
	assert("[b][i]both[/i][/b]" in bbcode)
	pass


func bold_does_not_add_font_size_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("**bold**")
	assert(bbcode == "[b]bold[/b]")
	pass


func blank_lines_preserved_test() -> void:
	var source := "para one\n\npara two\n\n\n末尾"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	assert(label.get_parsed_text() == source)
	label.free()
	pass


## select_all used to stop at the first line of a final, multi-line table cell.
func final_block_selection_test() -> void:
	for source: String in ["> first\n> last", "> [!NOTE]\n> first\n> last", "~~~gdscript\n# first\n# last\n~~~"]:
		var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
		label.size = Vector2(480, 160)
		gdf.gdf_node.add_child(label)
		await label.get_tree().process_frame
		label.select_all()
		assert(label.get_selected_text() == label.get_parsed_text())
		assert(label.get_selected_text().ends_with("last"))
		label.free()
	pass


func code_fence_copy_test() -> void:
	var source := "    [b]literal[/b]  \n\n\tend "
	var result := MarkdownParser.to_bbcode("~~~gdscript\n" + source + "\n~~~\n~~~\npartial")
	assert(result.code_blocks == [source, "partial"])
	assert(result.bbcode.count("[table=2][cell shrink=false expand=1 ") == 2)
	assert(result.bbcode.count('href="copy-code://0"') == 2)
	assert(result.bbcode.count('href="copy-code://1"') == 2)
	assert(Icons.GODOT in result.bbcode and "GDScript[/b]" in result.bbcode)
	assert("[b]</> Code[/b]" in result.bbcode)
	assert(result.bbcode.count(Icons.MDI_CONTENT_COPY) == 2)
	var links := MarkdownParser.to_bbcode("[link](copy-code://0) ![image](copy-code://1)")
	assert("copy-code://" not in links.bbcode and links.image_urls.is_empty())
	pass


func code_header_and_indentation_test() -> void:
	var code := "\t\tImagePreviewWindow.show_window(path)"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "~~~gdscript\n" + code, true)
	label.size = Vector2(300, 180)
	gdf.gdf_node.add_child(label)
	for ending: String in ["", "\n~~~"]:
		MarkdownHelper.update_rich_text_label_text(label, "~~~gdscript\n" + code + ending, true)
		await label.get_tree().process_frame
		var y := Margin.ma_2 + ControlSize.icon_sm / 2
		var copy := I18n.t("common.copy_code")
		assert(label.get_tooltip(Vector2(Margin.ma_4, y)) == copy)
		assert(label.get_tooltip(Vector2(label.size.x - Margin.ma_4, y)) == copy)
		# Include the transparent padding on both sides of the copy icon.
		var right := label.size.x - Margin.ma_2
		assert(label.get_tooltip(Vector2(right - 1, y)) == copy)
		assert(label.get_tooltip(Vector2(right - ControlSize.icon_lg + 1, y)) == copy)
		assert(label.code_blocks == [code])
		label.select_all()
		assert(MarkdownParser.strip_layout_spacing(label.get_selected_text()).ends_with(code.replace("\t", "    ")))
		label.deselect()
	label.free()
	pass


## Indentation can shrink with a split pane. A wrapped gutter must not add a blank row.
func narrow_code_indent_test() -> void:
	var code := "    a\n        b\n            c\n                d\n                        e"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "~~~python\n" + code + "\n~~~", true)
	gdf.gdf_node.add_child(label)
	label.size.x = Typography.body_medium * 60
	await label.get_tree().process_frame
	var full_height := label.get_content_height()
	label.size.x = Typography.body_medium * 16
	await label.get_tree().process_frame
	assert(label.get_content_width() <= label.size.x and label.get_content_height() == full_height)
	label.select_all()
	assert(MarkdownParser.strip_layout_spacing(label.get_selected_text()).ends_with(code))
	label.free()
	pass


func code_fence_language_icon_test() -> void:
	var cases := {
		"Java": Icons.JAVA, "python3": Icons.PYTHON, "py": Icons.PYTHON, "gd": Icons.GODOT,
		"JS": Icons.JAVASCRIPT, "tsx": Icons.REACT_TS, "C++": Icons.CPP, "C#": Icons.CSHARP,
		"perl": Icons.PERL, "jl": Icons.JULIA, "sol": Icons.SOLIDITY, "Dockerfile": Icons.DOCKER, "qmd": Icons.MARKDOWN,
	}
	for language: String in cases:
		assert(FileIcon.language_icon_path(language) == cases[language], language)
	var result := MarkdownParser.to_bbcode("~~~Java\na\n~~~\n![icon](" + Icons.MDI_BROKEN_IMAGE + ")\n~~~unknown-language\nb\n~~~")
	assert(Icons.JAVA in result.bbcode and "Java[/b]" in result.bbcode)
	assert("</> unknown-language" in result.bbcode)
	assert(result.image_urls == [Icons.MDI_BROKEN_IMAGE])
	assert(result.code_blocks == ["a", "b"])
	pass


func code_fence_stream_update_test() -> void:
	var label := MarkdownRichTextLabel.new()
	MarkdownHelper.update_rich_text_label_text(label, "~~~\npart", true)
	assert(label.code_blocks == ["part"])
	var background := label.background_layer
	assert(background.visible and background.show_behind_parent)
	MarkdownHelper.update_rich_text_label_text(label, "~~~\npartial\n~~~", true)
	assert(label.code_blocks == ["partial"])
	var visible_text := label.get_parsed_text()
	assert("partial" in visible_text and Icons.MDI_CONTENT_COPY not in visible_text)
	var result := MarkdownParser.to_bbcode(label.raw_text)
	assert(result.images[0].key == "copy-code://0" and result.images[0].url == Icons.MDI_CONTENT_COPY)
	assert(I18n.t("common.copy_code") not in visible_text)
	assert('tooltip="' + I18n.t("common.copy_code") + '"' in result.bbcode)
	MarkdownHelper.update_rich_text_label_text(label, "plain", false)
	assert(label.code_blocks.is_empty())
	assert(not background.visible)
	MarkdownHelper.update_rich_text_label_text(label, "![icon](" + Icons.MDI_BROKEN_IMAGE + ")\n~~~\nnext\n~~~", true)
	assert(label.bbcode_enabled and label.code_blocks == ["next"])
	assert(label.background_layer == background and background.visible)
	assert(label.backgrounds.keys() == [1, 2])
	assert("next" in label.get_parsed_text() and "plain" not in label.get_parsed_text())
	MarkdownHelper.update_rich_text_label_text(label, "", true)
	assert(label.get_parsed_text().is_empty() and not background.visible)
	label.free()
	pass


func code_copy_feedback_test() -> void:
	var source := "~~~py\nprint(42)\n~~~"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	gdf.gdf_node.add_child(label)
	var key := MarkdownParser.COPY_CODE_PREFIX + "0"
	var idle := label.copy_icon(key)
	label.meta_hover_started.emit(key)
	assert(label.copy_icon(key) != idle)
	label.show_code_copied(key)
	var first := label.copy_feedback[key]
	label.meta_hover_ended.emit(key)
	label.show_code_copied(key)
	MarkdownHelper.update_rich_text_label_text(label, source + "\nMore text", true)
	first.time_left = 0
	await label.get_tree().process_frame
	await label.get_tree().process_frame
	assert(label.copy_icon(key) == IconStyle.tinted(Icons.MDI_CHECK, Colors.success))
	MarkdownHelper.update_rich_text_label_text(label, "~~~js\nrun()\n~~~", true)
	assert(label.copy_icon(key) == idle)
	label.free()
	pass


func code_copy_alert_test() -> void:
	var source := "~~~py\nprint(42)\n~~~"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	gdf.gdf_node.add_child(label)
	var stacked := Alert.alerts.size()
	await MarkdownHelper.handle_meta_clicked(MarkdownParser.COPY_CODE_PREFIX + "0", label)
	assert(label.copy_feedback.has(MarkdownParser.COPY_CODE_PREFIX + "0"))
	assert(Alert.alerts.size() == stacked + 1)
	var card: Alert = Alert.alerts[Alert.alerts.size() - 1]
	assert(card.label.text == I18n.t("common.copied"))
	await MarkdownHelper.handle_meta_clicked(MarkdownParser.COPY_CODE_PREFIX + "9", label)
	assert(Alert.alerts.size() == stacked + 1)
	await card.dismiss()
	label.free()
	pass


func code_fence_blank_lines_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("```\nline1\n\nline2\n```").bbcode
	assert("[table=1]" in bbcode)
	assert("[/table]" in bbcode)
	assert("[cell shrink=false expand=1 padding=" in bbcode)
	assert("[code]" in bbcode)
	assert("line1" in bbcode and "line2" in bbcode)
	pass


func highlighted_fence_keeps_source_test() -> void:
	var code := "func greet() -> void:\n\tprint(\"[b]原样[/b] **word** {}\")\n\n\tpass  "
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "```gdscript\n" + code + "\n```", true)
	assert(label.code_blocks == [code])
	assert(MarkdownParser.strip_layout_spacing(label.get_parsed_text()).ends_with("\n" + code.replace("\t", "    ")))
	var body := StringUtils.substring_after(MarkdownParser.to_bbcode(label.raw_text).bbcode, "[code]")
	assert("[color=" in body and "[lb]b[rb]" in body)
	assert("[b]原样" not in body)
	for language: String in ["python", "javascript", "json"]:
		var highlighted := MarkdownParser.format_fenced_code("\"key\": 123", language)
		assert("[color=" in highlighted)
	assert(MarkdownParser.format_fenced_code("plain [x]", "text") == "[code]plain [lb]x[rb][/code]")
	label.free()
	pass


func fenced_language_aliases_test() -> void:
	for language: String in FileIcon.LANGUAGE_ALIASES:
		assert(not FileIcon.language_icon_path(language).is_empty(), language)
		var code := "return 42"
		var result := MarkdownParser.to_bbcode("~~~" + language + "\n" + code + "\n~~~")
		assert("[color=" in StringUtils.substring_after(result.bbcode, "[code]"), language)
		assert(result.code_blocks == [code])
	assert(MarkdownParser.format_fenced_code("return 42", "unknown") == MarkdownParser.wrap_code("return 42"))
	pass


func streamed_and_large_fences_test() -> void:
	var code := "var value := values[0]"
	var streaming := MarkdownParser.to_bbcode("~~~gdscript\n" + code)
	assert(streaming.code_blocks == [code])
	assert(MarkdownParser.wrap_code(code) in streaming.bbcode)
	var complete := MarkdownParser.to_bbcode("~~~gdscript\n" + code + "\n~~~")
	assert(complete.code_blocks == [code])
	assert("[color=" in StringUtils.substring_after(complete.bbcode, "[code]"))
	var large := (code + "\n").repeat(1500) + "return value"
	var pasted := MarkdownParser.to_bbcode("~~~gdscript\n" + large + "\n~~~")
	assert(pasted.code_blocks == [large])
	assert("[color=" in StringUtils.substring_after(pasted.bbcode, "[code]"))
	pass


## Wrapped lines and multiline cells must not change which paragraph owns the panel.
func code_block_bg_themed_test() -> void:
	var source := "# Heading\n" + "words ".repeat(24) + "\n> first\n> last\n\n~~~\nx\n~~~\n| h |\n|---|\n| a |\n~~~\ny\n~~~"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	label.size = Vector2(320, 560)
	gdf.gdf_node.add_child(label)
	await label.get_tree().process_frame
	assert(label.get_line_count() > label.get_paragraph_count())
	assert(label.backgrounds.keys() == [2, 4, 5, 6, 7, 8])
	assert(label.backgrounds[6].bg_color == Colors.surface_container)
	assert(label.backgrounds[6].corner_radius_top_left == ControlSize.radius_lg)
	assert(label.get_paragraph_count() == 9)
	for index: int in [4, 7]:
		var header := label.backgrounds[index]
		var panel := label.backgrounds[index + 1]
		assert(header.bg_color == Colors.surface_container_high and panel.bg_color == Colors.surface_container)
		assert(header.bg_color != panel.bg_color)
		assert(header.corner_radius_top_left == ControlSize.radius_lg and header.corner_radius_bottom_left == 0)
		assert(panel.corner_radius_top_left == 0 and panel.corner_radius_bottom_left == ControlSize.radius_lg)
	label.free()
	pass


func code_fence_full_width_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("```\nx\n```").bbcode
	assert(bbcode.begins_with("[table=2][cell shrink=false expand=1 padding="))
	assert("[/table]\n[table=1][cell shrink=false expand=1 padding=" in bbcode)
	assert(bbcode.ends_with("[/cell][/table]"))
	pass


## A long filename wraps in the header. The code must start below its last line.
func wrapped_code_header_test() -> void:
	var title := "path/to/a/very/long/filename/that/wraps.gd"
	var source := "~~~%s\n    first\n        second\n    last\n~~~" % title
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	gdf.gdf_node.add_child(label)
	label.size.x = 620
	await label.get_tree().process_frame
	var wide := label.get_paragraph_offset(1)
	label.size.x = 225
	await label.get_tree().process_frame
	assert(label.get_paragraph_offset(1) > wide)
	assert(label.get_paragraph_count() == 2 and label.get_content_width() <= label.size.x)
	label.select_all()
	assert(MarkdownParser.strip_layout_spacing(label.get_selected_text()).ends_with(label.code_blocks[0]))
	label.free()
	pass


func short_cjk_code_test() -> void:
	var source := "设置 `最大宽度` 和 `打印(\"你好\")`。"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	var visible := label.get_parsed_text()
	assert(MarkdownParser.WORD_JOINER in visible)
	assert(MarkdownParser.strip_layout_spacing(visible) == source.replace("`", ""))
	assert(MarkdownParser.WORD_JOINER not in MarkdownParser.inline_to_bbcode("`" + "很长的代码".repeat(8) + "`"))
	label.free()
	pass


func chinese_line_breaks_test() -> void:
	var source := "今天调整图片预览尺寸。\n展开目录后阅读[查看文档](target)。\n按下按钮即可**打开图片**"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	label.size.x = Typography.body_large * 9 + 2
	gdf.gdf_node.add_child(label)
	await label.get_tree().process_frame
	var lines: PackedStringArray = []
	for i in label.get_line_count():
		var bounds := label.get_line_range(i)
		var line := label.get_parsed_text().substr(bounds.x, bounds.y - bounds.x)
		lines.append(MarkdownParser.strip_layout_spacing(line).strip_edges())
	assert("尺寸。" in lines and "查看文档。" in lines and "打开图片" in lines)
	assert(collect_link_tooltips(label) == ["target"])
	label.select_all()
	assert(MarkdownParser.strip_layout_spacing(label.get_selected_text()) == "今天调整图片预览尺寸。\n展开目录后阅读查看文档。\n按下按钮即可打开图片")
	label.free()
	pass


func inline_code_tinted_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("`x`")
	assert(bbcode.begins_with(MarkdownParser.INLINE_CODE_MARGIN))
	assert(bbcode.ends_with(MarkdownParser.INLINE_CODE_MARGIN))
	assert("[bgcolor=" + MarkdownParser.to_bbcode_color(MarkdownStyle.inline_code_surface()) + "]" in bbcode)
	assert("[color=" + MarkdownParser.to_bbcode_color(MarkdownStyle.inline_code_color()) + "]" in bbcode)
	assert("[code]x[/code]" in bbcode)
	assert("[table=" not in bbcode)
	pass


## Only a label containing inline code needs the corner shader. Text remains selectable.
func inline_code_box_padding_test() -> void:
	var markdown_label := MarkdownHelper.create_rich_text_label(Color.WHITE, "`x`", true)
	assert(markdown_label.get_theme_constant("text_highlight_v_padding") == 0)
	assert(markdown_label.material == MarkdownStyle.inline_material)
	assert(markdown_label.get_theme_constant("line_separation") == MarkdownStyle.line_spacing())
	assert(markdown_label.get_theme_font("italics_font") != markdown_label.get_theme_font("normal_font"))
	assert(markdown_label.get_theme_font("bold_italics_font") != markdown_label.get_theme_font("bold_font"))
	assert(markdown_label.get_theme_constant("text_highlight_h_padding") == Margin.ma_1 + ControlSize.border_xs)
	assert(markdown_label.get_theme_constant("table_h_separation") == MarkdownHelper.TABLE_H_SEPARATION)
	assert(markdown_label.get_theme_font_size("normal_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("bold_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("italics_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("bold_italics_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("mono_font_size") == Typography.body_large)
	MarkdownHelper.update_rich_text_label_text(markdown_label, "plain", true)
	assert(markdown_label.material == null and markdown_label.get_parsed_text() == "plain")
	markdown_label.free()
	pass


## A highlight over a bubble follows the theme color ([ThemeColor]) instead of the
## engine's default tint, and both label kinds share it.
func selection_theme_test() -> void:
	var markdown_labels: Array[MarkdownRichTextLabel] = [
		MarkdownHelper.create_rich_text_label(Color.WHITE, "select me", true),
		MarkdownHelper.create_plain_rich_text_label(Color.WHITE),
	]
	for markdown_label: MarkdownRichTextLabel in markdown_labels:
		assert(markdown_label.get_theme_color("selection_color") == ThemeColor.selection_color)
		assert(markdown_label.get_theme_color("font_selected_color") == ThemeColor.title_color)
		markdown_label.free()
	pass


func html_underline_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("<u>图生图</u>, plain")
	assert(MarkdownParser.strip_layout_spacing(bbcode) == "[u]图生图[/u], plain")
	assert("<u>" not in bbcode)
	pass


func brackets_escaped_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("array[0]")
	assert(bbcode == "array[lb]0[rb]")
	assert("[lb[rb]" not in bbcode)
	pass


func inline_code_protects_markdown_test() -> void:
	var link_in_code := MarkdownParser.inline_to_bbcode("`[text](url)`")
	assert("[code]" in link_in_code)
	assert("[url " not in link_in_code)
	assert("[lb]text[rb](url)" in link_in_code)

	var bold_in_code := MarkdownParser.inline_to_bbcode("`**x**`")
	assert("[code]" in bold_in_code)
	assert("[b]" not in bold_in_code)
	assert("**x**" in bold_in_code)
	var nested := MarkdownParser.inline_to_bbcode("`` `code()` ``")
	assert("[code]`code()`[/code]" in nested and nested.count("[code]") == 1)
	pass


func dunder_not_bold_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("call __init__ now")
	assert("__init__" in bbcode)
	assert("[b]" not in bbcode)
	assert("[i]" not in bbcode)
	var emphasis := MarkdownParser.inline_to_bbcode("__strong__ and __中文__")
	assert(MarkdownParser.strip_layout_spacing(emphasis) == "[b]strong[/b] and [b]中文[/b]")
	var python := "__name__ == '__main__', obj.__custom__, __custom__()"
	assert(MarkdownParser.inline_to_bbcode(python) == python)
	pass


func nested_emphasis_test() -> void:
	var bold_italic := MarkdownParser.inline_to_bbcode("**foo *bar* baz**")
	assert(bold_italic == "[b]foo [i]bar[/i] baz[/b]")
	var italic_bold := MarkdownParser.inline_to_bbcode("*foo **bar** baz*")
	assert(italic_bold == "[i]foo [b]bar[/b] baz[/i]")
	pass


func link_title_stripped_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("[hi](https://a.com \"t\")")
	assert("[url href=\"https://a.com\" tooltip=\"https://a.com\" underline=hover]" in bbcode)
	assert("[url]hi[/url]" not in bbcode)
	assert("hi" in bbcode)
	assert("\"t\"" not in bbcode)
	pass


func url_with_parens_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("[w](https://en.wikipedia.org/wiki/Foo_(bar))")
	assert("Foo_(bar)" in bbcode)
	assert("[url href=\"https://en.wikipedia.org/wiki/Foo_(bar)\" tooltip=\"https://en.wikipedia.org/wiki/Foo_(bar)\" underline=hover]" in bbcode)
	pass


func link_label_blue_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("[hi](https://a.com)")
	# A site uses a text arrow in link blue. Only a file link draws a FileIcon.
	assert("[color=%s]↗ [/color]" % MarkdownParser.to_bbcode_color(Colors.info) in bbcode)
	assert("↗" not in MarkdownParser.inline_to_bbcode("visit [hi](https://a.com) now"))
	assert("[img=" not in bbcode)
	assert("[color=%s]" % MarkdownParser.to_bbcode_color(Colors.info) in bbcode)
	var bold_label := MarkdownParser.inline_to_bbcode("[**hi**](https://a.com)")
	assert("[b]hi[/b]" in bold_label)
	assert("[/color][/url]" in bold_label)
	pass


## A label shorter than its destination (`audio-denoise`) still says where the click goes: the rendered
## `[url]` carries the destination as its tooltip and the engine answers the hover from it. The quoted
## options also keep a destination holding `[` / `]` intact, which BBCode escaping used to mangle.
func link_hover_tooltip_test() -> void:
	var markdown_label := MarkdownHelper.create_rich_text_label(
			Color.WHITE,
			"see [audio-denoise](<C:/skills/audio/SKILL.md>) and [draft](<C:/a/[1].md>) now",
			true
	)
	gdf.gdf_node.add_child(markdown_label)
	markdown_label.size = Vector2(900, 60)
	await markdown_label.get_tree().process_frame
	await markdown_label.get_tree().process_frame
	assert("audio-denoise" in markdown_label.get_parsed_text())
	assert(collect_link_tooltips(markdown_label) == ["C:/skills/audio/SKILL.md", "C:/a/[1].md"])
	markdown_label.free()
	pass


## Distinct link tooltips over a laid-out label, in reading order. RichTextLabel exposes no link
## rectangle, so a test reaches a hover by asking the label about positions across its text.
static func collect_link_tooltips(markdown_label: MarkdownRichTextLabel) -> Array[String]:
	var tooltips: Array[String] = []
	for y in range(0, int(markdown_label.size.y), 4):
		for x in range(0, int(markdown_label.size.x), 4):
			var tooltip: String = markdown_label.get_tooltip(Vector2(x, y))
			if StringUtils.is_not_blank(tooltip) and not tooltips.has(tooltip):
				tooltips.append(tooltip)
	return tooltips


func crlf_normalized_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("# Title\r\n\r\n**bold**").bbcode
	assert(bbcode == MarkdownParser.to_bbcode("# Title\n\n**bold**").bbcode)
	assert("[b]bold[/b]" in bbcode)
	assert("\r" not in bbcode)
	pass


func tilde_fence_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("~~~\ncode\n~~~").bbcode
	assert("[code]" in bbcode)
	assert("code" in bbcode)
	pass


func block_marker_boundaries_test() -> void:
	# Only a matching, sufficiently long fence with no trailing text closes the block.
	var body := "~~~\n````\n~~~~ extra\n    ~~~~"
	var result := MarkdownParser.to_bbcode("   ~~~~text info\r\n" + body + "\n  ~~~~~ \t\n# After")
	assert(result.code_blocks == [body])
	assert("[b]After[/b]" in result.bbcode)
	assert(MarkdownParser.to_bbcode("    ~~~\nplain").code_blocks.is_empty())
	assert(MarkdownParser.to_bbcode("   > quote").bbcode == MarkdownParser.to_bbcode("> quote").bbcode)
	assert(MarkdownParser.to_bbcode("    > quote").backgrounds.is_empty())
	pass


func heading_trailing_hashes_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("# Title ##").bbcode
	assert(bbcode == MarkdownParser.to_bbcode("# Title").bbcode)
	pass


func indented_heading_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("  # Title").bbcode
	assert(bbcode == MarkdownParser.to_bbcode("# Title").bbcode)
	pass


func ordered_paren_list_test() -> void:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "1) first", true)
	assert(label.get_parsed_text() == "1. first")
	label.free()
	pass


func literal_bbcode_tag_escaped_test() -> void:
	assert(MarkdownParser.inline_to_bbcode("press [b] to bold") == "press [lb]b[rb] to bold")
	assert(MarkdownParser.inline_to_bbcode("the [/code] tag") == "the [lb]/code[rb] tag")
	assert(MarkdownParser.inline_to_bbcode("[lb]") == "[lb]lb[rb]")
	assert(
			MarkdownParser.inline_to_bbcode("[url=https://a.com]x[/url]")
			== "[lb]url=https://a.com[rb]x[lb]/url[rb]"
	)
	pass


func brackets_inside_emphasis_escaped_test() -> void:
	assert(MarkdownParser.inline_to_bbcode("**a[0]b**") == "[b]a[lb]0[rb]b[/b]")
	assert(MarkdownParser.inline_to_bbcode("**[b]**") == "[b][lb]b[rb][/b]")
	assert(MarkdownParser.inline_to_bbcode("*[i]*") == "[i][lb]i[rb][/i]")
	pass


func literal_tag_in_block_escaped_test() -> void:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "- use [i] for italic", true)
	assert(label.get_parsed_text() == "• use [i] for italic")
	label.free()
	assert("[lb]center[rb]" in MarkdownParser.to_bbcode("# [center] title").bbcode)
	pass


func image_urls_test() -> void:
	var result := MarkdownParser.to_bbcode("before ![Landscape](https://example.com/image.png) after")
	assert(result.bbcode == "before [img]https://example.com/image.png[/img] after")
	assert(result.image_urls == ["https://example.com/image.png"])
	assert(result.images[0].alt_text == "Landscape")
	assert(MarkdownParser.to_bbcode("![Run `demo`](a.png)").images[0].alt_text == "Run demo")
	var mixed := MarkdownParser.to_bbcode("![A](a.png) ![Clip](demo.mp4) ![](<photos/b [1].jpg>) ![B](a.png)")
	assert(mixed.image_urls == ["a.png", "demo.mp4", "photos/b [1].jpg", "a.png"])
	assert(mixed.images[1].alt_text == "Clip" and mixed.images[2].alt_text == "" and mixed.images[3].alt_text == "B")
	assert(mixed.bbcode.count("[img]") == 4)
	var code_result := MarkdownParser.to_bbcode("```\n![not an image](https://example.com/code.png)\n```")
	assert(code_result.image_urls.is_empty())
	pass


func local_markdown_image_test() -> void:
	var markdown_label := MarkdownHelper.create_rich_text_label(
			Color.WHITE,
			"before ![Girl](res://.agents/skills/fixtures/image/girl.png) after",
			true
	)
	assert("before" in markdown_label.get_parsed_text())
	assert("after" in markdown_label.get_parsed_text())
	markdown_label.free()
	pass


func dropped_file_markdown_test() -> void:
	assert(MarkdownHelper.format_path_as_markdown(r"C:\My Files\notes.md") == "[notes.md](<C:/My Files/notes.md>)")
	assert(MarkdownHelper.format_path_as_markdown(r"C:\My Files\voice.WAV") == "[voice.WAV](<C:/My Files/voice.WAV>)")
	assert(MarkdownHelper.format_path_as_markdown(r"C:\My Files\photo.png") == "![photo.png](<C:/My Files/photo.png>)")
	assert(MarkdownHelper.format_path_as_markdown(r"C:\My Files\demo.MP4") == "[demo.MP4](<C:/My Files/demo.MP4>)")
	# A folder takes the same shape, with the trailing `/` on the label and on the destination that make
	# the row and the click read as a folder.
	assert(MarkdownHelper.format_path_as_markdown("C:/My Files/assets", MarkdownHelper.PathKind.DIRECTORY) == "[assets/](<C:/My Files/assets/>)")
	assert(MarkdownHelper.format_path_as_markdown("C:/My Files/assets/", MarkdownHelper.PathKind.DIRECTORY) == "[assets/](<C:/My Files/assets/>)")
	assert(MarkdownHelper.format_path_as_markdown("C:/My Files/[draft]", MarkdownHelper.PathKind.DIRECTORY) == "[(draft)/](<C:/My Files/[draft]/>)")
	pass


## Drops and clipboard file lists hand over OS paths without their kind, so the one entry point reads it
## from the path and the disk: a real folder takes the folder link (trailing separator or not), a real file
## the file link. A caller that already knows the kind passes it and no disk read happens.
func path_markdown_kind_test() -> void:
	var folder_path := ProjectSettings.globalize_path("res://agent/markdown").replace("\\", "/")
	var file_path := ProjectSettings.globalize_path("res://agent/markdown/MarkdownHelper.gd").replace("\\", "/")
	assert(MarkdownHelper.format_path_as_markdown(folder_path) == "[markdown/](<" + folder_path + "/>)")
	assert(MarkdownHelper.format_path_as_markdown(folder_path + "/") == "[markdown/](<" + folder_path + "/>)")
	assert(MarkdownHelper.format_path_as_markdown(file_path) == "[MarkdownHelper.gd](<" + file_path + ">)")
	# The kind the caller passes wins over the disk, which is how the `@` rows stay stat-free.
	assert(MarkdownHelper.format_path_as_markdown(file_path, MarkdownHelper.PathKind.DIRECTORY)
		== "[MarkdownHelper.gd/](<" + file_path + "/>)")
	assert(MarkdownHelper.format_path_as_markdown("C:/no/such/folder", MarkdownHelper.PathKind.DIRECTORY)
		== "[folder/](<C:/no/such/folder/>)")
	pass


## Replies link workspace files without a prefix (`agent/views/input/AgentChatInput.gd#L671`).
## Such a destination is a local path, not a domain, so it must resolve against the workspace
## root instead of falling into the `https://` guess that opened the browser.
func local_link_resolution_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	assert(Workspace.set_workspace_dir(FileUtils.get_project_root_path()))
	var relative := "agent/views/input/AgentChatInput.gd"
	var expected := Workspace.resolve_workspace_path(relative)
	assert(relative in MarkdownParser.inline_to_bbcode("[AgentChatInput.gd:671](" + relative + "#L671)"))
	assert(MarkdownHelper.resolve_local_link(relative) == expected)
	assert(MarkdownHelper.resolve_local_link(relative + "#L671") == expected)
	assert(MarkdownHelper.resolve_local_link(expected) == expected)
	assert(MarkdownHelper.resolve_local_link("file:///" + expected.trim_prefix("/")) == expected)
	assert(MarkdownHelper.resolve_local_link("missing/folder/nothing.gd#L3") == StringUtils.EMPTY)
	assert(MarkdownHelper.resolve_local_link("https://example.com/" + relative) == StringUtils.EMPTY)
	assert(Workspace.set_workspace_dir(previous_workspace))
	pass


## A document in a subfolder links its siblings by bare name (`[focus.md](focus.md)`), and that name
## sits nowhere near the workspace root — the click used to fall into the `https://` guess and open the
## browser. The search places it, and same-named files are told apart by their content.
func workspace_link_search_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	assert(Workspace.set_workspace_dir(FileUtils.get_project_root_path()))
	var reply_markdown := MarkdownHelper.create_rich_text_label(Color.WHITE, "SkillSummary.gd 定义了一行索引", true)
	# Bare name, only present in a subfolder, found by searching the whole workspace.
	var summary_path := Workspace.resolve_workspace_path("agent/manager/skill/SkillSummary.gd")
	assert(await MarkdownHelper.async_search_link_file("SkillSummary.gd", reply_markdown) == summary_path)
	assert(await MarkdownHelper.async_search_link_file("SkillSummary.gd#intro", reply_markdown) == summary_path)
	# Several README.md files exist; the body decides which one the link means.
	var workflow_path := Workspace.resolve_workspace_path("agent/app/workflow/README.md")
	var workflow_markdown := MarkdownHelper.create_rich_text_label(Color.WHITE, FileUtils.read_file_to_string(workflow_path), true)
	assert(await MarkdownHelper.async_search_link_file("README.md", workflow_markdown) == workflow_path)
	var root_path := Workspace.resolve_workspace_path("README.md")
	var root_markdown := MarkdownHelper.create_rich_text_label(Color.WHITE, FileUtils.read_file_to_string(root_path), true)
	assert(await MarkdownHelper.async_search_link_file("README.md", root_markdown) == root_path)
	# A destination that spells a path is searched by that tail too, because a link inside a document is
	# relative to the document: `markdown/MarkdownHelper.gd` from inside `agent/` is resolved by the search
	# when the workspace root has no such folder. An absolute destination is taken as it is.
	assert(await MarkdownHelper.async_search_link_file("markdown/MarkdownHelper.gd", reply_markdown) == Workspace.resolve_workspace_path("agent/markdown/MarkdownHelper.gd"))
	assert(await MarkdownHelper.async_search_link_file("agent/views/input/AgentChatInput.gd#L671", reply_markdown) == Workspace.resolve_workspace_path("agent/views/input/AgentChatInput.gd"))
	assert(await MarkdownHelper.async_search_link_file("C:/no/such/folder/README.md", reply_markdown) == "C:/no/such/folder/README.md")
	# Only a real file name is searched; a site path, an in-page anchor, and an unknown file keep falling
	# through to the click handler's browser guess.
	assert(await MarkdownHelper.async_search_link_file("example.com/page", reply_markdown) == StringUtils.EMPTY)
	assert(await MarkdownHelper.async_search_link_file("#L671", reply_markdown) == StringUtils.EMPTY)
	assert(await MarkdownHelper.async_search_link_file("nothing-here.md", reply_markdown) == StringUtils.EMPTY)
	reply_markdown.free()
	workflow_markdown.free()
	root_markdown.free()
	assert(Workspace.set_workspace_dir(previous_workspace))
	pass


## Nested documents link with `./` and `../`. Those destinations are files beside the document, and a
## miss used to become `https://../…` and open the browser.
func document_relative_link_search_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	assert(Workspace.set_workspace_dir(FileUtils.get_project_root_path()))
	var readme_path := Workspace.resolve_workspace_path("agent/test/visual/ink_landscape/README.md")
	var preview_path := Workspace.resolve_workspace_path("agent/test/visual/VisualEffectPreview.tscn")
	var landscape_path := Workspace.resolve_workspace_path("agent/views/visuals/ink_landscape/InkLandscape.gd")
	var body := MarkdownHelper.create_rich_text_label(Color.WHITE, FileUtils.read_file_to_string(readme_path), true)
	body.document_path = readme_path
	assert(await MarkdownHelper.async_search_link_file("../VisualEffectPreview.tscn#top", body) == preview_path)
	assert(await MarkdownHelper.async_search_link_file("../../../views/visuals/ink_landscape/InkLandscape.gd", body) == landscape_path)
	assert(await MarkdownHelper.async_search_link_file("./README.md", body) == readme_path)
	assert(await MarkdownHelper.async_search_link_file("../missing.tscn", body) == StringUtils.EMPTY)
	body.free()
	assert(Workspace.set_workspace_dir(previous_workspace))
	pass


func local_file_link_prefix_test() -> void:
	var folder_path := ProjectSettings.globalize_path("res://agent/markdown").replace("\\", "/")
	var file_bbcode := MarkdownParser.inline_to_bbcode(MarkdownHelper.format_path_as_markdown(r"C:\My Files\notes.bin"))
	var audio_bbcode := MarkdownParser.inline_to_bbcode(MarkdownHelper.format_path_as_markdown(r"C:\My Files\voice.WAV"))
	var folder_bbcode := MarkdownParser.inline_to_bbcode(MarkdownHelper.format_path_as_markdown(folder_path))
	var config_bbcode := MarkdownParser.inline_to_bbcode("[settings.json](<C:/My Files/settings.json>)")
	var document_bbcode := MarkdownParser.inline_to_bbcode("[README.md](<C:/My Files/README.md>)")
	var website_bbcode := MarkdownParser.inline_to_bbcode("[website](https://example.com/file.txt)")
	var email_bbcode := MarkdownParser.inline_to_bbcode("[email](mailto:user@example.com)")
	var inline_link := MarkdownParser.inline_to_bbcode("打开 [文件](res://agent/markdown/MarkdownParser.gd) 或 [目录](res://agent/markdown/)。")
	assert("[img=" not in inline_link and "📁" not in inline_link and inline_link.count("[url ") == 2)
	var image_bbcode := MarkdownParser.inline_to_bbcode("[sprite.png](<C:/assets/sprite.png>)")
	var video_bbcode := MarkdownParser.inline_to_bbcode("[clip.mp4](<C:/clips/clip.mp4>)")
	# A file link draws the same [FileIcon] glyph as the editor row: known type, own fill, body size.
	assert(Icons.icon("image") in image_bbcode and "sprite.png" in image_bbcode)
	assert(video_bbcode == "[img]C:/clips/clip.mp4[/img]")
	assert(Icons.icon("audio") in audio_bbcode and "voice.WAV" in audio_bbcode)
	assert(Icons.icon("json") in config_bbcode and "settings.json" in config_bbcode)
	assert(Icons.icon("markdown") in document_bbcode and "README.md" in document_bbcode)
	assert(("[img=%dx%d]" % [Typography.body_large, Typography.body_large]) in audio_bbcode)
	assert(("[color=%s]" % MarkdownParser.to_bbcode_color(FileColors.audio_color)) not in audio_bbcode)
	# `.bin` has no glyph in the set, so it keeps the generic file emoji in its category color.
	assert("[color=%s]📄 [/color]" % MarkdownParser.to_bbcode_color(FileColors.generic_color) in file_bbcode)
	# Folder, web, and mailto use text markers in their category color.
	assert("[color=%s]📁 [/color]" % MarkdownParser.to_bbcode_color(FileColors.folder_color) in folder_bbcode)
	assert("[color=%s]↗ [/color]" % MarkdownParser.to_bbcode_color(Colors.info) in website_bbcode)
	assert("[color=%s]✉ [/color]" % MarkdownParser.to_bbcode_color(Colors.info) in email_bbcode)
	pass


## The icon set covers the common extensions only, so a file it does not know keeps the emoji marker its
## [FileColors] category implies instead of a blank-page glyph. [method FileIcon.icon_stem] is the answer
## that decides between the two.
func unknown_file_emoji_fallback_test() -> void:
	assert(FileIcon.icon_stem("C:/game/main.gd") == "godot")
	assert(FileIcon.icon_stem("Dockerfile") == "docker")
	assert(FileIcon.icon_stem("C:/tmp/notes.bin") == FileIcon.GENERIC_STEM)
	assert(FileIcon.icon_path("C:/tmp/notes.bin") == Icons.icon(FileIcon.GENERIC_STEM))
	var document_bbcode := MarkdownParser.inline_to_bbcode("[spec.docx](<C:/docs/spec.docx>)")
	var config_bbcode := MarkdownParser.inline_to_bbcode("[app.config](<C:/cfg/app.config>)")
	assert("[color=%s]📝 [/color]" % MarkdownParser.to_bbcode_color(FileColors.text_color) in document_bbcode)
	assert("[color=%s]⚙ [/color]" % MarkdownParser.to_bbcode_color(FileColors.config_color) in config_bbcode)
	assert("[img=" not in document_bbcode and "[img=" not in config_bbcode)
	# A known extension still takes the icon even though [FileColors] has a category color for it.
	var script_bbcode := MarkdownParser.inline_to_bbcode("[main.gd](<C:/game/main.gd>)")
	assert(Icons.icon("godot") in script_bbcode and "[img=" in script_bbcode)
	assert("📝 " not in script_bbcode)
	pass


func markdown_video_preview_test() -> void:
	assert(VideoHelper.is_video_path("C:/clips/demo.mp4"))
	assert(VideoHelper.is_video_path("C:/clips/demo.WEBM"))
	assert(VideoHelper.is_video_path("https://example.com/demo.mp4?token=1"))
	assert(not VideoHelper.is_video_path("C:/clips/demo.png"))
	var video_bbcode := MarkdownParser.inline_to_bbcode("![GAI_零点二_电子05_4K.mp4](<D:/B站视频/10.GAI零点二/GAI_零点二_电子05_4K.mp4>)")
	assert(video_bbcode == "[img]D:/B站视频/10.GAI零点二/GAI_零点二_电子05_4K.mp4[/img]")
	for url: String in ["demo.ogv", "demo.webm", "https://example.org/demo.mp4", "custom://demo.mp4"]:
		var result := MarkdownParser.to_bbcode("![clip](%s)" % url)
		assert(result.image_urls.is_empty() and "[url " in result.bbcode)
	var linked := MarkdownParser.to_bbcode("[![still](still.png)](https://example.com)")
	assert(linked.image_urls == ["still.png"] and "[url " in linked.bbcode)
	var mixed := MarkdownParser.to_bbcode("before [clip](demo.mp4) middle ![still](still.png) after")
	assert(mixed.image_urls == ["demo.mp4", "still.png"])
	assert(mixed.bbcode == "before [img]demo.mp4[/img] middle [img]still.png[/img] after")
	pass


## Cover placement belongs to the inline image sequence shared with pictures.
func inline_video_cover_test() -> void:
	var clip := "res://test/cpp/silent.mp4"
	var text := "[clip](%s) ![again](%s) ![icon](%s)" % [clip, clip, Icons.MDI_PLAY_ARROW]
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, text, true)
	label.size = Vector2(480, 320)
	gdf.gdf_node.add_child(label)
	assert(label.images.size() == 3)
	assert(label.images[0].url == clip and label.images[1].url == clip and label.images[2].url == Icons.MDI_PLAY_ARROW)
	assert(label.image_textures.size() == 2)
	for frame in 300:
		await label.get_tree().process_frame
		if label.image_textures[clip] != null:
			break
	var cover := label.image_textures[clip]
	assert(cover != null and cover.get_size() == Vector2(96, 64))
	assert(label.image_width(1, 48) == 48)
	MarkdownHelper.update_rich_text_label_text(label, text, false)
	assert(label.images.is_empty() and label.image_textures.is_empty())
	MarkdownHelper.update_rich_text_label_text(label, text, true)
	MarkdownHelper.update_rich_text_label_text(label, "[remote](https://example.org/video.mp4) `[code](video.mp4)`", true)
	await ExecutorHelper.async_execute(func() -> bool: return true)
	await label.get_tree().process_frame
	assert(label.images.is_empty() and label.image_textures.is_empty())
	label.free()
	pass


func media_loading_state_test() -> void:
	var markdown_label := MarkdownRichTextLabel.new()
	var image_url := "https://example.com/image.png"
	assert(MarkdownRender.media_loading_meta_key(image_url) != MarkdownRender.media_loading_meta_key("https://example.com/other.png"))
	assert(not markdown_label.has_meta(MarkdownRender.media_loading_meta_key(image_url)))
	MarkdownRender.set_media_loading(markdown_label, image_url, true)
	assert(markdown_label.has_meta(MarkdownRender.media_loading_meta_key(image_url)))
	MarkdownRender.set_media_loading(markdown_label, image_url, false)
	assert(not markdown_label.has_meta(MarkdownRender.media_loading_meta_key(image_url)))
	markdown_label.free()
	pass


func markdown_image_max_width_test() -> void:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "", true)
	var placeholder := IconStyle.tinted(Icons.MDI_BROKEN_IMAGE, Colors.secondary_text)
	MarkdownRender.append_markdown_image(label, MarkdownParseResult.InlineImage.new("photo", ""))
	gdf.gdf_node.add_child(label)
	for source_width: int in [1200, 200]:
		var texture := ImageTexture.create_from_image(Image.create_empty(source_width, source_width / 2, false, Image.FORMAT_RGBA8))
		MarkdownRender.update_label_image(label, "photo", texture)
		for width: int in [720, 280, 960]:
			label.size.x = width
			await label.get_tree().process_frame
			await label.get_tree().process_frame
			var expected := mini(width, mini(source_width, ControlSize.image_xl))
			assert(label.get_content_width() == expected)
			assert(label.get_content_height() == expected / 2 + label.get_theme_constant("line_separation"))
	MarkdownHelper.update_rich_text_label_text(label, "new body", false)
	MarkdownRender.update_label_image(label, "photo", placeholder)
	assert(label.get_parsed_text() == "new body" and label.image_textures.is_empty())
	label.free()
	pass


## Simulate a loaded picture between an alert and a streaming code block.
## UI glyphs must never consume an image index or start a file request.
func streaming_media_test() -> void:
	var url := "res://.agents/skills/fixtures/image/tank1.jpg"
	var source := "> [!TIP]\n> Screenshot\n![image](%s)\n~~~gdscript\nprint" % url
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	label.size.x = 420
	gdf.gdf_node.add_child(label)
	var texture := ImageTexture.create_from_image(Image.create_empty(240, 120, false, Image.FORMAT_RGBA8))
	MarkdownRender.update_label_image(label, url, texture)
	MarkdownHelper.update_rich_text_label_text(label, source + "(42)\n~~~", true)
	assert(label.images.size() == 1 and label.image_textures[url] == texture)
	assert(label.image_width(0, 420) == 240 and label.code_blocks == ["print(42)"])
	assert(label.backgrounds.keys() == [0, 2, 3])
	MarkdownRender.update_label_image(label, url, null)
	assert(label.image_textures[url] == IconStyle.tinted(Icons.MDI_BROKEN_IMAGE, Colors.warning, ControlSize.icon_lg))
	MarkdownHelper.update_rich_text_label_text(label, "new text", true)
	assert(label.images.is_empty() and label.image_textures.is_empty() and not label.background_layer.visible)
	label.free()
	pass


## A late image above the viewport must preserve even a partially visible line.
func preview_image_scroll_test() -> void:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "", true)
	label.fit_content = false
	label.scroll_active = true
	label.size = Vector2(500, 240)
	gdf.gdf_node.add_child(label)
	MarkdownRender.append_markdown_image(label, MarkdownParseResult.InlineImage.new("photo", ""))
	label.append_text("\n" + "paragraph\n".repeat(40))
	await label.get_tree().process_frame
	label.scroll_to_paragraph(12)
	var bar := label.get_v_scroll_bar()
	bar.value += 4
	var before := bar.value
	var texture := ImageTexture.create_from_image(Image.create_empty(400, 200, false, Image.FORMAT_RGBA8))
	MarkdownRender.update_label_image(label, "photo", texture)
	await label.get_tree().process_frame
	assert(bar.value > before and bar.value == label.get_paragraph_offset(12) + 4)
	label.size.x = 280
	await label.get_tree().process_frame
	await label.get_tree().process_frame
	assert(bar.value == label.get_paragraph_offset(12) + 4)
	label.free()
	pass


func repeated_image_url_test() -> void:
	var photo := "![Tank](res://.agents/skills/fixtures/image/tank1.jpg)"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, photo + photo, true)
	label.size.x = 3 * ControlSize.image_xl
	gdf.gdf_node.add_child(label)
	for frame in 120:
		await label.get_tree().process_frame
		if label.get_content_width() == 2 * ControlSize.image_xl:
			break
	assert(label.get_content_width() == 2 * ControlSize.image_xl)
	label.free()
	pass


## One texture can be full-width in the body and narrower in a list, quote, and table.
## Resizing must not apply the final occurrence's width to the other three.
func nested_image_widths_test() -> void:
	var url := "res://.agents/skills/fixtures/image/tank1.jpg"
	var photo := "![Tank](%s)" % url
	var source := photo + "\n- " + photo + "\n> " + photo + "\n| A | B |\n|---|---|\n| A | " + photo + " |"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, source, true)
	label.size.x = 370
	gdf.gdf_node.add_child(label)
	for frame in 120:
		await label.get_tree().process_frame
		if label.image_textures.get(url) != null:
			break
	assert(label.images.size() == 4 and label.image_textures.size() == 1)
	for width: int in [370, 300, 440]:
		label.size.x = width
		for frame in 3:
			await label.get_tree().process_frame
		assert(label.get_content_width() <= width)
		assert(label.get_line_height(0) == width + label.get_theme_constant("line_separation"))
		assert(label.get_line_height(1) == label.get_line_height(0) - Margin.ma_7)
		assert(label.get_line_height(2) < label.get_line_height(0))
		assert(label.get_line_height(3) < label.get_line_height(2))
		assert(label.get_tooltip(Vector2(width - 2, width * 0.5)).begins_with("Tank\n"))
	label.free()
	pass


func spaced_markers_stay_plain_test() -> void:
	var stars := MarkdownParser.inline_to_bbcode("3 * 4 * 5")
	assert("[i]" not in stars)
	assert(stars == "3 * 4 * 5")
	var unders := MarkdownParser.inline_to_bbcode("a _ b _ c")
	assert("[i]" not in unders)
	assert(unders == "a _ b _ c")
	pass


func gfm_table_test() -> void:
	var md := "| 时段 | 天气 | 气温 |\n|---|---|---|\n| 12–13时 | 多云 | ~30℃ |\n| 14–16时 | 阴 | 29~30℃ |"
	var bbcode := MarkdownParser.to_bbcode(md).bbcode
	assert("[table=3]" in bbcode)
	assert("[/table]" in bbcode)
	assert("border=" not in bbcode)
	assert(bbcode.count("padding=0,%d,0,0][/cell]" % ControlSize.border_xs) == 9)
	assert("[b]时段[/b]" in bbcode)
	assert("[b]天气[/b]" in bbcode)
	assert("12–13时" in bbcode)
	assert("29~30℃" in bbcode)
	assert("| 时段 |" not in bbcode)
	pass


func table_inline_in_cell_test() -> void:
	var md := "| name | val |\n|---|---|\n| **x** | *y* |"
	var bbcode := MarkdownParser.to_bbcode(md).bbcode
	assert("[b]name[/b]" in bbcode)
	assert("[b]x[/b]" in bbcode)
	assert("[i]y[/i]" in bbcode)
	pass


func table_column_alignment_test() -> void:
	var table := "| A | B | C |\n| :--- | :---: | ---: |\n| left | middle | right |"
	var bbcode := MarkdownParser.to_bbcode(table).bbcode
	assert(bbcode.count("[center]") == 2 and bbcode.count("[right]") == 2)
	var font := "[font_size=%d]" % ((Typography.body_medium + Typography.body_large) / 2)
	assert("[center]" + font + "[b]B[/b]" in bbcode and "[center]" + font + "middle" in bbcode)
	assert("[right]" + font + "[b]C[/b]" in bbcode and "[right]" + font + "right" in bbcode)
	pass


## The table and its padded cells must fit at both split-pane and full document widths.
## Check real glyph positions. Godot ignores a paragraph alignment tag nested
## inside a font tag, even though both versions have the same tags in the BBCode.
func table_rendered_alignment_test() -> void:
	var table := "| A | A | A |\n| :--- | :---: | ---: |\n| [A](left) | [A](center) | [A](right) |"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, table, true)
	gdf.gdf_node.add_child(label)
	for width: int in [600, 390]:
		label.size = Vector2(width, 140)
		await label.get_tree().process_frame
		var y := label.get_content_height() * 0.7
		assert(label.get_tooltip(Vector2(Margin.ma_3, y)) == "left")
		assert(label.get_tooltip(Vector2(width / 2, y)) == "center")
		assert(label.get_tooltip(Vector2(width - Margin.ma_4, y)) == "right")
	label.free()
	var short := MarkdownParser.inline_to_bbcode("[x](a)")
	var long := MarkdownParser.inline_to_bbcode("[x](%s)" % "long/path/".repeat(20))
	var font_size := Typography.body_medium
	assert(MarkdownParser.table_cell_width(short, font_size, false) == MarkdownParser.table_cell_width(long, font_size, false))
	pass


func table_fits_label_width_test() -> void:
	var cell := "两个入口：async_fetch(url, screenshot_path) / async_search(query, count, screenshot_path)；10s 超时；浏览器 UA"
	var md := StringUtils.format(
			"| 文件 | 职责 | 约 | 行 |\n|---|---|---|---|\n| agent/server/WebFallback.gd | {} | +140 | 320 |\n| agent/tools/WebFetchTool.gd | {} | +2 | 90 |",
			cell,
			cell
	)
	for width: int in [400, 900]:
		var markdown_label := MarkdownHelper.create_rich_text_label(Color.WHITE, md, true)
		gdf.gdf_node.add_child(markdown_label)
		markdown_label.size = Vector2(width, 400)
		await markdown_label.get_tree().process_frame
		await markdown_label.get_tree().process_frame
		assert(markdown_label.get_content_width() <= width)
		markdown_label.free()
	pass


func pipe_without_separator_stays_plain_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("a | b\nc | d").bbcode
	assert("[table=" not in bbcode)
	assert("a | b" in bbcode)
	pass
