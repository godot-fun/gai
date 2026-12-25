@abstract
class_name BubbleContainer
extends PanelContainer

## Base control for chat bubbles. Subclasses own their UI and refresh behavior.

## The chat entry this bubble renders; set by [method ChatBubbleFactory.append].
var chat_entry: ChatEntry = null

@abstract
func apply(session_id: int, entry: ChatEntry) -> void


@abstract
func refresh(entry: ChatEntry) -> void


## Stable card background for this bubble; flash highlight restores to this instead of reading StyleBox mid-tween.
@abstract
func panel_color() -> Color


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass


## TextEdit is intentional: for very large multiline text, Label can use substantially more layout memory.
## Creates selectable, copyable plain text without Markdown or BBCode rendering.
static func create_plain_text_edit(text: String, text_color: Color = Colors.secondary_text, font_size: int = Typography.body_large) -> TextEdit:
	var edit := TextEdit.new()
	edit.text = text
	edit.editable = false
	edit.selecting_enabled = true
	edit.context_menu_enabled = true
	edit.shortcut_keys_enabled = true
	edit.deselect_on_focus_loss_enabled = false
	edit.scroll_fit_content_height = true
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	edit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	edit.add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	edit.add_theme_color_override("background_color", Color.TRANSPARENT)
	edit.add_theme_color_override("font_color", text_color)
	edit.add_theme_color_override("font_readonly_color", text_color)
	edit.add_theme_color_override("font_selected_color", ThemeColor.title_color)
	edit.add_theme_color_override("selection_color", ThemeColor.selection_color)
	edit.add_theme_color_override("caret_color", ThemeColor.accent_theme_color())
	edit.add_theme_font_override("font", Fonts.regular())
	edit.add_theme_font_size_override("font_size", font_size)
	return edit


## Creates a selectable, copyable one-line plain-text field for compact bubble headers.
static func create_plain_text_line_edit(text: String, text_color: Color = Colors.secondary_text, font_size: int = Typography.label_medium) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = text
	edit.editable = false
	edit.selecting_enabled = true
	edit.context_menu_enabled = true
	edit.shortcut_keys_enabled = true
	edit.deselect_on_focus_loss_enabled = false
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	edit.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	edit.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	edit.add_theme_stylebox_override("read_only", StyleBoxEmpty.new())
	edit.add_theme_color_override("font_color", text_color)
	edit.add_theme_color_override("font_uneditable_color", text_color)
	edit.add_theme_color_override("font_selected_color", ThemeColor.title_color)
	edit.add_theme_color_override("selection_color", ThemeColor.selection_color)
	edit.add_theme_font_override("font", Fonts.regular())
	edit.add_theme_font_size_override("font_size", font_size)
	return edit


func apply_panel_style(bg_color: Color) -> void:
	var key := StringName(StringUtils.format("agent.chat.bubble.panel:{}", bg_color.to_html(true)))
	add_theme_stylebox_override("panel", StyleBoxCache.get_shared(key, create_panel_style.bind(bg_color)) as StyleBoxFlat)
	pass


## Give conversation text a little more room at the edges. Tool rows keep their compact panel.
static func message_panel_style(bg_color: Color) -> StyleBoxFlat:
	var key := StringName(StringUtils.format("agent.chat.message.panel:{}", bg_color.to_html(true)))
	return StyleBoxCache.get_shared(key, func() -> StyleBoxFlat:
		var style := create_panel_style(bg_color)
		StyleBoxHelper.apply_margin(style, Margin.ma_3, Margin.ma_5, Margin.ma_4, Margin.ma_5)
		return style
	) as StyleBoxFlat


## Panel that receives the pulse; override when the visible card is not [code]self[/code] (e.g. [UserBubble]).
func flash_panel() -> PanelContainer:
	return self


## Pulses the panel background when this bubble is scrolled into view (e.g. chat search jump).
func flash_highlight() -> void:
	var panel := flash_panel()
	var base_color := panel_color()
	var style := panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	panel.add_theme_stylebox_override("panel", style)
	var apply_pulse := func(weight: float) -> void: style.bg_color = base_color.lerp(Colors.warning, weight)
	var tween := panel.create_tween()
	for _i in 4:
		tween.tween_method(apply_pulse, 0.0, 0.6, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_method(apply_pulse, 0.6, 0.0, 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	pass


static func apply_cached_button_style(button: BaseButton, cache_key: StringName, normal_builder: Callable, hover_builder: Callable, pressed_builder: Callable) -> void:
	var normal := StyleBoxCache.get_shared(StringName(str(cache_key) + ".normal"), normal_builder) as StyleBoxFlat
	var hover := StyleBoxCache.get_shared(StringName(str(cache_key) + ".hover"), hover_builder) as StyleBoxFlat
	var pressed := StyleBoxCache.get_shared(StringName(str(cache_key) + ".pressed"), pressed_builder) as StyleBoxFlat
	var focus := StyleBoxCache.get_shared(StringName(str(cache_key) + ".focus"), func() -> StyleBoxFlat:
		return hover.duplicate() as StyleBoxFlat
	) as StyleBoxFlat
	var disabled := StyleBoxCache.get_shared(StringName(str(cache_key) + ".disabled"), func() -> StyleBoxFlat:
		return normal.duplicate() as StyleBoxFlat
	) as StyleBoxFlat
	var hover_pressed := StyleBoxCache.get_shared(StringName(str(cache_key) + ".hover_pressed"), func() -> StyleBoxFlat:
		return pressed.duplicate() as StyleBoxFlat
	) as StyleBoxFlat
	ButtonStyle.apply_style(button, normal, hover, pressed, focus, disabled, hover_pressed)
	pass


static func create_panel_style(bg_color: Color) -> StyleBoxFlat:
	var style := StyleBoxHelper.create_style_box_flat(bg_color, ControlSize.radius_lg, Margin.ma_3, Margin.ma_3)
	if ThemeColor.is_light_theme():
		style.border_color = Colors.outline_variant
		style.set_border_width_all(ControlSize.border_xs)
		style.shadow_color = Color(0, 0, 0, 0.04)
		style.shadow_size = ControlSize.radius_md
		style.shadow_offset = Vector2(0, ControlSize.radius_xs)
	return style


## Applies the shared appearance for bubble header actions such as Copy, Delete, and Revert.
static func style_header_button(button: Button, bubble_bg: Color, tooltip: String, min_width: float) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = tooltip
	button.custom_minimum_size = Vector2(min_width, ControlSize.xs)
	button.add_theme_font_size_override("font_size", Typography.label_medium)
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.primary_text, ThemeColor.title_color)

	var key := StringName("agent.chat.bubble.header:" + bubble_bg.to_html(true))
	apply_cached_button_style(button, key, create_header_button_style.bind(bubble_bg),
		create_header_button_hover_style.bind(bubble_bg), create_header_button_pressed_style.bind(bubble_bg))
	pass


static func create_header_button_style(bubble_bg: Color) -> StyleBoxFlat:
	return StyleBoxHelper.create_style_box_flat(bubble_bg, ControlSize.radius_sm, Margin.ma_2, Margin.ma_0,
		Colors.outline_variant, ControlSize.border_xs)


static func create_header_button_hover_style(bubble_bg: Color) -> StyleBoxFlat:
	return ButtonStyle.theme_hover_style_for(create_header_button_style(bubble_bg))


static func create_header_button_pressed_style(bubble_bg: Color) -> StyleBoxFlat:
	return ButtonStyle.theme_pressed_style_for(create_header_button_style(bubble_bg))
