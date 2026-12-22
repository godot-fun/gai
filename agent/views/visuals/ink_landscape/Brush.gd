extends Node2D

## The river and the weather share a soft, ink-loaded tip. The canvas renderer
## can submit a whole shower of marks together, including their shadows.
const STEPS := 8
static var dot: ImageTexture
static var bristles: ImageTexture
static var triangles := PackedInt32Array()
static var coordinates := PackedVector2Array()

const VERTICES := 2 * (STEPS + 1)
var batch_points := PackedVector2Array()
var batch_colours := PackedColorArray()
var batch_triangles := PackedInt32Array()
var batch_uvs := PackedVector2Array()
var cursor := -1


func _ready() -> void:
	use_parent_material = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if dot == null:
		dot = soft_dot()
		bristles = dry_tip()
		for i in range(STEPS + 1):
			var u := float(i) / STEPS
			coordinates.append(Vector2(u, 0.0))
			coordinates.append(Vector2(u, 1.0))
			if i == STEPS:
				break
			var k := i * 2
			triangles.append_array(PackedInt32Array([k, k + 1, k + 2, k + 2, k + 1, k + 3]))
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


## An imprint in brush coordinates. The white channels between bundles widen
## towards the unloaded end. The seed is private so a stroke never flickers.
static func dry_tip() -> ImageTexture:
	var image := Image.create(96, 40, true, Image.FORMAT_RGBA8)
	var random := RandomNumberGenerator.new()
	random.seed = 4681
	for y in range(40):
		var v := absf((y - 19.5) / 20.0)
		var load_at_tip := random.randf_range(0.44, 1.61) - v * 0.33
		var split := random.randf_range(0.46, 0.95)
		for x in range(96):
			var u := float(x) / 95.0
			var pore := random.randf()
			var edge := 1.0 - smoothstep(0.63, 1.06, v + (pore - 0.5) * 0.22)
			var gap := smoothstep(load_at_tip - 0.21, load_at_tip + 0.15, u + 0.094 * pore)
			image.set_pixel(x, y, Color(Color.WHITE, edge * (1.0 - gap * split) * (0.84 + 0.16 * pore)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Draw strokes that share a transform in one submission. Keep the vertex
## layout across frames. Only the positions and ink change as the wind blows.
func begin_strokes(count: int) -> void:
	cursor = 0
	if batch_points.size() == count * VERTICES:
		return
	batch_points.resize(count * VERTICES)
	batch_colours.resize(count * VERTICES)
	batch_triangles.clear()
	batch_uvs.clear()
	for i in range(count):
		for index in triangles:
			batch_triangles.append(i * VERTICES + index)
		batch_uvs.append_array(coordinates)
	pass


func finish_strokes() -> void:
	assert(cursor == batch_points.size())
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), batch_triangles, batch_points, batch_colours, batch_uvs, PackedInt32Array(), PackedFloat32Array(), bristles.get_rid())
	cursor = -1
	pass


## A tapered quadratic brush mark. Two vertices across the hairs at each
## sample keep the grain tangent to the curve. No polygon triangulation is
## needed when a brush reverses tightly or turns edge-on.
func stroke(a: Vector2, bend: Vector2, b: Vector2, width: float, colour: Color, pressure: float = 0.48) -> void:
	if cursor >= 0:
		bend_tip(batch_points, cursor, a, bend, b, width, pressure)
		for index in range(cursor, cursor + VERTICES):
			batch_colours[index] = colour
		cursor += VERTICES
		return
	var points := PackedVector2Array()
	points.resize(VERTICES)
	bend_tip(points, 0, a, bend, b, width, pressure)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, points, PackedColorArray([colour]), coordinates, PackedInt32Array(), PackedFloat32Array(), bristles.get_rid())
	pass


static func bend_tip(points: PackedVector2Array, offset: int, a: Vector2, bend: Vector2, b: Vector2, width: float, pressure: float) -> void:
	for i in range(STEPS + 1):
		var u := float(i) / STEPS
		var start := a.lerp(bend, u)
		var finish := bend.lerp(b, u)
		var point := start.lerp(finish, u)
		var spread := lerpf(pressure, 0.021, u) + 0.796 * sin(u * PI)
		var across := start.direction_to(finish).orthogonal() * (width * 0.63 * spread)
		points[offset + 2 * i] = point + across
		points[offset + 2 * i + 1] = point - across
	pass
