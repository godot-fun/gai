class_name PixelVehicle
extends "PixelCanvas.gd"

var session_id := 0
var tool_call_id := ""
var lane := 0
var progress := 0.0
var speed := 0.0
var result := PixelCity.VehicleResult.RUNNING
var exiting := false
var last_lap := false
var vehicle_seed := 0
var pixel := 4.0
var tint := Color.TRANSPARENT
var night := true


func depart(outcome: PixelCity.VehicleResult = PixelCity.VehicleResult.RUNNING) -> void:
	if exiting:
		return
	result = outcome
	exiting = true
	# A result received just as the car disappears gets a full crossing.
	last_lap = progress > 0.85 and result != PixelCity.VehicleResult.RUNNING
	speed = 0.26
	queue_redraw()
	pass


func advance(delta: float, limit: float) -> void:
	progress = maxf(progress, minf(progress + speed * delta, limit))
	pass


func update_layout(view_size: Vector2, new_pixel: float) -> void:
	pixel = new_pixel
	var paint := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	if result == PixelCity.VehicleResult.SUCCESS:
		paint = Colors.success
	elif result == PixelCity.VehicleResult.FAILED:
		paint = Colors.error
	if tint != paint or night != ThemeColor.is_dark_theme():
		tint = paint
		night = ThemeColor.is_dark_theme()
		queue_redraw()
	var road := PixelBridgeLayer.road_level(view_size, pixel)
	var x := progress * view_size.x
	if lane == 1:
		x = view_size.x - x
	position = Vector2(x, pixel * (road + 1.0 + lane * 2.0))
	scale = Vector2(-pixel if lane else pixel, pixel)
	z_index = lane + 1
	pass


func _draw() -> void:
	var van := vehicle_seed % 3 == 0
	var body := Color("0a1431")
	var glass := Color("b3edff") if night else Color("325176")
	var lamp := Color("fff7c5")
	var roof := -8 if van else -7
	if night:
		halo(12.0, -2.0, 16.0, Color(lamp, 0.39), 0.26)
		halo(-9.0, -2.0, 9.0, Color("ff355a", 0.52), 0.39)
	box(-10, -4, 20, 4, body)
	box(-9, -5, 18, 3, tint)
	box(-8 if van else -6, roof, 13 if van else 10, -roof - 4, tint)
	box(-7 if van else -5, roof + 1, 6 if van else 4, -roof - 5, glass)
	box(1, roof + 1, 3, -roof - 5, glass)
	dot(5, -5, glass)
	box(-9, -2, 18, 1, tint.darkened(0.4))
	box(-10, -4, 2, 2, Color("ff5669"))
	box(8, -4, 2, 1, lamp)
	for x in [-6, 6]:
		disc(x, -1, 1, body)
		dot(x, -1, Color("7e95b6"))
	if result == PixelCity.VehicleResult.RUNNING:
		box(-3, roof - 1, 3, 1, lamp)
	if night:
		halo(0, -1, 14.0, Color(tint, 0.34), 0.24)
		box(9, -4, 1, 1, lamp)
	pass
