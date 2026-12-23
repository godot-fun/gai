extends "PixelCanvas.gd"

## Two adjacent quays let the tracking shot wrap without resetting the wheel.
## The tower and shopfronts are retained draw commands, only the cabins rotate.
const Wheel := preload("PixelFerrisWheel.gd")
const SHOP_LIGHTS: Array[Color] = [Color("ffc776"), Color("ff8d68"), Color("ffc88b"), Color("7af1fa"), Color("ffd899"), Color("fa6795")]

var span := 0
var night := true
var wheels: Array[Wheel] = []
var beacons: Array[Node2D] = []


func _init() -> void:
	for i in 2:
		var wheel := Wheel.new()
		wheel.show_behind_parent = true
		add_child(wheel)
		wheels.append(wheel)
		var beacon := Node2D.new()
		beacon.draw.connect(draw_beacon.bind(beacon))
		add_child(beacon)
		beacons.append(beacon)
	pass


func update_visual(view_size: Vector2, pixel: float, camera: float, clock: float, dark: bool) -> void:
	var width := maxi(164, ceili(view_size.x / pixel))
	var scroll := fposmod(camera * PixelCityLayer.NEAR_PARALLAX / pixel, width)
	position = Vector2(-scroll * pixel, PixelCity.shoreline(view_size, pixel))
	scale = Vector2.ONE * pixel
	if width != span or night != dark:
		span = width
		night = dark
		queue_redraw()
	for i in 2:
		var x := roundi(0.683 * span) + i * span
		wheels[i].position = Vector2(x, -36)
		wheels[i].update_visual(clock, night)
		beacons[i].position = Vector2(roundi(0.246 * span) + i * span, -126)
		beacons[i].visible = night
		beacons[i].modulate.a = 0.20 + 0.8 * pow(maxf(sin(clock * 2.65), 0.0), 6.0)
	pass


func _draw() -> void:
	if span <= 0:
		return
	for tile in 2:
		var edge := span * tile
		draw_tower(edge + roundi(0.246 * span))
		draw_quay(edge)
	pass


func draw_beacon(beacon: Node2D) -> void:
	beacon.draw_texture_rect_region(atlas, Rect2(-6.5, -6.5, 14, 14), GLOW, Color("ff355a"))
	beacon.draw_texture_rect_region(atlas, Rect2(0, 0, 1, 1), SOLID, Color("ffefe0"))
	pass


## The steelwork flares at the foot and tapers into the radio mast above two
## observation decks. Narrow breaks in the lattice reveal the skyline behind.
func draw_tower(cx: int) -> void:
	var steel := Color("5e2746") if night else Color("99374c")
	var paint := Color("fc6737") if night else Color("f45938")
	var trim := Color("ffb244") if night else Color("fff4d2")
	var lamp := Color("ffeaa1") if night else Color("fffcef")
	var glass := Color("202348") if night else Color("3e5c75")
	if night:
		halo(cx, -62, 50.0, Color("ff6329", 0.22), 1.60)
		halo(cx, -88, 19.0, Color("ff6d2c", 0.31))
	var heights := [-8, -20, -32, -43, -53, -62, -71, -79, -86, -94]
	var spans := [20, 15, 11, 8, 6, 5, 4, 3, 2, 1]
	for tier in heights.size() - 1:
		var y: int = heights[tier]
		var top: int = heights[tier + 1]
		var lo: int = spans[tier]
		var hi: int = spans[tier + 1]
		var flank := 3 if tier < 4 else 2
		for side in [-1, 1]:
			var a: int = cx + side * lo
			var b: int = cx + side * hi
			var inner: int = cx + side * maxi(0, lo - flank)
			segment(a, y, b, top, steel)
			segment(a - side, y, b - side, top, paint)
			segment(inner, y, b - side * (flank - 1), top, trim)
			if tier < 3:
				segment(a, y, b - side * (flank - 1), top, paint)
				segment(inner, y, b, top, trim)
			segment(inner, y, cx - side * maxi(hi - 2, 0), top, paint if tier % 2 else trim)
			dot(b, top, lamp)
		if tier > 0:
			box(cx - lo, y, lo * 2 + 1, 1, paint)
			box(cx - lo + 2, y + 1, lo * 2 - 3, 1, steel)
	for i in 5:
		box(cx - 1, -121 + i * 6, 3, 6, paint if i % 2 == 0 else lamp)
		box(cx, -121 + i * 6, 1, 5, trim)
	box(cx, -126, 1, 6, lamp)
	dot(cx, -126, Color("fc4455"))
	for deck in 2:
		var y := -92 if deck else -58
		var w := 5 if deck else 11
		box(cx - w + 2, y - 2, w * 2 - 3, 10, steel)
		box(cx - w, y, w * 2 + 1, 6, glass)
		box(cx - w, y, w * 2 + 1, 1, paint)
		box(cx - w + 1, y - 1, w * 2 - 1, 1, trim)
		box(cx - w, y + 5, w * 2 + 1, 1, lamp)
		box(cx - w + 1, y + 6, w * 2 - 1, 1, paint)
		for col in range(cx - w + 1, cx + w, 2):
			box(col, y + 2, 1, 2, lamp if night else Color("a7e0f3"))
		if night:
			halo(cx, y + 4, w * 2.7, Color("ffa031", 0.54), 0.5)
	pass


func draw_quay(edge: int) -> void:
	var wall := Color("10132c") if night else Color("315277")
	var rail := Color("49547b") if night else Color("91c2ca")
	var clay := Color("23264a") if night else Color("df7458")
	var slate := Color("192345") if night else Color("3d7a88")
	var index := 0
	var x := 0
	while x < span:
		var width := mini(span - x, 8 + floori(PixelCity.stable_random(index, 101) * 16.0))
		var height := 7 + floori(PixelCity.stable_random(index, 39) * 10.0)
		var left := edge + x
		var light := SHOP_LIGHTS[floori(PixelCity.stable_random(index, 63) * SHOP_LIGHTS.size())]
		var roof := clay if index % 5 < 3 else slate
		var facade := wall if night else Color("d7b68d").lerp(Color("6789a9"), PixelCity.stable_random(index, 29))
		box(left, -height, width, height - 3, facade)
		box(left, -height, width, 1, roof)
		if index % 3 and width >= 8:
			box(left + 2, -height - 1, width - 4, 1, roof)
			box(left + 3, -height - 2, width - 6, 1, roof)
			box(left + 1, -height - 3, 2, 3, wall)
		if index % 3 == 2 and width >= 5:
			box(left + 1, -height + 1, width - 2, 2, light if night else roof)
			if night:
				halo(left + width * 0.5, -height + 2, width, Color(light, 0.40), 0.65)
		for row in range(-height + 4, -4, 3):
			for col in range(1, width - 2, 3):
				var pane := rail if night else wall
				if night and PixelCity.stable_random(index * 31 + col, row) < 0.55:
					pane = light
				box(left + col, row, 2, 2 if row <= -6 else 1, pane)
		if index % 4 == 1 and width >= 9:
			var awning := Color("ce5150") if index % 8 == 1 else Color("319390")
			var stripe := Color("ffdb96") if night else Color("fff5cf")
			box(left + 1, -9, width - 2, 3, awning)
			for sx in range(1, width - 2, 4):
				box(left + sx, -9, 2, 3, stripe)
				box(left + sx, -7, 2, 1, stripe.darkened(0.32))
		if (index % 5 == 0 or index % 7 == 4) and width >= 9:
			draw_tree(left + 4, 9 + index % 6, wall)
			if width >= 17 and index % 2 == 0:
				draw_tree(left + 11, 8 + index % 4, wall)
		x += width
		index += 1
	box(edge, -4, span, 4, wall)
	box(edge, -3, span, 1, rail)
	for lamp in range(4, span - 2, 9):
		var x_pos := edge + lamp
		var high := lamp % 27 == 4
		var y := -8 if high else -3
		if high:
			box(x_pos, -8, 1, 5, wall)
		if night:
			var lamp_color := Color("ffbd52") if high else Color("ff9e52")
			halo(x_pos, y, 9.0 if high else 5.0, Color(lamp_color, 0.75))
			box(x_pos - 1, y, 3 if high else 2, 1, Color("ffe995"))
		else:
			box(x_pos - 1, y, 2, 1, Color("fff3ce"))
	pass


func draw_tree(x: int, h: int, trunk: Color) -> void:
	var shade := Color("101a36") if night else Color("215662")
	var leaves := Color("183749") if night else Color("357e6a")
	var sunlit := Color("295773") if night else Color("94bb63")
	box(x, -h, 1, h - 4, trunk)
	segment(x, -7, x - 3, -10, trunk)
	for i in 3:
		var cx := x + i * 2 - 2
		var y := -h + absi(i - 1) * 2
		disc(cx, y, 3, shade)
		disc(cx - 1, y - 1, 2, leaves)
		box(cx - 2, y - 3, 2, 1, sunlit)
		dot(cx - 3, y, sunlit)
	pass
