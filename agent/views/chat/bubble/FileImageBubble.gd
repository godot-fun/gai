class_name FileImageBubble
extends BubbleContainer

## Image-file result bubble with the source paths and their previews.
##
## A tool round that reads several images shares one entry, so the bubble draws them as a wrapped grid instead
## of stacking a full-size preview per image. A single image keeps the full preview.

## Largest single-image preview; a bigger image is scaled down to this box, and a gallery row never gets wider.
const MAX_PREVIEW_SIZE := Vector2(1024.0, 768.0)
## A gallery adds one column per image up to this many, then starts a new row.
const GALLERY_COLUMNS := 6
## Cell aspect before the first image has loaded; that image's own aspect replaces it.
const GALLERY_CELL_ASPECT := 0.75

var session_id: int = -1
var gallery: GridContainer = null
var path_button: LinkButton = null
## Images the bubble currently draws; picks the single-preview or the gallery cell size.
var image_count: int = 0
## Tile per path, so a refresh only loads the images that arrived since.
var tiles: Dictionary[String, TextureRect] = {}


func panel_color() -> Color:
	return Colors.warning_surface


func apply(p_session_id: int, entry: ChatEntry) -> void:
	session_id = p_session_id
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

	var file_message: String = entry.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "")
	if StringUtils.is_not_blank(file_message):
		header.add_child(FileBubble.create_file_detail_label(file_message, Colors.error))

	var file_path: String = entry.details.get(ChatEntry.DETAIL_FILE_PATH, "")
	if StringUtils.is_not_blank(file_path):
		path_button = FileBubble.create_file_path_button(file_path)
		header.add_child(path_button)

	gallery = GridContainer.new()
	gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gallery.add_theme_constant_override("h_separation", Margin.ma_2)
	gallery.add_theme_constant_override("v_separation", Margin.ma_2)
	gallery.resized.connect(resize_tiles)
	vbox.add_child(gallery)

	refresh(entry)
	pass


## Draws every previewable image of [param entry], keeping the tiles that are already there.
func refresh(entry: ChatEntry) -> void:
	var session := AgentSessionStore.load_session(session_id)
	var image_paths: Array[String] = []
	for image_path: String in entry.get_image_paths():
		# A tile that already holds its texture stays: the grid, its column count and the tile sizes must agree with
		# the tiles that are really in it, even when the file behind one of them is gone by now.
		if tiles.has(image_path) or is_visible_image(session, image_path):
			image_paths.append(image_path)
	image_count = image_paths.size()
	gallery.columns = clampi(image_count, 1, GALLERY_COLUMNS)
	# Each tile tooltips its own path, so the header keeps its path only while it holds a single image.
	if is_instance_valid(path_button):
		path_button.visible = image_count <= 1
	for index in image_paths.size():
		var image_path := image_paths[index]
		if tiles.has(image_path):
			continue
		# The node is in the grid right away so the tiles keep read order while the texture is still decoding on a
		# worker thread.
		var tile := TextureRect.new()
		tile.visible = false
		tile.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tile.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		tile.tooltip_text = image_path
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tile.gui_input.connect(func(event: InputEvent) -> void:
			var mouse := event as InputEventMouseButton
			if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
				FileBubble.open_file(image_path))
		tiles[image_path] = tile
		gallery.add_child(tile)
		load_texture(tile, image_path)
	resize_tiles()
	pass


## An image the user already attached to one of their messages is not previewed a second time, and a path that
## no longer exists has nothing to show.
func is_visible_image(session: AgentSession, image_path: String) -> bool:
	if StringUtils.is_blank(image_path) or not FileAccess.file_exists(image_path):
		return false
	if session == null:
		return true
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
		Log.error("failed to load read image path:[{}]", image_path)
		tile.queue_free()
		return
	tile.texture = texture
	tile.visible = true
	resize_tiles()
	pass


func resize_tiles() -> void:
	var gallery_cell := Vector2.ZERO
	if image_count > 1:
		# Gallery tiles share one cell: the row is the width the bubble actually got and follows the first image's
		# aspect, so a round of screenshots spreads over the bubble instead of leaving its right side empty. A tile
		# is never taller than a full-size preview, which keeps two portrait images from growing the bubble forever.
		var columns := gallery.columns
		var gap := float(gallery.get_theme_constant("h_separation"))
		var cell_aspect := GALLERY_CELL_ASPECT
		var first_tile := gallery.get_child(0) as TextureRect
		if first_tile != null and first_tile.texture != null:
			var first_size := Vector2(first_tile.texture.get_size())
			cell_aspect = first_size.y / maxf(first_size.x, 1.0)
		var row_width := gallery.size.x if gallery.size.x > 0.0 else MAX_PREVIEW_SIZE.x
		var column_width := floorf((row_width - gap * float(columns - 1)) / float(columns))
		var cell_width := minf(column_width, MAX_PREVIEW_SIZE.y / cell_aspect)
		gallery_cell = Vector2(cell_width, cell_width * cell_aspect)
	for child in gallery.get_children():
		var tile := child as TextureRect
		if tile == null or tile.texture == null:
			continue
		if image_count <= 1:
			# A single image keeps its own aspect inside the full preview box.
			var image_size := Vector2(tile.texture.get_size())
			var preview_scale := minf(1.0, minf(MAX_PREVIEW_SIZE.x / maxf(image_size.x, 1.0), MAX_PREVIEW_SIZE.y / maxf(image_size.y, 1.0)))
			tile.custom_minimum_size = image_size * preview_scale
		else:
			tile.custom_minimum_size = gallery_cell
	pass
