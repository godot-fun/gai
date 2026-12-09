class_name AgentToolbar
extends RefCounted

## Top toolbar — panel chrome, GAI logo, and workspace path button theme.

var toolbar_panel: PanelContainer
var logo_label: Label
var workspace_button: Button


func setup(
	p_toolbar_panel: PanelContainer,
	p_logo_label: Label,
	p_workspace_button: Button
) -> void:
	toolbar_panel = p_toolbar_panel
	logo_label = p_logo_label
	workspace_button = p_workspace_button
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	apply_theme()
	pass


func apply_theme() -> void:
	toolbar_panel.add_theme_stylebox_override("panel", build_toolbar_style())
	toolbar_panel.queue_redraw()
	apply_logo_theme()
	workspace_button.add_theme_color_override("font_color", Colors.secondary_text)
	workspace_button.add_theme_color_override("font_hover_color", Colors.primary_text)
	workspace_button.add_theme_color_override("font_pressed_color", Colors.primary_text)
	pass


## GAI wordmark on the far left of the toolbar row.
func apply_logo_theme() -> void:
	var theme_color: Color = ThemeColor.accent_theme_color()
	var logo_font: FontVariation = FontVariation.new()
	logo_font.base_font = Fonts.bold()
	logo_font.spacing_glyph = Typography.letter_spacing_lg
	logo_label.text = Agent.TITLE
	logo_label.tooltip_text = Agent.SUBTITLE
	logo_label.add_theme_font_override("font", logo_font)
	logo_label.add_theme_font_size_override("font_size", Typography.title_medium)
	logo_label.add_theme_color_override("font_color", theme_color if ThemeColor.is_dark_theme() else theme_color.darkened(0.08))
	pass


func build_toolbar_style() -> StyleBoxFlat:
	# deep_surface already reads one step behind the sidebar and chat area, so the row needs no bottom
	# hairline; only the light theme keeps one against the OS title bar above it.
	var style: StyleBoxFlat = StyleBoxHelper.create_style_box_flat(Colors.deep_surface)
	style.content_margin_left = Margin.ma_3
	if ThemeColor.is_light_theme():
		style.border_color = Colors.outline_variant
		style.set_border_width(SIDE_TOP, ControlSize.border_xs)
	return style
