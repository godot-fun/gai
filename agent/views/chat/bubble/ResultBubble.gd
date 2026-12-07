class_name ResultBubble
extends BubbleContainer

## Result bubble — plain text preview in chat.
## Full text lives on ChatEntry.body; the header ··· button opens it in PopupWindow.

var markdown_label: MarkdownRichTextLabel
var view_button: Button
var line_label: Label

func panel_color() -> Color:
	return Colors.control_surface


func apply(_session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_label: Label = Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", title_color_for(entry))
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	header.add_child(title_label)

	view_button = Button.new()
	view_button.text = "…"
	style_view_button(view_button)
	view_button.pressed.connect(entry.open_full_view)
	header.add_child(view_button)

	line_label = Label.new()
	line_label.add_theme_color_override("font_color", Colors.secondary_text)
	line_label.add_theme_font_size_override("font_size", Typography.label_small)
	header.add_child(line_label)

	vbox.add_child(header)

	markdown_label = MarkdownHelper.create_plain_rich_text_label(Colors.secondary_text)
	vbox.add_child(markdown_label)
	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	BubblePreview.apply(markdown_label, view_button, line_label, entry.body)
	pass


static func title_color_for(entry: ChatEntry) -> Color:
	if not entry.title.begins_with("exit_code:"):
		return Colors.secondary_text
	var exit_code: int = int(StringUtils.substring_after(entry.title, "exit_code:"))
	return Colors.success if exit_code == 0 else Colors.error


static func style_view_button(button: Button) -> void:
	button.tooltip_text = I18n.t("agent.chat.view_full_result")
	button.custom_minimum_size = ControlSize.square(ControlSize.xs)
	button.add_theme_font_size_override("font_size", Typography.label_small)
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, ThemeColor.promote(Colors.primary_text, Weights.w_2), ThemeColor.demote(Colors.secondary_text, Weights.w_2))

	apply_cached_button_style(button, &"agent.chat.result.view", create_view_normal_style,
		create_view_hover_style, create_view_pressed_style)
	pass


static func create_view_normal_style() -> StyleBoxFlat:
	var border := ThemeColor.demote(Colors.secondary_text, Weights.w_2)
	return StyleBoxHelper.create_style_box_flat(ThemeColor.promote(Colors.blue_grey_surface, Weights.w_2),
		ControlSize.radius_sm, Margin.ma_1, Margin.ma_0, border, ControlSize.border_xs)


static func create_view_hover_style() -> StyleBoxFlat:
	return StyleBoxHelper.duplicate_with_bg_color(create_view_normal_style(),
		ThemeColor.promote(Colors.blue_grey_surface, Weights.w_3), Colors.secondary_text)


static func create_view_pressed_style() -> StyleBoxFlat:
	return StyleBoxHelper.duplicate_with_bg_color(create_view_normal_style(),
		ThemeColor.demote(Colors.blue_grey_surface, Weights.w_2), Colors.secondary_text)
