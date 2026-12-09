extends RefCounted


func logo_load_test() -> void:
	var original_theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	AgentEvents.events.theme_change_ready.emit()
	var light_logo := LogoHelper.load_logo()
	assert_logo_ai_color(light_logo, Color.BLACK)
	assert(LogoHelper.load_logo().get_rid() == light_logo.get_rid())
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	AgentEvents.events.theme_change_ready.emit()
	var dark_logo := LogoHelper.load_logo()
	assert_logo_ai_color(dark_logo, Color.WHITE)
	assert(dark_logo.get_rid() == light_logo.get_rid())
	assert(LogoHelper.load_logo().get_rid() == dark_logo.get_rid())
	ThemeColor.current_theme = original_theme
	AgentEvents.events.theme_change_ready.emit()
	pass


func logo_load_image_test() -> void:
	var image := LogoHelper.load_logo_image_for_size(ControlSize.IMAGE_MD)
	assert(image != null)
	assert(image.get_size() == Vector2i(320, 320))
	var full_size_image := LogoHelper.load_logo_image()
	assert(full_size_image != null)
	assert(full_size_image.get_size() == Vector2i(1280, 1280))
	pass
func assert_logo_ai_color(texture: ImageTexture, expected: Color) -> void:
	assert(texture != null)
	assert(texture.get_size() == Vector2(1280, 1280))
	var pixel := texture.get_image().get_pixel(300, 600)
	assert(pixel.is_equal_approx(expected))
	pass
