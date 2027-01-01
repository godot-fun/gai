extends RefCounted

const SILENT := "res://test/cpp/silent.mp4"


func editor_native_video_fullscreen_test() -> void:
	if OSUtils.is_headless() or not DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS):
		return
	var tree := gdf.gdf_node.get_tree()
	var host := EditorWindow.new()
	gdf.gdf_node.add_child(host)
	host.present()
	host.editor.on_file_selected(ProjectSettings.globalize_path(SILENT))
	await tree.process_frame
	var viewer := (host.editor.active_view as EditorVideoView).video_viewer
	await wait_for_video(viewer)
	for mode: Window.Mode in [Window.MODE_WINDOWED, Window.MODE_MAXIMIZED]:
		host.mode = mode
		await tree.process_frame
		await tree.process_frame
		var original := Rect2i(host.position, host.size)
		assert(viewer.aspect.size == viewer.size)
		assert(viewer.toolbar.get_rect().end.y < viewer.size.y)
		viewer.player.paused = true
		viewer.fullscreen_button.pressed.emit()
		await tree.process_frame
		await tree.process_frame
		var overlay := viewer.fullscreen_window
		assert(overlay.current_screen == host.current_screen)
		assert(overlay.size == DisplayServer.screen_get_size(host.current_screen))
		var surface := overlay.get_node("VideoSurface") as TextureRect
		assert(surface.size == Vector2(overlay.size))
		# The 3:2 fixture leaves side bars on wide displays and top/bottom bars on narrow ones.
		await RenderingServer.frame_post_draw
		var frame := overlay.get_texture().get_image()
		var center := frame.get_size() / 2
		# A valid viewport texture can still be missing from the composited Windows desktop.
		if OSUtils.is_windows():
			var expected := frame.get_pixelv(center)
			var deadline := Time.get_ticks_msec() + 2000
			var sample := overlay.position + center
			while not desktop_matches_video(sample, expected) and Time.get_ticks_msec() < deadline:
				await tree.process_frame
			assert(desktop_matches_video(sample, expected))
		if frame.get_width() * 2 > frame.get_height() * 3 + 6:
			assert(frame.get_pixel(0, center.y) == Color.BLACK)
			assert(frame.get_pixel(frame.get_width() - 1, center.y) == Color.BLACK)
		elif frame.get_height() * 3 > frame.get_width() * 2 + 6:
			assert(frame.get_pixel(center.x, 0) == Color.BLACK)
			assert(frame.get_pixel(center.x, frame.get_height() - 1) == Color.BLACK)
		viewer.set_fullscreen(false)
		await tree.process_frame
		assert(host.mode == mode and Rect2i(host.position, host.size) == original)
	host.free()
	pass


func desktop_matches_video(point: Vector2i, expected: Color) -> bool:
	var actual := DisplayServer.screen_get_pixel(point)
	return absf(actual.r - expected.r) < 0.04 and absf(actual.g - expected.g) < 0.04 and absf(actual.b - expected.b) < 0.04


func editor_video_document_test() -> void:
	var directory := Workspace.get_shared_data_dir("tests/editor_video")
	DirAccess.make_dir_recursive_absolute(directory)
	var clip := directory.path_join("片段 01.MP4")
	var unsupported := directory.path_join("clip.webm")
	assert(FileUtils.copy(ProjectSettings.globalize_path(SILENT), clip) == OK)
	assert(FileUtils.write_string_to_file(unsupported, "binary placeholder") == OK)
	assert(not EditorDocument.can_open(unsupported))
	assert(not EditorDocument.can_open(directory.path_join("missing.mp4")))
	assert(EditorDocument.can_open(clip))
	var document := EditorDocument.read(clip)
	assert(document.kind == EditorDocument.Kind.VIDEO)
	assert(not document.is_text() and document.text.is_empty() and document.saved_text.is_empty())
	var before := FileAccess.get_sha256(clip)
	document.text = "ignored"
	assert(not document.is_dirty() and document.save() == OK)
	assert(FileAccess.get_sha256(clip) == before)
	document.refresh_kind()
	assert(document.text.is_empty())
	var view := EditorViewFactory.create(document)
	assert(view is EditorVideoView)
	view.free()
	pass


## Activate a real workspace row and exercise the editor's cached views, including closing a background tab.
func workspace_video_tab_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var directory := Workspace.get_shared_data_dir("tests/video_workspace")
	DirAccess.make_dir_recursive_absolute(directory)
	var clip := directory.path_join("movie.mp4")
	var note := directory.path_join("other.md")
	assert(FileUtils.copy(ProjectSettings.globalize_path(SILENT), clip) == OK)
	assert(FileUtils.write_string_to_file(note, "other") == OK)
	var prior_workspace := Setting.get_string(Workspace.SETTING_KEY)
	Setting.set_string(Workspace.SETTING_KEY, directory)
	var editor: PanelContainer = load("res://agent/app/editor/Editor.tscn").instantiate()
	gdf.gdf_node.add_child(editor)
	var files: EditorFileTree = editor.file_tree
	assert(files.reveal_path(clip))
	files.item_activated.emit()
	assert(editor.active_view is EditorVideoView)
	var view := editor.active_view as EditorVideoView
	var viewer := view.video_viewer
	await wait_for_video(viewer)
	assert(viewer.player.is_playing() and not viewer.player.paused)
	files.item_activated.emit()
	assert(editor.tabs.files.size() == 1 and editor.active_view == view)
	viewer.toggle_playback()
	viewer.seek(0.75)
	viewer.set_volume(0.32)
	viewer.fullscreen_button.pressed.emit()
	assert(viewer.fullscreen and editor.sidebar.visible and editor.toolbar_panel.visible)
	await tree.process_frame
	await tree.process_frame
	var surface := viewer.fullscreen_window.get_node("VideoSurface") as TextureRect
	assert(surface.texture == viewer.player.get_video_texture() and viewer.toolbar.visible)
	assert(viewer.player.paused and is_equal_approx(viewer.player.stream_position, 0.75))
	assert(files.reveal_path(note))
	files.item_activated.emit()
	assert(editor.active_view is EditorTextView and not viewer.has_video())
	assert(not viewer.fullscreen and editor.sidebar.visible and editor.toolbar_panel.visible)
	editor.activate_tab(editor.tabs.find_index(clip))
	await wait_for_video(viewer)
	assert(editor.active_view == view and viewer.player.paused)
	assert(is_equal_approx(viewer.player.stream_position, 0.75))
	assert(is_equal_approx(viewer.player.volume, 0.32))
	send_key(view, KEY_F11)
	assert(viewer.fullscreen)
	send_key(view, KEY_ESCAPE)
	assert(not viewer.fullscreen and editor.sidebar.visible)
	send_key(view, KEY_SPACE)
	assert(not viewer.player.paused)
	editor.activate_tab(editor.tabs.find_index(note))
	assert(not viewer.has_video())
	editor.activate_tab(editor.tabs.find_index(clip))
	await wait_for_video(viewer)
	assert(viewer.player.is_playing() and not viewer.player.paused)
	assert(viewer.player.stream_position >= 0.75 and viewer.player.stream_position < 1.0)
	viewer.seek(1.8)
	await tree.create_timer(0.6).timeout
	assert(viewer.ended)
	editor.activate_tab(editor.tabs.find_index(note))
	editor.activate_tab(editor.tabs.find_index(clip))
	await wait_for_video(viewer)
	assert(viewer.ended and viewer.player.paused)
	var stream := viewer.player.stream
	editor.on_tab_close_pressed(editor.tabs.find_index(note))
	assert(viewer.player.stream == stream and viewer.player.paused)
	viewer.toggle_playback()
	await tree.create_timer(0.15).timeout
	assert(not viewer.ended and viewer.player.stream_position > 0.0 and viewer.player.stream_position < 1.0)
	editor.on_tab_close_pressed(0)
	assert(editor.tabs.files.is_empty() and not is_instance_valid(view))
	editor.free()
	Setting.set_string(Workspace.SETTING_KEY, prior_workspace)
	pass


## An inactive tab must stay silent even when its original load completes.
func video_deactivate_during_open_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var view := EditorVideoView.new()
	view.path = SILENT
	tree.root.add_child(view)
	view.deactivate()
	tree.root.remove_child(view)
	await tree.create_timer(0.15).timeout
	assert(not view.video_viewer.has_video())
	tree.root.add_child(view)
	await wait_for_video(view.video_viewer)
	assert(view.video_viewer.player.is_playing())
	view.free()
	pass


func wait_for_video(viewer: VideoViewer) -> void:
	for frame in 300:
		if viewer.has_video():
			return
		await gdf.gdf_node.get_tree().process_frame
	assert(false, "Video did not open")
	pass


func send_key(view: EditorVideoView, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	view.get_viewport().push_input(event, true)
	event.pressed = false
	view.get_viewport().push_input(event, true)
	pass
