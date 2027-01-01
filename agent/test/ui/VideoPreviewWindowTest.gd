## Exercise the same MP4s as the native playback tests through real Godot controls.
extends RefCounted

const SILENT := "res://test/cpp/silent.mp4"
const WITH_AUDIO := "res://test/cpp/视频 sample.mp4"


func VideoViewer_controls_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var viewer := VideoViewer.new()
	gdf.gdf_node.add_child(viewer)
	assert(not viewer.show_video(null))
	assert(viewer.play_button.disabled and not viewer.progress_slider.editable)
	assert(viewer.show_video(await VideoHelper.async_create_stream(WITH_AUDIO)))
	var player := viewer.player
	assert(player.is_playing() and not player.paused)
	assert(viewer.progress_slider.editable and is_equal_approx(viewer.progress_slider.max_value, 2.0))
	viewer.volume_slider.value = 0.37
	assert(is_equal_approx(player.volume, 0.37))
	viewer.volume_button.pressed.emit()
	assert(is_zero_approx(player.volume) and is_zero_approx(viewer.volume_slider.value))
	viewer.volume_button.pressed.emit()
	assert(is_equal_approx(player.volume, 0.37))
	var deadline := Time.get_ticks_msec() + 1500
	while viewer.progress_slider.value <= 0.0 and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert(is_equal_approx(viewer.aspect.ratio, 1.5))
	assert(viewer.progress_slider.value > 0.0)
	viewer.play_button.pressed.emit()
	assert(player.paused)
	var slider := viewer.progress_slider
	slider.drag_started.emit()
	slider.value = 0.4
	slider.value = 1.2
	slider.drag_ended.emit(true)
	await tree.create_timer(0.15).timeout
	assert(player.paused and is_equal_approx(player.stream_position, 1.2))
	assert(viewer.time_label.text == "00:01 / 00:02")
	viewer.play_button.pressed.emit()
	assert(not player.paused)
	slider.drag_started.emit()
	assert(player.paused)
	slider.value = 0.5
	slider.drag_ended.emit(true)
	await tree.create_timer(0.15).timeout
	assert(not player.paused and player.stream_position > 0.5)
	viewer.clear_video()
	assert(not viewer.has_video() and not player.is_playing())
	assert(not viewer.is_processing() and not slider.editable)
	viewer.free()
	pass


## With matching aspect ratios the picture fills the entire viewport, including behind the controls.
## Check the shared texture, black backdrop and overlay independently.
## Hiding the controls must leave the video rectangle unchanged.
func VideoViewer_fullscreen_overlay_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var viewer := VideoViewer.new()
	gdf.gdf_node.add_child(viewer)
	viewer.size = Vector2(960, 640)
	assert(viewer.show_video(await VideoHelper.async_create_stream(SILENT)))
	await tree.process_frame
	await tree.process_frame
	var video_rect := Rect2(Vector2.ZERO, viewer.size)
	assert(viewer.aspect.get_rect() == video_rect and viewer.player.get_rect() == video_rect)
	assert(video_rect.encloses(viewer.toolbar.get_rect()))
	assert(viewer.toolbar.position.x > 0 and viewer.toolbar.get_rect().end.y < viewer.size.y)
	var style := viewer.toolbar.get_theme_stylebox("panel") as StyleBoxFlat
	assert(style.bg_color.a > 0.0 and style.bg_color.a < 1.0)
	var delay := VideoViewer.HIDE_DELAY + VideoViewer.FADE_DURATION + 0.1
	viewer.update_overlay(delay)
	assert(not viewer.toolbar.visible)
	await tree.process_frame
	assert(viewer.player.get_rect() == video_rect)
	var hover := InputEventMouseMotion.new()
	hover.relative = Vector2.RIGHT
	viewer.aspect.gui_input.emit(hover)
	assert(viewer.toolbar.visible and viewer.toolbar.modulate.a == 1.0)
	viewer.set_fullscreen(true)
	if OSUtils.is_headless():
		viewer.fullscreen_window.size = Vector2i(1280, 720)
	await tree.process_frame
	await tree.process_frame
	var whole := viewer.fullscreen_window.get_visible_rect()
	var surface := viewer.fullscreen_window.get_node("VideoSurface") as TextureRect
	var backdrop := viewer.fullscreen_window.get_node("Backdrop") as ColorRect
	assert(backdrop.color == Color.BLACK and backdrop.get_rect() == whole)
	assert(backdrop.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(backdrop.get_index() < surface.get_index() and surface.get_index() < viewer.toolbar.get_index())
	var panel := viewer.toolbar.get_theme_stylebox("panel") as StyleBoxFlat
	assert(panel.bg_color.a > 0.0 and panel.bg_color.a < 1.0)
	assert(surface.get_rect() == whole and surface.texture == viewer.player.get_video_texture())
	assert(viewer.toolbar.visible and whole.encloses(viewer.toolbar.get_rect()))
	assert(viewer.toolbar.get_rect().end.y < whole.size.y)
	viewer.on_drag_started()
	viewer.update_overlay(delay)
	assert(viewer.toolbar.visible)
	viewer.on_drag_ended(false)
	viewer.toggle_playback()
	viewer.update_overlay(delay)
	assert(viewer.toolbar.visible and viewer.player.paused)
	viewer.toggle_playback()
	viewer.update_overlay(delay)
	assert(not viewer.toolbar.visible)
	assert(backdrop.visible and backdrop.get_rect() == whole)
	await tree.process_frame
	assert(surface.get_rect() == whole)
	var motion := InputEventMouseMotion.new()
	motion.position = whole.get_center()
	viewer.fullscreen_window.window_input.emit(motion)
	assert(not viewer.toolbar.visible)
	motion.relative = Vector2(1, 0)
	viewer.fullscreen_window.window_input.emit(motion)
	assert(viewer.toolbar.visible and viewer.toolbar.modulate.a == 1.0)
	viewer.size = Vector2(1200, 640)
	await tree.process_frame
	await tree.process_frame
	assert(surface.get_rect() == whole)
	viewer.set_fullscreen(false)
	await tree.process_frame
	assert(viewer.aspect.size == viewer.size and viewer.toolbar.visible)
	assert(viewer.toolbar.position.x > 0 and viewer.toolbar.get_rect().end.y < viewer.size.y)
	assert(viewer.fullscreen_window == null and viewer.toolbar.get_parent() == viewer)
	viewer.free()
	pass


func VideoViewer_replay_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var viewer := VideoViewer.new()
	assert(viewer.show_video(await VideoHelper.async_create_stream(SILENT)))
	gdf.gdf_node.add_child(viewer)
	await tree.process_frame
	assert(viewer.player.is_playing())
	assert(viewer.play_button.tooltip_text == I18n.t("video_preview.pause"))
	viewer.seek(1.8)
	await tree.create_timer(0.6).timeout
	assert(viewer.ended and not viewer.player.is_playing())
	assert(is_equal_approx(viewer.progress_slider.value, 2.0))
	viewer.play_button.pressed.emit()
	assert(not viewer.ended and viewer.player.is_playing())
	assert(viewer.player.stream_position < 0.1)
	viewer.free()
	pass


## Route actual pointer events through the preview viewport to check slider hit testing and signal order.
func VideoPreviewWindow_pointer_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var window := await VideoPreviewWindow.show_window(SILENT)
	var viewer := window.video_viewer
	await tree.process_frame
	await tree.process_frame
	var rect := viewer.progress_slider.get_global_rect()
	var start := rect.get_center()
	var finish := start + Vector2(rect.size.x * 0.25, 0.0)
	window.push_input(mouse_button(start, true), true)
	assert(viewer.dragging and viewer.player.paused)
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.relative = finish - start
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	window.push_input(motion, true)
	assert(absf(viewer.player.stream_position - 1.5) < 0.1)
	window.push_input(mouse_button(finish, false), true)
	assert(not viewer.dragging and not viewer.player.paused)
	window.on_close_requested()
	await tree.process_frame
	pass


func VideoPreviewWindow_fullscreen_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var window := await VideoPreviewWindow.show_window(ProjectSettings.globalize_path(SILENT), "Preview")
	assert(window != null and window.visible and VideoPreviewWindow.is_open())
	assert(window.title == "silent.mp4 - Preview")
	assert(window.transient and not window.exclusive and not window.dismiss_on_focus_out())
	assert((window.container.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == ThemeColor.inset_surface)
	var viewer := window.video_viewer
	assert(viewer.get_parent() == window.container and viewer.has_video())
	window.on_window_input(key_press(KEY_SPACE))
	assert(viewer.player.paused)
	var modified := key_press(KEY_SPACE)
	modified.ctrl_pressed = true
	window.on_window_input(modified)
	assert(viewer.player.paused)
	var repeat_key := key_press(KEY_F11)
	repeat_key.echo = true
	assert(not viewer.handle_shortcut(repeat_key) and not viewer.fullscreen)
	await tree.process_frame
	var previous_size := window.size
	var previous_mode := window.mode
	var root_mode := tree.root.mode
	viewer.fullscreen_button.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	assert(viewer.fullscreen and root_mode == tree.root.mode)
	var overlay := viewer.fullscreen_window
	var surface := overlay.get_node("VideoSurface") as TextureRect
	assert(surface.texture == viewer.player.get_video_texture() and viewer.toolbar.visible)
	assert(overlay.visible and viewer.toolbar.get_window() == overlay)
	assert(window.mode == previous_mode and window.size == previous_size)
	if overlay.force_native:
		assert(not overlay.transparent and not overlay.transparent_bg)
		if OSUtils.is_windows():
			assert(overlay.borderless and overlay.position == DisplayServer.screen_get_position(window.current_screen))
		else:
			assert(overlay.mode == Window.MODE_FULLSCREEN)
		assert(overlay.size == DisplayServer.screen_get_size(window.current_screen))
	viewer.refresh_controls()
	viewer.set_fullscreen(true)
	assert(viewer.fullscreen_window == overlay and surface.get_parent() == overlay)
	assert(viewer.fullscreen_button.tooltip_text == I18n.t("video_preview.exit_fullscreen"))
	modified.ctrl_pressed = false
	modified.alt_pressed = true
	overlay.window_input.emit(modified)
	assert(viewer.player.paused)
	overlay.window_input.emit(key_press(KEY_SPACE))
	assert(not viewer.player.paused)
	overlay.window_input.emit(key_press(KEY_SPACE))
	overlay.window_input.emit(key_press(KEY_ESCAPE))
	await tree.process_frame
	assert(not viewer.fullscreen and window.visible and viewer.player.paused)
	assert(window.size == previous_size and window.mode == previous_mode)
	assert(not is_instance_valid(overlay))
	window.on_window_input(key_press(KEY_F11))
	assert(viewer.fullscreen)
	window.on_ui_cancel()
	assert(not viewer.fullscreen)
	window.on_window_input(key_press(KEY_ESCAPE))
	assert(not viewer.has_video())
	await tree.process_frame
	assert(not VideoPreviewWindow.is_open())
	pass


func VideoPreviewWindow_caption_test() -> void:
	var tree := gdf.gdf_node.get_tree()
	await tree.process_frame
	var window := VideoPreviewWindow.show_video(await VideoHelper.async_create_stream(SILENT))
	assert(window.title == I18n.t("video_preview.title"))
	window.on_close_requested()
	await tree.process_frame
	# An explicit caption is display text even if it happens to resemble a translation key.
	window = VideoPreviewWindow.show_video(await VideoHelper.async_create_stream(SILENT), "video_preview.pause")
	assert(window.title == "video_preview.pause")
	window.on_close_requested()
	await tree.process_frame
	pass


func VideoPreviewWindow_missing_test() -> void:
	assert(await VideoPreviewWindow.show_window("res://missing.mp4") == null)
	assert(not VideoPreviewWindow.is_open())
	pass


func key_press(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	return event


func mouse_button(point: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	return event
