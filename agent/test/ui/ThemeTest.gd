extends RefCounted


func dpi_icon_tint_test() -> void:
	const PATH := Icons.MDI_DARK_MODE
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


func logo_unread_badge_test() -> void:
	var clean := LogoHelper.load_window_icon_image()
	var saved_indexes := AgentSessionManager.session_indexes
	var saved_dir := AgentSessionScope.resolved_dir
	DirAccess.make_dir_recursive_absolute("user://logo_badge_test_sessions")
	AgentSessionScope.resolved_dir = "user://logo_badge_test_sessions"
	AgentSessionManager.session_indexes = AgentSessionIndexes.new()
	for session_id in [1, 2]:
		var session_index := AgentSessionIndexes.SessionIndex.new()
		session_index.id = session_id
		AgentSessionManager.session_indexes.indexes.append(session_index)

	AgentSessionManager.set_unread(1, true)
	assert(AgentSessionManager.is_unread(1))
	assert(AgentSessionManager.get_unread_count() == 1)
	var badged := LogoHelper.load_window_icon_image()
	var disc := expected_badge_color()
	assert(has_painted_pixel(clean, badged, disc))
	assert(has_painted_pixel(clean, badged, disc.inverted()))
	AgentSessionManager.set_unread(2, true)
	assert(AgentSessionManager.get_unread_count() == 2)
	# Clearing a flag drops it from the count and the icon follows.
	AgentSessionManager.set_unread(2, false)
	assert(AgentSessionManager.get_unread_count() == 1)
	AgentSessionManager.set_unread(1, false)
	assert(AgentSessionManager.get_unread_count() == 0)
	assert(LogoHelper.load_window_icon_image().get_data() == clean.get_data())
	# The flag lives on the index, so a clone carries it.
	AgentSessionManager.set_unread(1, true)
	assert(AgentSessionManager.session_indexes.deep_clone().indexes[0].unread)
	# Disc and glyph follow the theme: dark is a black disc with a white glyph, light the opposite.
	var original_theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	AgentEvents.events.theme_change_ready.emit()
	var light_clean := LogoHelper.load_logo_image_for_size(ControlSize.IMAGE_MD)
	var light_badged := LogoHelper.load_window_icon_image()
	assert(has_painted_pixel(light_clean, light_badged, Color.WHITE))
	assert(has_painted_pixel(light_clean, light_badged, Color.BLACK))
	ThemeColor.current_theme = original_theme
	AgentEvents.events.theme_change_ready.emit()

	AgentSessionManager.session_indexes = saved_indexes
	AgentSessionScope.resolved_dir = saved_dir
	pass


## The disc takes the theme surface: black on dark theme, white on light theme.
func expected_badge_color() -> Color:
	return Color.BLACK if ThemeColor.is_dark_theme() else Color.WHITE


## A pixel in the badge corner that [param badged] painted [param color] and [param clean] did not.
func has_painted_pixel(clean: Image, badged: Image, color: Color) -> bool:
	for y in badged.get_height() / 2:
		for x in range(badged.get_width() / 2, badged.get_width()):
			if is_color_close(badged.get_pixel(x, y), color) and not is_color_close(clean.get_pixel(x, y), color):
				return true
	return false


func is_color_close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01 and absf(a.a - b.a) < 0.01


func assert_logo_ai_color(texture: ImageTexture, expected: Color) -> void:
	assert(texture != null)
	assert(texture.get_size() == Vector2(1280, 1280))
	# The headless dummy renderer returns the original image after ImageTexture.update().
	var image := LogoHelper.load_logo_image() if OSUtils.is_headless() else texture.get_image()
	assert(image.get_pixel(300, 600).is_equal_approx(expected))
	pass
