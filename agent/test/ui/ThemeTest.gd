extends RefCounted


func logo_load_test() -> void:
	var original_theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	var light_logo := LogoHelper.load_logo()
	assert_logo_ai_color(light_logo, Color.BLACK)
	assert(LogoHelper.load_logo().get_rid() == light_logo.get_rid())
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	var dark_logo := LogoHelper.load_logo()
	assert_logo_ai_color(dark_logo, Color.WHITE)
	assert(dark_logo.get_rid() != light_logo.get_rid())
	assert(LogoHelper.load_logo().get_rid() == dark_logo.get_rid())
	ThemeColor.current_theme = original_theme
	pass


func logo_load_image_test() -> void:
	var image := LogoHelper.load_logo_image(0.25)
	assert(not image.is_empty())
	assert(image.get_size() == Vector2i(320, 320))
	var recolored := LogoHelper.load_logo_image(1.0, {"#23ffff": Color.RED, "#17dce9": Color.RED})
	assert(not recolored.is_empty())
	var pixel := recolored.get_pixel(300, 530)
	assert(pixel.a > 0.8 and pixel.r > 0.8 and pixel.g < 0.2 and pixel.b < 0.2)
	pass
func assert_logo_ai_color(texture: ImageTexture, expected: Color) -> void:
	assert(texture != null)
	assert(texture.get_size() == Vector2(1280, 1280))
	var pixel := texture.get_image().get_pixel(300, 600)
	assert(pixel.is_equal_approx(expected))
	pass
