extends "PixelCanvas.gd"

## A cat watching the last train from the near rail.
var night := true
var pose := 0
var turned := false
var blink := false


func update_visual(clock: float, dark: bool) -> void:
	var phase := roundi(3.0 * sin(clock * 2.35) + sin(clock * 1.03))
	var glance := fposmod(clock + 1.0, 14.0) < 5.2
	var eyes_closed := fposmod(clock, 4.3) > 4.1
	if night == dark and pose == phase and turned == glance and blink == eyes_closed:
		return
	pose = phase
	turned = glance
	blink = eyes_closed
	night = dark
	queue_redraw()
	pass


func _draw() -> void:
	var fur := Color("050819") if night else Color("1d253b")
	var rim := Color("bb7978") if night else Color("e8a467")
	var chest := Color("333450") if night else Color("605370")
	var eye := Color("ffe689")
	# Curled tail, haunch, shoulders and the triangular ears.
	for i in 14:
		var tail_x := 3 + roundi(7.0 * sin(i * 0.175) + pose * i / 16.0)
		var y := -2 + roundi(i * i * 0.052)
		box(tail_x, y, 3, 3, fur)
		if i < 7:
			dot(tail_x, y, rim)
	disc(0, -5, 5, fur)
	box(-5, -2, 11, 2, fur)
	box(-4, -11, 8, 7, fur)
	box(-4, -9, 1, 6, chest)
	box(-5, -7, 1, 5, rim)
	var x := -2 if turned else 0
	box(x - 4, -15, 9, 5, fur)
	box(x - 3, -16, 7, 7, fur)
	for sign_x in [-1, 1]:
		for i in 4:
			box(x + sign_x * (4 - i), -19 + i, 1, 4, fur)
		dot(x + sign_x * 4, -19, rim)
	box(x - 4, -17, 1, 6, rim)
	box(x - 2, -16, 4, 1, rim)
	if turned:
		box(x - 5, -12, 2, 2, fur)
		if not blink:
			box(x - 3, -13, 2, 1, eye)
		box(x - 2, -9, 6, 1, Color("cf5546"))
		dot(x - 2, -8, eye)
	pass
