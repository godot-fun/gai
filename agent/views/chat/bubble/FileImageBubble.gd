class_name FileImageBubble
extends BubbleContainer

## Image-file result bubble with the source path and an inline preview.

const MAX_PREVIEW_SIZE := Vector2(1024.0, 768.0)


func panel_color() -> Color:
	return Colors.warning_surface


func apply(session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	var title_label := Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", Colors.warning)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	header.add_child(title_label)

	var file_message: String = entry.details.get(AgentToolResult.DETAIL_FILE_MESSAGE, "")
	if StringUtils.is_not_blank(file_message):
		header.add_child(FileBubble.create_file_detail_label(file_message, Colors.error))

	var file_path: String = entry.details.get(AgentToolResult.DETAIL_FILE_PATH, "")
	if StringUtils.is_not_blank(file_path):
		header.add_child(FileBubble.create_file_path_button(file_path))

	if should_show_image(session_id, file_path):
		append_image_preview(vbox, file_path)
	pass


func refresh(_entry: ChatEntry) -> void:
	pass


static func should_show_image(session_id: int, image_path: String) -> bool:
	if StringUtils.is_blank(image_path) or not FileAccess.file_exists(image_path):
		return false
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return true

	for index in range(session.messages.size() - 1, -1, -1):
		var message: ChatMessage = session.messages[index]
		if not message is UserChatMessage:
			continue
		var user_message := message as UserChatMessage
		for part: ChatUserPart in user_message.parts:
			if part is UserTextPart and FileUtils.text_contains_path((part as UserTextPart).text, image_path):
				return false
	return true


## Decoding a full-size image on the main thread stalls the chat, so it happens on a worker thread and the
## preview is dropped when the bubble is already gone.
static func append_image_preview(parent: VBoxContainer, file_path: String) -> void:
	var texture := await ResourceHelper.async_load(file_path) as Texture2D
	if texture == null:
		Log.error("failed to load read image path:[{}]", file_path)
		return
	if not is_instance_valid(parent):
		return
	parent.add_child(create_image_preview(texture, file_path))
	pass


static func create_image_preview(texture: Texture2D, file_path: String) -> TextureRect:
	var preview := TextureRect.new()
	var image_size := Vector2(texture.get_size())
	var preview_scale := minf(1.0, minf(MAX_PREVIEW_SIZE.x / image_size.x, MAX_PREVIEW_SIZE.y / image_size.y))
	preview.texture = texture
	preview.custom_minimum_size = image_size * preview_scale
	preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	preview.tooltip_text = file_path
	preview.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	preview.gui_input.connect(on_image_input.bind(file_path))
	return preview


static func on_image_input(event: InputEvent, file_path: String) -> void:
	if not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
		FileBubble.open_file(file_path)
	pass
