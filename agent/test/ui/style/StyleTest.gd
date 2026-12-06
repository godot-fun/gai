## Unit tests for [StyleBoxHelper], [ButtonStyle], [Margin], [DisplayScale], [ThemeColor] helpers, and the builders that go through them.

const GRAY := Color(0.5, 0.5, 0.5)


## [method DisplayScale.compute_ui_scale] maps main-window pixels to viewport units, clamped to 0.5–4.0.
func DisplayScale_compute_ui_scale_test() -> void:
	var scale := DisplayScale.compute_ui_scale()
	assert(scale >= 0.5 and scale <= 4.0)
	pass


## [method DisplayScale.compute_screen_scale] is usable width / 2K reference under the anchor.
func DisplayScale_compute_screen_scale_test() -> void:
	var anchor := Vector2i(200, 300)
	var screen := DisplayServer.get_screen_from_rect(Rect2(Vector2(anchor), Vector2.ONE))
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	var expected := float(usable.size.x) / float(DisplayScale.REF_SCREEN_WIDTH) if usable.size.x > 0 else 1.0
	assert(is_equal_approx(DisplayScale.compute_screen_scale(anchor), expected))
	pass


static func DisplayScale_set_ui_scale_snaps_to_preset_test() -> void:
	var saved := DisplayScale.get_ui_scale()
	DisplayScale.set_ui_scale(1.07)
	assert(is_equal_approx(DisplayScale.get_ui_scale(), 1.05))
	assert(Typography.body_large == roundi(Typography.BODY_LARGE * 1.05))
	assert(Margin.ma_5 == roundi(Margin.STEP * 5.0 * 1.05))
	assert(ControlSize.md == roundi(ControlSize.MD * 1.05))
	DisplayScale.set_ui_scale(saved)
	pass


func ColorBase_follow_theme_test() -> void:
	var original := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	assert(Colors.app_background == Colors.DARK_BACKGROUND)
	assert(Colors.deep_surface == Colors.DARK_DEEP_SURFACE)
	assert(Colors.control_surface == Colors.DARK_CONTROL_SURFACE)
	assert(Colors.chrome_surface == Colors.DARK_CHROME_SURFACE)
	assert(Colors.surface == Colors.DARK_SURFACE)
	assert(Colors.surface_container == Colors.DARK_SURFACE_CONTAINER)
	assert(Colors.surface_container_high == Colors.DARK_SURFACE_CONTAINER_HIGH)
	assert(Colors.surface_container_highest == Colors.DARK_SURFACE_CONTAINER_HIGHEST)
	assert(Colors.outline == Colors.DARK_OUTLINE)
	assert(Colors.outline_variant == Colors.DARK_OUTLINE_VARIANT)
	assert(Colors.primary_text == Colors.DARK_TEXT)
	assert(Colors.secondary_text == Colors.DARK_SECONDARY_TEXT)
	assert(Colors.disabled_text == Colors.DARK_DISABLED)
	assert(Colors.info == Colors.DARK_INFO)
	assert(Colors.success == Colors.DARK_SUCCESS)
	assert(Colors.warning == Colors.DARK_WARNING)
	assert(Colors.error == Colors.DARK_ERROR)
	assert(Colors.purple == Colors.DARK_PURPLE)
	assert(Colors.info_surface == Colors.DARK_INFO_SURFACE)
	assert(Colors.success_surface == Colors.DARK_SUCCESS_SURFACE)
	assert(Colors.warning_surface == Colors.DARK_WARNING_SURFACE)
	assert(Colors.error_surface == Colors.DARK_ERROR_SURFACE)
	assert(Colors.blue_grey_surface == Colors.DARK_BLUE_GREY_SURFACE)
	assert(Colors.grey_surface == Colors.DARK_GREY_SURFACE)
	assert(Colors.purple_surface == Colors.DARK_PURPLE_SURFACE)
	assert(Colors.lime_surface == Colors.DARK_LIME_SURFACE)
	assert(ThemeColor.field_surface == ThemeColor.derive_theme_color(ThemeColor.FIELD_SATURATION_DARK, ThemeColor.FIELD_VALUE_DARK))
	assert(ThemeColor.selected_surface == ThemeColor.DARK_SELECTED_SURFACE_BASE.lerp(ThemeColor.accent_theme_color(), ThemeColor.DARK_SELECTED_SURFACE_MIX))

	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	ThemeColor.refresh_derived_colors()
	assert(Colors.app_background == Colors.LIGHT_BACKGROUND)
	assert(Colors.deep_surface == Colors.LIGHT_DEEP_SURFACE)
	assert(Colors.control_surface == Colors.LIGHT_CONTROL_SURFACE)
	assert(Colors.chrome_surface == Colors.LIGHT_CHROME_SURFACE)
	assert(Colors.surface == Colors.LIGHT_SURFACE)
	assert(Colors.surface_container == Colors.LIGHT_SURFACE_CONTAINER)
	assert(Colors.surface_container_high == Colors.LIGHT_SURFACE_CONTAINER_HIGH)
	assert(Colors.surface_container_highest == Colors.LIGHT_SURFACE_CONTAINER_HIGHEST)
	assert(Colors.outline == Colors.LIGHT_OUTLINE)
	assert(Colors.outline_variant == Colors.LIGHT_OUTLINE_VARIANT)
	assert(Colors.primary_text == Colors.LIGHT_TEXT)
	assert(Colors.secondary_text == Colors.LIGHT_SECONDARY_TEXT)
	assert(Colors.disabled_text == Colors.LIGHT_DISABLED)
	assert(Colors.info == Colors.LIGHT_INFO)
	assert(Colors.success == Colors.LIGHT_SUCCESS)
	assert(Colors.warning == Colors.LIGHT_WARNING)
	assert(Colors.error == Colors.LIGHT_ERROR)
	assert(Colors.purple == Colors.LIGHT_PURPLE)
	assert(Colors.info_surface == Colors.LIGHT_INFO_SURFACE)
	assert(Colors.success_surface == Colors.LIGHT_SUCCESS_SURFACE)
	assert(Colors.warning_surface == Colors.LIGHT_WARNING_SURFACE)
	assert(Colors.error_surface == Colors.LIGHT_ERROR_SURFACE)
	assert(Colors.blue_grey_surface == Colors.LIGHT_BLUE_GREY_SURFACE)
	assert(Colors.grey_surface == Colors.LIGHT_GREY_SURFACE)
	assert(Colors.purple_surface == Colors.LIGHT_PURPLE_SURFACE)
	assert(Colors.lime_surface == Colors.LIGHT_LIME_SURFACE)
	assert(ThemeColor.field_surface == ThemeColor.derive_theme_color(ThemeColor.FIELD_SATURATION_LIGHT, ThemeColor.FIELD_VALUE_LIGHT))
	assert(ThemeColor.selected_surface == ThemeColor.LIGHT_SELECTED_SURFACE_BASE.lerp(ThemeColor.accent_theme_color(), ThemeColor.LIGHT_SELECTED_SURFACE_MIX))

	ThemeColor.current_theme = original
	ThemeColor.refresh_derived_colors()
	pass


func Colors_hover_state_layer_test() -> void:
	var layer := Color(Colors.primary_text, Colors.HOVER_STATE_OPACITY)
	assert(Colors.hover(Colors.surface).is_equal_approx(Colors.surface.blend(layer)))
	assert(Colors.hover(Color.TRANSPARENT).is_equal_approx(layer))
	pass


## The container ladder walks away from `surface` one step at a time: the light theme darkens, the dark
## theme lightens. Inverted values still pass a "does it compile" check but read as a typo on screen —
## a nearly white `highest` makes inline code vanish on a white panel.
func Colors_surface_container_ladder_test() -> void:
	var original := ThemeColor.current_theme

	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	var dark_surface := Colors.surface.get_luminance()
	var dark_container := Colors.surface_container.get_luminance()
	var dark_high := Colors.surface_container_high.get_luminance()
	var dark_highest := Colors.surface_container_highest.get_luminance()
	assert(dark_surface < dark_container)
	assert(dark_container < dark_high)
	assert(dark_high < dark_highest)

	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	ThemeColor.refresh_derived_colors()
	var light_surface := Colors.surface.get_luminance()
	var light_container := Colors.surface_container.get_luminance()
	var light_high := Colors.surface_container_high.get_luminance()
	var light_highest := Colors.surface_container_highest.get_luminance()
	assert(light_surface > light_container)
	assert(light_container > light_high)
	assert(light_high > light_highest)
	# Every step is wide enough to see, including the last one that carries inline code.
	assert(light_high - light_highest > 0.01 and dark_highest - dark_high > 0.01)

	ThemeColor.current_theme = original
	ThemeColor.refresh_derived_colors()
	pass


func Colors_chrome_surface_roles_test() -> void:
	assert(Colors.DARK_SURFACE == Color(0.118, 0.122, 0.133))
	assert(Colors.DARK_TEXT == Color(0.91, 0.92, 0.93))
	assert(Colors.DARK_SECONDARY_TEXT == Color(0.60, 0.63, 0.65))
	assert(Colors.DARK_DISABLED == Color(0.37, 0.39, 0.41))
	assert(Colors.LIGHT_SURFACE == Color(1.00, 1.00, 1.00))
	assert(Colors.LIGHT_TEXT == Color(0.13, 0.13, 0.14))
	assert(Colors.LIGHT_SECONDARY_TEXT == Color(0.37, 0.39, 0.41))
	assert(Colors.LIGHT_DISABLED == Color(0.60, 0.63, 0.65))
	pass


func ThemeColor_promote_demote_test() -> void:
	var original := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	assert(ThemeColor.promote(GRAY, Weights.w_2) == GRAY.lightened(Weights.w_2))
	assert(ThemeColor.demote(GRAY, Weights.w_2) == GRAY.darkened(Weights.w_2))
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	assert(ThemeColor.promote(GRAY, Weights.w_2) == GRAY.darkened(Weights.w_2))
	assert(ThemeColor.demote(GRAY, Weights.w_2) == GRAY.lightened(Weights.w_2))
	ThemeColor.current_theme = original
	pass


func ButtonStyle_with_alpha_test() -> void:
	var tinted := Color(Colors.info, 0.45)
	# `Color` stores 32-bit floats, so compare approximately.
	assert(is_equal_approx(tinted.a, 0.45))
	assert(tinted.r == Colors.info.r and tinted.b == Colors.info.b)
	pass


func StyleBoxHelper_create_style_box_flat_test() -> void:
	var style := StyleBoxHelper.create_style_box_flat(Color(0.1, 0.2, 0.3), 8, Margin.ma_2, Margin.ma_1, Colors.info, 1)
	assert(style.bg_color == Color(0.1, 0.2, 0.3))
	assert(style.corner_radius_top_left == 8 and style.corner_radius_bottom_right == 8)
	assert(style.get_margin(SIDE_LEFT) == Margin.ma_2 and style.get_margin(SIDE_RIGHT) == Margin.ma_2)
	assert(style.get_margin(SIDE_TOP) == Margin.ma_1 and style.get_margin(SIDE_BOTTOM) == Margin.ma_1)
	assert(style.border_width_left == 1 and style.border_color == Colors.info)

	# No border width means no border at all, so a caller that does not want one keeps the default.
	var plain := StyleBoxHelper.create_style_box_flat(Color.WHITE, 4)
	assert(plain.border_width_left == 0 and plain.get_margin(SIDE_LEFT) == 0.0)
	pass


func StyleBoxHelper_apply_margin_test() -> void:
	var style := StyleBoxHelper.create_style_box_flat(Color.WHITE, 4)
	StyleBoxHelper.apply_margin(style, Margin.ma_2, Margin.ma_1, Margin.ma_0, Margin.ma_3)
	assert(style.get_margin(SIDE_LEFT) == Margin.ma_3 and style.get_margin(SIDE_RIGHT) == Margin.ma_1)
	assert(style.get_margin(SIDE_TOP) == Margin.ma_2 and style.get_margin(SIDE_BOTTOM) == Margin.ma_0)

	# Base class on purpose: an empty box takes the same padding as a filled one.
	var empty := StyleBoxEmpty.new()
	StyleBoxHelper.apply_margin(empty, Margin.ma_1, Margin.ma_1, Margin.ma_1, Margin.ma_1)
	assert(empty.get_margin(SIDE_LEFT) == Margin.ma_1)
	pass


## The snackbar shadow is the one card value that cannot be a plain token: the same alpha over a dark
## surface and over a light one reads as either nothing or a smudge.
func Alert_card_shadow_test() -> void:
	var original: ThemeColor.ThemeEnum = ThemeColor.current_theme

	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	var dark := Alert.make_card_style(Colors.info)
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	var light := Alert.make_card_style(Colors.info)
	assert(is_equal_approx(dark.shadow_color.a, Alert.shadow_alpha_dark))
	assert(is_equal_approx(light.shadow_color.a, Alert.shadow_alpha_light))
	assert(dark.shadow_color.a > light.shadow_color.a)
	assert(light.shadow_size == Margin.ma_1)
	assert(light.shadow_offset == Vector2(0, ControlSize.radius_xs))

	ThemeColor.current_theme = original
	pass


## Both feedback cards use the accent surface; the snackbar frames both edges while the desktop toast
## only marks the leading one.
func card_components_test() -> void:
	var snackbar := Alert.make_card_style(Colors.success)
	assert(snackbar.corner_radius_top_left == ControlSize.radius_md)
	assert(snackbar.border_width_left == ControlSize.border_md)
	assert(snackbar.shadow_size == Margin.ma_1)

	var scale := DisplayScale.compute_ui_scale()
	var toast: DesktopToast = DesktopToast.new()
	toast.accent = Colors.success
	toast.build_card()
	var toast_card: StyleBoxFlat = toast.card.get_theme_stylebox("panel") as StyleBoxFlat
	assert(toast_card.bg_color == snackbar.bg_color)
	assert(toast_card.border_color == snackbar.border_color)
	assert(toast_card.border_width_left == DisplayScale.scale_int_floor_min(ControlSize.border_md, scale))
	assert(toast_card.border_width_right == 0)
	# StyleBox stores margins as engine floats, so a non-integer display scale can round-trip with
	# slightly different precision when this scene follows native-window integration tests.
	assert(is_equal_approx(toast_card.get_margin(SIDE_RIGHT), Margin.ma_5 * scale))
	toast.free()
	pass


## Every state box is a copy of the normal one with a new background color, so the border, padding and corners
## only have to be written once — this is the copy that keeps them.
func StyleBoxHelper_duplicate_with_bg_color_test() -> void:
	var normal := StyleBoxHelper.create_style_box_flat(Color(0.2, 0.2, 0.2), 6, Margin.ma_2, Margin.ma_1, Color.WHITE, 1)
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(0.3, 0.3, 0.3))
	assert(hover.bg_color == Color(0.3, 0.3, 0.3))
	assert(hover.border_color == normal.border_color and hover.get_margin(SIDE_LEFT) == Margin.ma_2)
	assert(hover.corner_radius_top_left == 6)
	assert(normal.bg_color == Color(0.2, 0.2, 0.2))

	# A border color is only written when one is given, so a state keeps the normal outline by default.
	var outlined := StyleBoxHelper.duplicate_with_bg_color(normal, Color(0.3, 0.3, 0.3), Color.RED)
	assert(outlined.border_color == Color.RED and normal.border_color == Color.WHITE)
	pass


## A missed `hover_pressed` override resolves to the *default theme* box, not to `pressed`,
## so the helper has to set it. This is what that regression looked like.
func ButtonStyle_apply_test() -> void:
	var normal := StyleBoxHelper.create_style_box_flat(Color(0.2, 0.2, 0.2), 6, Margin.ma_2, Margin.ma_1, Color.WHITE, 1)
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(0.3, 0.3, 0.3))
	var pressed := StyleBoxHelper.duplicate_with_bg_color(normal, Color(0.1, 0.1, 0.1))

	var button := Button.new()
	ButtonStyle.apply_style(button, normal, hover, pressed)
	assert(button.get_theme_stylebox("normal") == normal)
	assert(button.get_theme_stylebox("hover") == hover)
	assert(button.get_theme_stylebox("pressed") == pressed)
	assert((button.get_theme_stylebox("focus") as StyleBoxFlat).bg_color == hover.bg_color)
	assert((button.get_theme_stylebox("disabled") as StyleBoxFlat).bg_color == normal.bg_color)
	assert((button.get_theme_stylebox("hover_pressed") as StyleBoxFlat).bg_color == pressed.bg_color)

	var bare := Button.new()
	bare.add_theme_stylebox_override("pressed", pressed)
	assert(bare.get_theme_stylebox("hover_pressed") != pressed)

	button.free()
	bare.free()
	pass


func ButtonStyle_theme_style_test() -> void:
	var normal := ButtonStyle.theme_normal_style()
	assert(normal.bg_color == ThemeColor.card_surface)
	assert(normal.corner_radius_top_left == ControlSize.radius_md)
	assert(normal.get_margin(SIDE_LEFT) == Margin.ma_2)
	assert(normal.border_color == ThemeColor.accent_theme_color())
	var hover := ButtonStyle.theme_hover_style()
	var pressed := ButtonStyle.theme_pressed_style()
	assert(hover.bg_color == ThemeColor.selected_surface)
	assert(hover.border_color == ThemeColor.alpha_theme_color(Weights.w_10))
	assert(pressed.bg_color == ThemeColor.promote(ThemeColor.selected_surface, Weights.w_2))
	assert(pressed.border_color == ThemeColor.accent_theme_color())
	assert(hover.get_margin(SIDE_LEFT) == normal.get_margin(SIDE_LEFT))
	pass


func ButtonStyle_apply_action_button_test() -> void:
	var button := Button.new()
	ButtonStyle.apply_action_button(button)
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var pressed := button.get_theme_stylebox("pressed") as StyleBoxFlat
	assert(normal.bg_color == Colors.blue_grey_surface)
	assert(hover.bg_color == Colors.hover(Colors.blue_grey_surface))
	assert(pressed.bg_color == ThemeColor.promote(Colors.blue_grey_surface, Weights.w_2))
	assert(button.get_theme_color("font_color") == Colors.primary_text)
	assert(button.get_theme_color("font_hover_color") == Colors.primary_text)
	assert(button.get_theme_color("font_pressed_color") == Colors.primary_text)
	button.free()
	pass


func RangeStyle_apply_spin_box_test() -> void:
	var spin := SpinBox.new()
	RangeStyle.apply_spin_box(spin)
	assert((spin.get_line_edit().get_theme_stylebox("normal") as StyleBoxFlat).bg_color == ThemeColor.field_surface)
	assert(spin.get_theme_color("up_icon_modulate") == Colors.primary_text)
	assert(spin.get_theme_color("up_hover_icon_modulate") == Colors.primary_text)
	assert(spin.get_theme_color("up_pressed_icon_modulate") == ThemeColor.accent_theme_color())
	assert(spin.get_theme_color("up_disabled_icon_modulate") == Colors.disabled_text)
	assert(spin.get_theme_color("down_icon_modulate") == Colors.primary_text)
	assert(spin.get_theme_color("down_disabled_icon_modulate") == Colors.disabled_text)
	assert((spin.get_theme_stylebox("up_background") as StyleBoxFlat).bg_color == ThemeColor.field_surface)
	assert((spin.get_theme_stylebox("up_background") as StyleBoxFlat).border_color == Colors.outline_variant)
	assert((spin.get_theme_stylebox("up_background_hovered") as StyleBoxFlat).bg_color == Colors.hover(ThemeColor.field_surface))
	assert((spin.get_theme_stylebox("up_background_pressed") as StyleBoxFlat).bg_color == ThemeColor.field_surface.blend(Color(Colors.primary_text, RangeStyle.PRESSED_STATE_OPACITY)))
	assert((spin.get_theme_stylebox("up_background_disabled") as StyleBoxFlat).bg_color == ThemeColor.demote(ThemeColor.field_surface))
	assert(spin.get_theme_constant("buttons_width") == ControlSize.icon_xs)
	assert(spin.get_theme_constant("icon_max_width") == ControlSize.icon_xs)
	assert(spin.get_theme_constant("set_min_buttons_width_from_icons") == 0)
	assert(spin.get_theme_constant("field_and_buttons_separation") == Margin.ma_1)
	assert(spin.get_theme_constant("buttons_vertical_separation") == Margin.ma_1)
	assert(spin.get_theme_stylebox("field_and_buttons_separator") is StyleBoxEmpty)
	spin.free()
	pass


func RangeStyle_apply_slider_test() -> void:
	var slider := HSlider.new()
	RangeStyle.apply_slider(slider)
	var track := slider.get_theme_stylebox("slider") as StyleBoxFlat
	assert(track.bg_color == ThemeColor.demote(ThemeColor.field_surface, Weights.w_4))
	assert(track.border_color == Colors.outline_variant)
	# The track height comes from the box margins, so a zero minimum size would draw nothing.
	assert(track.get_minimum_size().y > 0)
	var filled := slider.get_theme_stylebox("grabber_area") as StyleBoxFlat
	assert(filled.bg_color == ThemeColor.accent_theme_color())
	assert(filled.get_minimum_size().y == track.get_minimum_size().y)
	assert((slider.get_theme_stylebox("grabber_area_highlight") as StyleBoxFlat).bg_color == ThemeColor.promote(ThemeColor.accent_theme_color(), Weights.w_2))
	assert(slider.get_theme_constant("center_grabber") == 0)
	slider.free()
	pass


func ButtonStyle_apply_option_button_test() -> void:
	var option := OptionButton.new()
	var normal := StyleBoxHelper.create_style_box_flat(Color(0.2, 0.2, 0.2), 6, Margin.ma_2, Margin.ma_1, Color.WHITE, 1)
	ButtonStyle.apply_option_button(option, normal, Color.BLACK)
	var hover: StyleBoxFlat = option.get_theme_stylebox("hover") as StyleBoxFlat
	assert(option.get_theme_stylebox("normal") == normal)
	assert(hover.border_color == ThemeColor.accent_theme_color())
	assert((option.get_theme_stylebox("pressed") as StyleBoxFlat).border_color == ThemeColor.accent_theme_color())
	var focus := option.get_theme_stylebox("focus") as StyleBoxFlat
	assert(focus.border_color == ThemeColor.accent_theme_color())
	assert(focus.border_width_left == ControlSize.border_sm)
	assert(option.get_theme_constant("arrow_margin") == Margin.ma_3)
	assert(option.get_theme_constant("modulate_arrow") == 1)
	assert(option.get_theme_color("font_color") == Color.BLACK)
	option.free()
	pass


func LineEditStyle_apply_test() -> void:
	var edit := LineEdit.new()
	edit.clear_button_enabled = true
	var normal := StyleBoxHelper.create_style_box_flat(Color(0.2, 0.2, 0.2), 6, Margin.ma_2, Margin.ma_1, Color.WHITE, 1)
	LineEditStyle.apply(edit, normal, Color.BLACK, Color.GRAY, Color.BLUE)
	var focus: StyleBoxFlat = edit.get_theme_stylebox("focus") as StyleBoxFlat
	assert(edit.get_theme_color("font_color") == Color.BLACK)
	assert(edit.get_theme_color("font_uneditable_color") == Colors.disabled_text)
	assert(edit.get_theme_color("font_placeholder_color") == Color.GRAY)
	assert(edit.get_theme_color("selection_color") == Color.BLUE)
	assert(focus.border_color == ThemeColor.accent_theme_color())
	assert(focus.border_width_left == ControlSize.border_sm)
	var read_only := edit.get_theme_stylebox("read_only") as StyleBoxFlat
	assert(read_only != normal)
	assert(read_only.bg_color == ThemeColor.demote(normal.bg_color))
	assert(read_only.border_color == Colors.outline_variant)
	assert(edit.get_theme_color("clear_button_color") == Colors.secondary_text)
	edit.free()
	pass


func LineEditStyle_apply_default_style_test() -> void:
	var edit := LineEdit.new()
	LineEditStyle.apply(edit)
	var normal: StyleBoxFlat = edit.get_theme_stylebox("normal") as StyleBoxFlat
	assert(normal.bg_color == ThemeColor.field_surface)
	assert(normal.corner_radius_top_left == ControlSize.radius_md)
	assert(normal.get_margin(SIDE_LEFT) == Margin.ma_3)
	assert(normal.border_color == Colors.outline)
	assert(normal.border_width_left == ControlSize.border_xs)
	assert(edit.get_theme_stylebox("focus") is StyleBoxFlat)
	edit.free()
	pass


func LineEditStyle_theme_normal_style_test() -> void:
	var normal := LineEditStyle.theme_normal_style()
	assert(normal.bg_color == ThemeColor.field_surface)
	assert(normal.corner_radius_top_left == ControlSize.radius_md)
	assert(normal.get_margin(SIDE_LEFT) == Margin.ma_3)
	assert(normal.border_color == Colors.outline)
	pass


## Same hole on the text side: the default theme paints focus and hover-pressed text near white,
## so a button that only overrides normal / hover / pressed goes blank on a light surface.
func ButtonStyle_apply_font_colors_test() -> void:
	var button := Button.new()
	ButtonStyle.apply_font_colors(button, Color.BLACK, Color.RED, Color.GREEN)
	assert(button.get_theme_color("font_color") == Color.BLACK)
	assert(button.get_theme_color("font_hover_color") == Color.RED)
	assert(button.get_theme_color("font_pressed_color") == Color.GREEN)
	assert(button.get_theme_color("font_focus_color") == Color.RED)
	assert(button.get_theme_color("font_hover_pressed_color") == Color.GREEN)
	assert(button.get_theme_color("font_disabled_color") == Color(Color.BLACK, 0.5))
	button.free()
	pass


func ButtonStyle_apply_flat_icon_button_test() -> void:
	var button := Button.new()
	ButtonStyle.apply_flat_icon_button(button)
	var normal: StyleBoxFlat = button.get_theme_stylebox("normal") as StyleBoxFlat
	assert(normal.bg_color == Color.TRANSPARENT)
	assert(button.get_theme_color("font_color") == Colors.secondary_text)
	assert(button.get_theme_color("icon_pressed_color") == ThemeColor.accent_theme_color())
	button.free()
	pass


func ButtonStyle_apply_icon_colors_test() -> void:
	var button := Button.new()
	ButtonStyle.apply_icon_colors(button, Color.BLACK, Color.RED, Color.GREEN)
	assert(button.get_theme_color("icon_normal_color") == Color.BLACK)
	assert(button.get_theme_color("icon_hover_color") == Color.RED)
	assert(button.get_theme_color("icon_pressed_color") == Color.GREEN)
	assert(button.get_theme_color("icon_focus_color") == Color.RED)
	assert(button.get_theme_color("icon_hover_pressed_color") == Color.GREEN)
	assert(button.get_theme_color("icon_disabled_color") == Color(Color.BLACK, 0.5))
	button.free()
	pass


## A glyph button stays square on every tier and shows its hover as a filled disc, never as the
## outlined box a text button beside it uses. The disc radius is half the tier, so the shape is a circle.
func ButtonStyle_apply_icon_button_test() -> void:
	var button := Button.new()
	ButtonStyle.apply_icon_button(button)
	assert(button.custom_minimum_size == ControlSize.square(ControlSize.sm))
	# The glyph takes the room left after the ma_1 padding, which lands on the matching icon token at
	# 100% (sm → icon_md). Other presets round the tier and the padding independently, so derive the
	# expectation from the live tokens and allow the one-pixel rounding drift.
	var icon_size := ControlSize.sm - 2 * Margin.ma_1
	assert(button.get_theme_constant("icon_max_width") == icon_size)
	assert(button.get_theme_constant("icon_max_height") == icon_size)
	assert(absi(icon_size - ControlSize.icon_md) <= 1)
	assert(button.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND)
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	assert(normal.bg_color.a == 0.0)
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	assert(hover.bg_color == ThemeColor.selected_surface)
	assert(hover.corner_radius_top_left == ControlSize.sm / 2)
	assert(hover.get_margin(SIDE_LEFT) == Margin.ma_1)
	var pressed := button.get_theme_stylebox("pressed") as StyleBoxFlat
	assert(pressed.bg_color == ThemeColor.selected_surface.lerp(ThemeColor.accent_theme_color(), Weights.w_2))
	button.free()

	# The same rule holds for a smaller tier: the glyph takes the room left after the ma_1 padding.
	var small := Button.new()
	ButtonStyle.apply_icon_button(small, ControlSize.xs)
	assert(small.custom_minimum_size == ControlSize.square(ControlSize.xs))
	assert(small.get_theme_constant("icon_max_width") == ControlSize.xs - 2 * Margin.ma_1)
	small.free()
	pass


## The factory returns a ready-to-add button: rasterized glyph, tooltip, accent icon, hover chrome.
## A caller that wants a different icon only swaps the path.
func ButtonStyle_create_icon_button_test() -> void:
	var button := ButtonStyle.create_icon_button("res://agent/asset/image/ui/help.svg", "help text")
	assert(button.tooltip_text == "help text")
	assert(button.icon != null and button.icon.get_width() > 0)
	assert(button.get_theme_color("icon_normal_color") == ThemeColor.accent_theme_color())
	assert(button.get_theme_color("icon_hover_color") == ThemeColor.accent_theme_color())
	assert(button.custom_minimum_size == ControlSize.square(ControlSize.sm))

	# Transparent is the "unset" sentinel; an explicit color wins.
	var tinted := ButtonStyle.create_icon_button("res://agent/asset/image/ui/help.svg", "", ControlSize.xs, Color.RED)
	assert(tinted.get_theme_color("icon_normal_color") == Color.RED)
	assert(tinted.custom_minimum_size == ControlSize.square(ControlSize.xs))
	button.free()
	tinted.free()
	pass


func FileDialogStyle_apply_test() -> void:
	var dialog := FileDialog.new()
	FileDialogStyle.apply(dialog)
	var dialog_panel: StyleBoxFlat = dialog.theme.get_stylebox("panel", "AcceptDialog") as StyleBoxFlat
	var file_list_panel: StyleBoxFlat = dialog.theme.get_stylebox("panel", "ItemListSecondary") as StyleBoxFlat
	assert(dialog_panel.bg_color == ThemeColor.inset_surface)
	assert(dialog_panel.expand_margin_left == ControlSize.border_xs)
	assert(dialog_panel.expand_margin_top == ControlSize.border_xs)
	assert(dialog_panel.expand_margin_right == ControlSize.border_xs)
	assert(dialog_panel.expand_margin_bottom == ControlSize.border_xs)
	assert(file_list_panel.bg_color == ThemeColor.card_surface)
	assert(file_list_panel.border_color == Colors.outline_variant)
	assert(dialog.get_theme_color("folder_icon_color") == Colors.info.lerp(ThemeColor.accent_theme_color(), 0.35))
	assert(dialog.get_theme_color("file_disabled_color") == Colors.disabled_text)
	assert(dialog.get_theme_color("title_color") == ThemeColor.title_color)
	assert(dialog.transient)
	# Exclusive dialogs block the parent window; Godot only sends outside-click close requests for
	# non-exclusive popups, so the title-bar close button and Esc remain the dismissal paths.
	assert(dialog.exclusive)
	assert(not dialog.popup_window)
	assert(dialog.close_requested.is_connected(FileDialogStyle.hide_dialog.bind(dialog)))
	assert(dialog.window_input.is_connected(FileDialogStyle.on_dialog_window_input.bind(dialog)))
	assert(dialog.get_theme_font("title_font") == Fonts.semibold())
	assert(dialog.theme.get_color("font_color", "Label") == ThemeColor.title_color)
	var confirm: Button = dialog.get_ok_button()
	assert((confirm.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Color.TRANSPARENT)
	assert((confirm.get_theme_stylebox("hover") as StyleBoxFlat).bg_color == ThemeColor.selected_surface)
	assert((confirm.get_theme_stylebox("pressed") as StyleBoxFlat).bg_color == ThemeColor.accent_theme_color())
	assert(confirm.get_theme_color("font_color") == ThemeColor.accent_theme_color())
	var cancel: Button = dialog.get_cancel_button()
	assert((cancel.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == Color.TRANSPARENT)
	assert((cancel.get_theme_stylebox("normal") as StyleBoxFlat).border_color == Color(ThemeColor.title_color, 0.35))
	assert((cancel.get_theme_stylebox("hover") as StyleBoxFlat).bg_color == Colors.error_surface)
	assert((cancel.get_theme_stylebox("pressed") as StyleBoxFlat).bg_color == Colors.error)
	assert(cancel.get_theme_color("font_color") == ThemeColor.title_color)
	assert(cancel.get_theme_color("font_pressed_color") == ThemeColor.inset_surface)
	dialog.free()
	pass


func FileDialogStyle_path_option_test() -> void:
	var option := OptionButton.new()
	FileDialogStyle.style_path_option(option)
	var normal: StyleBoxFlat = option.get_theme_stylebox("normal") as StyleBoxFlat
	var hover: StyleBoxFlat = option.get_theme_stylebox("hover") as StyleBoxFlat
	assert(normal.bg_color == ThemeColor.card_surface)
	assert(normal.border_color == Colors.outline)
	assert(normal.border_width_left == ControlSize.border_xs)
	assert(hover.bg_color == ThemeColor.card_surface)
	assert(hover.border_color == ThemeColor.accent_theme_color())
	assert(option.get_theme_color("font_color") == ThemeColor.title_color)
	option.free()
	pass


func FileDialogStyle_internal_controls_test() -> void:
	var dialog := FileDialog.new()
	FileDialogStyle.apply(dialog)
	var drive_selector := find_internal_option_button(dialog)
	assert(drive_selector != null)
	var normal: StyleBoxFlat = drive_selector.get_theme_stylebox("normal") as StyleBoxFlat
	assert(normal.bg_color == ThemeColor.field_surface)
	dialog.free()
	pass


func FileDialogStyle_apply_label_text_test() -> void:
	var label := Label.new()
	label.text = "Favorites:"
	FileDialogStyle.apply_label_text(label, {"Favorites:": "收藏夹："})
	assert(label.text == "收藏夹：")
	assert(label.get_meta("file_dialog_label_source") == "Favorites:")
	label.free()
	pass


func FileDialogStyle_apply_tooltip_text_test() -> void:
	var button := Button.new()
	button.tooltip_text = "View items as a grid of thumbnails."
	FileDialogStyle.apply_tooltip_text(button, {"View items as a grid of thumbnails.": "以缩略图网格方式查看项目。"})
	assert(button.tooltip_text == "以缩略图网格方式查看项目。")
	assert(button.get_meta("file_dialog_tooltip_source") == "View items as a grid of thumbnails.")
	button.free()
	pass


func FileDialogStyle_apply_popup_menu_text_test() -> void:
	var popup_menu := PopupMenu.new()
	popup_menu.add_item("Sort by Name (Ascending)")
	FileDialogStyle.apply_popup_menu_text(popup_menu, {"Sort by Name (Ascending)": "按名称排序（升序）"})
	assert(popup_menu.get_item_text(0) == "按名称排序（升序）")
	popup_menu.free()
	pass


func FileDialogStyle_file_list_selection_test() -> void:
	var list := ItemList.new()
	FileDialogStyle.style_item_list(list)
	var hovered: StyleBoxFlat = list.get_theme_stylebox("hovered") as StyleBoxFlat
	var selected: StyleBoxFlat = list.get_theme_stylebox("selected") as StyleBoxFlat
	var hovered_selected: StyleBoxFlat = list.get_theme_stylebox("hovered_selected") as StyleBoxFlat
	assert(hovered.bg_color == ThemeColor.inset_surface.lerp(ThemeColor.accent_theme_color(), Weights.w_2))
	assert(hovered.corner_radius_top_left == 0 and hovered.corner_radius_bottom_right == 0)
	assert(hovered.border_width_top == 0 and hovered.border_width_bottom == 0)
	assert(selected.bg_color == FileDialogStyle.file_list_selection_surface())
	assert(hovered_selected.bg_color == FileDialogStyle.file_list_selection_surface())
	assert(selected.corner_radius_top_left == 0 and selected.corner_radius_bottom_right == 0)
	assert(list.get_theme_color("font_selected_color") == ThemeColor.title_color)
	assert(list.get_theme_color("font_hovered_selected_color") == ThemeColor.title_color)
	list.free()
	pass


func FileDialogStyle_full_width_tree_selection_test() -> void:
	var tree := Tree.new()
	FileDialogStyle.style_tree(tree)
	var selected := tree.get_theme_stylebox("selected") as StyleBoxFlat
	var selected_focus := tree.get_theme_stylebox("selected_focus") as StyleBoxFlat
	var hovered := tree.get_theme_stylebox("hovered") as StyleBoxFlat
	assert(selected.corner_radius_top_left == 0 and selected.corner_radius_bottom_right == 0)
	assert(selected.expand_margin_left >= 4096 and selected.expand_margin_right >= 4096)
	assert(selected_focus.expand_margin_left >= 4096 and selected_focus.expand_margin_right >= 4096)
	assert(hovered.corner_radius_top_left == 0 and hovered.corner_radius_bottom_right == 0)
	assert(hovered.expand_margin_left >= 4096 and hovered.expand_margin_right >= 4096)
	assert(hovered.border_width_top == 0 and hovered.border_width_bottom == 0)
	tree.free()
	pass


func FileDialogStyle_popup_menu_test() -> void:
	var dialog := FileDialog.new()
	var menu := PopupMenu.new()
	dialog.add_child(menu, false, Node.INTERNAL_MODE_FRONT)
	FileDialogStyle.apply(dialog)
	var panel: StyleBoxFlat = menu.get_theme_stylebox("panel") as StyleBoxFlat
	assert(panel.bg_color == ThemeColor.inset_surface)
	assert(menu.get_theme_color("font_color") == Colors.primary_text)
	assert(menu.get_theme_color("font_disabled_color") == Colors.disabled_text)
	dialog.free()
	pass


func FileDialogStyle_menu_button_test() -> void:
	var button := MenuButton.new()
	FileDialogStyle.style_control(button)
	var normal: StyleBoxFlat = button.get_theme_stylebox("normal") as StyleBoxFlat
	assert(normal.bg_color == Color.TRANSPARENT)
	assert(button.get_theme_color("font_color") == Colors.secondary_text)
	button.free()
	pass


func find_internal_option_button(root: Node) -> OptionButton:
	for child in root.get_children(true):
		if child is OptionButton:
			return child as OptionButton
		var nested := find_internal_option_button(child)
		if nested != null:
			return nested
	return null
