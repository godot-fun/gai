extends "PixelCanvas.gd"

const RADIUS := 25
const CABINS := 16
const CABIN_COLORS: Array[Color] = [Color("fa5676"), Color("ffc860"), Color("69edff"), Color("f78bf5")]

var night := true
var step := -1


func update_visual(clock: float, dark: bool) -> void:
	# Rotate one small pixel step at a time, keeping each gondola level.
	var tick := floori(clock * 6.0)
	if tick != step or dark != night:
		step = tick
		night = dark
		queue_redraw()
	pass


func _draw() -> void:
	var steel := Color("252553") if night else Color("546683")
	var frame := Color("77d3ff") if night else Color("fff6dd")
	var accent := Color("ff90bd") if night else Color("d65854")
	var hub := Color("fff2b4") if night else Color("ed685c")
	if night:
		halo(0.0, 0.0, 46.0, Color("4baffe", 0.24))
	for i in CABINS:
		var angle := i * TAU / CABINS + step * TAU / 384.0
		var outer := Vector2.from_angle(angle) * RADIUS
		var x := roundi(outer.x)
		var y := roundi(outer.y)
		segment(0, 0, x, y, Color(frame, 0.48))
		var inner := Vector2.from_angle(angle + PI / CABINS) * (RADIUS - 3)
		var next := Vector2.from_angle(angle + TAU / CABINS) * RADIUS
		segment(x, y, roundi(inner.x), roundi(inner.y), Color(accent, 0.67))
		segment(roundi(next.x), roundi(next.y), roundi(inner.x), roundi(inner.y), Color(accent, 0.67))
	for i in 200:
		var angle := i * TAU / 200.0
		var rim := Vector2.from_angle(angle) * RADIUS
		dot(roundi(rim.x), roundi(rim.y), frame)
	for side in [-1, 1]:
		for k in 3:
			segment(0, 0, 11 * side + k - 1, 31, steel)
		segment(0, 0, side * 10, 30, accent)
	disc(0, 0, 4, steel)
	disc(0, 0, 3, frame)
	disc(0, 0, 2, accent)
	dot(0, 0, hub)
	for i in CABINS:
		var angle := i * TAU / CABINS + step * TAU / 384.0
		var anchor := Vector2.from_angle(angle) * RADIUS
		var x := roundi(anchor.x)
		var y := roundi(anchor.y)
		var tint := CABIN_COLORS[i % 4] if night else accent
		if night:
			halo(x, y, 6.0, Color(tint, 0.60))
		box(x - 1, y + 1, 3, 3, steel)
		box(x - 1, y + 1, 3, 1, tint)
		dot(x, y + 2, hub)
		dot(x, y, frame)
	pass
