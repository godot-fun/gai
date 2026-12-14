extends RefCounted

## FileImageBubble — one image keeps the full preview, while the images one entry carries draw as a wrapped grid
## instead of stacking a full-size preview per image.

const TEST_SESSION_ID := 987654321
const IMAGE_DIR := "user://file_image_bubble_test"


static func single_image_keeps_full_preview_test() -> void:
	clear_images()
	var host := add_host()
	var bubble := append_entry(host, create_image_entry(write_image("single.png", Vector2i(400, 300))))
	await wait_for_images(bubble, 1)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 1)
	assert(tiles[0].custom_minimum_size == Vector2(400.0, 300.0))
	assert(bubble.gallery.columns == 1)
	assert(bubble.path_button.visible)
	teardown(host)
	pass


static func round_of_images_draws_one_grid_test() -> void:
	clear_images()
	var host := add_host()
	var image_paths: Array[String] = [
		write_image("first.png", Vector2i(800, 600)),
		write_image("second.png", Vector2i(800, 600)),
		write_image("third.png", Vector2i(800, 600)),
	]
	var bubble := append_entry(host, create_round_entry(image_paths))
	await wait_for_images(bubble, 3)

	# One bubble for the whole round.
	assert(host.get_child_count() == 1)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 3)
	assert(bubble.gallery.columns == 3)
	# Three equal cells of one row, following the first image's aspect.
	var gallery_cell := tiles[0].custom_minimum_size
	for tile: TextureRect in tiles:
		assert(tile.custom_minimum_size == gallery_cell)
	assert(is_equal_approx(gallery_cell.y / gallery_cell.x, 600.0 / 800.0))
	# The row fills the bubble instead of stopping at one preview width and leaving the right side empty.
	assert_row_fills(bubble, gallery_cell, 3)
	# Each tile tooltips its own path, so the header path would only repeat one of them.
	assert(not bubble.path_button.visible)
	teardown(host)
	pass


## A read that arrives later joins the entry, and the refresh only loads the image it brought.
static func refresh_adds_only_the_new_image_test() -> void:
	clear_images()
	var host := add_host()
	var entry := create_image_entry(write_image("first.png", Vector2i(800, 600)))
	var bubble := append_entry(host, entry)
	await wait_for_images(bubble, 1)
	assert(visible_tiles(bubble)[0].custom_minimum_size == Vector2(800.0, 600.0))

	entry.append_image_path(write_image("second.png", Vector2i(800, 600)))
	bubble.refresh(entry)
	await wait_for_images(bubble, 2)
	assert(bubble.gallery.get_child_count() == 2)
	assert(bubble.gallery.columns == 2)
	# The single preview shrinks into its gallery cell once a second image joins it.
	assert(visible_tiles(bubble)[0].custom_minimum_size == visible_tiles(bubble)[1].custom_minimum_size)
	assert(not bubble.path_button.visible)
	teardown(host)
	pass


static func gallery_widens_to_six_columns_test() -> void:
	clear_images()
	var host := add_host()
	var image_paths: Array[String] = []
	for index in 8:
		image_paths.append(write_image("run_%d.png" % index, Vector2i(800, 600)))
	var bubble := append_entry(host, create_round_entry(image_paths))
	await wait_for_images(bubble, 8)
	# One column per image up to six; the seventh and eighth image share the second row.
	assert(bubble.gallery.columns == 6)
	assert(visible_tiles(bubble).size() == 8)
	assert_row_fills(bubble, visible_tiles(bubble)[0].custom_minimum_size, 6)
	teardown(host)
	pass


## The agent's own read_image result comes back as a user-role message carrying the image, with an
## "Image read: <path>" caption. That caption must not count as the user attaching the image, or every image
## read once would lose its preview on the next refresh.
static func tool_image_message_does_not_hide_the_preview_test() -> void:
	clear_images()
	var session := AgentSessionStore.create_session()
	var image_path := write_image("shot.png", Vector2i(800, 600))
	session.messages.append(UserChatMessage.with_text_and_data_url(
		StringUtils.format("Image read: {}", image_path), "data:image/png;base64,QQ=="))
	var host := add_host()
	var bubble := append_entry(host, create_image_entry(image_path), session.id)
	await wait_for_images(bubble, 1)
	assert(visible_tiles(bubble).size() == 1)
	AgentSessionStore.delete_session(session.id)
	teardown(host)
	pass


## What the filter is for: an image the user attached to their own message shows there already.
static func user_message_mentioning_the_image_hides_the_preview_test() -> void:
	clear_images()
	var session := AgentSessionStore.create_session()
	var image_path := write_image("shot.png", Vector2i(800, 600))
	session.messages.append(UserChatMessage.with_text(
		StringUtils.format("what is in ![shot.png](<{}>)?", image_path)))
	var host := add_host()
	var bubble := append_entry(host, create_image_entry(image_path), session.id)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	assert(bubble.gallery.get_child_count() == 0)
	assert(bubble.path_button.visible)
	AgentSessionStore.delete_session(session.id)
	teardown(host)
	pass


static func missing_path_shows_the_header_only_test() -> void:
	clear_images()
	var host := add_host()
	var missing_path := ProjectSettings.globalize_path(IMAGE_DIR).path_join("gone.png")
	var bubble := append_entry(host, create_image_entry(missing_path))
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	assert(bubble.gallery.get_child_count() == 0)
	assert(bubble.path_button.visible)
	teardown(host)
	pass


## A temp frame the run deleted after reading must not tear the grid apart: its tile stays, so columns and tile
## sizes keep matching what is really in the grid.
static func tile_stays_when_its_file_is_gone_test() -> void:
	clear_images()
	var host := add_host()
	var image_paths: Array[String] = [
		write_image("a.png", Vector2i(800, 600)),
		write_image("b.png", Vector2i(800, 600)),
		write_image("c.png", Vector2i(800, 600)),
	]
	var entry := create_round_entry(image_paths)
	var bubble := append_entry(host, entry)
	await wait_for_images(bubble, 3)
	var gallery_cell := visible_tiles(bubble)[0].custom_minimum_size
	assert(bubble.gallery.columns == 3)

	for image_path: String in image_paths:
		DirAccess.remove_absolute(image_path)
	bubble.refresh(entry)
	await settled()

	# One column and single-preview sizes would stack the three tiles at full width — the broken layout.
	assert(bubble.gallery.columns == 3)
	assert(visible_tiles(bubble).size() == 3)
	for tile: TextureRect in visible_tiles(bubble):
		assert(tile.custom_minimum_size == gallery_cell)
	teardown(host)
	pass


## Reading the same file twice in one round keeps one path, so the grid does not repeat it.
static func repeated_path_is_kept_once_test() -> void:
	clear_images()
	var host := add_host()
	var image_path := write_image("same.png", Vector2i(800, 600))
	var entry := create_round_entry([image_path, image_path])
	assert(entry.get_image_paths().size() == 1)
	var bubble := append_entry(host, entry)
	await wait_for_images(bubble, 1)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	assert(visible_tiles(bubble).size() == 1)
	assert(bubble.gallery.columns == 1)
	teardown(host)
	pass


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

static func create_image_entry(image_path: String, message: String = StringUtils.EMPTY) -> ChatEntry:
	var details := AgentToolResult.ui_file_details(image_path, message)
	return ChatEntry.new(ChatEntry.KIND_FILE_IMAGE_TOOL, ReadImageTool.NAME, image_path, details)


## One entry carrying every image of the round, exactly as the runtime builds it.
static func create_round_entry(image_paths: Array[String]) -> ChatEntry:
	var entry := create_image_entry(image_paths[0])
	for index in range(1, image_paths.size()):
		entry.append_image_path(image_paths[index])
	return entry


static func add_host() -> Control:
	var host := VBoxContainer.new()
	host.add_theme_constant_override("separation", Margin.ma_3)
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	return host


static func append_entry(host: Control, entry: ChatEntry, session_id: int = TEST_SESSION_ID) -> FileImageBubble:
	return ChatBubbleFactory.append(host as VBoxContainer, session_id, entry) as FileImageBubble


static func visible_tiles(bubble: FileImageBubble) -> Array[TextureRect]:
	var tiles: Array[TextureRect] = []
	for child in bubble.gallery.get_children():
		var tile := child as TextureRect
		if tile != null and tile.texture != null:
			tiles.append(tile)
	return tiles


## Image decoding happens on a worker thread, so the tiles appear a few frames after the bubble.
static func wait_for_images(bubble: FileImageBubble, expected: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for _step in 300:
		if visible_tiles(bubble).size() >= expected:
			return
		await tree.process_frame
	assert(false)
	pass


## A gallery row takes the whole width the bubble got, gaps included, rounded down to whole pixels.
static func assert_row_fills(bubble: FileImageBubble, gallery_cell: Vector2, columns: int) -> void:
	var row_width := gallery_cell.x * float(columns) + float(Margin.ma_2) * float(columns - 1)
	assert(row_width <= bubble.gallery.size.x)
	assert(row_width + float(columns) > bubble.gallery.size.x)
	pass


static func settled() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame
	pass


static func write_image(file_name: String, image_size: Vector2i) -> String:
	var image_dir := ProjectSettings.globalize_path(IMAGE_DIR)
	DirAccess.make_dir_recursive_absolute(image_dir)
	var image_path := image_dir.path_join(file_name)
	var image := Image.create_empty(image_size.x, image_size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.ORANGE)
	assert(image.save_png(image_path) == OK)
	return image_path


static func teardown(host: Control) -> void:
	host.free()
	clear_images()
	pass


static func clear_images() -> void:
	var image_dir := ProjectSettings.globalize_path(IMAGE_DIR)
	FileUtils.delete_file_or_directory(image_dir)
	pass
