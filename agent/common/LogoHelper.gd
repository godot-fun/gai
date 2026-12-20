class_name LogoHelper
extends Object

static var logo_svg_source: String = ""
static var cached_logo_texture: ImageTexture


static func _static_init() -> void:
	AgentEvents.events.theme_change_ready.connect(on_theme_change_ready)
	AgentEvents.events.theme_color_change_ready.connect(on_theme_color_change_ready)
	AgentEvents.events.session_unread_changed.connect(on_session_unread_changed)
	pass


## Loads the app logo with theme-aware AI lettering and accent colors.
static func load_logo_image(
	scale: float = 1.0
) -> Image:
	var svg_source := load_logo_svg_source()
	if svg_source.is_empty():
		return null
	var ai_color := Color.WHITE if ThemeColor.is_dark_theme() else Color.BLACK
	var colored_svg := svg_source.replace("#000000", "#" + ai_color.to_html(false))
	var accent := ThemeColor.accent_theme_color()
	var saturation := maxf(accent.s, 0.45)
	var replacements := {
		"#3199df": Color.from_hsv(accent.h, clampf(saturation * 0.84, 0.0, 1.0), 0.90),
		"#55a5dc": Color.from_hsv(accent.h, clampf(saturation * 0.70, 0.0, 1.0), 0.80),
		"#2f8fd1": Color.from_hsv(accent.h, clampf(saturation * 0.94, 0.0, 1.0), 0.67),
		"#9bd4f3": Color.from_hsv(accent.h, clampf(saturation * 0.36, 0.0, 1.0), 0.97),
		"#5bafe5": Color.from_hsv(accent.h, clampf(saturation * 0.28, 0.0, 1.0), 0.84),
		"#186eb2": Color.from_hsv(accent.h, clampf(saturation * 0.92, 0.0, 1.0), 0.48),
		"#23ffff": Color.from_hsv(accent.h, clampf(saturation * 0.95, 0.0, 1.0), 1.0),
		"#17dce9": Color.from_hsv(accent.h, clampf(saturation * 0.86, 0.0, 1.0), 0.90),
	}
	for source_color in replacements:
		var target_color: Color = replacements[source_color]
		colored_svg = colored_svg.replace(String(source_color), "#" + target_color.to_html(false))
	var image := Image.new()
	if image.load_svg_from_string(colored_svg, maxf(scale, 0.01)) != OK:
		return null
	return image


## Loads the app logo rasterized to fit inside a square target size.
static func load_logo_image_for_size(size: int) -> Image:
	if size <= 0:
		return null
	var image := load_logo_image()
	if image == null:
		return null
	var source_size := image.get_size()
	var scale := minf(float(size) / source_size.x, float(size) / source_size.y)
	var target_size := Vector2i(
		maxi(1, roundi(float(source_size.x) * scale)),
		maxi(1, roundi(float(source_size.y) * scale)))
	image.resize(target_size.x, target_size.y, Image.INTERPOLATE_LANCZOS)
	return image


## Loads the taskbar / window icon: the logo with the unread badge composited at the corner.
## The in-app logo stays clean — only the OS icon carries the badge, and the OS downscales it to
## its own taskbar size, so the UI scale never plays into it.
static func load_window_icon_image() -> Image:
	var image := load_logo_image_for_size(ControlSize.IMAGE_MD)
	if image == null:
		return null
	if AgentSessionManager.get_unread_count() > 0:
		draw_unread_badge(image)
	return image


## Rebuilds and pushes the window icon with the current theme and unread state.
static func apply_window_icon() -> void:
	var image := load_window_icon_image()
	if image == null:
		return
	DisplayServer.window_set_icon(image, DisplayServer.MAIN_WINDOW_ID)
	pass


## Composites the unread badge onto the top-right corner of [param image]: a theme disc with the
## notification glyph knocked out of it, tangent to the top and right edges and a third of the
## icon's edge across, big enough to survive the OS downscaling the icon to 32 px.
static func draw_unread_badge(image: Image) -> void:
	if image == null:
		return
	var edge := mini(image.get_width(), image.get_height())
	var radius := edge * 0.30
	var center := Vector2(edge - radius, radius)
	var disc := Color.BLACK if ThemeColor.is_dark_theme() else Color.WHITE
	# One-pixel analytic edge coverage keeps the disc smooth without a renderer.
	for y in range(maxi(0, floori(center.y - radius - 0.5)), mini(image.get_height(), ceili(center.y + radius + 0.5))):
		for x in range(floori(center.x - radius - 0.5), mini(image.get_width(), ceili(center.x + radius + 0.5))):
			var coverage := clampf(radius + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(center), 0.0, 1.0)
			if coverage > 0.0:
				image.set_pixel(x, y, image.get_pixel(x, y).blend(Color(disc, coverage)))
	# The bell fills five sixths of its MDI cell and is centered in it, so it only has to be scaled
	# to sit comfortably inside the disc.
	var icon_size := roundi(radius * 1.70)
	var icon := IconStyle.tinted(Icons.MDI_NOTIFICATIONS, disc.inverted(), icon_size).get_image()
	if icon == null:
		return
	image.blend_rect(icon, Rect2i(0, 0, icon_size, icon_size),
		Vector2i(roundi(center.x - icon_size * 0.5), roundi(center.y - icon_size * 0.5)))
	pass


static func load_logo_svg_source() -> String:
	if not logo_svg_source.is_empty():
		return logo_svg_source
	logo_svg_source = ImageHelper.load_svg_source(Icons.APP_ICON)
	return logo_svg_source


## Loads and returns the cached app logo texture using the active theme's colors.
static func load_logo() -> ImageTexture:
	var image := load_logo_image()
	if image == null:
		return ImageTexture.new()
	if cached_logo_texture == null:
		cached_logo_texture = ImageTexture.create_from_image(image)
	else:
		cached_logo_texture.update(image)
	return cached_logo_texture


static func on_theme_change_ready() -> void:
	load_logo()
	apply_window_icon()
	pass


static func on_theme_color_change_ready() -> void:
	load_logo()
	apply_window_icon()
	pass


static func on_session_unread_changed(_session_id: int, _unread: bool) -> void:
	apply_window_icon()
	pass
