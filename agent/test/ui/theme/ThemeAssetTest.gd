extends RefCounted


func logo_load_test() -> void:
	var original_theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	assert_logo_ai_color(LogoHelper.load_logo(Color.BLACK), Color.BLACK)
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	assert_logo_ai_color(LogoHelper.load_logo(Color.WHITE), Color.WHITE)
	assert_logo_ai_color(LogoHelper.load_logo(Color.RED), Color.RED)
	ThemeColor.current_theme = original_theme
	pass


func logo_load_image_test() -> void:
	var image := LogoHelper.load_logo_image(Color.WHITE, 0.25)
	assert(not image.is_empty())
	assert(image.get_size() == Vector2i(320, 320))
	var recolored := LogoHelper.load_logo_image(Color.BLACK, 1.0, {"#23ffff": Color.RED, "#17dce9": Color.RED})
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
