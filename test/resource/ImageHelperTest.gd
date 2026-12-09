func external_image_test() -> void:
	var path: String = ProjectSettings.globalize_path("res://icon.svg")
	var texture := await ResourceHelper.async_load_external_file(path) as ImageTexture
	assert(texture != null)
	assert(texture.get_width() > 0)
	assert(texture.get_height() > 0)
	pass


func load_logo_test() -> void:
	var original_theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	assert_logo_ai_color(ImageHelper.load_logo(Color.BLACK), Color.BLACK)
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	assert_logo_ai_color(ImageHelper.load_logo(Color.WHITE), Color.WHITE)
	assert_logo_ai_color(ImageHelper.load_logo(Color.RED), Color.RED)
	ThemeColor.current_theme = original_theme
	pass


func load_logo_image_test() -> void:
	var image := ImageHelper.load_logo_image(Color.WHITE, 0.25)
	assert(not image.is_empty())
	assert(image.get_size() == Vector2i(320, 320))
	var recolored := ImageHelper.load_logo_image(Color.BLACK, 1.0, {"#23ffff": Color.RED, "#17dce9": Color.RED})
	assert(not recolored.is_empty())
	var pixel := recolored.get_pixel(300, 530)
	assert(pixel.a > 0.8 and pixel.r > 0.8 and pixel.g < 0.2 and pixel.b < 0.2)
	pass


func create_placeholder_texture_test() -> void:
	var texture := ImageHelper.create_placeholder_texture()
	assert(texture != null)
	assert(texture.get_size() == Vector2(160, 90))
	pass


func image_buffer_decode_test() -> void:
	var source := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var decoded := ImageHelper.decode_image(source.save_jpg_to_buffer())
	assert(decoded != null)
	assert(decoded.image.get_size() == Vector2i(2, 2))
	pass


func resize_image_to_max_size_test() -> void:
	var image := Image.create(2400, 1200, false, Image.FORMAT_RGBA8)
	assert(ImageHelper.resize_image_to_max_size(image, Vector2i(1300, 1300)))
	assert(image.get_size() == Vector2i(1300, 650))
	assert(not ImageHelper.resize_image_to_max_size(image, Vector2i(1300, 1300)))
	pass


func resize_image_to_max_size_extreme_ratio_test() -> void:
	var image := Image.create(2400, 1200, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	assert(ImageHelper.resize_image_to_max_size(image, Vector2i(400, 400)))
	assert(image.get_size() == Vector2i(400, 200))
	assert(image.get_pixel(0, 0).is_equal_approx(Color.RED))
	var extreme := Image.create(1000, 10, false, Image.FORMAT_RGBA8)
	assert(ImageHelper.resize_image_to_max_size(extreme, Vector2i(100, 100)))
	assert(extreme.get_size() == Vector2i(100, 1))
	pass


func resize_image_to_max_size_compressed_test() -> void:
	var image := Image.create(800, 400, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	assert(image.compress(Image.COMPRESS_S3TC) == OK)
	assert(ImageHelper.resize_image_to_max_size(image, Vector2i(200, 200)))
	assert(not image.is_compressed())
	assert(image.get_size() == Vector2i(200, 100))
	pass


func convert_to_jpg_with_max_size_test() -> void:
	var source := Image.create(2400, 1200, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var original := source.save_jpg_to_buffer()
	var converted := ImageHelper.convert_to_jpg_with_max_size(original, Vector2i(1300, 1300))
	var decoded := ImageHelper.decode_image(converted)
	assert(decoded != null)
	assert(decoded.format == ImageHelper.jpg)
	assert(decoded.image.get_size() == Vector2i(1300, 650))
	assert(ImageHelper.convert_to_jpg_with_max_size(original, Vector2i(2400, 1200)) == original)
	pass


func convert_to_png_with_max_size_test() -> void:
	var source := Image.create(2400, 1200, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var original := source.save_png_to_buffer()
	var converted := ImageHelper.convert_to_png_with_max_size(original, Vector2i(1300, 1300))
	var decoded := ImageHelper.decode_image(converted)
	assert(decoded != null)
	assert(decoded.format == ImageHelper.png)
	assert(decoded.image.get_size() == Vector2i(1300, 650))
	assert(ImageHelper.convert_to_png_with_max_size(original, Vector2i(2400, 1200)) == original)
	assert(ImageHelper.decode_image(ImageHelper.convert_to_png_with_max_size(source.save_jpg_to_buffer(), Vector2i(2400, 1200))).format == ImageHelper.png)
	pass


func convert_svg_to_png_preserves_transparency_test() -> void:
	var svg_bytes := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"2\" height=\"2\"><rect width=\"1\" height=\"1\" fill=\"red\"/></svg>".to_utf8_buffer()
	var converted := ImageHelper.convert_to_png_with_max_size(svg_bytes, Vector2i(2, 2))
	var decoded := ImageHelper.decode_image(converted)
	assert(decoded != null)
	assert(decoded.format == ImageHelper.png)
	assert(decoded.image.get_pixel(1, 1).a == 0.0)
	pass


func convert_to_webp_with_max_size_test() -> void:
	var source := Image.create(2400, 1200, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var original := source.save_webp_to_buffer()
	var converted := ImageHelper.convert_to_webp_with_max_size(original, Vector2i(1300, 1300))
	var decoded := ImageHelper.decode_image(converted)
	assert(decoded != null)
	assert(decoded.format == ImageHelper.webp)
	assert(decoded.image.get_size() == Vector2i(1300, 650))
	assert(ImageHelper.convert_to_webp_with_max_size(original, Vector2i(2400, 1200)) == original)
	pass


func get_image_format_test() -> void:
	assert(ImageHelper.get_image_format("res://image/photo.PNG") == ImageHelper.png)
	assert(ImageHelper.get_image_format("https://example.com/photo.webp") == ImageHelper.webp)
	assert(ImageHelper.get_image_format("https://example.com/photo.jpg?width=320#preview") == ImageHelper.jpg)
	assert(ImageHelper.get_image_format("https://example.com/photo") == ImageHelper.png)
	assert(ImageHelper.get_image_format("res://document.txt") == ImageHelper.png)
	assert(ImageHelper.get_image_format("res://document.txt", ImageHelper.webp) == ImageHelper.webp)
	pass


func save_image_test() -> void:
	var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	var base_path := "user://image_helper_save_image_test"
	for extension in [ImageHelper.jpg, ImageHelper.png, ImageHelper.webp]:
		var path: String = base_path + "." + extension
		var source_bytes := image.save_jpg_to_buffer() if extension == ImageHelper.jpg else image.save_png_to_buffer() if extension == ImageHelper.png else image.save_webp_to_buffer()
		assert(ImageHelper.save_image(source_bytes, ProjectSettings.globalize_path(path)) == OK)
		assert(ImageHelper.decode_image(FileAccess.get_file_as_bytes(path)).format == extension)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert(ImageHelper.save_image(image.save_png_to_buffer(), ProjectSettings.globalize_path(base_path + ".svg")) == ERR_FILE_UNRECOGNIZED)
	assert(ImageHelper.save_image(image.save_png_to_buffer(), ProjectSettings.globalize_path(base_path + "_no_extension")) == ERR_FILE_UNRECOGNIZED)
	pass


func decode_image_format_test() -> void:
	var source := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	assert(ImageHelper.decode_image(source.save_jpg_to_buffer()).format == ImageHelper.jpg)
	assert(ImageHelper.decode_image(source.save_png_to_buffer()).format == ImageHelper.png)
	assert(ImageHelper.decode_image(source.save_webp_to_buffer()).format == ImageHelper.webp)
	assert(ImageHelper.decode_image("<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\"/>".to_utf8_buffer()).format == ImageHelper.svg)
	pass


func detect_image_format_test() -> void:
	var source := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	assert(ImageHelper.detect_image_format(source.save_jpg_to_buffer()) == ImageHelper.jpg)
	assert(ImageHelper.detect_image_format(source.save_png_to_buffer()) == ImageHelper.png)
	assert(ImageHelper.detect_image_format(source.save_webp_to_buffer()) == ImageHelper.webp)
	assert(ImageHelper.detect_image_format("<?xml version=\"1.0\"?><svg xmlns=\"http://www.w3.org/2000/svg\"/>".to_utf8_buffer()) == ImageHelper.svg)
	assert(ImageHelper.detect_image_format(PackedByteArray([0x01, 0x02, 0x03])) == "")
	pass


func tint_svg_test() -> void:
	var unfilled := "user://image_helper_tint_unfilled.svg"
	var stroked := "user://image_helper_tint_stroke.svg"
	var unfilled_file := FileAccess.open(unfilled, FileAccess.WRITE)
	unfilled_file.store_string("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"8\" height=\"8\"><path d=\"M0 0H8V8H0Z\"/></svg>")
	unfilled_file.close()
	var stroked_file := FileAccess.open(stroked, FileAccess.WRITE)
	stroked_file.store_string("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"8\" height=\"8\"><path d=\"M0 4H8\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"4\"/></svg>")
	stroked_file.close()
	assert(texture_has_red_pixel(ImageHelper.tint_svg(unfilled, Color.RED)))
	assert(texture_has_red_pixel(ImageHelper.tint_svg(stroked, Color.RED)))
	assert(ImageHelper.tint_svg("user://image_helper_tint_missing.svg", Color.RED).get_width() == 0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(unfilled))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(stroked))
	pass


func texture_has_red_pixel(texture: ImageTexture) -> bool:
	var image := texture.get_image()
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.8 and pixel.r > 0.8 and pixel.g < 0.2 and pixel.b < 0.2:
				return true
	return false


func assert_logo_ai_color(texture: ImageTexture, expected: Color) -> void:
	assert(texture != null)
	assert(texture.get_size() == Vector2(1280, 1280))
	var pixel := texture.get_image().get_pixel(300, 600)
	assert(pixel.is_equal_approx(expected))
	pass
