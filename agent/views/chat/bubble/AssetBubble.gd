class_name AssetBubble
extends BubbleContainer

## Per-run asset report: images, 3D models, and other media the agent added or removed.
## Nothing here is editable or revertable — the bubble exists so those files stop being invisible.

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
	vbox.add_child(markdown_label)
	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	markdown_label.clear()
	var current_category := StringUtils.EMPTY
	var rendered := false
	for line in entry.body.split(FileUtils.NEWLINE_LF, false):
		var parts := line.split("\t", false)
		if parts.size() < 3:
			continue
		if parts[0] != current_category or not rendered:
			current_category = parts[0]
			if rendered:
				markdown_label.newline()
			markdown_label.push_color(Colors.secondary_text)
			markdown_label.add_text(I18n.t("asset.category_" + current_category))
			markdown_label.pop()
			rendered = true
		var added := parts[1] == AssetTracker.ASSET_ADDED
		markdown_label.newline()
		markdown_label.add_text("  ")
		markdown_label.push_color(Colors.success if added else Colors.error)
		markdown_label.add_text("+ " if added else "- ")
		markdown_label.pop()
		markdown_label.add_text(parts[2])
	pass
