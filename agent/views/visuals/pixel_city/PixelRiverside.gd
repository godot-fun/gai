extends "PixelCanvas.gd"

## A closer bank drifts past the bridge. Draw its vegetation once per layout,
## keeping the moving tail on a much smaller canvas item.
const Cat := preload("PixelLookout.gd")

var span := 0
var night := true
var cats: Array[Cat] = []


func _init() -> void:
	z_index = 5
	for index in 2:
		var cat := Cat.new()
		add_child(cat)
		cats.append(cat)
	pass


func update_visual(view_size: Vector2, pixel: float, camera: float, clock: float, dark: bool) -> void:
	var width := maxi(240, ceili(view_size.x / pixel))
	if width != span or night != dark:
		span = width
		night = dark
		for index in 2:
			cats[index].position = Vector2(roundi(span * 0.815) + index * span, -14.0)
		queue_redraw()
	var scroll := fposmod(camera * 1.3 / pixel, span)
	position = Vector2(-scroll * pixel, view_size.y)
	scale = Vector2.ONE * pixel
	for cat in cats:
		cat.update_visual(clock, night)
	pass


func _draw() -> void:
	if span <= 0:
		return
	var beam := Color("070d1f") if night else Color("1b3e4a")
	var edge := Color("434162") if night else Color("cf9572")
	for tile in 2:
		var left := tile * span
		var fence := left + roundi(span * 0.725)
		var end := left + span
		box(fence, -14, end - fence, 3, beam)
		box(fence, -14, end - fence, 1, edge)
		box(fence, -6, end - fence, 2, beam)
		for x in range(fence + 2, end, 30):
			box(x, -16, 4, 17, beam)
			box(x, -16, 4, 1, edge)
			box(x + 3, -11, 1, 11, edge.darkened(0.44))
		# Low grasses and bushes in an uneven arc, silhouetted against the water.
		for i in range(0, span, 5):
			var t := float(i) / span
			var height := 0.0
			if t < 0.235:
				height = 29.0 * (1.0 - smoothstep(0.0, 0.235, t))
			elif t > 0.88:
				height = 28.0 * smoothstep(0.88, 0.995, t)
			elif t > 0.31 and t < 0.5:
				height = 4.0 * sin((t - 0.31) * 16.5)
			var amount := roundi(height * (0.66 + 0.49 * PixelCity.stable_random(i, 57)))
			if amount > 0:
				draw_bush(left + i, amount, i)
	pass


func draw_bush(x: int, h: int, key: int) -> void:
	var dark := Color("080e22") if night else Color("16404a")
	var mid := Color("102342") if night else Color("226054")
	var lit := Color("245474") if night else Color("69a057")
	var petal := Color("ff9f94") if night else Color("ffe298")
	var top := -h
	box(x - 4, top + 2, 10, h + 2, dark)
	box(x - 3, top, 8, 3, mid)
	box(x - 2, top - 2, 4, 3, mid)
	for i in 12:
		var col := x + floori(PixelCity.stable_random(key + i, 9) * 11.0) - 5
		var row := top + floori(PixelCity.stable_random(key + i, 15) * (h + 4.0)) - 3
		var leaf := mid.lerp(lit, PixelCity.stable_random(key, 30 + i)) if i % 3 else dark
		box(col, row, 2, 1, leaf)
		dot(col + 1, row - 1, leaf)
	if key % 3 == 0:
		segment(x, top + 1, x - 3, top - 6, mid)
		segment(x + 1, top + 2, x + 3, top - 3, lit)
		box(x + 3, top - 4, 2, 2, petal)
		dot(x + 2, top - 3, petal)
		dot(x + 3, top - 3, Color("ffa158"))
		if key % 2 == 0:
			box(x - 4, top - 7, 2, 2, petal)
	pass
