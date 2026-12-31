class_name MovingAccentBorder
extends ColorRect

## Theme-accent highlight traveling along a rounded-rectangle border.
## Use [method attach] to follow a control without affecting its layout.
## Supports rounded rectangles, capsules, and circles. Applying the capsule shape to a square creates
## a circle; applying it to a non-square rectangle creates a capsule. Ellipses and arbitrary outlines
## are not supported.

const DEFAULT_STRENGTH: float = 0.55
const BORDER_SHADER: Shader = preload("res://agent/ui/shader/moving_accent_border.gdshader")

## A negative value selects the capsule shape and derives its radius from the current height.
var corner_radius: float = -1.0
var highlight_strength: float = DEFAULT_STRENGTH
var border_material := ShaderMaterial.new()


## A negative radius follows the capsule shape. The target owns the returned border.
static func attach(target: Control, radius: float = -1.0, strength: float = DEFAULT_STRENGTH) -> MovingAccentBorder:
	# Containers only arrange Control children, so the glow can extend past the target.
	var overlay := Node2D.new()
	target.add_child(overlay)
	var border := MovingAccentBorder.new()
	border.name = "MovingAccentBorder"
	border.corner_radius = radius
	border.set_highlight_strength(strength)
	overlay.add_child(border)
	target.resized.connect(border.fit_target.bind(target))
	border.fit_target(target)
	return border


func fit_target(target: Control) -> void:
	var padding := Vector2.ONE * Margin.ma_1
	position = -padding
	size = target.size + padding * 2.0
	apply_geometry()
	pass


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.TRANSPARENT
	border_material.shader = BORDER_SHADER
	border_material.set_shader_parameter("edge_pad", Margin.ma_1)
	border_material.set_shader_parameter("highlight_strength", highlight_strength)
	material = border_material
	apply_accent_color()
	pass


func set_corner_radius(radius: float) -> void:
	var next_radius := maxf(radius, 0.0)
	if is_equal_approx(corner_radius, next_radius):
		return
	corner_radius = next_radius
	apply_geometry()
	pass


func use_capsule_shape() -> void:
	if corner_radius < 0.0:
		return
	corner_radius = -1.0
	apply_geometry()
	pass


func set_highlight_strength(strength: float) -> void:
	var next_strength := clampf(strength, 0.0, 1.0)
	if is_equal_approx(highlight_strength, next_strength):
		return
	highlight_strength = next_strength
	border_material.set_shader_parameter("highlight_strength", highlight_strength)
	pass


func apply_accent_color() -> void:
	border_material.set_shader_parameter("accent_color", ThemeColor.theme_color)
	pass


func apply_geometry() -> void:
	var radius := corner_radius if corner_radius >= 0.0 else maxf(size.y * 0.5 - Margin.ma_1, 1.0)
	border_material.set_shader_parameter("corner_radius", radius)
	border_material.set_shader_parameter("rect_size", size)
	pass
