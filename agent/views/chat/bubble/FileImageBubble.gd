class_name FileImageBubble
extends BubbleContainer

## Image-file result bubble with the source paths and their previews.
##
## A tool round that reads several images shares one entry, so the bubble draws them in rows of shared height
## instead of stacking a full-size preview per image: the images of a row split the row width by their own aspect,
## so mixed portrait and landscape images fill the bubble without being cropped or padded. A single image keeps
## the plain preview.

## Images a row holds before the next image starts a new one.
const GALLERY_COLUMNS := 6

var session_id: int = -1
var content: VBoxContainer = null
## Created only once an image is really previewed, so a bubble whose images are all skipped stays header-only.
var gallery: VBoxContainer = null
var path_button: LinkButton = null
## Tile per path, so a refresh only loads the images that arrived since.
var tiles: Dictionary[String, TextureRect] = {}


func panel_color() -> Color:
	return Colors.warning_surface


func apply(p_session_id: int, entry: ChatEntry) -> void:
	session_id = p_session_id
	apply_panel_style(panel_color())

	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", Margin.ma_2)
	add_child(content)

	var header := HBoxContainer.new()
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

	var file_path: String = entry.details.get(ChatEntry.DETAIL_FILE_PATH, "")
	if StringUtils.is_not_blank(file_path):
		path_button = FileBubble.create_file_path_button(file_path)
		header.add_child(path_button)

	refresh(entry)
	pass


func ensure_gallery() -> VBoxContainer:
	if gallery != null:
		return gallery
	gallery = VBoxContainer.new()
	gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gallery.add_theme_constant_override("separation", Margin.ma_2)
	gallery.resized.connect(resize_tiles)
	content.add_child(gallery)
	return gallery


## Draws every previewable image of [param entry], keeping the tiles that are already there.
func refresh(entry: ChatEntry) -> void:
	var session := AgentSessionStore.load_session(session_id)
	var image_paths: Array[String] = []
	for image_path: String in entry.get_image_paths():
		# A tile that already holds its texture stays: the rows and the tile sizes must agree with the tiles that
		# are really in them, even when the file behind one of them is gone by now.
		if tiles.has(image_path) or is_visible_image(session, image_path):
			image_paths.append(image_path)
	# Each tile tooltips its own path, so the header keeps its path only while it holds a single image.
	if path_button != null:
		path_button.visible = image_paths.size() <= 1
	for image_path: String in image_paths:
		if tiles.has(image_path):
			continue
		tiles[image_path] = create_tile(image_path)
		load_texture(tiles[image_path], image_path)
	build_rows(image_paths)
	pass


## Splits [param image_paths] into rows of at most [constant GALLERY_COLUMNS]. The tiles survive a rebuild, so this
## only moves them into their row.
func build_rows(image_paths: Array[String]) -> void:
	# A skipped image never gets a tile and a tile always keeps its path, so an empty list also means no gallery
	# exists yet and the bubble stays header-only.
	if image_paths.is_empty():
		return
	var target := ensure_gallery()
	for row: Node in target.get_children():
		for child: Node in row.get_children():
			row.remove_child(child)
		target.remove_child(row)
		row.queue_free()
	for start in range(0, image_paths.size(), GALLERY_COLUMNS):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", Margin.ma_2)
		target.add_child(row)
		for index in range(start, mini(start + GALLERY_COLUMNS, image_paths.size())):
			row.add_child(tiles[image_paths[index]])
	resize_tiles()
	pass


## An image the user already attached to one of their messages is not previewed a second time, a browser
## screenshot a neighboring bubble already shows is not drawn again, and a path that no longer exists has nothing
## to show.
func is_visible_image(session: AgentSession, image_path: String) -> bool:
	if StringUtils.is_blank(image_path) or not FileAccess.file_exists(image_path):
		return false
	if session == null:
		return true
	# A browser screenshot the bubble right above or below already shows: the read_image of that same path only
	# repeats it, and the screenshot sits next to the read that follows it.
	var entry_index := session.chat_entries.find(chat_entry)
	for index in [entry_index - 1, entry_index + 1]:
		if entry_index < 0 or index < 0 or index >= session.chat_entries.size():
			continue
		if session.chat_entries[index].details.get(ChatEntry.DETAIL_SCREENSHOT_PATH, "") == image_path:
			return false
	# An image the user attached to one of their own messages shows there already.
	for message: ChatMessage in session.messages:
		if not message is UserChatMessage:
			continue
		var user_message := message as UserChatMessage
		# Only read_image injects an image part, as the user-role block the API wants back — the user never sends
		# one — so its "Image read: <path>" caption says nothing about what the user attached.
		if StringUtils.is_not_blank(user_message.first_image_data_url()):
			continue
		for part: ChatUserPart in user_message.parts:
			if part is UserTextPart and FileUtils.text_contains_path((part as UserTextPart).text, image_path):
				return false
	return true


func load_texture(tile: TextureRect, image_path: String) -> void:
	var texture := await ResourceHelper.async_load(image_path) as Texture2D
	if not is_instance_valid(tile):
		return
	if texture == null:
		# The tile stays in [member tiles] and hidden: a later refresh must not hand a freed node to a row.
		Log.error("failed to load read image path:[{}]", image_path)
		return
	tile.texture = texture
	tile.visible = true
	resize_tiles()
	pass


func resize_tiles() -> void:
	if gallery == null:
		return
	# The row is as wide as the bubble actually got; the widest image tier stands in before the first layout pass.
	var row_width := gallery.size.x if gallery.size.x > 0.0 else float(ControlSize.image_xxl)
	for row: HBoxContainer in gallery.get_children():
		resize_row(row, row_width)
	pass


## A single image keeps its own preview size. A row of them shares one height and splits the row width by each
## image's aspect, so the row fills the bubble exactly, rounded down to whole pixels.
func resize_row(row: HBoxContainer, row_width: float) -> void:
	# Only the tiles that have their texture are on screen, so only they take part in the row.
	var loaded: Array[TextureRect] = []
	for child in row.get_children():
		var tile := child as TextureRect
		if tile != null and tile.texture != null:
			loaded.append(tile)
	if loaded.is_empty():
		return
	if loaded.size() == 1:
		# One image keeps its own pixels, scaled down only until its longer side fits the widest image tier.
		var image_size := Vector2(loaded[0].texture.get_size())
		loaded[0].custom_minimum_size = image_size * minf(1.0, float(ControlSize.image_xxl) / maxf(maxf(image_size.x, image_size.y), 1.0))
		return
	var aspect_sum := 0.0
	for tile: TextureRect in loaded:
		aspect_sum += tile_aspect(tile)
	var gaps := float(row.get_theme_constant("separation")) * float(loaded.size() - 1)
	var row_height := minf(floorf((row_width - gaps) / aspect_sum), float(ControlSize.image_xxl))
	for tile: TextureRect in loaded:
		tile.custom_minimum_size = Vector2(floorf(row_height * tile_aspect(tile)), row_height)
	pass


## Width / height of the tile's image.
static func tile_aspect(tile: TextureRect) -> float:
	var image_size := Vector2(tile.texture.get_size())
	return maxf(image_size.x, 1.0) / maxf(image_size.y, 1.0)


static func create_tile(image_path: String) -> TextureRect:
	var tile := TextureRect.new()
	tile.visible = false
	tile.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tile.tooltip_text = image_path
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.gui_input.connect(on_tile_input.bind(image_path))
	return tile


static func on_tile_input(event: InputEvent, image_path: String) -> void:
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		FileBubble.open_file(image_path)
	pass


