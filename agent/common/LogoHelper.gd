class_name LogoHelper
extends Object

## Loads the app logo with theme-aware AI lettering and accent colors.
static func load_logo_image(
	scale: float = 1.0,
	color_replacements: Dictionary = {}
) -> Image:
	var svg_source := FileAccess.get_file_as_string("res://icon.svg")
	if svg_source.is_empty():
		return Image.new()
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
	for source_color in color_replacements:
		replacements[String(source_color)] = color_replacements[source_color]
	for source_color in replacements:
		var target_color: Color = replacements[source_color]
		colored_svg = colored_svg.replace(String(source_color), "#" + target_color.to_html(false))
	var image := Image.new()
	if image.load_svg_from_string(colored_svg, maxf(scale, 0.01)) != OK:
		return Image.new()
	return image


## Loads the app logo as a texture using the active theme's AI lettering color.
static func load_logo() -> ImageTexture:
	var image := load_logo_image()
	return ImageTexture.create_from_image(image) if not image.is_empty() else ImageTexture.new()
