class_name AssetBubble
extends BubbleContainer

## Per-run list of the media the agent added or removed: one clickable path per line, like the Git Diff
## bubble, with a single `+` or `-` mark instead of line counts. Records arrive ordered by
## [member AssetTracker.CATEGORIES] — images first — so the bubble prints them as they come.

var markdown_label: MarkdownRichTextLabel

func panel_color() -> Color:
	return Colors.control_surface


func apply(_session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())
	visible = StringUtils.is_not_blank(entry.body)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var title_label := Label.new()
	title_label.text = I18n.t("asset.title")
	title_label.add_theme_color_override("font_color", Colors.secondary_text)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	vbox.add_child(title_label)

	markdown_label = MarkdownHelper.create_plain_rich_text_label(Colors.secondary_text)
	markdown_label.meta_clicked.connect(open_asset)
	vbox.add_child(markdown_label)
	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	markdown_label.clear()
	var records := entry.body.split(FileUtils.NEWLINE_LF, false)
	for index in records.size():
		var parts := records[index].split("\t", false)
		if parts.size() < 3:
			continue
		var added := parts[1] == AssetTracker.ASSET_ADDED
		markdown_label.push_meta(parts[2])
		markdown_label.add_text(parts[2])
		markdown_label.pop()
		markdown_label.add_text("  ")
		markdown_label.push_color(Colors.success if added else Colors.error)
		markdown_label.add_text("+" if added else "-")
		markdown_label.pop()
		if index < records.size() - 1:
			markdown_label.newline()
	pass


## Opens the asset where the app can show it — images and glTF models get the editor's viewers — and hands
## everything else to the OS. An asset the run removed no longer exists, so the bubble says so instead of
## failing quietly.
static func open_asset(meta: Variant) -> void:
	var relative_path := str(meta)
	var absolute := FileUtils.normalize_path(Workspace.get_workspace_dir().path_join(relative_path))
	if not FileAccess.file_exists(absolute):
		Alert.alert(StringUtils.format(I18n.t("asset.unavailable"), relative_path), Colors.error)
		return
	if EditorWindow.show_file(absolute):
		return
	FileUtils.open_file(absolute)
	pass
