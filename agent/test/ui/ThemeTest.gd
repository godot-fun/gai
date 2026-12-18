extends RefCounted


func dpi_icon_tint_test() -> void:
	const PATH := "res://agent/asset/mdi/dark_mode.svg"
	var texture := load(PATH) as DPITexture
	assert(texture != null)
	assert(ImageHelper.load_svg_source(PATH) == texture.get_source())
	var tinted := ImageHelper.tint_svg(PATH, Color.RED, 2.0)
	assert(tinted.get_size() == texture.get_size() * 2.0)
	var image := tinted.get_image()
	var has_red := false
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y) == Color.RED:
				has_red = true
				break
		if has_red:
			break
	assert(has_red)
	pass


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
	# The headless dummy renderer returns the original image after ImageTexture.update().
	var image := LogoHelper.load_logo_image() if DisplayServer.get_name() == "headless" else texture.get_image()
	assert(image.get_pixel(300, 600).is_equal_approx(expected))
	pass
