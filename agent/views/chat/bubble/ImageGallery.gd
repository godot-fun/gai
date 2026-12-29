class_name ImageGallery
extends Control

## Rows have a shared height, with widths proportional to each image's aspect.
## Only height contributes to the parent minimum so the chat can shrink and reflow.
const FILE_COLUMNS := 6
const SCREENSHOT_COLUMNS := 3
const SCREENSHOT_MAX_EDGE := 1024

var screenshots: bool
var tiles: Dictionary[String, TextureRect] = {}
var columns := 0


func _init(use_thumbnails: bool = false) -> void:
	screenshots = use_thumbnails
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	resized.connect(layout_rows)
	pass


## Reserve the position before decoding. A slower load cannot change the order of the tiles.
func append_image(path: String) -> void:
	if tiles.has(path) or not FileAccess.file_exists(path):
		return
	var tile := create_tile(path)
	tiles[path] = tile
	visible = true
	if columns == 0:
		columns = column_count()
	add_to_row(tile)
	load_texture(tile, path)
	pass


func column_count() -> int:
	if not screenshots:
		return FILE_COLUMNS
	var gap := float(Margin.ma_2)
	return clampi(floori((size.x + gap) / (ControlSize.image_md + gap)), 1, SCREENSHOT_COLUMNS)


func add_to_row(tile: TextureRect) -> void:
	if get_child_count() == 0 or get_child(-1).get_child_count() == columns:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", Margin.ma_2)
		add_child(row)
	get_child(-1).add_child(tile)
	pass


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
	ImageHelper.resize_image_to_max_size(image, Vector2i(SCREENSHOT_MAX_EDGE, SCREENSHOT_MAX_EDGE))
	return image


func layout_rows() -> void:
	if size.x <= 0.0:
		return
	if columns != column_count():
		columns = column_count()
		for tile: TextureRect in tiles.values():
			tile.get_parent().remove_child(tile)
		for row in get_children():
			row.free()
		for tile: TextureRect in tiles.values():
			add_to_row(tile)
	var offset := 0.0
	for row: HBoxContainer in get_children():
		var height := resize_row(row)
		if height <= 0.0:
			continue
		if offset > 0.0:
			offset += Margin.ma_2
		row.position = Vector2(0, offset)
		row.size = Vector2(size.x, height)
		offset += height
	custom_minimum_size.y = offset
	pass


func resize_row(row: HBoxContainer) -> float:
	var loaded: Array[TextureRect] = []
	var aspect_sum := 0.0
	for tile: TextureRect in row.get_children():
		if tile.texture != null:
			loaded.append(tile)
			aspect_sum += tile_aspect(tile)
	if loaded.is_empty():
		return 0.0

	# Reserve the same share for each screenshot even on a partially filled last row.
	var slots := mini(columns, tiles.size()) if screenshots else loaded.size()
	var width := (size.x - Margin.ma_2 * (slots - 1)) * loaded.size() / slots
	var height := minf(floorf(width / aspect_sum), SCREENSHOT_MAX_EDGE if screenshots else ControlSize.image_xxl)
	if loaded.size() == 1 and slots == 1:
		var pixels := loaded[0].texture.get_size()
		height = minf(height, pixels.y)
		if not screenshots:
			height = minf(height, ControlSize.image_xxl / tile_aspect(loaded[0]))
	height = maxf(1.0, height)
	for tile: TextureRect in loaded:
		tile.custom_minimum_size = Vector2(floorf(height * tile_aspect(tile)), height)
	return height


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
