@abstract
class_name ImageResultBubble
extends BubbleContainer

## Shared text preview and image gallery for tool results.
var gallery: ImageGallery
var body: TextEdit
var view_button: Button
var line_label: Label


@abstract
func title_color(entry: ChatEntry) -> Color


func apply(_session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_label := Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", title_color(entry))
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	header.add_child(title_label)

	view_button = Button.new()
	view_button.text = "⋯"
	ResultBubble.style_view_button(view_button)
	view_button.pressed.connect(entry.open_full_view)
	header.add_child(view_button)

	line_label = Label.new()
	line_label.add_theme_color_override("font_color", Colors.secondary_text)
	line_label.add_theme_font_size_override("font_size", Typography.label_small)
	header.add_child(line_label)
	vbox.add_child(header)

	body = create_plain_text_edit(StringUtils.EMPTY)
	vbox.add_child(body)
	gallery = ImageGallery.new(true)
	vbox.add_child(gallery)

	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(body) or entry == null:
		return
	BubblePreview.apply(body, view_button, line_label, entry.body)
	for path in entry.get_image_paths():
		gallery.append_image(path)
	pass
