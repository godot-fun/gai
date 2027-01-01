## Local playback and cover extraction. Await async_create_stream() from the UI.
## Use read_first_frame() on a worker when only the cover is needed.
class_name VideoHelper
extends Object

const avi := "avi"
const m4v := "m4v"
const mkv := "mkv"
const mov := "mov"
const mp4 := "mp4"
const mpeg := "mpeg"
const mpg := "mpg"
const ogv := "ogv"
const webm := "webm"
const EXTENSIONS: PackedStringArray = [avi, m4v, mkv, mov, mp4, mpeg, mpg, ogv, webm]


## Classify links for display, including formats that can only open as files.
static func is_video_path(path: String) -> bool:
	var clean_path := path.get_slice("?", 0).get_slice("#", 0)
	return EXTENSIONS.has(clean_path.get_extension().to_lower())


## Check the container extension. FFmpeg identifies the codec during preparation.
static func can_play(path: String) -> bool:
	return path.get_extension().to_lower() in [mp4, m4v, mov, ogv]


## The built-in Theora stream can play videos but cannot extract covers.
static func can_extract_first_frame(path: String) -> bool:
	return path.get_extension().to_lower() != ogv and can_play(path)


## Synchronous decode. Call on a worker and upload the image on the main thread.
static func read_first_frame(path: String, max_edge: int) -> Image:
	if max_edge <= 0 or not can_extract_first_frame(path):
		return null
	var stream := FFmpegVideoStream.new()
	stream.file = path
	return stream.get_first_frame(max_edge)


## Prepare FFmpeg metadata on a worker before handing the stream to the player.
## Call on the main thread. A failed open returns null. External Theora files
## use Godot's file-backed stream and defer decoding to the player.
static func async_create_stream(path: String) -> VideoStream:
	if not can_play(path):
		return null
	if path.get_extension().to_lower() == ogv:
		if path.begins_with("res://") and ResourceLoader.exists(path, "VideoStream"):
			return await ResourceHelper.async_load(path) as VideoStream
		if not FileAccess.file_exists(path):
			return null
		var theora := VideoStreamTheora.new()
		theora.file = path
		return theora

	var stream := FFmpegVideoStream.new()
	stream.file = path
	var error: Variant = await ExecutorHelper.async_execute_pooled(stream.prepare)
	return stream if error == OK else null


static func format_time(seconds: float) -> String:
	var total := maxi(0, floori(seconds))
	if total >= 3600:
		return "%d:%02d:%02d" % [total / 3600, total / 60 % 60, total % 60]
	return "%02d:%02d" % [total / 60, total % 60]
