## Read-only video tab. Inactive tabs keep their playback position and volume without retaining a decoder.
class_name EditorVideoView
extends EditorView

var video_viewer := VideoViewer.new()
var path: String
# Volume stays on the viewer. These values must survive detaching its stream.
var saved_position := 0.0
var saved_paused := false
var saved_ended := false
# A cached tab can leave and re-enter the tree before its first open finishes.
# Only the latest request may start playback or display a load error.
var load_id := 0


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	focus_mode = FOCUS_ALL
	add_child(video_viewer)
	video_viewer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	pass


func open_document(document: EditorDocument) -> void:
	path = document.path
	saved_position = 0.0
	saved_paused = false
	saved_ended = false
	if is_inside_tree():
		load_video()
	pass


func _ready() -> void:
	if not path.is_empty():
		load_video()
	pass


func load_video() -> void:
	load_id += 1
	var request := load_id
	var stream := await VideoHelper.async_create_stream(path)
	if request != load_id or not is_inside_tree():
		return
	if not video_viewer.show_video(stream):
		Alert.alert(I18n.t("video_preview.load_error"), Colors.error)
		return
	if saved_position > 0.0 or saved_paused or saved_ended:
		video_viewer.restore_playback(saved_position, saved_paused, saved_ended)
	pass


## Invalidate in-flight opens even if no stream has been attached yet.
## request_ready() lets reactivation restore the tab with a fresh decoder.
func deactivate() -> void:
	load_id += 1
	if video_viewer.has_video():
		saved_position = video_viewer.player.stream_position
		saved_paused = video_viewer.is_playback_paused()
		saved_ended = video_viewer.ended
		video_viewer.clear_video()
	request_ready()
	pass


func focus_view() -> void:
	grab_focus()
	pass


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if not video_viewer.fullscreen and (focused == null or (focused != self and not is_ancestor_of(focused))):
		return
	if video_viewer.handle_shortcut(event):
		get_viewport().set_input_as_handled()
	pass
