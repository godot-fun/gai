extends RefCounted

const SAMPLE := "res://test/cpp/视频 sample.mp4"


func VideoHelper_paths_test() -> void:
	assert(VideoHelper.is_video_path("https://example.org/file.MP4?download=true#t=1"))
	assert(VideoHelper.is_video_path("file.webm") and not VideoHelper.can_play("file.webm"))
	assert(not VideoHelper.is_video_path("file.mp4.png"))
	for ext: String in ["MP4", "mov", "m4v"]:
		assert(VideoHelper.can_play("sample." + ext))
		assert(VideoHelper.can_extract_first_frame("sample." + ext))
	for ext: String in ["OGV", "webm", "png"]:
		assert(not VideoHelper.can_extract_first_frame("sample." + ext))
	assert(VideoHelper.can_play("sample.OGV"))
	assert(VideoHelper.read_first_frame("sample.OGV", 48) == null)
	pass


func VideoHelper_stream_test() -> void:
	for path: String in [SAMPLE, ProjectSettings.globalize_path(SAMPLE)]:
		var stream := await VideoHelper.async_create_stream(path)
		assert(stream is FFmpegVideoStream)
		assert(stream.file == path)
	pass


## Check asynchronous failure and the native error after changing a prepared path.
func video_prepare_test() -> void:
	assert(await VideoHelper.async_create_stream("res://missing.mp4") == null)
	assert(await VideoHelper.async_create_stream("res://missing.ogv") == null)
	assert(await VideoHelper.async_create_stream("res://project.godot") == null)
	var stream := await VideoHelper.async_create_stream(SAMPLE) as FFmpegVideoStream
	assert(stream != null and stream.file == SAMPLE)
	stream.file = "res://missing.mp4"
	assert(stream.prepare() == ERR_CANT_OPEN)
	pass


func VideoHelper_time_test() -> void:
	assert(VideoHelper.format_time(-1.0) == "00:00")
	assert(VideoHelper.format_time(59.999) == "00:59")
	assert(VideoHelper.format_time(60.0) == "01:00")
	assert(VideoHelper.format_time(3662.9) == "1:01:02")
	pass
