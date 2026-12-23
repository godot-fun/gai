class_name PixelBridgeBay
extends "PixelCanvas.gd"

## The rail runs behind the road. An overhead wire, cast-iron spandrels, and a
## pool of light over the pier all repeat at exactly the same expansion joint.
const WIDTH := PixelBridgeLayer.BAY_WIDTH_RATIO
const PIER := 17

var height := 0
var night := true
var bay_index := 0
var lamp := PixelBridgePierLights.new()


func _init() -> void:
	lamp.position.x = PIER + 32
	lamp.z_index = 3
	add_child(lamp)
	pass


func configure(index: int, drop: int, dark: bool) -> void:
	if height == drop and night == dark and bay_index == index:
		return
	bay_index = index
	height = drop
	night = dark
	lamp.configure(night, posmod(index, 4) == 2)
	queue_redraw()
	pass


func _draw() -> void:
	var cut := Color("070d23") if night else Color("193754")
	var beam := Color("142744") if night else Color("245470")
	var steel := Color("254066") if night else Color("3e8091")
	var lit := Color("4e7093") if night else Color("90bfbb")
	var asphalt := Color("17203a") if night else Color("516880")
	var edge := Color("85abc0") if night else Color("ffe7bf")
	var rail := PixelBridgeLayer.TRACK_OFFSET
	# Back fence and contact line. The pole is carried by the pier below.
	for x in range(0, WIDTH, 6):
		box(x, rail - 4, 1, 4, beam)
	box(0, rail - 4, WIDTH + 1, 1, steel)
	box(0, rail - 2, WIDTH + 1, 1, beam)
	box(PIER, -35, 2, 31, cut)
	box(PIER, -35, 1, 30, steel)
	box(PIER - 4, -32, 15, 1, beam)
	segment(PIER, -27, PIER + 7, -32, beam)
	box(PIER + 8, -33, 2, 3, lit)
	for x in WIDTH:
		var t := float(posmod(x - PIER, WIDTH)) / WIDTH
		var sag := roundi(12.0 * t * (1.0 - t))
		dot(x, -32 + sag, Color(cut, 0.77))
		if x % 27 == PIER:
			box(x, -32 + sag, 1, 6 - sag, Color(beam, 0.75))
	box(0, -27, WIDTH + 1, 1, Color(beam, 0.86))
	# Paired diagonals and a continuous bottom chord read as weight-bearing steel.
	var bottom := 19
	for x in range(0, WIDTH, 18):
		var low := (x / 18) % 2 == 0
		var y1 := bottom if low else 9
		var y2 := 9 if low else bottom
		segment(x, y1 - 1, x + 18, y2 - 1, steel)
		segment(x, y1, x + 18, y2, beam)
		segment(x, y1 + 1, x + 18, y2 + 1, cut)
		box(x, 8, 1, 12, beam)
		box(x - 1, bottom - 1, 4, 2, steel)
	box(0, bottom, WIDTH + 1, 2, cut)
	box(0, bottom, WIDTH + 1, 1, beam)
	box(0, bottom + 2, WIDTH + 1, 1, Color(steel, 0.76))
	# Shadowed stone piers widen at the cap and waterline.
	var end := maxi(26, height - 4)
	box(PIER - 6, bottom, 13, end - bottom, cut)
	box(PIER - 5, bottom + 5, 8, end - bottom - 6, beam)
	box(PIER + 3, bottom + 4, 2, end - bottom - 5, steel)
	box(PIER - 10, bottom + 1, 21, 3, cut)
	box(PIER - 8, bottom + 4, 17, 2, beam)
	box(PIER - 8, bottom + 4, 17, 1, steel)
	box(PIER - 9, end - 3, 19, 4, cut)
	box(PIER - 9, end - 3, 19, 1, beam)
	box(PIER - 13, end + 1, 28, 1, Color(lit, 0.44))
	# Track sleepers and asphalt are separate planes so cars can pass a train.
	box(0, rail, WIDTH + 1, 7, cut)
	box(0, rail, WIDTH + 1, 1, lit)
	box(0, rail + 2, WIDTH + 1, 2, beam)
	for x in range(0, WIDTH, 6):
		box(x, rail + 1, 2, 2, steel)
	box(0, -1, WIDTH + 1, 6, asphalt)
	box(0, -1, WIDTH + 1, 1, edge)
	for x in range(0, WIDTH, 12):
		box(x, 1, 5, 1, Color(edge, 0.61))
	box(0, 4, WIDTH + 1, 6, cut)
	box(0, 4, WIDTH + 1, 1, lit)
	box(0, 5, WIDTH + 1, 2, steel)
	box(0, 7, WIDTH + 1, 1, beam)
	for x in range(0, WIDTH, 18):
		box(x, 4, 2, 5, beam)
		dot(x, 6, lit)
		if night:
			box(x + 6, 5, 3, 1, Color("ffa357"))
			halo(x + 7, 5, 6, Color("ff733b", 0.55))
	pass
