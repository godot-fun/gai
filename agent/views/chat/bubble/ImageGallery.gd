class_name ImageGallery
extends Control

## Rows have a shared height, with widths proportional to each image's aspect.
## Only height contributes to the parent minimum so the chat can shrink and reflow.
const FILE_COLUMNS := 6
const SCREENSHOT_COLUMNS := 3

var screenshots: bool
var tiles: Dictionary[String, TextureRect] = {}


func _init(use_thumbnails: bool = false) -> void:
	screenshots = use_thumbnails
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	resized.connect(layout_rows)
	pass


## Keep loaded and pending tiles for paths that survived the update.
func set_images(paths: PackedStringArray) -> void:
	if tiles.keys() == Array(paths):
		return
	var previous := tiles
	tiles = {}
	for path in paths:
		if previous.has(path):
			tiles[path] = previous[path]
			previous.erase(path)
		elif not tiles.has(path) and FileAccess.file_exists(path):
			var tile := create_tile(path)
			tiles[path] = tile
			add_child(tile)
			load_texture(tile, path)
	for tile: TextureRect in previous.values():
		tile.free()
	visible = not tiles.is_empty()
	layout_rows()
	pass


func column_count() -> int:
	if not screenshots:
		return FILE_COLUMNS
	var gap := float(Margin.ma_2)
	return clampi(floori((size.x + gap) / (ControlSize.image_md + gap)), 1, SCREENSHOT_COLUMNS)


func load_texture(tile: TextureRect, path: String) -> void:
	var texture: Texture2D
	if screenshots:
		var image := await ExecutorHelper.async_execute_pooled(load_thumbnail.bind(path)) as Image
		if not is_instance_valid(tile) or image == null or image.is_empty():
			return
		texture = ImageTexture.create_from_image(image)
	else:
		texture = await ResourceHelper.async_load(path) as Texture2D
	if not is_instance_valid(tile) or texture == null:
		return
	tile.texture = texture
	tile.visible = true
	layout_rows()
	pass


static func load_thumbnail(path: String) -> Image:
	var image := Image.load_from_file(path)
	ImageHelper.resize_image_to_max_size(image, Vector2i(UserChatMessage.IMAGE_MAX_EDGE, UserChatMessage.IMAGE_MAX_EDGE))
	return image


func layout_rows() -> void:
	if size.x <= 0.0:
		return
	var columns := column_count()
	var images := tiles.values()
	var y := 0.0
	for start in range(0, images.size(), columns):
		var row := images.slice(start, start + columns)
		var loaded := row.filter(func(tile: TextureRect) -> bool: return tile.texture != null)
		if loaded.is_empty():
			continue
		if y > 0.0:
			y += Margin.ma_2
		var slots := mini(columns, images.size()) if screenshots else loaded.size()
		y += layout_row(loaded, slots, y)
	custom_minimum_size.y = y
	pass


## Screenshots reserve empty slots on the last row. File previews share the full width.
func layout_row(row: Array[TextureRect], slots: int, y: float) -> float:
	var aspect_sum := 0.0
	for tile in row:
		aspect_sum += tile_aspect(tile)
	var width := (size.x - Margin.ma_2 * (slots - 1)) * row.size() / slots
	var height := minf(floorf(width / aspect_sum), UserChatMessage.IMAGE_MAX_EDGE if screenshots else ControlSize.image_xxl)
	if slots == 1:
		var pixels := row[0].texture.get_size()
		height = minf(height, pixels.y)
		if not screenshots:
			height = minf(height, ControlSize.image_xxl / aspect_sum)
	height = maxf(1.0, height)
	var x := 0.0
	for tile in row:
		tile.position = Vector2(x, y)
		tile.size = Vector2(floorf(height * tile_aspect(tile)), height)
		x += tile.size.x + Margin.ma_2
	return height


## Width / height of the tile's image.
static func tile_aspect(tile: TextureRect) -> float:
	var image_size := Vector2(tile.texture.get_size())
	return maxf(image_size.x, 1.0) / maxf(image_size.y, 1.0)


static func create_tile(image_path: String) -> TextureRect:
	var tile := TextureRect.new()
	tile.visible = false
	tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tile.tooltip_text = image_path
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.gui_input.connect(on_tile_input.bind(tile, image_path))
	return tile


static func on_tile_input(event: InputEvent, tile: TextureRect, image_path: String) -> void:
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		if FileAccess.file_exists(image_path):
			FileBubble.open_file(image_path)
		else:
			ImagePreviewWindow.show_image(tile.texture, image_path.get_file())
	pass
