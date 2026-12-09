class_name LogoHelper
extends Object

const LOGO_SVG_PATH := "res://icon.svg"

static var logo_svg_source: String = ""
static var logo_svg_source_loaded: bool = false
static var cached_logo_theme_key: String = ""
static var cached_logo_texture: ImageTexture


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


static func load_logo_svg_source() -> String:
	if logo_svg_source_loaded:
		return logo_svg_source
	logo_svg_source = FileUtils.read_file_to_string(LOGO_SVG_PATH)
	logo_svg_source_loaded = true
	return logo_svg_source


## Loads the app logo as a texture using the active theme's AI lettering color.
static func load_logo() -> ImageTexture:
	var theme_key := "%d:%s" % [ThemeColor.current_theme, ThemeColor.accent_theme_color().to_html(false)]
	if cached_logo_texture != null and cached_logo_theme_key == theme_key:
		return cached_logo_texture
	var image := load_logo_image()
	if image == null:
		return ImageTexture.new()
	cached_logo_texture = ImageTexture.create_from_image(image)
	cached_logo_theme_key = theme_key
	return cached_logo_texture
