class_name NewSessionButton
extends Button

## The sidebar supplies the sky's clock. Hover adds a gesture to both trails.

signal glint_moved(progress: float)

const SKY_SHADER := preload("res://agent/views/sidebar/new_session.gdshader")

@onready var background: ColorRect = $Background
var sky := ShaderMaterial.new()
var transition: Tween


func _ready() -> void:
	sky.shader = SKY_SHADER
	sky.set_shader_parameter("hover", 0.0)
	background.material = sky
	background.resized.connect(update_geometry)
	mouse_entered.connect(set_hover.bind(true))
	mouse_exited.connect(set_hover.bind(false))
	button_down.connect(set_pressed_tint.bind(true))
	button_up.connect(set_pressed_tint.bind(false))
	pass


func apply_theme() -> void:
	custom_minimum_size.y = ControlSize.xxl
	add_theme_font_override("font", Fonts.semibold())
	add_theme_font_size_override("font_size", Typography.title_medium)
	var clear := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, 0, Margin.ma_3)
	clear.content_margin_left += ControlSize.icon_lg + Margin.ma_2
	ButtonStyle.apply_style(self, clear, clear, clear)

	var ink := Colors.LIGHT_SURFACE if ThemeColor.is_dark_theme() else Colors.DARK_DEEP_SURFACE
	ButtonStyle.apply_font_colors(self, ink, ink, ink)
	sky.set_shader_parameter("base", ThemeColor.accent_theme_color())
	sky.set_shader_parameter("mineral", SessionSidebarTheme.mineral())
	sky.set_shader_parameter("night", ThemeColor.is_dark_theme())
	apply_locale()
	update_geometry()
	pass


## Keep the artwork clear of the translated label, including after a UI scale change.
func apply_locale() -> void:
	text = I18n.t("agent.sidebar.new_session")
	var font := get_theme_font("font")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
	sky.set_shader_parameter("label_end", get_theme_stylebox("normal").get_margin(SIDE_LEFT) + width)
	pass


func _draw() -> void:
	var center := Vector2(Margin.ma_3 + ControlSize.icon_lg * 0.5, size.y * 0.5)
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var arm := axis * ControlSize.icon_sm * 0.45
		draw_line(center - arm, center + arm, get_theme_color("font_color"), ControlSize.border_sm, true)
	pass


func update_geometry() -> void:
	sky.set_shader_parameter("rect_size", background.size)
	sky.set_shader_parameter("radius", float(ControlSize.radius_xl))
	pass


func set_hover(active: bool) -> void:
	if transition != null:
		transition.kill()
	var start: float = sky.get_shader_parameter("hover")
	var target := 1.0 if active else 0.0
	var duration := lerpf(0.18, 0.52, absf(target - start))
	transition = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	transition.tween_method(move_glint, start, target, duration)
	pass


func move_glint(progress: float) -> void:
	sky.set_shader_parameter("hover", progress)
	glint_moved.emit(progress)
	pass


func set_pressed_tint(active: bool) -> void:
	sky.set_shader_parameter("pressed", active)
	pass
