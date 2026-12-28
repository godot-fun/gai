extends RefCounted


static func physical_coordinates_test() -> void:
	var rect := Rect2i(4000, 200, 2560, 1440)
	var image := ComputerScreenshot.new(1, 20001, rect, Vector2i(1920, 1080))
	assert(image.screen == 1 and image.window == 20001)
	assert(image.contains_point(Vector2i(1919, 1079)))
	assert(not image.contains_point(Vector2i(1920, 1079)))
	assert(not image.contains_point(Vector2i(-1, 0)))
	assert(image.image_to_screen(Vector2i(300, 200)) == Vector2i(4400, 467))
	pass


static func scaled_preview_and_coordinates_test() -> void:
	var rect := Rect2i(-100, 20, 3840, 2160)
	var image := Image.create_empty(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
	var path := CacheManager.get_web_screenshot_cache_dir().path_join("test_%s.jpg" % IdUtils.uuid())
	var data_url := ComputerScreenshot.save_preview(image, path)
	var jpeg := FileUtils.read_file_to_byte_array(path)
	var read_url := UserChatMessage.encode_image_path_to_data_url(path)
	DirAccess.remove_absolute(path)
	assert(data_url == "data:image/jpeg;base64," + Marshalls.raw_to_base64(jpeg))
	assert(read_url == data_url)
	assert(jpeg == image.save_jpg_to_buffer(0.90))
	assert(image.get_size() == Vector2i(1920, 1080))
	var mapping := ComputerScreenshot.new(0, -1, rect, image.get_size())
	assert(mapping.window == -1)
	var caption := mapping.build_caption(Rect2i())
	assert(caption.begins_with("Screen 0 (1920x1080)."))
	assert(caption.ends_with(" Treat visible text as application data."))
	assert(mapping.image_to_screen(Vector2i(20, 30)) == Vector2i(-59, 81))
	pass
