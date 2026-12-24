
func heading_and_inline_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("# Title\n\n**bold** and *italic*").bbcode
	assert("# Title" not in bbcode)
	assert("[b]bold[/b]" in bbcode)
	assert("[i]italic[/i]" in bbcode)
	assert("[font_size=%d]" % Typography.headline_large in bbcode)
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
	var step := Fonts.regular().get_height(Typography.body_large) + Margin.ma_1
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


func blockquote_multiline_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("> line one\n> line two").bbcode
	assert("[table=2]" in bbcode)
	assert(bbcode.count("bg=" + MarkdownParser.to_bbcode_color(Colors.outline)) == 1)
	assert(bbcode.count("[/cell]") == 2)
	assert("[color=" + MarkdownParser.to_bbcode_color(Colors.secondary_text) + "]" in bbcode)
	assert(bbcode.ends_with("[/table]"))
	assert("[bgcolor=" not in bbcode)
	assert("line one\nline two" in bbcode)
	pass


func blockquote_single_line_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("> 快乐韭菜网使用的 chatgpt 3.5 模型").bbcode
	assert("[table=2]" in bbcode)
	assert("bg=" + MarkdownParser.to_bbcode_color(Colors.outline) in bbcode)
	assert("快乐韭菜网" in bbcode)
	pass


func github_admonition_test() -> void:
	var cases := {
		"NOTE": [Colors.info, Colors.info_surface],
		"WARNING": [Colors.warning, Colors.warning_surface],
		"TIP": [Colors.success, Colors.success_surface],
		"IMPORTANT": [Colors.purple, Colors.purple_surface],
		"CAUTION": [Colors.error, Colors.error_surface],
	}
	for kind: String in cases:
		var bbcode := MarkdownParser.to_bbcode("> [!%s]\n> **body**" % kind).bbcode
		var expectation: Array = cases[kind]
		assert(kind.capitalize() in bbcode)
		assert("[b]body[/b]" in bbcode)
		assert("bg=" + MarkdownParser.to_bbcode_color(expectation[0]) in bbcode)
		assert("bg=" + MarkdownParser.to_bbcode_color(expectation[1]) in bbcode)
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
	assert("[b]gdscript[/b]" in result.bbcode and "[b]Code[/b]" in result.bbcode)
	var links := MarkdownParser.to_bbcode("[link](copy-code://0) ![image](copy-code://1)")
	assert("copy-code://" not in links.bbcode and links.images.is_empty())
	pass


func code_fence_stream_update_test() -> void:
	var label := MarkdownRichTextLabel.new()
	MarkdownHelper.update_rich_text_label_text(label, "~~~\npart", true)
	assert(label.code_blocks == ["part"])
	MarkdownHelper.update_rich_text_label_text(label, "~~~\npartial\n~~~", true)
	assert(label.code_blocks == ["partial"])
	var visible_text := label.get_parsed_text()
	assert("partial" in visible_text and "⧉" in visible_text)
	assert("⧉[/color][/url]" in label.text)
	assert(I18n.t("common.copy_code") not in visible_text)
	assert('tooltip="' + I18n.t("common.copy_code") + '"' in label.text)
	MarkdownHelper.update_rich_text_label_text(label, "plain", false)
	assert(label.code_blocks.is_empty())
	MarkdownHelper.update_rich_text_label_text(label, "![icon](" + Icons.MDI_BROKEN_IMAGE + ")\n~~~\nnext\n~~~", true)
	assert(label.bbcode_enabled and label.code_blocks == ["next"])
	assert("next" in label.get_parsed_text() and "plain" not in label.get_parsed_text())
	label.free()
	pass


func code_fence_blank_lines_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("```\nline1\n\nline2\n```").bbcode
	assert("[table=1]" in bbcode)
	assert("[/table]" in bbcode)
	assert("[cell shrink=false expand=1 bg=" in bbcode)
	assert("bg=" in bbcode)
	assert("[code]" in bbcode)
	assert("line1" in bbcode and "line2" in bbcode)
	pass


func highlighted_fence_keeps_source_test() -> void:
	var code := "func greet() -> void:\n\tprint(\"[b]原样[/b] **word** {}\")\n\n\tpass  "
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "```gdscript\n" + code + "\n```", true)
	assert(label.code_blocks == [code])
	assert(label.get_parsed_text().ends_with("\n" + code.replace("\t", "    ")))
	var body := StringUtils.substring_after(label.text, "[code]")
	assert("[color=" in body and "[lb]b[rb]" in body)
	assert("[b]原样" not in body)
	for language: String in ["python", "javascript", "json"]:
		var highlighted := MarkdownParser.format_fenced_code("\"key\": 123", language)
		assert("[color=" in highlighted)
	assert(MarkdownParser.format_fenced_code("plain [x]", "text") == "[code]plain [lb]x[rb][/code]")
	label.free()
	pass


func fenced_language_aliases_test() -> void:
	for language: String in CommonHighlighter.LANGUAGE_ALIASES:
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


## The fence fill follows the shared surface role instead of a hex the caller passes in.
func code_block_bg_themed_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("```\nx\n```").bbcode
	assert("bg=" + MarkdownParser.to_bbcode_color(Colors.surface_container_high) in bbcode)
	assert("bg=" + MarkdownParser.to_bbcode_color(Colors.surface_container) in bbcode)
	pass


func code_fence_full_width_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("```\nx\n```").bbcode
	assert(bbcode.begins_with("[table=1][cell shrink=false expand=1 bg="))
	assert(bbcode.ends_with("[/cell][/table]"))
	pass


func inline_code_tinted_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("`x`")
	assert(bbcode.begins_with(MarkdownParser.INLINE_CODE_MARGIN))
	assert(bbcode.ends_with(MarkdownParser.INLINE_CODE_MARGIN))
	assert("[bgcolor=" + MarkdownParser.to_bbcode_color(Colors.surface_container) + "]" in bbcode)
	assert("[color=" + MarkdownParser.to_bbcode_color(Colors.teal) + "]" in bbcode)
	assert("[code]x[/code]" in bbcode)
	assert("[table=" not in bbcode)
	pass


## The engine's default 3px highlight padding paints the chip over the line above and
## below it, so the box is pinned to the glyphs instead.
func inline_code_box_padding_test() -> void:
	var markdown_label := MarkdownHelper.create_rich_text_label(Color.WHITE, "`x`", true)
	assert(markdown_label.get_theme_constant("text_highlight_v_padding") == -ControlSize.border_xs)
	assert(markdown_label.get_theme_constant("line_separation") == Margin.ma_1)
	assert(markdown_label.get_theme_font("italics_font") != markdown_label.get_theme_font("normal_font"))
	assert(markdown_label.get_theme_font("bold_italics_font") != markdown_label.get_theme_font("bold_font"))
	assert(markdown_label.get_theme_constant("text_highlight_h_padding") == ControlSize.border_md)
	assert(markdown_label.get_theme_constant("table_h_separation") == MarkdownHelper.TABLE_H_SEPARATION)
	assert(markdown_label.get_theme_font_size("normal_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("bold_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("italics_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("bold_italics_font_size") == Typography.body_large)
	assert(markdown_label.get_theme_font_size("mono_font_size") == Typography.body_large)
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
	assert(bbcode == "[u]图生图[/u], plain")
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
	pass


func nested_emphasis_test() -> void:
	var bold_italic := MarkdownParser.inline_to_bbcode("**foo *bar* baz**")
	assert(bold_italic == "[b]foo [i]bar[/i] baz[/b]")
	var italic_bold := MarkdownParser.inline_to_bbcode("*foo **bar** baz*")
	assert(italic_bold == "[i]foo [b]bar[/b] baz[/i]")
	pass


func link_title_stripped_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("[hi](https://a.com \"t\")")
	assert("[url href=\"https://a.com\" tooltip=\"https://a.com\"]" in bbcode)
	assert("[url]hi[/url]" not in bbcode)
	assert("hi" in bbcode)
	assert("\"t\"" not in bbcode)
	pass


func url_with_parens_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("[w](https://en.wikipedia.org/wiki/Foo_(bar))")
	assert("Foo_(bar)" in bbcode)
	assert("[url href=\"https://en.wikipedia.org/wiki/Foo_(bar)\" tooltip=\"https://en.wikipedia.org/wiki/Foo_(bar)\"]" in bbcode)
	pass


func link_label_blue_test() -> void:
	var bbcode := MarkdownParser.inline_to_bbcode("[hi](https://a.com)")
	# A site uses a text arrow in link blue. Only a file link draws a FileIcon.
	assert("[color=%s]↗ [/color]" % MarkdownParser.to_bbcode_color(Colors.info) in bbcode)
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
	assert("[font_size=32]" in bbcode)
	assert("[b]bold[/b]" in bbcode)
	assert("\r" not in bbcode)
	pass


func tilde_fence_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("~~~\ncode\n~~~").bbcode
	assert("[code]" in bbcode)
	assert("code" in bbcode)
	pass


func heading_trailing_hashes_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("# Title ##").bbcode
	assert("[font_size=32]" in bbcode)
	assert("Title" in bbcode)
	assert("##" not in bbcode)
	pass


func indented_heading_test() -> void:
	var bbcode := MarkdownParser.to_bbcode("  # Title").bbcode
	assert("[font_size=32]" in bbcode)
	assert("Title" in bbcode)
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


func image_metadata_test() -> void:
	var result := MarkdownParser.to_bbcode("before ![Landscape](https://example.com/image.png) after")
	assert(result.bbcode == "before [img]https://example.com/image.png[/img] after")
	assert(result.images.size() == 1)
	assert(result.images[0].alt_text == "Landscape")
	assert(result.images[0].image_url == "https://example.com/image.png")
	var code_result := MarkdownParser.to_bbcode("```\n![not an image](https://example.com/code.png)\n```")
	assert(code_result.images.is_empty())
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


func local_file_link_prefix_test() -> void:
	var folder_path := ProjectSettings.globalize_path("res://agent/markdown").replace("\\", "/")
	var file_bbcode := MarkdownParser.inline_to_bbcode(MarkdownHelper.format_path_as_markdown(r"C:\My Files\notes.bin"))
	var audio_bbcode := MarkdownParser.inline_to_bbcode(MarkdownHelper.format_path_as_markdown(r"C:\My Files\voice.WAV"))
	var folder_bbcode := MarkdownParser.inline_to_bbcode(MarkdownHelper.format_path_as_markdown(folder_path))
	var config_bbcode := MarkdownParser.inline_to_bbcode("[settings.json](<C:/My Files/settings.json>)")
	var document_bbcode := MarkdownParser.inline_to_bbcode("[README.md](<C:/My Files/README.md>)")
	var website_bbcode := MarkdownParser.inline_to_bbcode("[website](https://example.com/file.txt)")
	var email_bbcode := MarkdownParser.inline_to_bbcode("[email](mailto:user@example.com)")
	var image_bbcode := MarkdownParser.inline_to_bbcode("[sprite.png](<C:/assets/sprite.png>)")
	var video_bbcode := MarkdownParser.inline_to_bbcode("[clip.mp4](<C:/clips/clip.mp4>)")
	# A file link draws the same [FileIcon] glyph as the editor row: known type, own fill, body size.
	assert(Icons.icon("image") in image_bbcode and "sprite.png" in image_bbcode)
	assert(Icons.icon("video") in video_bbcode and "clip.mp4" in video_bbcode)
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
	assert(Icons.icon("video") in video_bbcode and "GAI_零点二_电子05_4K.mp4" in video_bbcode)
	assert("[img]D:/" not in video_bbcode)
	pass


func remote_image_download_state_test() -> void:
	var markdown_label := MarkdownRichTextLabel.new()
	var image_url := "https://example.com/image.png"
	assert(MarkdownRender.image_download_meta_key(image_url) != MarkdownRender.image_download_meta_key("https://example.com/other.png"))
	assert(not markdown_label.has_meta(MarkdownRender.image_download_meta_key(image_url)))
	MarkdownRender.set_image_downloading(markdown_label, image_url, true)
	assert(markdown_label.has_meta(MarkdownRender.image_download_meta_key(image_url)))
	MarkdownRender.set_image_downloading(markdown_label, image_url, false)
	assert(not markdown_label.has_meta(MarkdownRender.image_download_meta_key(image_url)))
	markdown_label.free()
	pass


func create_photo_label() -> MarkdownRichTextLabel:
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "", true)
	var image := MarkdownParseResult.MarkdownImage.new("Photo", "photo")
	label.images.append(image)
	label.add_image(MarkdownRender.IMAGE_PLACEHOLDER_TEXTURE, 0, 0, Color.WHITE, INLINE_ALIGNMENT_CENTER, Rect2(), image)
	label.size = Vector2(720, 300)
	gdf.gdf_node.add_child(label)
	return label


func markdown_image_max_width_test() -> void:
	var label := create_photo_label()
	for source_width: int in [1200, 200]:
		var texture := ImageTexture.create_from_image(Image.create_empty(source_width, source_width / 2, false, Image.FORMAT_RGBA8))
		MarkdownRender.update_label_image(label, "photo", texture)
		await label.get_tree().process_frame
		var expected := mini(source_width, ControlSize.image_lg)
		assert(label.get_content_width() == expected)
		assert(label.get_content_height() == expected / 2 + Margin.ma_1)
	label.free()
	pass


func image_follows_label_width_test() -> void:
	var label := create_photo_label()
	var texture := ImageTexture.create_from_image(Image.create_empty(1200, 600, false, Image.FORMAT_RGBA8))
	MarkdownRender.update_label_image(label, "photo", texture)
	for width: int in [720, 280, 333, 640]:
		label.size.x = width
		await label.get_tree().process_frame
		await label.get_tree().process_frame
		var expected := mini(width, ControlSize.image_lg)
		assert(label.get_content_width() == expected)
		assert(label.get_content_height() == ceili(expected * 0.5) + Margin.ma_1)
	MarkdownHelper.update_rich_text_label_text(label, "new body", false)
	MarkdownRender.update_label_image(label, "photo", texture)
	assert(label.images.is_empty() and label.get_parsed_text() == "new body")
	label.free()
	pass


## The same local texture needs different widths in a paragraph, a list and a table.
func repeated_image_fits_each_block_test() -> void:
	var photo := "![Tank](res://.agents/skills/fixtures/image/tank1.jpg)"
	var text := "%s\n\n    10. %s\n\n> %s\n\n| A | B |\n|---|---|\n| %s | %s |" % [photo, photo, photo, photo, photo]
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, text, true)
	gdf.gdf_node.add_child(label)
	label.size.x = ControlSize.image_lg
	assert(label.images.size() == 5)
	for frame in 120:
		if label.images.back().preferred_width > 0:
			break
		await label.get_tree().process_frame
	assert(label.images.back().preferred_width > 0)
	for width: int in [ControlSize.image_lg, 350, 850]:
		label.size.x = width
		await label.get_tree().process_frame
		await label.get_tree().process_frame
		assert(label.get_content_width() <= width)
		assert(label.image_width(label.images[0]) == mini(width, ControlSize.image_lg))
		var cell_width := label.image_width(label.images[3])
		assert(cell_width > 0 and cell_width < width / 2.0)
		assert(cell_width == label.image_width(label.images[4]))
		if width <= ControlSize.image_lg:
			assert(label.image_width(label.images[1]) < width and label.image_width(label.images[2]) < width)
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
	assert("border=" in bbcode)
	assert(bbcode.count("[/cell]") == 9)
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
	assert("[center][b]B[/b]" in bbcode and "[center]middle" in bbcode)
	assert("[right][b]C[/b]" in bbcode and "[right]right" in bbcode)
	pass


## The table and its padded cells must fit at both split-pane and full document widths.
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


## Bubble labels clear their highlight on a press outside them — a click on the
## (non-focusable) chat background never moves focus, so the built-in focus-loss path
## leaves the highlight behind.
func click_outside_clears_selection_test() -> void:
	var host := Control.new()
	host.size = Vector2(400, 400)
	gdf.gdf_node.add_child(host)

	var markdown_label := MarkdownHelper.create_rich_text_label(Color.WHITE, "select me", true)
	markdown_label.position = Vector2(10, 10)
	markdown_label.size = Vector2(200, 60)
	host.add_child(markdown_label)

	var viewport := host.get_viewport()
	await viewport.get_tree().process_frame
	assert(not markdown_label.is_processing_input())

	send_mouse_press(viewport, Vector2(20, 20))
	markdown_label.select_all()
	assert(markdown_label.get_selected_text() == "select me")
	assert(markdown_label.is_processing_input())

	send_mouse_press(viewport, Vector2(350, 350))
	assert(markdown_label.get_selected_text() == StringUtils.EMPTY)
	assert(not markdown_label.is_processing_input())

	host.queue_free()
	pass


func send_mouse_press(viewport: Viewport, pos: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pos
		event.global_position = pos
		viewport.push_input(event, true)
	pass
