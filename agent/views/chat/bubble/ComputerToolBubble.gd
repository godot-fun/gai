class_name ComputerToolBubble
extends BubbleContainer

var body: LineEdit


func panel_color() -> Color:
	return Colors.sage_surface


func apply(_session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", Margin.ma_3)
	add_child(row)

	var title_label := Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", Colors.sage)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	row.add_child(title_label)

	body = create_plain_text_line_edit(StringUtils.EMPTY, Colors.primary_text)
	row.add_child(body)
	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(body) or entry == null:
		return
	body.text = entry.body.replace("\n", " → ")
	body.tooltip_text = entry.body
	body.visible = StringUtils.is_not_blank(entry.body)
	pass
