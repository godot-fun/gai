class_name AgentToolbarButton
extends Object

## Native toolbar button states. Monochrome icons use one white texture across all states.


static func bind_theme(refresh: Callable) -> void:
	AgentEvents.events.theme_changed.connect(refresh)
	AgentEvents.events.theme_color_changed.connect(refresh)
	AgentEvents.events.locale_changed.connect(refresh)
	refresh.call()
	pass


## Text actions in the standalone workflow window.
static func style(button: Button, tooltip: String) -> void:
	button.tooltip_text = tooltip
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	button.flat = false
	button.add_theme_font_size_override("font_size", Typography.label_small)
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.primary_text, ThemeColor.accent_theme_color())

	var normal := StyleBoxHelper.create_style_box_flat(Colors.control_surface, ControlSize.radius_md, Margin.ma_2, Margin.ma_1, Colors.outline_variant, ControlSize.border_xs)
	ButtonStyle.apply_style(button, normal,
		StyleBoxHelper.duplicate_with_bg_color(normal, Colors.hover(Colors.control_surface)),
		StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.selected_surface))
	button.add_theme_stylebox_override("hover_pressed", StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.promote(ThemeColor.selected_surface, Weights.w_2)))
	pass


## Keep small glyphs and lettering readable with arbitrary user-picked colors.
static func ink() -> Color:
	var accent := SessionSidebarTheme.accent()
	if ThemeColor.is_dark_theme():
		return accent.lerp(Colors.primary_text, 0.14)
	# Cap luminance in linear space so bright pinks and greens stay legible on tinted fills.
	var linear := accent.srgb_to_linear()
	var luminance := linear.get_luminance()
	return linear.darkened(1.0 - 0.095 / luminance).linear_to_srgb() if luminance > 0.095 else accent


static func style_tool(button: Button, tooltip: String, icon_path: String = "", highlighted: bool = false, icon_size: int = ControlSize.icon_md) -> void:
	button.tooltip_text = tooltip
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	button.flat = false
	button.add_theme_font_override("font", Fonts.medium())
	button.add_theme_font_size_override("font_size", Typography.label_large)
	var accent := ink()
	var padding := Margin.ma_2 if icon_path.is_empty() else Margin.ma_1
	var normal := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_lg, padding)
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.11))
	var pressed := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.17))
	var active_hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.23))
	ButtonStyle.apply_style(button, normal, hover, pressed, hover, normal, active_hover)
	ButtonStyle.apply_font_colors(button, Colors.primary_text.lerp(Colors.secondary_text, 0.34), Colors.primary_text, accent)
	# Cache the glyph at its display size so fine strokes survive fractional UI scales.
	button.icon = null if icon_path.is_empty() else IconStyle.tinted(icon_path, Color.WHITE, icon_size)
	if button.icon != null:
		button.add_theme_constant_override("icon_max_width", icon_size)
		button.add_theme_constant_override("icon_max_height", icon_size)
		button.add_theme_constant_override("h_separation", Margin.ma_1)
		var icon_color := Colors.secondary_text.lerp(Colors.primary_text, 0.15)
		ButtonStyle.apply_icon_colors(button, accent if highlighted else icon_color, Colors.primary_text, accent)
	pass


static func style_toggle(button: Button) -> void:
	button.custom_minimum_size.y = ControlSize.sm
	button.add_theme_font_override("font", Fonts.semibold())
	button.add_theme_font_size_override("font_size", Typography.label_medium)
	var accent := ink()
	var normal := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_md, Margin.ma_1, 0)
	normal.content_margin_left += Margin.ma_2
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(Colors.primary_text, 0.08))
	var active_hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.13))
	ButtonStyle.apply_style(button, normal, hover, normal, hover, normal, active_hover)
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.primary_text, accent)
	pass
