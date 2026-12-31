extends Node2D

## Stone stores depth, relief and lamps in RGB. Domes flag gilding in G and
## use the full range of R and B for texture coordinates on the curved roof.
const EXTENT := Vector2i(1344, 288)
const SCALE := 4
var rng := RandomNumberGenerator.new()


static func bake(parent: Node) -> ViewportTexture:
	var plate := SubViewport.new()
	plate.name = "MirageCity"
	plate.size = EXTENT * SCALE
	plate.disable_3d = true
	plate.transparent_bg = true
	plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(plate)
	var drawing := new()
	plate.add_child(drawing)
	RenderingServer.frame_post_draw.connect(drawing.queue_free, CONNECT_ONE_SHOT)
	return plate.get_texture()


func _draw() -> void:
	draw_set_transform(Vector2(EXTENT.x * 0.5, EXTENT.y) * SCALE, 0.0, Vector2(SCALE, -SCALE))
	rng.seed = 9056
	# Outlying settlements leave a window of open sky across the sun.
	quarter(-405.0, 190.0, 53.0, 0.28)
	pavilion(-367.0, 68.0, 20.0, 0.38)
	spire(-411.0, 121.0, 4.0, 0.39)
	spire(-315.0, 83.0, 3.0, 0.34)
	quarter(-401.0, 150.0, 27.0, 0.46)
	bridge(-305.0, -65.0, 10, 32.0, 0.45)
	quarter(401.0, 245.0, 60.0, 0.22)
	spire(425.0, 144.0, 4.5, 0.32)
	pavilion(384.0, 78.0, 24.0, 0.32)
	quarter(391.0, 143.0, 36.0, 0.48)
	bridge(219.0, 379.0, 8, 43.0, 0.54)
	quarter(77.0, 265.0, 98.0, 0.34)
	spire(-107.0, 124.0, 4.5, 0.55)
	pavilion(-68.0, 93.0, 22.0, 0.56)
	spire(266.0, 147.0, 5.0, 0.52)
	pavilion(222.0, 103.0, 28.0, 0.52)
	quarter(81.0, 238.0, 68.0, 0.63)
	pavilion(7.0, 130.0, 23.0, 0.77)
	pavilion(138.0, 128.0, 23.0, 0.75)
	spire(-23.0, 232.0, 6.5, 0.81)
	spire(168.0, 243.0, 7.0, 0.77)
	palace(72.0)
	spire(-59.0, 147.0, 4.5, 0.95)
	spire(206.0, 162.0, 5.0, 0.93)
	quarter(67.0, 205.0, 53.0, 0.91)
	bridge(-84.0, 246.0, 22, 26.0, 1.0)
	palm(-305.0, 66.0, 6.0)
	palm(-281.0, 50.0, 1.0)
	palm(-164.0, 61.0, 5.0)
	palm(308.0, 72.0, -7.0)
	palm(329.0, 59.0, 6.0)
	pass


func block(x: float, y: float, width: float, height: float, stone: Color) -> void:
	draw_rect(Rect2(x - width * 0.5, y, width, height), stone)
	pass


func palm(x: float, height: float, lean: float) -> void:
	var stone := Color(0.68, 0.0, 0.0)
	var top := Vector2(x + lean, height)
	draw_polyline([Vector2(x, 0), Vector2(x + lean * 0.35, height * 0.63), top], stone, 2.3)
	for i in 11:
		var angle := lerpf(-0.36, PI + 0.36, i / 10.0) + rng.randf_range(-0.14, 0.14)
		var tip := Vector2.from_angle(angle) * height * rng.randf_range(0.22, 0.38)
		var spine := PackedVector2Array()
		for j in 11:
			var t := j * 0.1
			var point := top + tip * t + Vector2(0.0, height * t * (0.20 - 0.32 * t))
			spine.append(point)
			var leaf := Vector2(tip.x * 0.16, -height * 0.10) * sin(PI * t)
			draw_line(point, point + leaf, stone, 1.45)
		draw_polyline(spine, stone, 1.6)
	pass


func quarter(center: float, span: float, rise: float, depth: float) -> void:
	var x := center - span
	while x < center + span:
		var width := rng.randf_range(6.0, 22.0)
		var slope := 1.0 - absf(x - center) / span
		var h := 2.0 + rise * pow(slope, 0.68) * rng.randf_range(0.57, 1.12)
		var shade := depth * rng.randf_range(0.80, 1.0)
		var stone := Color(shade, 0.0, 0.0)
		block(x, 0.0, width, h, stone)
		block(x - width * 0.36, 0.0, width * 0.27, h, Color(shade, rng.randf_range(0.04, 0.28), 0.0))
		block(x, h, width + 0.9, 1.1, Color(shade, 0.22, 0.0))
		if h > 16.0 and rng.randf() < 0.24:
			draw_circle(Vector2(x, h), width * 0.38, stone)
			block(x, h, 0.75, width * 0.63, stone)
		else:
			block(x + width * 0.1, h, width * 0.6, rng.randf_range(1.5, 6.0), stone)
		for i in int(h / 4.0):
			if rng.randf() < 0.57:
				block(x + rng.randf_range(-0.32, 0.32) * width, 4.0 * i, 1.3, 2.2, Color(depth, 0.0, rng.randf_range(0.15, 0.82)))
		x += width * 0.69
	pass


## The arcade has real gaps so both the sun and the inverted sky show through.
func bridge(left: float, right: float, bays: int, height: float, depth: float) -> void:
	var step := (right - left) / bays
	var r := step * 0.38
	var y := height - r - 4.0
	var stone := Color(depth, 0.0, 0.0)
	block((left + right) * 0.5, height - 4.0, right - left, 4.0, stone)
	block((left + right) * 0.5, height, right - left, 0.85, Color(depth, 0.34, 0.0))
	for i in bays:
		var x := left + step * i
		block(x, 0.0, step - 2.0 * r, height, stone)
		block(x, 0.0, step * 0.39, y * 0.57, stone)
		block(x, height, 1.2, 2.2, Color(depth, 0.0, 0.78))
		var arch := PackedVector2Array([Vector2(x, y), Vector2(x, height - 3.0), Vector2(x + step, height - 3.0), Vector2(x + step, y)])
		for j in 13:
			arch.append(Vector2(x + step * 0.5, y) + Vector2.from_angle(PI * j / 12.0) * r)
		draw_colored_polygon(arch, stone)
	pass


func dome(x: float, y: float, r: float, depth: float) -> void:
	var root := Vector2(x, y)
	var stone := Color(depth, 0.0, 0.0)
	var rim := PackedVector2Array()
	for i in 49:
		var t := i / 48.0
		var p := Vector2(0.79, 0.0).bezier_interpolate(Vector2(1.52, 0.96), Vector2(0.23, 0.88), Vector2(0.0, 1.35), t)
		rim.append(p * r)
	# Interpolate glaze coordinates across each latitude. The shader can
	# then light all domes with the same ribbing and moving sky reflection.
	var glaze := 0.56 + depth * 0.43
	for i in range(1, rim.size()):
		var a := rim[i - 1]
		var b := rim[i]
		var low := a.y / (1.35 * r)
		var high := b.y / (1.35 * r)
		var left := Vector2(-1.0, 1.0)
		var patch := PackedVector2Array([root + a * left, root + a, root + b])
		var colors := PackedColorArray([Color(0.0, glaze, low), Color(1.0, glaze, low), Color(1.0, glaze, high)])
		if i < rim.size() - 1:
			patch.append(root + b * left)
			colors.append(Color(0.0, glaze, high))
		else:
			colors[2] = Color(0.5, glaze, high)
		draw_polygon(patch, colors)
	block(x, y - 0.8, r * 1.65, 1.4, Color(depth, 0.47, 0.0))
	var top := y + r * 1.35
	block(x, top - 1.0, maxf(0.8, r * 0.026), r * 0.60, stone)
	for i in 3:
		var orb := Vector2(x, top + r * (0.05 + i * 0.13))
		var radius := r * (0.09 - i * 0.024)
		draw_circle(orb, radius, stone)
		draw_arc(orb, radius, PI * 0.63, PI * 1.16, 9, Color(depth, 0.39, 0.0), r * 0.019)
	pass


func gallery(x: float, y: float, width: float, height: float, bays: int, depth: float) -> void:
	block(x, y, width, height, Color(depth, 0.095, 0.0))
	var r := width / bays * 0.29
	for i in bays:
		var cx := x + width * ((i + 0.5) / bays - 0.5)
		var glow := rng.randf_range(0.34, 0.94) if rng.randf() < 0.48 else 0.0
		var color := Color(minf(depth + 0.17, 1.0), 0.0, glow)
		block(cx, y, r * 2.0, height * 0.6, color)
		draw_circle(Vector2(cx, y + height * 0.6), r, color)
		if r > 1.8:
			draw_arc(Vector2(cx, y + height * 0.6), r + 0.55, 0.0, PI, 11, Color(depth, 0.34, 0.0), 0.78)
			block(cx - r - 0.42, y, 0.79, height * 0.61, Color(depth, 0.42, 0.0))
			block(cx, y, 0.8, height * 0.68, Color(depth, 0.09, 0.0))
			block(cx, y + height * 0.44, r * 2.0, 0.8, Color(depth, 0.06, 0.0))
	block(x, y - 1.0, width * 1.10, 2.0, Color(depth, 0.16, 0.0))
	block(x, y + height, width * 1.06, 1.25, Color(depth, 0.35, 0.0))
	pass


func pavilion(x: float, height: float, radius: float, depth: float) -> void:
	block(x, 0.0, radius * 1.7, height, Color(depth, 0.008, 0.0))
	block(x - radius * 0.72, 0.0, radius * 0.26, height, Color(depth, 0.21, 0.0))
	block(x - radius * 0.84, 0.0, radius * 0.051, height, Color(depth, 0.46, 0.0))
	for i in 3:
		block(x, height - radius * (0.61 + 0.06*i), radius * 1.77, 1.1, Color(depth, 0.25, 0.0))
	gallery(x, height - radius * 0.53, radius * 1.62, radius * 0.53, 7, depth)
	dome(x, height + 0.5, radius, depth)
	pass


func spire(x: float, height: float, r: float, depth: float) -> void:
	var stone := Color(depth, 0.0, 0.0)
	var crown := height - 4.4 * r
	var foot := r * 1.32
	var tip := r * 0.72
	draw_polygon([Vector2(x - foot,0), Vector2(x - tip,crown), Vector2(x + tip,crown), Vector2(x + foot,0)],
		[Color(depth,0.41,0.0),Color(depth,0.26,0.0),stone,stone])
	block(x + r * 0.34, 0.0, r * 0.59, crown, stone)
	draw_line(Vector2(x - foot,0), Vector2(x - tip,crown), Color(depth,0.46,0.0), maxf(0.9, r * 0.27))
	for i in 4:
		var y := crown * 0.5 + r * 0.85 * i
		block(x, y, r * 2.1, r * 0.32, Color(depth,0.29,0.0))
	for level in [0.62, 0.84, 1.0]:
		var y: float = crown * level
		draw_colored_polygon([Vector2(x - r*1.55,y),Vector2(x + r*1.55,y),
			Vector2(x + r*0.79,y - r*1.08),Vector2(x - r*0.79,y - r*1.08)],stone)
		block(x, y - r * 0.76, r * 2.21, r * 0.18, Color(depth, 0.20, 0.0))
		block(x, y, r * 3.2, r * 0.46, stone)
		block(x, y + r * 0.36, r * 3.2, 0.85, Color(depth, 0.44, 0.0))
		block(x, y - r * 1.85, r * 0.34, r * 0.71, Color(depth, 0.0, 0.94))
		for i in 7:
			block(x + (i - 3) * r * 0.46, y + r * 0.4, 0.79, r * 0.48, stone)
		block(x, y + r * 0.84, r * 3.02, 0.74, Color(depth, 0.28, 0.0))
	gallery(x, crown + r * 0.45, r * 1.62, r * 1.4, 3, depth)
	dome(x, crown + 1.86 * r, r * 1.18, depth)
	pass


func palace(x: float) -> void:
	pavilion(x, 166.0, 51.0, 0.84)
	block(x, 0.0, 144.0, 125.0, Color(0.88, 0.0, 0.0))
	gallery(x, 100.0, 139.0, 21.0, 17, 0.81)
	gallery(x, 69.0, 144.0, 19.0, 17, 0.85)
	for side in [-1.0, 1.0]:
		var tower: float = x + side * 60.0
		pavilion(tower, 137.0, 12.0, 0.96)
		block(tower, 59.0, 1.8, 55.0, Color(1.0, 0.3, 0.0))
	block(x, 0.0, 63.0, 133.0, Color(0.97, 0.06, 0.0))
	block(x, 131.0, 66.0, 3.0, Color(0.89, 0.30, 0.0))
	for side: float in [-1.0, 1.0]:
		block(x + 29.0 * side, 0.0, 1.4, 131.0, Color(0.92, 0.26, 0.0))
		block(x + 34.0 * side, 0.0, 1.4, 131.0, Color(0.94, 0.32, 0.0))
		for i in 11:
			draw_circle(Vector2(x + side * 29.0, 61.0 + 6.1 * i), 1.18, Color(0.99, 0.04, 0.56))
	for width in [53.0, 47.0, 43.0]:
		var r: float = width * 0.5
		var arch := PackedVector2Array([Vector2(x - r, 0.0), Vector2(x + r, 0.0)])
		for i in 25:
			var u := 1.0 - i / 12.0
			arch.append(Vector2(x + r * u, 81.0 + r * sqrt(1.0 - absf(u)) * 1.61))
		draw_colored_polygon(arch, Color(1.0, 0.36 if width == 47.0 else 0.0, 0.0))
		draw_polyline(arch, Color(0.98, 0.23, 0.0), 0.8)
	gallery(x, 42.0, 42.0, 31.0, 3, 0.94)
	var center := Vector2(x, 91.0)
	for i in 12:
		var ray := Vector2.from_angle(TAU * i / 12.0)
		draw_line(center + ray * 4.5, center + ray * 11.0, Color(0.96, 0.19, 0.0), 0.95)
		draw_circle(center + ray * 8.4, 0.94, Color(0.95, 0.0, 0.71))
	draw_circle(center, 4.5, Color(0.96, 0.56, 0.0))
	draw_circle(center, 2.6, Color(0.95, 0.0, 0.79))
	for i in 21:
		block(x - 30.0 + 3.0 * i, 134.0, 1.5, 2.3, Color(0.91, 0.17, 0.0))
	pass
