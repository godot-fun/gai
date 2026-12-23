extends "PixelCanvas.gd"

## A harbour shuttle travels against the camera. Reflected cabin lights break up
## below the waterline while the two edges of its wake spread out astern.
var night := true
var tick := 0


func update_visual(view_size: Vector2, pixel: float, clock: float, dark: bool) -> void:
	var width := view_size.x / pixel
	var x := fposmod(width * 0.68 - clock * 8.0 + 104.0, width + 150.0) - 104.0
	var waterline := view_size.y / pixel * 0.648
	position = Vector2(x, roundf(waterline) + 0.34 * sin(clock * 2.12)) * pixel
	scale = Vector2.ONE * pixel
	var frame := floori(clock * 10.0)
	if frame != tick or night != dark:
		tick = frame
		night = dark
		queue_redraw()
	pass


func _draw() -> void:
	var hull := Color("101633") if night else Color("234164")
	var paint := Color("bac6ce") if night else Color("fff4d5")
	var red := Color("ed5341")
	var foam := Color("98cdf8") if night else Color("effffa")
	var pane := Color("ffdf7b") if night else Color("4888a4")
	for i in 30:
		var depth := i % 5
		var x := 14 + posmod(i * 17 + tick, 60)
		var y := roundi((x - 14) * 0.073) + depth - 3
		var alpha := (74.0 - x) * 0.009
		box(x, y, 2 + i % 6, 1, Color(foam, alpha))
	for row in 10:
		var shift := roundi(2.5 * sin(row * 7.71 + tick * 0.46))
		var fade := 1.0 - row * 0.09
		box(-16 + shift, row + 1, 31, 1, Color(hull, 0.49 * fade))
		if row % 3 != 1:
			box(-12 - shift, row + 1, 4 + row % 3, 1, Color(pane, 0.72 * fade))
			box(7 + shift, row + 1, 7 - row % 4, 1, Color(paint, 0.51 * fade))
			box(shift - 2, row + 1, 4, 1, Color(red, 0.6 * fade))
	# Puffs trail the red funnel, thinning out as they rise into the breeze.
	for i in 4:
		var age := float(posmod(tick + i * 7, 28)) / 28.0
		var x := 5 + roundi(age * 19.0)
		var y := -16 - roundi(7.0 * age + sin(5.0 * age) * 1.2)
		disc(x, y, 1 + floori(3.0 * age), Color(foam, 0.42 * (1.0 - age)))
	# Funnel, mast and pennant.
	box(-5, -18, 1, 7, hull)
	box(-5, -18, 4, 2, red)
	dot(-1, -18 + (tick / 4) % 2, red)
	box(4, -15, 3, 5, red)
	box(4, -15, 3, 1, hull)
	box(-9, -13, 10, 4, paint)
	box(-10, -14, 12, 1, hull)
	for x in range(-9, 1, 3):
		box(x, -12, 2, 2, pane)
	box(-14, -9, 27, 5, paint)
	box(-15, -10, 30, 1, red)
	box(-13, -8, 25, 3, hull)
	for x in range(-13, 11, 4):
		box(x, -8, 3, 2, pane)
	if night:
		halo(-4, -8, 15.0, Color("ff9e35", 0.61), 0.48)
		halo(-18, -5, 8.0, Color("ffe391", 0.73))
		dot(-18, -5, Color("fff7bd"))
	box(-20, -4, 39, 2, hull)
	box(-18, -2, 35, 2, hull)
	box(-16, -1, 32, 1, red)
	box(-20, -5, 39, 1, paint)
	for x in [-14, 9]:
		box(x, -5, 3, 3, red)
		dot(x + 1, -4, paint)
	box(-21, 0, 13, 1, foam)
	box(10, 0, 15, 1, foam)
	box(-19, -1, 2, 1, foam)
	pass
