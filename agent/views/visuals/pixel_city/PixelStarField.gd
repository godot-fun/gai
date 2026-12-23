class_name PixelStarField
extends "PixelCanvas.gd"

const STAR_TOP_RATIO := 0.018
const STAR_BOTTOM_RATIO := 0.275

var grid := Vector2.ZERO
var elapsed := 0.0
var scroll := 0.0
var night := true
var moon_center := Vector2.ZERO
var moon_radius := 0.0


func update_visual(view_size: Vector2, pixel: float, clock: float, daylight: float, rain: float, camera_x: float, moon: PixelCelestialBody) -> void:
	var switched := night != (daylight < 0.5)
	night = daylight < 0.5
	scale = Vector2.ONE * pixel
	modulate.a = 1.0 - rain
	var new_grid := view_size / pixel
	var repaint := grid != new_grid or floori(clock * 12.0) != floori(elapsed * 12.0)
	grid = new_grid
	elapsed = clock
	scroll = camera_x * 0.022 / pixel
	moon_center = moon.position / pixel
	moon_radius = moon.radius / pixel
	if repaint or switched:
		queue_redraw()
	pass


func _draw() -> void:
	if not night:
		draw_gulls()
		return
	for index in range(ceili(grid.x * 0.37)):
		var x := roundi(fposmod(PixelCity.stable_random(index, 11) * grid.x - scroll, grid.x))
		var y := roundi(star_y_ratio(index) * grid.y)
		if Vector2(x, y).distance_squared_to(moon_center) <= (moon_radius + 0.5) ** 2:
			continue
		var pulse := 0.80 + 0.20 * sin(elapsed * (1.2 + PixelCity.stable_random(index, 19)) + float(index))
		var strength := pow(PixelCity.stable_random(index, 23), 2.0) * 0.61 + 0.12
		var tint := Color("b7ebff") if index % 5 else Color("ffe6bb")
		if index % 17 == 0:
			halo(x, y, 6.0, Color(tint, 0.27 * pulse))
			box(x, y - 1, 1, 3, Color(tint, 0.56 * pulse))
			box(x - 1, y, 3, 1, Color(tint, 0.56 * pulse))
			strength = 1.0
		dot(x, y, Color(tint, pulse * strength))
	var t := fposmod(elapsed + 10.5, 17.0) / 1.45
	if t < 1.0:
		var head := Vector2(grid.x * 0.59, grid.y * 0.028) + Vector2(-104.0, 38.0) * t
		var fade := sin(t * PI)
		for i in 47:
			var strength := fade * (1.0 - float(i) / 47.0)
			dot(roundi(head.x + i), roundi(head.y - i * 0.365), Color("bdfdff", strength * strength))
		halo(head.x, head.y, 5.0, Color("9beaff", fade * 0.62))
	pass


func draw_gulls() -> void:
	var tint := Color("1b4267", 0.81)
	var flock := fposmod(elapsed * 6.9 + grid.x * 0.42, grid.x + 90.0)
	for i in 6:
		var x := roundi(flock - i * 13.0 + 2.0 * sin(elapsed * 0.44 + i))
		var y := roundi(grid.y * 0.117 + i * 3.0 + 4.0 * sin(elapsed * 0.65 + i * 4.2))
		var flap := sin(elapsed * (3.2 + 0.1 * i) + i * 0.77)
		var rise := roundi(2.2 * flap) if sin(elapsed * 1.15 + i) > 0.0 else -1
		for side in [-1, 1]:
			segment(x, y, x + side * 2, y + rise, tint)
			dot(x + side * 3, y + rise, tint)
		dot(x + 1, y, Color("fff4dc"))
	pass


static func star_y_ratio(index: int) -> float:
	return lerpf(STAR_TOP_RATIO, STAR_BOTTOM_RATIO, PixelCity.stable_random(index, 17))
