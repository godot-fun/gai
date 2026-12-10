class_name WebResultBubble
extends BubbleContainer

## Web-tool result bubble with a text preview and an optional browser screenshot.

var body: TextEdit
var view_button: Button
var line_label: Label

func panel_color() -> Color:
	return Colors.grey_surface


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
	title_label.add_theme_color_override("font_color", Colors.info)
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
	append_screenshot(vbox, entry)

	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(body) or entry == null:
		return
	BubblePreview.apply(body, view_button, line_label, entry.body)
	pass


## A browser screenshot is large, so it is decoded on a worker thread and attached when it arrives — unless
## the bubble is gone by then.
static func append_screenshot(parent: VBoxContainer, entry: ChatEntry) -> void:
	var screenshot_path: String = entry.details.get(AgentToolResult.DETAIL_SCREENSHOT_PATH, "")
	if StringUtils.is_blank(screenshot_path) or not FileAccess.file_exists(screenshot_path):
		return
	var preview_texture := await ResourceHelper.async_load(screenshot_path) as Texture2D
	if preview_texture == null:
		Log.error("failed to load web screenshot path:[{}]", screenshot_path)
		return
	if not is_instance_valid(parent):
		return
	var preview_width := 1024.0
	var preview_height := preview_width * float(preview_texture.get_height()) / float(preview_texture.get_width())
	var preview := TextureRect.new()
	preview.texture = preview_texture
	preview.custom_minimum_size = Vector2(preview_width, preview_height)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.tooltip_text = screenshot_path
	preview.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	preview.gui_input.connect(func(event: InputEvent) -> void: on_screenshot_input(event, screenshot_path, preview_texture))
	parent.add_child(preview)
	pass


static func on_screenshot_input(event: InputEvent, screenshot_path: String, texture: Texture2D) -> void:
	if not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
		ImagePreviewWindow.show_image(texture, screenshot_path.get_file())
	pass
