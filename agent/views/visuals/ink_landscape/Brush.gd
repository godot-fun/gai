extends Node2D

## The river and the weather share a soft, ink-loaded tip. The canvas renderer
## can submit a whole shower of marks together, including their shadows.
static var dot: ImageTexture


func _ready() -> void:
	use_parent_material = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if dot == null:
		dot = soft_dot()
	pass


static func soft_dot() -> ImageTexture:
	const PIXELS := 24
	var image := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in range(PIXELS):
		for x in range(PIXELS):
			var d := (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(Vector2(12, 12))
			image.set_pixel(x, y, Color(Color.WHITE, 1.0 - smoothstep(5.8, 11.9, d)))
	return ImageTexture.create_from_image(image)


func draw_dab(point: Vector2, half_size: Vector2, colour: Color) -> void:
	draw_texture_rect(dot, Rect2(point - half_size, half_size * 2.0), false, colour)
	pass


func draw_dot(point: Vector2, radius: float, colour: Color) -> void:
	draw_dab(point, Vector2.ONE * maxf(0.86, radius * 1.33), colour)
	pass
