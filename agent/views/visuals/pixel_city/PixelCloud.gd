class_name PixelCloud
extends "PixelCanvas.gd"

## Loose, wind-sheared strips sit above the banks and move at their own height.
var index := 0
var lit := false


func update_visual(grid: Vector2, pixel: float, elapsed: float, daylight: float, scroll: float) -> void:
	if lit != (daylight > 0.5):
		lit = daylight > 0.5
		queue_redraw()
	var distance := elapsed * (0.62 + 0.22 * (index % 3)) + scroll * 0.075
	var x := fposmod((index * 0.384 + 0.07) * (grid.x + 98.0) - distance, grid.x + 98.0) - 92.0
	var y := (0.095 + PixelCity.stable_random(index, 127) * 0.30) * grid.y
	scale = Vector2.ONE * pixel
	position = Vector2(x, roundf(y)) * pixel
	pass


func _draw() -> void:
	var tint := Color("fff8e6") if lit else Color("ffafd0")
	var alpha := 0.46 if lit else 0.26
	for i in 9:
		var x := floori(PixelCity.stable_random(index * 17 + i, 3) * 54.0)
		var w := 2 + floori(PixelCity.stable_random(index * 17 + i, 4) * 26.0)
		box(x, i % 5 - x / 17, w, 1, Color(tint, alpha * (1.0 - 0.07 * i)))
	pass
