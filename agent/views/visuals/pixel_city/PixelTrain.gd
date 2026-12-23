extends "PixelCanvas.gd"

## A four-car local with alternate directions. The contact shoe runs under the
## bridge wire and the moving undercarriage sits on the back rail.
const CAR_LENGTH := 62
const CARS := 4
const HEADWAY := 28.0
const CROSSING := 18.5

var night := true
var inbound := true


func update_visual(view_size: Vector2, pixel: float, clock: float, dark: bool) -> void:
	var t := clock + 4.45
	var phase := fposmod(t, HEADWAY)
	var forward := floori(t / HEADWAY) % 2 == 0
	visible = phase < CROSSING
	if not visible:
		return
	if forward != inbound or dark != night:
		inbound = forward
		night = dark
		queue_redraw()
	var length := view_size.x / pixel + CARS * CAR_LENGTH + 72.0
	var x := (length * phase / CROSSING - 36.0) * pixel
	var y := PixelBridgeLayer.road_level(view_size, pixel) + PixelBridgeLayer.TRACK_OFFSET
	position = Vector2(x if forward else view_size.x - x, y * pixel)
	scale = Vector2(pixel if forward else -pixel, pixel)
	pass


## The train's horizontal scale is signed. Measuring in its coordinates
## keeps the signal sequence identical in the two directions of travel.
func update_signals(bridge: PixelBridgeLayer) -> void:
	for bay in bridge.bays:
		if not bay.lamp.signal_post:
			continue
		var lamp_x := bay.position.x + bay.lamp.position.x * bridge.pixel
		var distance := (position.x - lamp_x) / scale.x
		var aspect := PixelBridgePierLights.Aspect.CLEAR
		if visible and distance >= 0.0:
			if distance < CARS * CAR_LENGTH + 16:
				aspect = PixelBridgePierLights.Aspect.STOP
			elif distance < CARS * CAR_LENGTH + 82:
				aspect = PixelBridgePierLights.Aspect.CAUTION
		bay.lamp.set_aspect(aspect)
	pass


func _draw() -> void:
	var dark := Color("091327") if night else Color("233957")
	var frame := Color("236176") if night else Color("157175")
	var paint := Color("d7bd91") if night else Color("fff2ce")
	var band := Color("ed654a") if inbound else Color("2aa8af")
	var trim := Color("617e94") if night else Color("82a1b6")
	var lamp := Color("ffefad") if night else Color("72acc2")
	if night:
		halo(5.0, -4.0, 34.0, Color("ffe287", 0.44), 0.26)
		halo(-CARS * CAR_LENGTH, -4.0, 13.0, Color("ff5c45", 0.64), 0.48)
	for index in CARS:
		var x := -(index + 1) * CAR_LENGTH
		box(x, -12, CAR_LENGTH, 10, dark)
		box(x + 1, -14, 60, 11, frame)
		box(x + 2, -15, 58, 1, trim)
		box(x + 3, -13, 57, 9, paint)
		box(x + 2, -6, 59, 2, band)
		box(x + 2, -3, 59, 1, trim)
		box(x + 4, -12, 55, 5, dark)
		for car_window in 9:
			var left := x + 5 + 6 * car_window
			var door := car_window == 2 or car_window == 6
			if door:
				box(left - 1, -13, 6, 10, frame)
				box(left, -11, 1, 4, lamp)
				box(left + 3, -11, 1, 4, lamp)
				box(left + 1, -12, 1, 8, dark)
				continue
			var key := index * 11 + car_window
			var pane := lamp.lerp(Color("ffab58") if night else Color("305272"), PixelCity.stable_random(key, 302) * 0.78)
			box(left, -11, 5, 4, pane)
			box(left, -11, 5, 1, Color("fffee4", 0.54))
			if PixelCity.stable_random(key, 40) < 0.65:
				var head := left + 1 + (key % 3)
				box(head, -9, 1, 2, dark)
				box(head - 1, -8, 3, 1, dark)
			if night:
				halo(left + 2, -10, 6, Color("ffaf51", 0.34))
		for offset in [8, 44]:
			box(x + offset, -17, 10, 2, dark)
			box(x + offset + 1, -17, 8, 1, trim)
			box(x + offset, -2, 10, 2, dark)
			box(x + offset + 2, -1, 6, 1, frame)
		if index == 1 or index == 3:
			segment(x + 27, -15, x + 33, -19, dark)
			segment(x + 33, -19, x + 28, -21, dark)
			segment(x + 27, -15, x + 22, -19, trim)
			segment(x + 22, -19, x + 27, -21, trim)
			box(x + 23, -21, 10, 1, dark)
	# Curved cab, destination blind and the twin marker lights.
	box(-5, -13, 4, 7, dark)
	box(-4, -12, 3, 4, lamp)
	box(-4, -7, 4, 3, band)
	box(-2, -5, 2, 1, Color("fffbd2"))
	box(-10, -14, 5, 1, Color("ff924d"))
	box(-CARS * CAR_LENGTH, -5, 2, 1, Color("ff594e"))
	if night:
		halo(-1, -5, 9, Color("ffeb9e", 0.85))
	pass
