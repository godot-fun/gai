extends RefCounted

## FileImageBubble — one image keeps the plain preview, while the images one entry carries draw as rows of shared
## height that fill the bubble without cropping or padding.

const TEST_SESSION_ID := 987654321
const IMAGE_DIR := "user://file_image_bubble_test"


static func computer_screenshot_bubbles_test() -> void:
	clear_images()
	var host := add_host() as VBoxContainer
	var path := write_image("computer.jpg", Vector2i(1920, 1080))
	var session := AgentSession.new(TEST_SESSION_ID)
	AgentSessionStore.sessions.put(session.id, session)
	var result := AgentToolResult.ok("preview")
	result.details[ChatEntry.DETAIL_SCREENSHOT_PATH] = path
	RuntimeManager.on_tool_execution_start(session.id, "call", ComputerTool.NAME, {"actions":[{"action":"keypress","keys":["CTRL","S"]},{"action":"screenshot_window"}]})
	RuntimeManager.on_tool_execution_end(session.id, "call", ComputerTool.NAME, result)
	AgentSessionStore.sessions.remove(session.id)
	assert(session.chat_entries.size() == 2)
	var call := ChatBubbleFactory.append(host, session.id, session.chat_entries[0]) as ComputerToolBubble
	assert(call != null and call.panel_color() == Colors.sage_surface)
	assert(call.body.get_parent() is HBoxContainer)
	assert(session.chat_entries[0].body == "keypress(CTRL, S) → screenshot_window")
	assert(call.body.text == session.chat_entries[0].body)
	assert(call.body.tooltip_text == session.chat_entries[0].body)
	call.refresh(ChatEntry.new(ChatEntry.KIND_COMPUTER_TOOL, ComputerTool.NAME, "wait"))
	assert(call.body.text == "wait")
	var bubble := ChatBubbleFactory.append(host, session.id, session.chat_entries[1])
	assert(bubble is ComputerResultBubble and not bubble is ResultBubble)
	var computer := bubble as ComputerResultBubble
	assert(computer.body.text == "preview")
	session.chat_entries[1].body = "updated"
	computer.refresh(session.chat_entries[1])
	assert(computer.body.text == "updated")
	for _step in 300:
		if not bubble.find_children("*", "TextureRect", true, false).is_empty():
			break
		await host.get_tree().process_frame
	var textures := bubble.find_children("*", "TextureRect", true, false)
	assert(textures.size() == 1)
	var thumbnail := textures[0] as TextureRect
	assert(thumbnail.texture.get_size() == Vector2(1024, 576))
	assert(Image.load_from_file(path).get_size() == Vector2i(1920, 1080))
	assert(host.get_child_count() == 2)
	var browser := ChatEntry.new(ChatEntry.KIND_WEB_RESULT, BrowserTool.NAME, "page")
	assert(ChatBubbleFactory.append(host, TEST_SESSION_ID, browser) is WebResultBubble)
	var ordinary := ChatEntry.new(ChatEntry.KIND_RESULT, ComputerTool.NAME, "done")
	assert(ChatBubbleFactory.append(host, TEST_SESSION_ID, ordinary).get_script() == ResultBubble)
	var text := ChatEntry.new(ChatEntry.KIND_COMPUTER_RESULT, ChatEntry.TITLE_RESULT, "done")
	assert(ChatBubbleFactory.append(host, TEST_SESSION_ID, text) is ComputerResultBubble)
	teardown(host)
	pass


static func web_screenshot_thumbnail_test() -> void:
	clear_images()
	var host := add_host() as VBoxContainer
	for size in [Vector2i(80, 64), Vector2i(600, 2400)]:
		var path := write_image("web_%d.png" % size.x, size)
		var details := AgentToolResult.ui_web_details("page", "preview", path)
		var entry := ChatEntry.new(ChatEntry.KIND_WEB_RESULT, "page", "preview", details)
		await BubblePreview.async_add_scaled_screenshot(host, entry)
	assert(host.get_child_count() == 2)
	assert((host.get_child(0) as TextureRect).texture.get_size() == Vector2(80, 64))
	assert((host.get_child(1) as TextureRect).texture.get_size() == Vector2(256, 1024))
	teardown(host)
	pass


static func single_image_keeps_full_preview_test() -> void:
	clear_images()
	var host := add_host()
	var bubble := append_entry(host, create_image_entry(write_image("single.png", Vector2i(400, 300))))
	await wait_for_images(bubble, 1)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 1)
	assert(tiles[0].custom_minimum_size == Vector2(400.0, 300.0))
	assert(bubble.gallery.get_child_count() == 1)
	assert(bubble.path_button.visible)
	teardown(host)
	pass


static func round_of_images_draws_one_row_test() -> void:
	clear_images()
	var host := add_host()
	var image_paths: Array[String] = [
		write_image("first.png", Vector2i(800, 600)),
		write_image("second.png", Vector2i(800, 600)),
		write_image("third.png", Vector2i(800, 600)),
	]
	var bubble := append_entry(host, create_round_entry(image_paths))
	await wait_for_images(bubble, 3)

	# One bubble for the whole round, one row for its three images.
	assert(host.get_child_count() == 1)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 3)
	assert(bubble.gallery.get_child_count() == 1)
	# Same height, widths by each image's own aspect: 4:3 images share the row evenly and it fills the bubble.
	var row_height := tiles[0].custom_minimum_size.y
	for tile: TextureRect in tiles:
		assert(tile.custom_minimum_size.y == row_height)
		assert(absf(tile.custom_minimum_size.x - row_height * 800.0 / 600.0) < 1.5)
	assert_row_fills(bubble)
	# Each tile tooltips its own path, so the header path would only repeat one of them.
	assert(not bubble.path_button.visible)
	teardown(host)
	pass


## Mixed portrait and landscape images share one row height and still fill the bubble: the portrait ones get narrow
## tiles, the landscape ones wide, and nothing is cropped or padded.
static func mixed_aspect_row_fills_without_padding_test() -> void:
	clear_images()
	var host := add_host()
	var image_paths: Array[String] = [
		write_image("portrait.png", Vector2i(600, 1100)),
		write_image("landscape.png", Vector2i(1280, 800)),
		write_image("portrait_2.png", Vector2i(600, 1100)),
	]
	var bubble := append_entry(host, create_round_entry(image_paths))
	await wait_for_images(bubble, 3)

	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 3)
	var row_height := tiles[0].custom_minimum_size.y
	for tile: TextureRect in tiles:
		assert(tile.custom_minimum_size.y == row_height)
	# Each tile keeps its image's aspect, so its rect is exactly what its image is drawn at.
	assert(absf(tiles[0].custom_minimum_size.x - row_height * 600.0 / 1100.0) < 1.5)
	assert(absf(tiles[1].custom_minimum_size.x - row_height * 1280.0 / 800.0) < 1.5)
	assert(tiles[1].custom_minimum_size.x > tiles[0].custom_minimum_size.x)
	assert_row_fills(bubble)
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
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 2)
	assert(bubble.gallery.get_child_count() == 1)
	# The single preview shrinks into its row once a second image joins it.
	assert(tiles[0].custom_minimum_size == tiles[1].custom_minimum_size)
	assert_row_fills(bubble)
	assert(not bubble.path_button.visible)
	teardown(host)
	pass


static func a_row_holds_six_images_test() -> void:
	clear_images()
	var host := add_host()
	var image_paths: Array[String] = []
	for index in 8:
		image_paths.append(write_image("run_%d.png" % index, Vector2i(800, 600)))
	var bubble := append_entry(host, create_round_entry(image_paths))
	await wait_for_images(bubble, 8)
	# Six images fill the first row, the seventh and eighth start a second one.
	var rows := bubble.gallery.get_children()
	assert(rows.size() == 2)
	assert(rows[0].get_child_count() == 6)
	assert(rows[1].get_child_count() == 2)
	assert(visible_tiles(bubble).size() == 8)
	# Each row fills the width on its own: fewer images share it, so the second row is the taller one.
	var first_row_height := (rows[0].get_child(0) as TextureRect).custom_minimum_size.y
	var second_row_height := (rows[1].get_child(0) as TextureRect).custom_minimum_size.y
	assert(second_row_height > first_row_height)
	for row: Node in rows:
		assert_row_fills(bubble, row as HBoxContainer)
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
	for i in 36:
		session.messages.append(UserChatMessage.with_text_and_data_url(str(i), "data:image/png;base64,QQ=="))
	ContextImageManager.limit_images(session.messages)
	assert((session.messages[0] as UserChatMessage).first_image_data_url().is_empty())
	assert(not (session.messages[33] as UserChatMessage).first_image_data_url().is_empty())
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
	var prompt := StringUtils.format("what is in ![shot.png](<{}>)?", image_path)
	session.messages.append(UserChatMessage.with_text(prompt))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, prompt))
	var host := add_host()
	var bubble := append_entry(host, create_image_entry(image_path), session.id)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	assert(bubble.gallery == null)
	assert(bubble.path_button.visible)
	# An empty gallery must not add its VBox separation: the bubble is exactly one header tall.
	var header_only := append_entry(host, create_image_entry(image_path + ".gone"))
	await tree.process_frame
	assert(bubble.size.y == header_only.size.y)
	AgentSessionStore.delete_session(session.id)
	teardown(host)
	pass


## A browser screenshot an earlier bubble already shows is not previewed a second time when the agent reads that
## same file back, while another image read in the same round still shows.
static func screenshot_shown_earlier_hides_the_preview_test() -> void:
	clear_images()
	var session := AgentSessionStore.create_session()
	var image_path := write_image("shot.png", Vector2i(800, 600))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_WEB_RESULT, BrowserTool.NAME, "some page",
		AgentToolResult.ui_web_details(BrowserTool.NAME, "some page", image_path)))
	var other_path := write_image("other.png", Vector2i(800, 600))
	var read_entry := create_image_entry(other_path)
	read_entry.append_image_path(image_path)
	session.chat_entries.append(read_entry)

	var host := add_host()
	var bubble := append_entry(host, read_entry, session.id)
	await wait_for_images(bubble, 1)
	await settled()
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 1)
	assert(tiles[0].tooltip_text == other_path)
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
	assert(bubble.gallery == null)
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
	assert(bubble.gallery.get_child_count() == 1)
	assert(visible_tiles(bubble).size() == 3)

	for image_path: String in image_paths:
		DirAccess.remove_absolute(image_path)
	bubble.refresh(entry)
	await settled()

	# The tiles keep their row; losing the files must not turn the bubble back into single previews.
	assert(bubble.gallery.get_child_count() == 1)
	assert(visible_tiles(bubble).size() == 3)
	assert_row_fills(bubble)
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
	assert(bubble.gallery.get_child_count() == 1)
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


## A fixed-width chat list, so a row has a real width to fill instead of shrinking to its own minimum.
static func add_host() -> Control:
	var host := VBoxContainer.new()
	host.add_theme_constant_override("separation", Margin.ma_3)
	host.custom_minimum_size.x = 1200.0
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	host.size = Vector2(1200.0, 0.0)
	return host


static func append_entry(host: Control, entry: ChatEntry, session_id: int = TEST_SESSION_ID) -> FileImageBubble:
	return ChatBubbleFactory.append(host as VBoxContainer, session_id, entry) as FileImageBubble


static func visible_tiles(bubble: FileImageBubble) -> Array[TextureRect]:
	var tiles: Array[TextureRect] = []
	if bubble.gallery == null:
		return tiles
	for row: Node in bubble.gallery.get_children():
		for child in row.get_children():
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


## A row takes the whole width the bubble got, gaps included, rounded down to whole pixels.
static func assert_row_fills(bubble: FileImageBubble, row: HBoxContainer = null) -> void:
	var target := row if row != null else bubble.gallery.get_child(0) as HBoxContainer
	var row_width := float(Margin.ma_2) * float(target.get_child_count() - 1)
	for child in target.get_children():
		row_width += (child as TextureRect).custom_minimum_size.x
	assert(row_width <= bubble.gallery.size.x)
	assert(row_width + float(target.get_child_count()) > bubble.gallery.size.x)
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
	if file_name.ends_with(".jpg"):
		assert(not ComputerScreenshot.save_preview(image, image_path).is_empty())
	else:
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
