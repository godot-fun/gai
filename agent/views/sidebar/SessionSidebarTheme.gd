class_name SessionSidebarTheme
extends Object

## Shared row geometry keeps the title, inline editor and drag preview aligned at every UI scale.


static func mineral() -> Color:
	var color := ThemeColor.accent_theme_color()
	return Color.from_hsv(fposmod(color.h + 0.076, 1.0), minf(0.85, color.s * 1.2), 0.79)


static func surface() -> Color:
	var paper := Colors.chrome_surface.lerp(Colors.surface, 0.45)
	if ThemeColor.is_dark_theme():
		paper = Colors.deep_surface.lerp(Colors.chrome_surface, 0.42)
	return paper.lerp(mineral(), 0.025)


## Keep tiny indicators legible even when the user has picked a very dark or very pale accent.
static func accent() -> Color:
	var color := ThemeColor.accent_theme_color()
	var brightness := color.get_luminance()
	if ThemeColor.is_dark_theme() and brightness < 0.62:
		return color.lightened((0.62 - brightness) / (1.0 - brightness))
	if ThemeColor.is_light_theme() and brightness > 0.43:
		return color.darkened(1.0 - 0.43 / brightness)
	return color


static func marker() -> StyleBox:
	return StyleBoxCache.get_shared(&"session_row_marker", func() -> StyleBoxFlat:
		return StyleBoxHelper.create_style_box_flat(accent(), ControlSize.radius_xs))


static func title_veil() -> StyleBox:
	return StyleBoxCache.get_shared(&"session_title_veil", func() -> StyleBoxFlat:
		var style := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_lg)
		style.shadow_color = Color(surface(), 0.56 if ThemeColor.is_dark_theme() else 0.50)
		style.shadow_size = Margin.ma_7
		return style)


static func row(selected: bool, hovered: bool, editing: bool) -> StyleBoxFlat:
	var style := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_lg)
	if editing:
		style.bg_color = Colors.surface
		style.border_color = accent()
		style.set_border_width_all(ControlSize.border_xs)
	elif selected:
		# Blend a wide border into the fill. The zero content margins keep the title flush.
		var tint := accent()
		var lift := 0.045 if hovered else 0.0
		style.border_blend = true
		style.border_width_left = AgentLayout.sidebar_min_width - 2 * (Margin.ma_3 + ControlSize.radius_lg)
		style.border_color = surface().lerp(tint, 0.26 + lift)
		style.bg_color = surface().lerp(mineral(), 0.15 + lift)
	elif hovered:
		style.bg_color = Colors.hover(surface())
	return style


static func title_box(right: int) -> StyleBoxFlat:
	var box := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, 0, Margin.ma_3)
	box.content_margin_right = right
	return box


## Only the right inset changes when a status or action appears.
static func apply_title(item: SessionRow) -> void:
	var button := item.title_button
	var emphasized := item.selected or item.unread_label.visible
	var box: StyleBoxFlat
	if item.delete_button.visible or item.running:
		box = StyleBoxCache.get_shared(&"session_row_action", title_box.bind(ControlSize.sm + Margin.ma_2))
	elif item.unread_label.visible:
		box = StyleBoxCache.get_shared(&"session_row_unread", title_box.bind(Margin.ma_7))
	else:
		box = StyleBoxCache.get_shared(&"session_row_title", title_box.bind(Margin.ma_3))
	ButtonStyle.apply_style(button, box, box, box, box, box, box)
	button.add_theme_font_size_override("font_size", Typography.body_medium)
	button.add_theme_font_override("font", Fonts.semibold() if emphasized else Fonts.regular())
	var text_color := Colors.primary_text if emphasized or item.hovered else Colors.primary_text.lerp(Colors.secondary_text, 0.34)
	ButtonStyle.apply_font_colors(button, text_color, text_color, text_color)
	pass


static func tooltip_theme() -> Theme:
	var theme := Theme.new()
	var fill := Colors.surface_container if ThemeColor.is_dark_theme() else Colors.surface
	var panel := StyleBoxHelper.create_style_box_flat(fill, ControlSize.radius_lg, Margin.ma_3, Margin.ma_2,
			Colors.outline_variant, ControlSize.border_xs)
	theme.set_stylebox("panel", "TooltipPanel", panel)
	theme.set_font("font", "TooltipLabel", Fonts.regular())
	theme.set_font_size("font_size", "TooltipLabel", Typography.body_medium)
	theme.set_color("font_color", "TooltipLabel", Colors.primary_text)
	return theme


static func apply_delete(button: Button) -> void:
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	var clear := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_md)
	var hover := StyleBoxHelper.duplicate_with_bg_color(clear, Color(Colors.error, 0.12))
	var pressed := StyleBoxHelper.duplicate_with_bg_color(clear, Color(Colors.error, 0.2))
	ButtonStyle.apply_style(button, clear, hover, pressed, clear, clear, pressed)
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.error, Colors.error)
	pass


static func drag_ghost() -> StyleBoxFlat:
	var style := StyleBoxHelper.create_style_box_flat(Colors.chrome_surface.lerp(accent(), 0.12),
			ControlSize.radius_lg, Margin.ma_3, 0, Color(accent(), 0.55), ControlSize.border_xs)
	style.shadow_color = Color(Color.BLACK, 0.32 if ThemeColor.is_dark_theme() else 0.16)
	style.shadow_size = Margin.ma_2
	style.shadow_offset = Vector2(0, Margin.ma_1)
	return style


static func apply_rename_field(edit: LineEdit, title_button: Button) -> void:
	copy_font(edit, title_button)
	edit.add_theme_color_override("font_color", Colors.primary_text)
	edit.add_theme_color_override("font_placeholder_color", Colors.secondary_text)
	edit.add_theme_color_override("caret_color", accent())
	edit.add_theme_color_override("font_selected_color", ThemeColor.title_color)
	edit.add_theme_color_override("selection_color", ThemeColor.selection_color)
	edit.caret_blink = true
	edit.add_theme_stylebox_override("normal", title_button.get_theme_stylebox("normal"))
	edit.add_theme_stylebox_override("focus", StyleBoxCache.empty)
	pass


static func copy_font(target: Control, source: Control) -> void:
	target.add_theme_font_override("font", source.get_theme_font("font"))
	target.add_theme_font_size_override("font_size", source.get_theme_font_size("font_size"))
	pass
