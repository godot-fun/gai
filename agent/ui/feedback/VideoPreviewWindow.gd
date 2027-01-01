## A transient preview. VideoViewer owns the separate fullscreen window.
class_name VideoPreviewWindow
extends CommonWindow

const GROUP_NAME: StringName = &"video_preview_window"

var video_viewer := VideoViewer.new()


func _init() -> void:
	super()
	add_to_group(GROUP_NAME)
	force_native = DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS) and not OSUtils.is_headless()
	container.add_child(video_viewer)
	apply_theme()
	pass


func apply_theme() -> void:
	super()
	if container != null:
		container.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(ThemeColor.inset_surface, 0))
	pass


## Opening the fullscreen child transfers focus away from this preview.
func dismiss_on_focus_out() -> bool:
	return false


func on_window_input(event: InputEvent) -> void:
	if not visible:
		return
	if video_viewer.handle_shortcut(event):
		set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		on_ui_cancel()
		set_input_as_handled()
	pass


func on_ui_cancel() -> void:
	if video_viewer.fullscreen:
		video_viewer.set_fullscreen(false)
	else:
		super()
	pass


func on_close_requested() -> void:
	video_viewer.clear_video()
	super()
	pass


static func is_open() -> bool:
	return gdf.is_ready() and not gdf.gdf_node.get_tree().get_nodes_in_group(GROUP_NAME).is_empty()


## Await the result when the caller needs a window reference. On failure,
## show_video() reports the error, frees the temporary window and returns null.
static func show_window(path: String, i18n_title: String = "video_preview.title") -> VideoPreviewWindow:
	var caption := "%s - %s" % [path.get_file(), I18n.t(i18n_title)]
	return show_video(await VideoHelper.async_create_stream(path), caption)


static func show_video(stream: VideoStream, caption: String = "") -> VideoPreviewWindow:
	var window := VideoPreviewWindow.new()
	window.title = I18n.t("video_preview.title") if caption.is_empty() else caption
	gdf.gdf_node.add_child(window)
	if not window.video_viewer.show_video(stream):
		window.free()
		Alert.alert(I18n.t("video_preview.load_error"), Colors.error)
		return null
	window.min_size = Vector2i(window.container.get_combined_minimum_size())
	window.present_center_percent()
	return window
