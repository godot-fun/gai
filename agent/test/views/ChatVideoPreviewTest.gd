extends RefCounted

const SAMPLE := "res://test/cpp/视频 sample.mp4"


func chat_file_and_asset_editor_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var previous := Setting.get_string(Workspace.SETTING_KEY)
	Setting.set_string(Workspace.SETTING_KEY, Workspace.get_app_dir())
	var relative := SAMPLE.trim_prefix("res://")
	var previous_editor := AgentSetting.get_workspace_editor()
	Setting.set_string(AgentSetting.WORKSPACE_EDITOR_KEY, EditorDiscovery.BUILTIN_ID)
	await FileBubble.open_file(ProjectSettings.globalize_path("res://test/cpp/silent.mp4"))
	Setting.set_string(AgentSetting.WORKSPACE_EDITOR_KEY, previous_editor)
	var host := EditorWindow.find_open_window()
	assert(host != null and host.editor.active_view is EditorVideoView)
	assert(host.editor.active_view.path.get_file() == "silent.mp4")
	assert(not VideoPreviewWindow.is_open())
	var record := "resource\tadded\t" + relative
	var entry := ChatEntry.new(ChatEntry.KIND_ASSET_DIFF, ChatEntry.TITLE_ASSET_DIFF, record)
	var bubble := AssetBubble.new()
	bubble.apply(1, entry)
	assert(relative in bubble.markdown_label.get_parsed_text())
	assert(bubble.find_children("*", "ImageGallery", true, false).is_empty())
	bubble.markdown_label.meta_clicked.emit(relative)
	assert(host.editor.active_view is EditorVideoView)
	assert(EditorDocument.same_path(host.editor.active_view.path, SAMPLE))
	assert(not VideoPreviewWindow.is_open())
	bubble.free()
	host.free()
	Setting.set_string(Workspace.SETTING_KEY, previous)
	pass


func chat_video_cover_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	clear_test_cover(SAMPLE)
	var host := VBoxContainer.new()
	host.size = Vector2(540, 0)
	gdf.gdf_node.add_child(host)
	var previous := AgentSetting.get_markdown_enabled()
	Setting.set_bool(AgentSetting.MARKDOWN_ENABLED_KEY, true)
	var markdown := "[clip](<%s>) ![same](<%s>)" % [SAMPLE, SAMPLE]
	var entry := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, markdown)
	var reply := ChatBubbleFactory.append(host, 1, entry)
	var user := ChatBubbleFactory.append(host, 1, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, markdown))
	var label: MarkdownRichTextLabel = reply.markdown_label
	assert(label.images.size() == 2 and label.images[0].url == SAMPLE and label.images[1].url == SAMPLE)
	assert(label.image_textures.size() == 1)
	assert(not VideoPreviewWindow.is_open())
	await wait_for_inline_cover(label, SAMPLE)
	await wait_for_inline_cover(user.markdown_label, SAMPLE)
	var cover := label.image_textures[SAMPLE]
	entry.body += "\nstream delta"
	reply.refresh(entry)
	assert(label.image_textures[SAMPLE] == cover)
	entry.body = "Edited [clip](<%s>)" % SAMPLE
	reply.refresh(entry)
	await wait_for_inline_cover(label, SAMPLE)
	label.meta_clicked.emit(SAMPLE)
	await check_preview()
	entry.body = "no video"
	reply.refresh(entry)
	assert(label.images.is_empty() and label.image_textures.is_empty())
	host.free()
	Setting.set_bool(AgentSetting.MARKDOWN_ENABLED_KEY, previous)
	pass


func chat_video_replaced_during_load_test() -> void:
	clear_test_cover(SAMPLE)
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "[clip](<%s>)" % SAMPLE, true)
	var other := "res://test/cpp/silent.mp4"
	MarkdownHelper.update_rich_text_label_text(label, "![next](%s)" % other, true)
	await wait_for_inline_cover(label, other)
	assert(label.images.size() == 1 and not label.image_textures.has(SAMPLE))
	label.free()
	var result := MarkdownParser.to_bbcode("`[code](clip.mp4)` [web](https://example.com/clip.mp4)")
	assert(result.image_urls.is_empty())
	pass


## A hit must survive a missing source and an in-place replacement.
## Only deleting the PNG forces this test to decode the new file.
func video_thumbnail_cache_test() -> void:
	var folder := Workspace.get_shared_data_dir("tests/cover_cache")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("cached.mp4")
	assert(FileUtils.copy(SAMPLE, path) == OK)
	var cached := CacheManager.get_video_cover_cache_path(path)
	assert(cached.get_file() == path.sha256_text() + ".png")
	assert(cached != CacheManager.get_video_cover_cache_path(folder.path_join("other/cached.mp4")))
	clear_test_cover(path)
	var first := await VideoThumbnailCache.async_load_image(path)
	assert(first != null and FileAccess.file_exists(cached))
	# The normalized path must find the PNG even when the original video is offline.
	assert(DirAccess.remove_absolute(path) == OK)
	var offline := await VideoThumbnailCache.async_load_image(folder.path_join("./cached.mp4"))
	assert(offline != null and offline.get_size() == first.get_size())
	# A new load must see a replaced PNG even while the original image is still live.
	var marker := Image.create_empty(7, 5, false, Image.FORMAT_RGB8)
	assert(marker.save_png(cached) == OK)
	var restored := await VideoThumbnailCache.async_load_image(path)
	assert(restored != null and restored.get_size() == Vector2i(7, 5))
	assert(FileUtils.copy("res://test/cpp/silent.mp4", path) == OK)
	assert(CacheManager.get_video_cover_cache_path(path) == cached)
	var hit := await VideoThumbnailCache.async_load_image(path)
	assert(hit != null and hit.get_size() == restored.get_size())
	clear_test_cover(path)
	var replacement := await VideoThumbnailCache.async_load_image(path)
	assert(replacement != null and replacement.get_size() != restored.get_size())
	assert(Image.load_from_file(cached).get_size() == replacement.get_size())
	DirAccess.remove_absolute(path)
	clear_test_cover(path)
	assert(await VideoThumbnailCache.async_load_image(path) == null)
	assert(not FileAccess.file_exists(cached))
	pass


func video_thumbnail_empty_png_test() -> void:
	var path := FileUtils.normalize_path(SAMPLE)
	clear_test_cover(path)
	var png := CacheManager.get_video_cover_cache_path(path)
	DirAccess.make_dir_recursive_absolute(png.get_base_dir())
	assert(FileUtils.write_string_to_file(png, "") == OK)
	assert(FileAccess.file_exists(png) and FileAccess.get_size(png) == 0)
	var image := await VideoThumbnailCache.async_load_image(path)
	assert(image != null and image.get_size() == Vector2i(96, 64))
	assert(Image.load_from_file(png).get_size() == Vector2i(96, 64))
	clear_test_cover(path)
	pass


func clear_test_cover(path: String) -> void:
	path = FileUtils.normalize_path(path)
	var png := CacheManager.get_video_cover_cache_path(path)
	if FileAccess.file_exists(png):
		assert(DirAccess.remove_absolute(png) == OK)
	pass


func chat_missing_video_cover_test() -> void:
	var path := Workspace.get_shared_data_dir("tests/missing-video.mp4")
	var bubble := FileBubble.new()
	var details: Dictionary[String, String] = {ChatEntry.DETAIL_FILE_PATH: path}
	bubble.apply(1, ChatEntry.new(ChatEntry.KIND_FILE_TOOL, "video", "", details))
	assert(bubble.find_children("*", "LinkButton", true, false).size() == 1)
	assert(bubble.find_children("*", "ImageGallery", true, false).is_empty())
	bubble.free()
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "[missing](<%s>)" % path, true)
	await ExecutorHelper.async_execute(func() -> bool: return true)
	await gdf.gdf_node.get_tree().process_frame
	assert(label.images[0].url == path and label.image_textures[path] != null)
	label.free()
	pass


func wait_for_inline_cover(label: MarkdownRichTextLabel, url: String) -> void:
	for frame in 300:
		await gdf.gdf_node.get_tree().process_frame
		var texture := label.image_textures.get(url) as Texture2D
		if texture != null:
			assert(texture.get_size() == Vector2(96, 64))
			return
	assert(false, "Timed out loading Markdown video cover")
	pass


func markdown_cover_click_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := gdf.gdf_node.get_tree()
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "[clip](<%s>)" % SAMPLE, true)
	label.size = Vector2(480, 200)
	gdf.gdf_node.add_child(label)
	await wait_for_inline_cover(label, SAMPLE)
	await tree.process_frame
	var frame := label.image_textures[SAMPLE].get_image()
	var center := frame.get_size() / 2
	assert(frame.get_pixelv(center).r > 0.95)
	for pressed: bool in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = label.global_position + Vector2(center.x, label.get_content_height() - center.y)
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		label.get_viewport().push_input(mouse, true)
	await check_preview()
	label.free()
	pass


func chat_markdown_preview_test() -> void:
	await gdf.gdf_node.get_tree().process_frame
	var absolute := FileUtils.normalize_path(SAMPLE)
	var file_url := "file:///" + absolute.trim_prefix("/").replace(" ", "%20")
	for target: String in [SAMPLE, file_url, absolute, SAMPLE.get_file()]:
		var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "", true)
		label.document_path = absolute.get_base_dir().path_join("readme.md")
		MarkdownHelper.update_rich_text_label_text(label, "![clip](<%s>)" % target, true)
		await wait_for_inline_cover(label, target)
		label.meta_clicked.emit(target)
		await check_preview()
		label.free()
	pass


## Rendering a bare name must finish synchronously without discovering the nested file.
func chat_video_search_on_click_test() -> void:
	var directory := Workspace.get_shared_data_dir("tests/video_search_on_click")
	var relative := "media/nested.mp4"
	var path := directory.path_join(relative)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	assert(FileUtils.copy(SAMPLE, path) == OK)
	clear_test_cover(path)
	var previous := Setting.get_string(Workspace.SETTING_KEY)
	Setting.set_string(Workspace.SETTING_KEY, directory)
	var name := relative.get_file()
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "[clip](%s)" % name, true)
	var icon := label.image_textures[name]
	var pending := label.has_meta(MarkdownRender.media_loading_meta_key(name))
	await ExecutorHelper.async_execute(func() -> bool: return true)
	var cached := FileAccess.file_exists(CacheManager.get_video_cover_cache_path(path))
	label.meta_clicked.emit(name)
	for frame in 300:
		if VideoPreviewWindow.is_open():
			break
		await gdf.gdf_node.get_tree().process_frame
	MarkdownHelper.update_rich_text_label_text(label, "[clip](%s)" % relative, true)
	Setting.set_string(Workspace.SETTING_KEY, previous)
	assert(not pending and not cached)
	assert(icon == IconStyle.tinted(Icons.MDI_PLAY_CIRCLE, Colors.secondary_text, ControlSize.icon_lg))
	await check_preview(path)
	await wait_for_inline_cover(label, relative)
	label.free()
	clear_test_cover(path)
	DirAccess.remove_absolute(path)
	pass


## A bare video name still resolves in a subfolder when the file exceeds the Markdown text search limit.
func chat_large_video_link_test() -> void:
	var directory := Workspace.get_shared_data_dir("tests/large_video_link")
	var path := directory.path_join("media/large.mp4")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null and file.resize(FileUtils.BYTES_PER_MB + 1) == OK)
	file.close()
	var previous := Setting.get_string(Workspace.SETTING_KEY)
	Setting.set_string(Workspace.SETTING_KEY, directory)
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "[clip](large.mp4)", true)
	var found := await MarkdownHelper.async_search_link_file("large.mp4", label)
	Setting.set_string(Workspace.SETTING_KEY, previous)
	label.free()
	DirAccess.remove_absolute(path)
	assert(found == path)
	pass


func chat_video_fallback_test() -> void:
	assert(MarkdownHelper.resolve_local_link("https://example.org/video.mp4").is_empty())
	assert(not VideoHelper.can_play("unsupported.webm"))
	assert(not VideoHelper.can_play("sample.png"))
	assert(not VideoPreviewWindow.is_open())
	pass


func check_preview(expected_path: String = SAMPLE) -> void:
	var tree := gdf.gdf_node.get_tree()
	for frame in 300:
		if VideoPreviewWindow.is_open():
			break
		await tree.process_frame
	var previews := tree.get_nodes_in_group(VideoPreviewWindow.GROUP_NAME)
	assert(previews.size() == 1)
	var window := previews[0] as VideoPreviewWindow
	var player := window.video_viewer.player
	assert(window.visible and player.is_playing())
	assert(EditorDocument.same_path(player.stream.file, expected_path))
	window.close_requested.emit()
	assert(player.stream == null)
	await tree.process_frame
	assert(not VideoPreviewWindow.is_open())
	pass
