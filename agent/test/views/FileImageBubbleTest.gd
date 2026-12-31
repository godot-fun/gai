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
	var result := AgentToolResult.ok("preview", AgentToolResult.ui_image_details(ChatEntry.TITLE_RESULT, "preview", path))
	RuntimeManager.on_tool_execution_start(session.id, "call", ComputerTool.NAME, {"actions":[{"action":"keypress","keys":["CTRL","S"]},{"action":"screenshot_window"}]})
	RuntimeManager.on_tool_execution_end(session.id, "call", ComputerTool.NAME, result)
	AgentSessionStore.sessions.remove(session.id)
	assert(session.chat_entries.size() == 2)
	var call := ChatBubbleFactory.append(host, session.id, session.chat_entries[0]) as ComputerToolBubble
	assert(call != null and call.panel_color() == Colors.sage_surface)
	assert(call.body.get_parent() is HBoxContainer)
	assert(session.chat_entries[0].body == "keypress(CTRL, S) → screenshot_window(0)")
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
	await wait_for_gallery(computer.gallery, 1)
	var textures := bubble.find_children("*", "TextureRect", true, false)
	assert(textures.size() == 1)
	var thumbnail := textures[0] as TextureRect
	assert(thumbnail.texture.get_size() == Vector2(1920, 1080))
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
		var details := AgentToolResult.ui_image_details("page", "preview", path)
		var entry := ChatEntry.new(ChatEntry.KIND_WEB_RESULT, "page", "preview", details)
		var bubble := ChatBubbleFactory.append(host, TEST_SESSION_ID, entry) as WebResultBubble
		await wait_for_gallery(bubble.gallery, 1)
		var tile := bubble.gallery.tiles[path]
		var expected := Vector2(80, 64) if size.x == 80 else Vector2(0.25, 1) * UserChatMessage.IMAGE_MAX_EDGE
		assert(tile.texture.get_size() == expected)
		assert(tile.size == expected)
	teardown(host)
	pass


static func wait_for_gallery(gallery: ImageGallery, count: int) -> void:
	for _frame in 300:
		await (Engine.get_main_loop() as SceneTree).process_frame
		var loaded := 0
		for tile: TextureRect in gallery.tiles.values():
			if tile.texture != null:
				loaded += 1
		if loaded == count:
			await settled()
			return
	assert(false, "Timed out loading image previews")
	pass


## Exercise the live chat signal path as well as a rebuild from the saved entries.
static func action_group_live_bubbles_test() -> void:
	clear_images()
	var host := add_host()
	var container := MarginContainer.new()
	host.add_child(container)
	var view := AgentChatView.new()
	AgentEvents.events.chat_entry_add.connect(view.on_chat_entry_add)
	AgentEvents.events.chat_entry_update.connect(view.on_chat_entry_update)
	for tool: String in [BrowserTool.NAME, ComputerTool.NAME]:
		var session := AgentSessionStore.create_session()
		AgentSessionManager.add_session_index(session)
		RuntimeManager.get_or_create_runtime(session.id)
		var list := view.chat_list_cache.show(session.id, container)
		var action := {"action": "click", "ref": "e1"} if tool == BrowserTool.NAME else {"action": "wait"}
		var args: Dictionary[String, Variant] = {"actions": [action]}
		for i in 3:
			if i > 0:
				RuntimeManager.on_turn_start(session.id)
				RuntimeManager.on_message_update(session.id, "step ", OpenAiClient.STREAM_KIND_REASONING)
				assert(list.get_child_count() == 3)
				RuntimeManager.on_message_update(session.id, str(i), OpenAiClient.STREAM_KIND_REASONING)
				if i == 2:
					await view.chat_bubble_flusher.flush()
					assert((list.get_child(2) as ThinkingBubble).body.text == "step 1\n\nstep 2")
			var path := write_image("%s_%d.png" % [tool, i], Vector2i(640, 360))
			var details := AgentToolResult.ui_image_details(tool, str(i), path)
			var result := AgentToolResult.error(str(i), details) if i == 1 else AgentToolResult.ok(str(i), details)
			if tool == BrowserTool.NAME:
				result.details[ChatEntry.DETAIL_SUMMARY] = "click(Tab %d)" % i
			RuntimeManager.on_tool_execution_start(session.id, str(i), tool, args)
			if i == 0:
				assert(list.get_child_count() == 1)
				if tool == BrowserTool.NAME:
					assert((list.get_child(0) as WebToolBubble).summary.text == "click")
			RuntimeManager.on_tool_execution_end(session.id, str(i), tool, result)
		await view.chat_bubble_flusher.flush()
		assert(list.get_child_count() == 3)
		assert((list.get_child(2) as ThinkingBubble).body.text == "step 1\n\nstep 2")
		assert(not RuntimeManager.is_stop_requested(session.id))
		var summary := list.get_child(0).find_children("*", "LineEdit", true, false)[0] as LineEdit
		var expected := "click(Tab 0) › click(Tab 1) › click(Tab 2)" if tool == BrowserTool.NAME else "wait → wait → wait"
		assert(summary.text == expected)
		if tool == BrowserTool.NAME:
			assert(summary.tooltip_text == expected)
		var bubble := list.get_child(1) as ImageResultBubble
		await wait_for_gallery(bubble.gallery, 3)
		assert(bubble.body.text == "1\n\n2")
		var saved := session.deep_clone()
		view.chat_list_cache.remove(session.id)
		var rebuilt := view.chat_list_cache.show(session.id, container)
		for entry: ChatEntry in saved.chat_entries:
			view.chat_list_cache.append_entry(session.id, entry)
		assert(rebuilt.get_child_count() == 3)
		assert((rebuilt.get_child(2) as ThinkingBubble).body.text == "step 1\n\nstep 2")
		if tool == BrowserTool.NAME:
			assert((rebuilt.get_child(0) as WebToolBubble).summary.text == expected)
		await wait_for_gallery((rebuilt.get_child(1) as ImageResultBubble).gallery, 3)
		RuntimeManager.remove_runtime(session.id)
		AgentSessionManager.remove_session_index(session.id)
		AgentSessionStore.delete_session(session.id)
	AgentEvents.events.chat_entry_add.disconnect(view.on_chat_entry_add)
	AgentEvents.events.chat_entry_update.disconnect(view.on_chat_entry_update)
	teardown(host)
	pass


static func screenshot_group_refresh_and_resize_test() -> void:
	clear_images()
	for kind: String in [ChatEntry.KIND_WEB_RESULT, ChatEntry.KIND_COMPUTER_RESULT]:
		var host := add_host() as VBoxContainer
		var entry := ChatEntry.new(kind, "preview", "First")
		var bubble := ChatBubbleFactory.append(host, TEST_SESSION_ID, entry) as ImageResultBubble
		var gallery := bubble.gallery
		assert(not gallery.visible)
		var paths: Array[String] = []
		for i in 4:
			var path := write_image("shot_%d.png" % i, Vector2i(1280, 720))
			paths.append(path)
			entry.append_action_result("Result %d" % i, path)
			bubble.refresh(entry)
			if i == 0:
				await wait_for_gallery(gallery, 1)
				DirAccess.remove_absolute(path)
		await wait_for_gallery(gallery, 4)
		assert(bubble.body.text.ends_with("Result 3") and bubble.view_button.visible)
		assert(gallery.tiles.keys() == paths)
		var first := gallery.tiles[paths[0]]
		assert(first.texture.get_size() == Vector2(1280, 720))
		await check_preview(gallery.tiles[paths[2]], Vector2(1280, 720))
		await check_preview(first, Vector2(1280, 720))
		var gap := Margin.ma_2
		host.custom_minimum_size.x = 0
		for columns in [3, 2, 1, 3]:
			host.size.x = columns * (ControlSize.image_md + gap) + ControlSize.image_xs
			await settled()
			for index in 4:
				var tile := gallery.tiles[paths[index]]
				var cell := Vector2(index % columns, floorf(float(index) / columns))
				assert(tile.size == first.size)
				assert(tile.position == cell * (first.size + Vector2.ONE * gap))
			assert(gallery.custom_minimum_size.y == gallery.tiles[paths[3]].get_rect().end.y)
		host.size.x = 3840
		await settled()
		assert(gallery.tiles[paths[3]].position == Vector2(0, first.size.y + gap))
		assert(first.size == gallery.tiles[paths[3]].size)
		entry.append_action_result("Missing", paths[0] + ".gone")
		bubble.refresh(entry)
		assert(gallery.tiles.size() == 4)
		teardown(host)
	pass


## A click opens the original while it exists, then falls back to the cached tile after eviction.
static func check_preview(tile: TextureRect, expected: Vector2) -> void:
	var tree := tile.get_tree()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	tile.gui_input.emit(click)
	for _frame in 300:
		var window := tree.get_first_node_in_group(ImagePreviewWindow.GROUP_NAME) as ImagePreviewWindow
		if window != null:
			assert(window.image_viewer.get_texture().get_size() == expected)
			window.free()
			return
		await tree.process_frame
	assert(false, "Screenshot preview did not open")
	pass


static func single_image_keeps_full_preview_test() -> void:
	clear_images()
	var host := add_host()
	var bubble := append_entry(host, create_image_entry(write_image("single.png", Vector2i(400, 300))))
	await wait_for_gallery(bubble.gallery, 1)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 1)
	assert(tiles[0].size == Vector2(400.0, 300.0))
	assert(tiles[0].position == Vector2.ZERO)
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
	await wait_for_gallery(bubble.gallery, 3)

	# One bubble for the whole round, one row for its three images.
	assert(host.get_child_count() == 1)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 3)
	# Same height, widths by each image's own aspect: 4:3 images share the row evenly and it fills the bubble.
	var row_height := tiles[0].size.y
	for tile: TextureRect in tiles:
		assert(tile.size.y == row_height)
		assert(absf(tile.size.x - row_height * 800.0 / 600.0) < 1.5)
	assert_row_fills(tiles, bubble.gallery.size.x)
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
	await wait_for_gallery(bubble.gallery, 3)

	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 3)
	var row_height := tiles[0].size.y
	for tile: TextureRect in tiles:
		assert(tile.size.y == row_height)
	# Each tile keeps its image's aspect, so its rect is exactly what its image is drawn at.
	assert(absf(tiles[0].size.x - row_height * 600.0 / 1100.0) < 1.5)
	assert(absf(tiles[1].size.x - row_height * 1280.0 / 800.0) < 1.5)
	assert(tiles[1].size.x > tiles[0].size.x)
	assert_row_fills(tiles, bubble.gallery.size.x)
	teardown(host)
	pass


## A read that arrives later joins the entry, and the refresh only loads the image it brought.
static func refresh_adds_only_the_new_image_test() -> void:
	clear_images()
	var host := add_host()
	var entry := create_image_entry(write_image("first.png", Vector2i(800, 600)))
	var bubble := append_entry(host, entry)
	await wait_for_gallery(bubble.gallery, 1)
	assert(visible_tiles(bubble)[0].size == Vector2(800.0, 600.0))

	entry.append_image_path(write_image("second.png", Vector2i(800, 600)))
	bubble.refresh(entry)
	await wait_for_gallery(bubble.gallery, 2)
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 2)
	# The single preview shrinks into its row once a second image joins it.
	assert(tiles[0].size == tiles[1].size)
	assert_row_fills(tiles, bubble.gallery.size.x)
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
	await wait_for_gallery(bubble.gallery, 8)
	# Six images fill the first row, the seventh and eighth start a second one.
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 8)
	assert(tiles[6].position.y == tiles[0].size.y + Margin.ma_2)
	assert(tiles[6].size.y > tiles[0].size.y)
	assert_row_fills(tiles.slice(0, 6), bubble.gallery.size.x)
	assert_row_fills(tiles.slice(6), bubble.gallery.size.x)
	teardown(host)
	pass


static func gallery_drops_three_oldest_images_test() -> void:
	clear_images()
	var paths: Array[String] = []
	for index in 13:
		paths.append(write_image("recent_%d.png" % index, Vector2i(160, 90)))
	for kind: String in [ChatEntry.KIND_FILE_IMAGE_TOOL, ChatEntry.KIND_WEB_RESULT, ChatEntry.KIND_COMPUTER_RESULT]:
		var host := add_host() as VBoxContainer
		var entry := ChatEntry.new(kind, "preview")
		for path: String in paths.slice(0, 12):
			entry.append_image_path(path)
		var bubble := ChatBubbleFactory.append(host, TEST_SESSION_ID, entry)
		var gallery := (bubble as FileImageBubble).gallery if bubble is FileImageBubble else (bubble as ImageResultBubble).gallery
		var original := gallery.tiles.values()
		assert(original.size() == 12)
		entry.append_image_path(paths[12])
		bubble.refresh(entry)
		for index in 3:
			assert(not is_instance_valid(original[index]))
		await wait_for_gallery(gallery, 10)
		bubble.refresh(entry)
		assert(gallery.tiles.keys() == paths.slice(3))
		assert(gallery.tiles[paths[3]] == original[3])
		assert(original[3].position == Vector2.ZERO)
		assert(gallery.get_child_count() == 10)
		assert(gallery.tiles[paths[12]].get_rect().end.y == gallery.custom_minimum_size.y)
		if bubble is FileImageBubble:
			# Once only one preview remains, its link must no longer point to the first evicted file.
			for index in 9:
				entry.append_image_path(paths[index] + ".gone")
			bubble.refresh(entry)
			assert(gallery.tiles.keys() == [paths[12]])
			assert(bubble.path_button.visible and bubble.path_button.text == paths[12])
		host.free()
	clear_images()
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
	await wait_for_gallery(bubble.gallery, 1)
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
	assert(not bubble.gallery.visible and bubble.gallery.tiles.is_empty())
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
		AgentToolResult.ui_image_details(BrowserTool.NAME, "some page", "earlier.png")))
	session.chat_entries[0].append_action_result("next page", image_path)
	var other_path := write_image("other.png", Vector2i(800, 600))
	var read_entry := create_image_entry(other_path)
	read_entry.append_image_path(image_path)
	session.chat_entries.append(read_entry)

	var host := add_host()
	var bubble := append_entry(host, read_entry, session.id)
	await wait_for_gallery(bubble.gallery, 1)
	await settled()
	var tiles := visible_tiles(bubble)
	assert(tiles.size() == 1)
	assert(tiles[0].tooltip_text == other_path)
	assert(bubble.path_button.visible)
	AgentSessionStore.delete_session(session.id)
	teardown(host)
	pass


static func only_the_read_next_to_a_screenshot_hides_its_preview_test() -> void:
	clear_images()
	var session := AgentSessionStore.create_session()
	var path := write_image("shared.png", Vector2i(400, 300))
	var first := create_image_entry(path)
	var second := create_image_entry(path, "image encoding failed")
	var screenshot := ChatEntry.new(ChatEntry.KIND_COMPUTER_RESULT, ComputerTool.NAME)
	screenshot.append_image_path(path)
	session.chat_entries.append(first)
	session.chat_entries.append(second)
	session.chat_entries.append(screenshot)
	var host := add_host()
	var first_bubble := append_entry(host, first, session.id)
	var second_bubble := append_entry(host, second, session.id)
	await wait_for_gallery(first_bubble.gallery, 1)
	assert(not second_bubble.gallery.visible and second_bubble.path_button.visible)
	AgentSessionStore.delete_session(session.id)
	teardown(host)
	pass


static func missing_path_shows_the_header_only_test() -> void:
	clear_images()
	var host := add_host()
	var missing_path := ProjectSettings.globalize_path(IMAGE_DIR).path_join("gone.png")
	var bubble := append_entry(host, create_image_entry(missing_path))
	assert(bubble.path_button.text == missing_path)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	assert(not bubble.gallery.visible and bubble.gallery.tiles.is_empty())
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
	await wait_for_gallery(bubble.gallery, 3)
	assert(visible_tiles(bubble).size() == 3)
	assert_row_fills(visible_tiles(bubble), bubble.gallery.size.x)

	for image_path: String in image_paths:
		DirAccess.remove_absolute(image_path)
	bubble.refresh(entry)
	await settled()

	# The tiles keep their row; losing the files must not turn the bubble back into single previews.
	assert(visible_tiles(bubble).size() == 3)
	assert_row_fills(visible_tiles(bubble), bubble.gallery.size.x)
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
	await wait_for_gallery(bubble.gallery, 1)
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
	var details := AgentToolResult.ui_image_details(ReadImageTool.NAME, StringUtils.EMPTY, image_path, message)
	return ChatEntry.new(ChatEntry.KIND_FILE_IMAGE_TOOL, ReadImageTool.NAME, StringUtils.EMPTY, details)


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
	return bubble.gallery.tiles.values().filter(func(tile: TextureRect) -> bool: return tile.visible)


## A row takes the whole width the bubble got, gaps included, rounded down to whole pixels.
static func assert_row_fills(row: Array[TextureRect], width: float) -> void:
	var x := 0.0
	for tile in row:
		assert(tile.position == Vector2(x, row[0].position.y))
		x += tile.size.x + Margin.ma_2
	var end := row[-1].get_rect().end.x
	assert(end <= width and end + row.size() > width)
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
