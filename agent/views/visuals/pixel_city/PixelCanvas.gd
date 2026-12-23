extends Node2D

## Drawing primitives use the scene's art grid. Only the transform of a complete
## sprite can be fractional. At rest every edge is aligned to a pixel boundary.
## Opaque pixels and halos share one tiny atlas. Switching textures for every
## illuminated window or bulb would break canvas batching hundreds of times.
const SOLID := Rect2(65, 0, 1, 1)
const GLOW := Rect2(0, 0, 64, 64)
static var atlas: ImageTexture


func _init() -> void:
	if atlas == null:
		var image := Image.create(66, 64, false, Image.FORMAT_RGBA8)
		image.set_pixel(65, 0, Color.WHITE)
		for row in 64:
			for col in 64:
				var length := Vector2(col - 31.5, row - 31.5).length() / 32.0
				var falloff := pow(maxf(0.0, 1.0 - length), 2.6)
				image.set_pixel(col, row, Color(1.0, 1.0, 1.0, falloff))
		atlas = ImageTexture.create_from_image(image)
	pass


func box(x: int, y: int, w: int, h: int, tint: Color) -> void:
	if w > 0 and h > 0:
		draw_texture_rect_region(atlas, Rect2(x, y, w, h), SOLID, tint)
	pass


func dot(x: int, y: int, tint: Color) -> void:
	draw_texture_rect_region(atlas, Rect2(x, y, 1, 1), SOLID, tint)
	pass


func segment(x: int, y: int, end_x: int, end_y: int, tint: Color) -> void:
	var distance := maxi(absi(end_x - x), absi(end_y - y))
	for i in range(distance + 1):
		var t := float(i) / maxf(1.0, distance)
		dot(roundi(lerpf(x, end_x, t)), roundi(lerpf(y, end_y, t)), tint)
	pass


func disc(cx: int, cy: int, radius: int, tint: Color) -> void:
	for y in range(-radius, radius + 1):
		var span := floori(sqrt((radius + 0.35) ** 2 - y * y))
		box(cx - span, cy + y, span * 2 + 1, 1, tint)
	pass


func halo(x: float, y: float, radius: float, tint: Color, aspect: float = 1.0) -> void:
	var half := Vector2(radius, radius * aspect)
	draw_texture_rect_region(atlas, Rect2(Vector2(x + 0.5, y + 0.5) - half, half * 2.0), GLOW, tint)
	pass
