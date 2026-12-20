class_name NewSessionButton
extends Button

## The glass fan moves only during the hover transition. The list itself has no shaders.

const GLASS_SHADER := preload("res://agent/views/sidebar/new_session.gdshader")

@onready var background: ColorRect = $Background
var glass := ShaderMaterial.new()
var transition: Tween


func _ready() -> void:
	glass.shader = GLASS_SHADER
	glass.set_shader_parameter("hover", 0.0)
	background.material = glass
	background.resized.connect(update_geometry)
	mouse_entered.connect(set_hover.bind(true))
	mouse_exited.connect(set_hover.bind(false))
	button_down.connect(set_pressed_tint.bind(true))
	button_up.connect(set_pressed_tint.bind(false))
	pass


func apply_theme() -> void:
	custom_minimum_size.y = ControlSize.xl
	icon = IconStyle.tinted(Icons.MDI_ADD, Color.WHITE, ControlSize.icon_lg)
	add_theme_constant_override("h_separation", Margin.ma_2)
	add_theme_font_override("font", Fonts.semibold())
	add_theme_font_size_override("font_size", Typography.title_medium)
	var clear := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, 0, Margin.ma_3)
	ButtonStyle.apply_style(self, clear, clear, clear)

	var accent := ThemeColor.accent_theme_color()
	var ink := Colors.DARK_DEEP_SURFACE if accent.srgb_to_linear().get_luminance() > 0.18 else Colors.LIGHT_SURFACE
	ButtonStyle.apply_font_colors(self, ink, ink, ink)
	ButtonStyle.apply_icon_colors(self, ink, ink, ink)
	glass.set_shader_parameter("base", accent)
	glass.set_shader_parameter("ink", ink)
	update_geometry()
	pass


func update_geometry() -> void:
	glass.set_shader_parameter("rect_size", background.size)
	glass.set_shader_parameter("radius", float(ControlSize.radius_xl))
	pass


func set_hover(active: bool) -> void:
	if transition != null:
		transition.kill()
	transition = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	transition.tween_property(glass, "shader_parameter/hover", 1.0 if active else 0.0, 0.32)
	pass


func set_pressed_tint(active: bool) -> void:
	glass.set_shader_parameter("pressed", active)
	pass
