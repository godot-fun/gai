class_name PixelCelestialBody
extends "PixelCanvas.gd"

@export var is_moon := false

var pixel := 4.0
var radius := 20.0


func update_visual(view_size: Vector2, new_pixel: float, time_of_day: float, _daylight: float, rain: float, moon_body: bool) -> void:
	is_moon = moon_body
	visible = is_moon == ThemeColor.is_dark_theme()
	if not visible:
		return
	pixel = new_pixel
	var cells := clampi(roundi(minf(view_size.x, view_size.y) / pixel * (0.053 if is_moon else 0.064)), 6, 18)
	if not is_equal_approx(radius, cells * pixel):
		radius = cells * pixel
		queue_redraw()
	scale = Vector2.ONE * pixel
	# The complete orbit wraps continuously, even at midnight in light mode.
	var phase := time_of_day * TAU
	var x := 0.735 + 0.028 * sin(phase) if is_moon else 0.682 + 0.084 * sin(phase)
	var y := 0.148 + 0.010 * cos(phase) if is_moon else 0.179 + 0.039 * cos(phase)
	position = view_size * Vector2(x, y)
	modulate.a = 1.0 - rain * 0.88
	pass


func _draw() -> void:
	var cells := roundi(radius / pixel)
	var tint := Color("a7edff") if is_moon else Color("fff8af")
	halo(0.0, 0.0, cells * 4.8, Color(tint, 0.31 if is_moon else 0.71))
	halo(0.0, 0.0, cells * 2.55, Color(tint, 0.38 if is_moon else 0.9))
	for y in range(-cells, cells + 1):
		var t := float(y + cells) / (2.0 * cells)
		var light := Color("fffde5").lerp(Color("92e8ff"), t) if is_moon else Color("fffde1").lerp(Color("ffcd63"), t)
		for x in range(-cells, cells + 1):
			if should_draw_cell(Vector2(x, y) * pixel):
				var edge := Vector2(x, y).length() > cells - 0.85
				dot(x, y, light.lerp(tint, 0.65) if edge else light)
	if not is_moon:
		halo(0.0, 1.0, cells * 3.6, Color("fff3ba", 0.5), 0.13)
	pass


func should_draw_cell(offset: Vector2) -> bool:
	if offset.length_squared() > radius * radius:
		return false
	if not is_moon:
		return true
	var cutout_center := radius * Vector2(0.385, -0.26)
	return offset.distance_squared_to(cutout_center) > (radius * 0.90) ** 2
