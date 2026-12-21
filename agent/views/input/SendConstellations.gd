extends RefCounted

## A single stroke per constellation. The first point is the brightest star.
## Retrace a line to reach a branch (the shader takes the maximum brightness).
const MAX_POINTS := 16
const CHANCE := 0.08
const PLANE := [
	Vector2(0.51, -0.54), Vector2(-0.71, -0.12), Vector2(-0.17, 0.08), Vector2(0.51, -0.54),
	Vector2(0.38, 0.53), Vector2(0.12, 0.275), Vector2(-0.08, 0.56), Vector2(-0.17, 0.08),
	Vector2(-0.08, 0.56), Vector2(0.51, -0.54),
]
const DIPPER := [
	Vector2(-0.78, -0.37), Vector2(-0.52, -0.39), Vector2(-0.30, -0.22), Vector2(-0.13, 0.02),
	Vector2(0.53, -0.08), Vector2(0.47, 0.34), Vector2(-0.01, 0.39), Vector2(-0.13, 0.02),
]
const WHALE := [
	Vector2(0.74, -0.31), Vector2(0.44, -0.25), Vector2(0.26, -0.46), Vector2(0.36, -0.09),
	Vector2(0.20, 0.07), Vector2(0.02, -0.17), Vector2(-0.26, -0.29), Vector2(-0.55, -0.21),
	Vector2(-0.72, 0.02), Vector2(-0.63, 0.27), Vector2(-0.31, 0.41), Vector2(0.00, 0.42),
	Vector2(0.28, 0.29), Vector2(0.46, 0.04), Vector2(0.49, -0.10), Vector2(0.74, -0.31),
]
const HEART := [
	Vector2(0.0, 0.60), Vector2(-0.55, 0.05), Vector2(-0.66, -0.23), Vector2(-0.52, -0.46),
	Vector2(-0.25, -0.52), Vector2(0.0, -0.32), Vector2(0.25, -0.52), Vector2(0.52, -0.46),
	Vector2(0.66, -0.23), Vector2(0.55, 0.05), Vector2(0.0, 0.60),
]
const ROCKET := [
	Vector2(0.52, -0.59), Vector2(0.08, -0.51), Vector2(-0.25, -0.21), Vector2(-0.51, -0.22),
	Vector2(-0.70, 0.08), Vector2(-0.39, 0.04), Vector2(-0.10, 0.33), Vector2(-0.13, 0.64),
	Vector2(0.17, 0.45), Vector2(0.15, 0.19), Vector2(0.45, -0.15), Vector2(0.52, -0.59),
]
const PILOT := [
	Vector2(0.0, -0.67), Vector2(0.0, -0.36), Vector2(-0.44, -0.36), Vector2(-0.61, -0.17),
	Vector2(-0.61, 0.26), Vector2(-0.39, 0.46), Vector2(0.39, 0.46), Vector2(0.61, 0.26),
	Vector2(0.61, -0.17), Vector2(0.44, -0.36), Vector2(0.0, -0.36),
]


static func select(roll: float, local: Dictionary, streak: int) -> Array:
	if roll < 0.05:
		return PILOT
	if local.month * 100 + local.day in [101, 214, 520, 1225]:
		return HEART
	if streak >= 3 and roll < 0.45:
		return ROCKET
	if (local.hour >= 22 or local.hour < 5) and roll < 0.75:
		return DIPPER
	return WHALE if roll > 0.76 else PLANE


static func apply(paint: ShaderMaterial, points: Array) -> void:
	paint.set_shader_parameter("star_count", points.size())
	if not points.is_empty():
		var path := PackedVector2Array(points)
		path.resize(MAX_POINTS)
		paint.set_shader_parameter("star_path_points", path)
		paint.set_shader_parameter("star_visor", points == PILOT)
		var circle := Vector3.ZERO
		if points == WHALE:
			circle = Vector3(-0.42, 0.02, 0.018)
		elif points == ROCKET:
			circle = Vector3(0.14, -0.20, 0.106)
		paint.set_shader_parameter("star_circle", circle)
	pass
