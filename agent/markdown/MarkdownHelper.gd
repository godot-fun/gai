class_name MarkdownHelper
extends Object

## RichTextLabel construction and interaction helpers for rendered Markdown bodies.
##
## TODO
## ----
## Transient substring highlight (e.g. chat search jump). Godot 4.8 only exposes
## [method RichTextLabel.select_all] and [method RichTextLabel.deselect] — no range
## [code]select(from, to)[/code]. Wait for engine PR godotengine/godot#84715 (proposal
## godotengine/godot-proposals#5517), then add:
##
## - [code]highlight_matching_text(markdown_label: MarkdownRichTextLabel, needle: String) -> void[/code]
##   Case-insensitive match in [method RichTextLabel.get_parsed_text]; highlight every
##   non-overlapping occurrence (or first only — pick one). Uses [method apply_selection_theme]
##   colors via [method RichTextLabel.select] / [method RichTextLabel.deselect] after
##   a short hold (~2s), not BBCode [bgcolor].
## - [code]select_parsed_range(markdown_label: MarkdownRichTextLabel, start: int, end: int) -> void[/code]
##   Map parsed-text indices to engine selection (exact API TBD when #84715 merges).
## - [code]find_all_match_starts(text: String, needle: String) -> Array[int][/code]
##   Shared index scan for [method highlight_matching_text].
##
## Call site: extend [code]BubbleContainer.flash_highlight(search_needle)[/code] →
## [code]flash_search_needle(needle)[/code] → [method highlight_matching_text] (from
## [code]ChatScroll.reveal_entry[/code] when [code]chat_search_result_selected[/code] carries
## the query).

# ---------------------------------------------------------------------------
# RichTextLabel body (markdown UI)
# ---------------------------------------------------------------------------

const TABLE_H_SEPARATION := 0
const TABLE_V_SEPARATION := 0
## Keep long-form previews near 54 full-width characters. Chat bubbles use the available space.
const READING_WIDTH_EM := 54

## What the caller already knows about a path, so the shared formatter need not ask the disk: the `@`
## completion rows read their kind from the workspace index. [constant PathKind.AUTO] classifies the path
## instead, the same way the markdown renderer does.
enum PathKind { AUTO, FILE, DIRECTORY }


## Formats one local path for display in Markdown: images render inline, other files
## are links (`[name](<path>)`), and a folder keeps both trailing slashes (`[name/](<path/>)`) — that is
## what makes [method FileColors.category_for_path] answer [constant FileColors.Category.FOLDER] for it and
## a click hand the path to the file manager instead of an editor tab.
##
## [param path_kind] carries the kind the caller already has. Leave [constant PathKind.AUTO] when it has
## none — drops and clipboard file lists hand over raw OS paths, and a folder may still carry a trailing
## separator — and the kind is read from the path and the disk here instead of by every caller.
static func format_path_as_markdown(path: String, path_kind: PathKind = PathKind.AUTO) -> String:
	var normalized_path := path.replace("\\", "/")
	var is_directory := path_kind == PathKind.DIRECTORY
	if path_kind == PathKind.AUTO:
		is_directory = FileColors.category_for_path(normalized_path) == FileColors.Category.FOLDER
	if is_directory:
		var folder_path := normalized_path if normalized_path.ends_with("/") else normalized_path + "/"
		var folder_name := folder_path.trim_suffix("/").get_file().replace("[", "(").replace("]", ")")
		return StringUtils.format("[{}/](<{}>)", folder_name, folder_path)
	var file_name := normalized_path.get_file().replace("[", "(").replace("]", ")")
	var link := StringUtils.format("[{}](<{}>)", file_name, normalized_path)
	var extension := normalized_path.get_extension().to_lower()
	if ImageHelper.EXTENSIONS.has(extension):
		return "!" + link
	return link


## Highlight colors of a selectable body: the card palette's accent-tinted selection plus its
## primary text for the highlighted glyphs. Both come from [ThemeColor], so a bubble keeps
## readable contrast in either theme and re-tints when the user picks another accent color.
static func apply_selection_theme(markdown_label: MarkdownRichTextLabel) -> void:
	markdown_label.add_theme_color_override("selection_color", ThemeColor.selection_color)
	markdown_label.add_theme_color_override("font_selected_color", ThemeColor.title_color)
	pass


## Reapplies the live typography tokens after the user changes the interface scale.
static func apply_typography(markdown_label: MarkdownRichTextLabel) -> void:
	markdown_label.add_theme_font_size_override("normal_font_size", Typography.body_large)
	markdown_label.add_theme_font_size_override("bold_font_size", Typography.body_large)
	markdown_label.add_theme_font_size_override("italics_font_size", Typography.body_large)
	markdown_label.add_theme_font_size_override("bold_italics_font_size", Typography.body_large)
	markdown_label.add_theme_font_size_override("mono_font_size", Typography.body_large)
	pass


## Neither bundled face has an italic cut.
static func oblique(base: Font) -> FontVariation:
	var font := FontVariation.new()
	font.base_font = base
	font.variation_transform = Transform2D(Vector2(1.0, 0.18), Vector2.DOWN, Vector2.ZERO)
	return font


static func apply_markdown_spacing(markdown_label: MarkdownRichTextLabel) -> void:
	markdown_label.add_theme_constant_override("line_separation", Margin.ma_1)
	# A negative vertical inset keeps inline highlights inside the line box.
	markdown_label.add_theme_constant_override("text_highlight_h_padding", ControlSize.border_md)
	markdown_label.add_theme_constant_override("text_highlight_v_padding", -ControlSize.border_xs)
	markdown_label.custom_minimum_size = Vector2(0, ControlSize.icon_lg)
	pass


static func reading_inset(width: float, minimum: int) -> int:
	return maxi(minimum, floori((width - Typography.body_large * READING_WIDTH_EM) * 0.5))


static func create_rich_text_label(text_color: Color, raw_text: String, markdown_enabled: bool) -> MarkdownRichTextLabel:
	var markdown_label := create_plain_rich_text_label(text_color)
	markdown_label.clip_contents = false
	markdown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	markdown_label.add_theme_font_override("bold_font", Fonts.bold())
	markdown_label.add_theme_font_override("italics_font", oblique(Fonts.regular()))
	markdown_label.add_theme_font_override("bold_italics_font", oblique(Fonts.bold()))
	markdown_label.add_theme_font_override("mono_font", Fonts.code())
	apply_markdown_spacing(markdown_label)
	markdown_label.add_theme_constant_override("table_h_separation", TABLE_H_SEPARATION)
	markdown_label.add_theme_constant_override("table_v_separation", TABLE_V_SEPARATION)
	# RichTextLabel copies what it draws, so a selection carries table separators and
	# inline-chip thin margins; restore the source characters before copying.
	markdown_label.gui_input.connect(
			func(event: InputEvent) -> void:
				if not event.is_action_pressed("ui_copy"):
					return
				markdown_label.accept_event()
				copy_to_clipboard(markdown_label.get_selected_text())
	)
	markdown_label.meta_clicked.connect(handle_meta_clicked.bind(markdown_label))
	update_rich_text_label_text(markdown_label, raw_text, markdown_enabled)
	return markdown_label


## Bare selectable label for plain-text bodies (thinking / result previews) — no markdown
## pass, same click-outside deselect as [method create_rich_text_label].
static func create_plain_rich_text_label(text_color: Color) -> MarkdownRichTextLabel:
	var markdown_label := MarkdownRichTextLabel.new()
	markdown_label.scroll_active = false
	markdown_label.fit_content = true
	markdown_label.bbcode_enabled = false
	markdown_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	markdown_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	markdown_label.add_theme_color_override("default_color", text_color)
	apply_selection_theme(markdown_label)
	markdown_label.add_theme_font_override("normal_font", Fonts.regular())
	apply_typography(markdown_label)
	return markdown_label


## Put [param text] on the clipboard without markdown's rendering-only spacing.
static func copy_to_clipboard(text: String) -> void:
	if StringUtils.is_blank(text):
		return
	DisplayServer.clipboard_set(text.replace(MarkdownParser.NBSP, StringUtils.SPACE).replace(MarkdownParser.INLINE_CODE_MARGIN, StringUtils.EMPTY).strip_edges())
	pass

static func update_rich_text_label_text(markdown_label: MarkdownRichTextLabel, raw_text: String, markdown_enabled: bool) -> void:
	markdown_label.raw_text = raw_text
	if not markdown_enabled:
		markdown_label.images.clear()
		markdown_label.code_blocks.clear()
		if markdown_label.bbcode_enabled:
			markdown_label.bbcode_enabled = false
		markdown_label.text = raw_text
		return

	var result := MarkdownParser.to_bbcode(raw_text)
	markdown_label.code_blocks = result.code_blocks
	markdown_label.images = result.images
	# Enabling BBCode reparses the current text. Replace raw Markdown first, as it
	# may contain literal table tags that RichTextLabel cannot parse safely.
	var has_images := not result.images.is_empty()
	markdown_label.text = StringUtils.EMPTY if has_images else result.bbcode
	if not markdown_label.bbcode_enabled:
		markdown_label.bbcode_enabled = true
	if has_images:
		MarkdownRender.render_markdown_with_images(markdown_label, result)
	# When a document ends inside a multi-line cell, Godot 4.8 stops select_all at its
	# first newline. Close the selection outside the table without adding a character.
	if result.bbcode.ends_with("[/table]"):
		markdown_label.push_normal()
		markdown_label.pop()
	pass

## Absolute path of the local file a Markdown link points at, or "" when the destination is not a
## local path. Accepts absolute paths ([code]res://[/code] / [code]user://[/code] included),
## [code]file://[/code] URLs, and workspace-relative paths — replies link workspace files without a
## prefix. A GitHub-style [code]#L671[/code] anchor names a line inside the file, not part of the path.
static func resolve_local_link(destination: String) -> String:
	var path := destination.strip_edges()
	var anchor_index := path.find("#")
	if anchor_index > 0:
		path = path.substr(0, anchor_index)
	if path.begins_with("file://"):
		path = path.trim_prefix("file://")
		# `file:///C:/dir/a.md` keeps the slash before the drive letter.
		if path.begins_with("/") and path.length() > 3 and path[2] == ":":
			path = path.substr(1)
	# Any other scheme (`https://…`) reads as an absolute path to the engine, so it must be
	# rejected before the local branches below.
	if path.is_empty() or path.contains("://"):
		return StringUtils.EMPTY
	# An absolute path — `res://` / `user://` included — is local whatever its state, and
	# [method FileUtils.normalize_path] globalizes the resource prefixes; the editor reports a
	# missing file itself. Relative destinations resolve against the workspace root, like every
	# agent tool path, and only count when they exist, so a bare `example.com/page` link still opens
	# in the browser.
	if path.is_absolute_path():
		return FileUtils.normalize_path(path)
	var workspace_path := Workspace.resolve_workspace_path(path)
	if FileUtils.exists(workspace_path):
		return workspace_path
	return StringUtils.EMPTY


# ---------------------------------------------------------------------------
# Link target lookup — file name search + content comparison
# ---------------------------------------------------------------------------

## Markdown characters of the body compared with a candidate file: enough to tell two documents apart.
const BODY_PROBE_LENGTH := 200

## Exact file a Markdown link points at, found by file name and content.
##
## A bare name (`focus.md`, a `#L671` anchor dropped) is searched for as a path tail: a link inside a
## document is relative to that document, and the workspace root may hold neither the file nor the folder
## it names. A destination that spells a path stays the workspace root's answer when that exists, and is
## searched by its tail otherwise. Same-named candidates are then narrowed by content — the one holding
## this body's text is the document being displayed, so `(focus.md)` inside a catalog means the file next
## door in `.memory/`. Absolute paths and `scheme://` keep the [method resolve_local_link] rules, and
## "" means the click belongs to the browser guess.
static func async_search_link_file(destination: String, markdown_body: MarkdownRichTextLabel) -> String:
	var path := destination.strip_edges()
	var local_path := resolve_local_link(path)
	if path.is_absolute_path() or path.contains("://"):
		return local_path
	var anchor_index := path.find("#")
	if anchor_index > 0:
		path = path.substr(0, anchor_index)
	var file_name := path.get_file()
	if file_name.is_empty() or file_name.get_extension().is_empty():
		return local_path
	# A destination that spells a path is the workspace root's answer when that exists; only a missing one
	# needs the tail search below (a document may still mean the copy next to itself).
	if file_name != path and StringUtils.is_not_blank(local_path):
		return local_path
	var tail := path.simplify_path().trim_prefix("./")
	var matches: Array[String] = await GlobUtils.async_glob(Workspace.get_workspace_dir(), "**/" + tail, true, FileUtils.BYTES_PER_MB, GitIgnore.search_ignore_rules())
	if matches.size() == 1:
		return matches[0]

	# Same name in several folders: the file holding this very Markdown is the one meant.
	var probe := markdown_body.raw_text.substr(0, BODY_PROBE_LENGTH)
	if not probe.is_empty():
		for match_path in matches:
			if FileUtils.read_file_to_string(match_path).contains(probe):
				return match_path

	# Nothing conclusive: the workspace-root rules, then the first candidate the walk returned.
	if StringUtils.is_not_blank(local_path) or matches.is_empty():
		return local_path
	Log.info("link search is ambiguous file:[{}] candidates:[{}] opening:[{}]", file_name, matches.size(), matches[0])
	return matches[0]


## Opens a clicked Markdown link; [param markdown_body] is the label it came from and is what tells same-named
## files apart. [method create_rich_text_label] binds it, so every rendered body always passes one.
static func handle_meta_clicked(meta: Variant, markdown_body: MarkdownRichTextLabel) -> void:
	var url := str(meta).strip_edges()
	if url.is_empty():
		return
	if url.begins_with(MarkdownParser.COPY_CODE_PREFIX):
		var suffix := url.trim_prefix(MarkdownParser.COPY_CODE_PREFIX)
		var index := suffix.to_int()
		if suffix == str(index) and index >= 0 and index < markdown_body.code_blocks.size():
			DisplayServer.clipboard_set(markdown_body.code_blocks[index])
			Alert.alert(I18n.t("common.copied"), Colors.success)
		return
	var lower := url.to_lower()
	if lower.begins_with("javascript:") or lower.begins_with("data:"):
		Log.info("blocked unsafe link:[{}]", url)
		return
	if HttpUtils.is_valid_http_url(url):
		var http_error := OS.shell_open(url)
		if http_error != OK:
			Log.error("open link failed url:[{}] err:[{}]", url, http_error)
		return
	# An existing local path wins over the `https://` guess below: replies link workspace files
	# relative to the workspace root, and that guess sent them to the browser. A bare name from a
	# subfolder is found by searching the workspace and comparing candidates with this very body.
	var local_path := await async_search_link_file(url, markdown_body)
	if StringUtils.is_not_blank(local_path):
		# A folder has nothing to show in the editor, so the OS file manager takes it.
		if DirAccess.dir_exists_absolute(local_path):
			var folder_error := FileUtils.open_file(local_path)
			if folder_error != OK:
				Log.error("open folder failed path:[{}] err:[{}]", local_path, folder_error)
			return
		if ImageHelper.EXTENSIONS.has(local_path.get_extension().to_lower()):
			ImagePreviewWindow.show_window(local_path, I18n.t("common.image_preview"))
			return
		await EditorDiscovery.async_open_file(local_path)
		return
	if not lower.begins_with("http://") and not lower.begins_with("https://") and not lower.begins_with("mailto:"):
		if url.begins_with("//"):
			url = "https:" + url
		elif url.contains(".") and not url.contains(" "):
			url = "https://" + url
		else:
			Log.info("unsupported link:[{}]", url)
			return
	var err := OS.shell_open(url)
	if err != OK:
		Log.error("open link failed url:[{}] err:[{}]", url, err)
	pass
