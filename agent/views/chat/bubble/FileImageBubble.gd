class_name FileImageBubble
extends BubbleContainer

## Image-file result bubble with the source paths and their previews.
var session_id: int = -1
var content: VBoxContainer
var header: HBoxContainer
var gallery: ImageGallery
var path_button: LinkButton


func panel_color() -> Color:
	return Colors.warning_surface


func apply(p_session_id: int, entry: ChatEntry) -> void:
	session_id = p_session_id
	apply_panel_style(panel_color())

	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", Margin.ma_2)
	add_child(content)

	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(header)

	var title_label := Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", Colors.warning)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	header.add_child(title_label)

	var file_message: String = entry.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "")
	if StringUtils.is_not_blank(file_message):
		header.add_child(FileBubble.create_file_detail_label(file_message, Colors.error))

	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	var session := AgentSessionStore.load_session(session_id)
	var index := session.chat_entries.find(entry) if session != null else -1
	var paths := entry.get_image_paths()
	if path_button == null and not paths.is_empty():
		path_button = FileBubble.create_file_path_button(paths[0])
		header.add_child(path_button)
	for path in paths:
		if gallery != null and gallery.tiles.has(path):
			continue
		if not FileAccess.file_exists(path) or (session != null and has_image_preview(session.chat_entries, index, path)):
			continue
		if gallery == null:
			gallery = ImageGallery.new()
			content.add_child(gallery)
		gallery.append_image(path)
	if path_button != null:
		path_button.visible = gallery == null or gallery.tiles.size() <= 1
	pass


## Skip images already shown by an adjacent screenshot bubble or a user attachment.
static func has_image_preview(entries: Array[ChatEntry], index: int, path: String) -> bool:
	if index >= 0:
		for neighbor in [index - 1, index + 1]:
			if neighbor < 0 or neighbor >= entries.size():
				continue
			var entry := entries[neighbor]
			if entry.kind in [ChatEntry.KIND_WEB_RESULT, ChatEntry.KIND_COMPUTER_RESULT] and entry.get_image_paths().has(path):
				return true
	for entry: ChatEntry in entries:
		if entry.kind == ChatEntry.KIND_USER and FileUtils.text_contains_path(entry.body, path):
			return true
	return false
