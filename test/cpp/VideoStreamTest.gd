## The delayed fixtures remux the same two-second H.264/AAC tracks with a 0.5 s offset.
extends RefCounted

const WITH_AUDIO := "res://test/cpp/视频 sample.mp4"
const DELAYED_AUDIO := "res://test/cpp/delayed_audio.mp4"
const DELAYED_VIDEO := "res://test/cpp/delayed_video.mp4"
const SILENT := "res://test/cpp/silent.mp4"


func video_registration_test() -> void:
	assert(ClassDB.is_parent_class("FFmpegVideoStream", "VideoStream"))
	assert(ClassDB.is_parent_class("FFmpegVideoStreamPlayback", "VideoStreamPlayback"))
	assert(not ClassDB.can_instantiate("FFmpegVideoStreamPlayback"))
	pass


## The Unicode filename and embedded space exercise the FileAccess bridge.
## Matching pixels verify that the optional AAC track does not alter the cover.
func video_first_frame_test() -> void:
	var first := await ExecutorHelper.async_execute(VideoHelper.read_first_frame.bind(WITH_AUDIO, 512)) as Image
	assert(first != null and first.get_size() == Vector2i(96, 64))
	assert(first.get_format() == Image.FORMAT_RGBA8)
	assert(first.get_pixel(3, 40).r > 0.8 and first.get_pixel(90, 57).b > 0.8)
	var silent := VideoHelper.read_first_frame(SILENT, 512)
	assert(first.get_data() == silent.get_data())
	var small := VideoHelper.read_first_frame(ProjectSettings.globalize_path(WITH_AUDIO), 48)
	assert(small != null and small.get_size() == Vector2i(48, 32))
	assert(VideoHelper.read_first_frame("res://test/cpp/missing.mp4", 512) == null)
	pass


func video_pause_seek_and_replay_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var player := create_player(ProjectSettings.globalize_path(WITH_AUDIO))
	assert(is_equal_approx(player.get_stream_length(), 2.0))
	player.play()
	await tree.create_timer(0.25).timeout
	assert(player.is_playing() and player.stream_position > 0)
	assert(player.get_video_texture().get_size() == Vector2(96, 64))
	var first := frame_hash(player)
	player.paused = true
	var position := player.stream_position
	await tree.create_timer(0.1).timeout
	assert(is_equal_approx(position, player.stream_position))
	for target in [0.7, 0.1, 1.2]:
		player.stream_position = target
	await tree.create_timer(0.2).timeout
	assert(player.paused and is_equal_approx(player.stream_position, 1.2))
	var paused_frame := frame_hash(player)
	player.stream_position = player.get_stream_length()
	await tree.create_timer(0.2).timeout
	assert(player.paused and is_equal_approx(player.stream_position, 2.0))
	if DisplayServer.get_name() != "headless":
		assert(paused_frame != first and frame_hash(player) != paused_frame)
	player.paused = false
	for target in [1.4, 0.2, 1.0]:
		player.stream_position = target
	await tree.create_timer(0.2).timeout
	assert(player.stream_position >= 1.0 and player.stream_position < 1.8)
	var sought := frame_hash(player)
	player.stop()
	assert(not player.is_playing())
	player.play()
	await tree.create_timer(0.25).timeout
	assert(player.get_video_texture() != null)
	assert(player.stream_position > 0 and player.stream_position < 1.0)
	if DisplayServer.get_name() != "headless":
		assert(first != sought and frame_hash(player) != sought)
	player.free()
	pass


func video_audio_and_eof_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus, "VideoTest")
	AudioServer.set_bus_mute(bus, true)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, capture)
	for path: String in [WITH_AUDIO, SILENT]:
		var player := create_player(path)
		player.bus = AudioServer.get_bus_name(bus)
		capture.clear_buffer()
		player.play()
		await tree.create_timer(0.45).timeout
		var peak := captured_peak(capture)
		assert(peak > 0.001 if path == WITH_AUDIO else peak == 0.0)
		player.stream_position = 1.6
		await tree.create_timer(0.75).timeout
		assert(not player.is_playing())
		player.play()
		await tree.create_timer(0.15).timeout
		assert(player.is_playing() and player.get_video_texture() != null)
		player.free()
	AudioServer.remove_bus(bus)
	pass


func captured_peak(capture: AudioEffectCapture) -> float:
	var peak := 0.0
	for sample in capture.get_buffer(capture.get_frames_available()):
		peak = maxf(peak, absf(sample.x))
	return peak


## Check both track orders before and after seeking. Length alone would miss
## an implementation that silently rebases each track to its own first sample.
func video_track_offsets_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var bus := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus, "TrackOffsets")
	AudioServer.set_bus_mute(bus, true)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, capture)
	for path: String in [DELAYED_AUDIO, DELAYED_VIDEO]:
		var player := create_player(path)
		player.bus = AudioServer.get_bus_name(bus)
		assert(is_equal_approx(player.get_stream_length(), 2.5))
		var blank := frame_hash(player)
		capture.clear_buffer()
		player.play()
		await tree.create_timer(0.25).timeout
		var early := captured_peak(capture)
		assert(early == 0.0 if path == DELAYED_AUDIO else early > 0.001)
		if path == DELAYED_VIDEO and not OSUtils.is_headless():
			assert(frame_hash(player) == blank)
		await tree.create_timer(0.55).timeout
		assert(captured_peak(capture) > 0.001)
		if path == DELAYED_VIDEO and not OSUtils.is_headless():
			assert(frame_hash(player) != blank)
		player.paused = true
		player.stream_position = 0.1
		await tree.create_timer(0.15).timeout
		if path == DELAYED_VIDEO and not OSUtils.is_headless():
			assert(frame_hash(player) == blank)
		capture.clear_buffer()
		player.paused = false
		await tree.create_timer(0.2).timeout
		var after_seek := captured_peak(capture)
		assert(after_seek == 0.0 if path == DELAYED_AUDIO else after_seek > 0.001, "%s after seek peak %f" % [path, after_seek])
		player.stream_position = 2.1
		capture.clear_buffer()
		await tree.create_timer(0.15).timeout
		assert(player.is_playing())
		if path == DELAYED_AUDIO:
			assert(captured_peak(capture) > 0.001)
		await tree.create_timer(0.5).timeout
		assert(not player.is_playing())
		player.free()
	AudioServer.remove_bus(bus)
	pass


## Seeking into the audio-only tail should still present the last video frame.
func video_last_frame_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var player := create_player(DELAYED_AUDIO)
	player.play()
	player.paused = true
	player.stream_position = 1.96
	await tree.create_timer(0.2).timeout
	var last := frame_hash(player)
	player.stream_position = 0.2
	await tree.create_timer(0.2).timeout
	if not OSUtils.is_headless():
		assert(frame_hash(player) != last)
	player.stream_position = player.get_stream_length()
	await tree.create_timer(0.2).timeout
	assert(is_equal_approx(player.stream_position, 2.5))
	if not OSUtils.is_headless():
		assert(frame_hash(player) == last)
	player.paused = false
	await tree.create_timer(0.25).timeout
	assert(not player.is_playing())
	# A slow consumer must still reach the same final image on natural EOF.
	player.play()
	player.stream_position = 1.7
	await tree.create_timer(1.1).timeout
	assert(not player.is_playing())
	if not OSUtils.is_headless():
		assert(frame_hash(player) == last)
	player.free()
	pass


## Two players may share the resource. Each must own its decoder, clock and texture.
func video_independent_players_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var first := VideoStreamPlayer.new()
	tree.root.add_child(first)
	first.stream = await VideoHelper.async_create_stream(SILENT)
	var second := VideoStreamPlayer.new()
	tree.root.add_child(second)
	second.stream = first.stream
	first.play()
	second.play()
	first.paused = true
	second.stream_position = 0.8
	await tree.create_timer(0.25).timeout
	assert(first.get_video_texture() != second.get_video_texture())
	assert(first.stream_position < 0.1 and second.stream_position > 0.8)
	first.free()
	var position := second.stream_position
	await tree.create_timer(0.1).timeout
	assert(second.stream_position > position)
	second.free()
	pass


func create_player(path: String) -> VideoStreamPlayer:
	var stream := FFmpegVideoStream.new()
	stream.file = path
	var player := VideoStreamPlayer.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(player)
	player.stream = stream
	return player


func frame_hash(player: VideoStreamPlayer) -> int:
	if DisplayServer.get_name() == "headless":
		return 0
	return hash(player.get_video_texture().get_image().get_data())
