class_name PixelBridgePierLights
extends "PixelCanvas.gd"

## A retained spill and a small bright emitter move with the lamp. Their size
## is independent of frame rate, camera speed and particle warm-up.
enum Aspect { STOP, CAUTION, CLEAR }

var aspect := Aspect.CLEAR
var night := true
var signal_post := false


func configure(dark: bool, signal_lamp: bool) -> void:
	if night != dark or signal_lamp != signal_post:
		night = dark
		signal_post = signal_lamp
		queue_redraw()
	pass


func set_aspect(next: Aspect) -> void:
	if aspect != next:
		aspect = next
		queue_redraw()
	pass


func _draw() -> void:
	var metal := Color("121933") if night else Color("2b4a5a")
	var cap := Color("45647c") if night else Color("749296")
	box(-1, -20, 2, 25, metal)
	box(-1, -20, 1, 23, cap)
	box(-2, -3, 4, 8, metal)
	box(-2, 0, 4, 1, cap)
	if signal_post:
		box(-3, -21, 6, 11, metal)
		box(-4, -22, 8, 1, cap)
		for i in 3:
			box(-2, -20 + 3 * i, 3, 2, Color("060c22"))
		var lamp: Color = [Color("ff4353"), Color("ffc552"), Color("59ffb6")][aspect]
		var y := -20 + aspect * 3
		halo(-1, y, 8.0, Color(lamp, 0.67))
		box(-1, y, 2, 2, lamp)
		dot(-1, y, lamp.lightened(0.62))
		return
	segment(0, -20, 4, -24, metal)
	segment(0, -19, 4, -23, cap)
	box(3, -24, 7, 2, metal)
	box(5, -22, 5, 1, Color("fff6bd"))
	if night:
		halo(7.0, -21.5, 16.0, Color("ff9b3e", 0.61))
		halo(7.0, -22.0, 7.0, Color("ffd069", 0.85))
		box(5, -22, 5, 1, Color("fffdd9"))
		halo(7.0, 0.5, 18.0, Color("ffb048", 0.36), 0.22)
	pass
