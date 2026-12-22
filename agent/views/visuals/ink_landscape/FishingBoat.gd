extends "Brush.gd"

## The boat pitches about the waterline while the float, pole tip, broken
## reflections and wake remain in the river's frame of reference.
const InkPage := preload("InkPage.gd")

const HULL := [
	Vector2(-57, -10), Vector2(-45, -7), Vector2(-14, -5), Vector2(18, -5), Vector2(45, -8),
	Vector2(54, -11), Vector2(46, -4), Vector2(34, -1), Vector2(9, 0), Vector2(-38, -1), Vector2(-51, -4),
]
const CLOAK := [
	Vector2(-29, -19), Vector2(-25, -21), Vector2(-22, -19), Vector2(-17, -10), Vector2(-14, -7),
	Vector2(-19, -8), Vector2(-17, -6), Vector2(-34, -6), Vector2(-35, -9), Vector2(-29, -12), Vector2(-32, -13),
]
const COVER := [
	Vector2(-5, -6), Vector2(-3, -16), Vector2(0, -20), Vector2(4, -21), Vector2(28, -20),
	Vector2(33, -18), Vector2(37, -8), Vector2(28, -6),
]

var time := 0.0
var season := InkPage.SUMMER
var ink: Color
var light: Color
var lamp: Color
var glint: Color


func drift(extent: Vector2, seconds: float, opacity: float, page: InkPage) -> void:
	time = seconds
	season = page.season
	var unit := minf(extent.x / 1160.0, extent.y / 805.0)
	var travel := clampf(page.age / InkPage.SECONDS, 0.0, 1.0)
	var x := 0.529 + 0.034 * sin(time * 0.093)
	var y := 0.802
	match season:
		InkPage.SPRING:
			x = 0.594 - 0.203 * travel + 0.0018 * sin(time * 1.46)
			y = 0.806 + 0.032 * travel
			unit *= 0.94 + 0.09 * travel
		InkPage.AUTUMN:
			x = 0.582 - 0.263 * travel
			y = 0.834 - 0.041 * travel
			unit *= 1.16 - 0.29 * travel
		InkPage.WINTER:
			x = 0.465 + 0.011 * sin(time * 0.14)
			y = 0.818
			unit *= 0.92
	scale = Vector2.ONE * maxf(unit, 0.25)
	position = Vector2(extent.x * x, extent.y * y + 1.1 * unit * sin(time * 1.72))
	self_modulate.a = opacity
	visible = opacity > 0.002 and extent.x >= 200.0 and extent.y >= 150.0
	if visible:
		queue_redraw()
	pass


func _draw() -> void:
	var night := ThemeColor.is_dark_theme()
	ink = Color("050c13") if night else Color("161b1c")
	light = Color("becfd2") if night else Color("efece2")
	glint = Color("879ea6") if night else ink
	lamp = Color("ffba61") if night else Color("c03921")
	var tilt := 0.012 * sin(time * 1.83 + 0.56) + 0.006 * sin(time * 2.41)
	draw_reflection()
	if season == InkPage.AUTUMN or season == InkPage.SPRING:
		draw_wake()
		draw_set_transform(Vector2.ZERO, tilt)
		draw_canopy()
		if season == InkPage.AUTUMN:
			draw_sail()
		else:
			draw_passenger()
			draw_boatman(tilt)
	else:
		var tip := Vector2(-82, -28 + sin(time * 1.23))
		var bob := Vector2(-85 + 1.2 * sin(time * 1.2), 3.4 - 0.5 * sin(time * 1.72))
		draw_float(bob)
		draw_line(tip.rotated(tilt), bob, Color(glint, 0.62), 0.55, true)
		draw_set_transform(Vector2.ZERO, tilt)
		draw_canopy()
		draw_angler(tip)
	draw_colored_polygon(PackedVector2Array(HULL), ink)
	draw_polyline(PackedVector2Array(HULL).slice(0, 6), glint, 0.91, true)
	draw_line(Vector2(-49, -5.6), Vector2(-8, -3.1), Color(light, 0.66), 0.64, true)
	draw_line(Vector2(2, -3.1), Vector2(43, -6.2), Color(light, 0.48), 0.55, true)
	if season != InkPage.SPRING:
		draw_line(Vector2(39, -9), Vector2(64, 1.5), ink, 1.1, true)
	draw_set_transform(Vector2.ZERO)
	pass


func draw_angler(tip: Vector2) -> void:
	var arm := Vector2(-35, -13)
	draw_colored_polygon(PackedVector2Array(CLOAK), ink)
	draw_line(Vector2(-29, -17), arm, ink, 3.1, true)
	draw_line(Vector2(-23, -17), Vector2(-18, -7), Color(light, 0.45), 0.77, true)
	draw_line(Vector2(-26, -16), Vector2(-22, -9), Color(light, 0.62), 0.61, true)
	draw_circle(Vector2(-28, -22), 3.1, ink, true, -1.0, true)
	# Bamboo hat, a bent rod, and the fine line below its tip.
	var hat := PackedVector2Array([Vector2(-35, -21.5), Vector2(-29.5, -28), Vector2(-20, -24.5)])
	draw_colored_polygon(hat, ink)
	draw_polyline(hat, glint, 0.92, true)
	draw_line(Vector2(-34, -21.5), Vector2(-21, -24), Color(light, 0.82), 0.58, true)
	if season == InkPage.WINTER:
		draw_polyline(hat, Color("d8e0db"), 1.2, true)
	var rod := PackedVector2Array()
	for i in range(13):
		var p := float(i) / 12.0
		rod.append(arm.bezier_interpolate(Vector2(-52, -22), Vector2(-71, -31), tip, p))
	draw_polyline(rod, glint, 0.82, true)
	draw_line(arm + Vector2(5, 2), rod[3], ink, 1.1, true)
	pass


func draw_canopy() -> void:
	# The lit edge of the rounded bamboo mat follows the ribs of the cabin.
	draw_colored_polygon(PackedVector2Array(COVER), Color(ink, 0.73))
	draw_polyline(PackedVector2Array(COVER).slice(0, 7), glint, 1.1, true)
	for i in range(4):
		var dx := float(i * 7)
		var rib := PackedVector2Array([Vector2(5 + dx, -20), Vector2(9 + dx, -17), Vector2(11 + dx, -7)])
		draw_polyline(rib, Color(light, 0.67), 0.82, true)
	draw_arc(Vector2(3, -7), 7.5, PI, TAU, 12, glint, 1.05, true)
	if season == InkPage.WINTER:
		draw_line(Vector2(1, -19), Vector2(28, -18), Color("dae3e3"), 2.2, true)
	draw_line(Vector2(-8, -7), Vector2(-8, -21), ink, 0.96, true)
	draw_line(Vector2(-12, -20), Vector2(2, -20), ink, 0.95, true)
	var flame := Vector2(-10.3, -15)
	if ThemeColor.is_dark_theme():
		for i in range(5):
			draw_circle(flame, 2.4 + 1.84 * i, Color(lamp, 0.085 - 0.014 * i), true, -1.0, true)
	draw_circle(flame, 4.7, Color(lamp, 0.09 + 0.03 * sin(time * 4.5)))
	draw_line(flame - Vector2(0, 1.9), flame + Vector2(0, 1.8), lamp, 2.9, true)
	pass


func draw_float(bob: Vector2) -> void:
	draw_line(bob, bob - Vector2(0, 2.0), lamp, 1.15, true)
	draw_set_transform(bob, 0.0, Vector2(1.0, 0.19))
	for index in range(2):
		var progress := fposmod(time * 0.32 + 0.5 * index, 1.0)
		var alpha := sin(progress * PI) * 0.36
		draw_arc(Vector2.ZERO, 2.0 + 19.0 * progress, -0.72, 3.82, 24, Color(glint, alpha), 1.6, true)
	draw_set_transform(Vector2.ZERO)
	pass


func draw_reflection() -> void:
	draw_line(Vector2(-56, 0.4), Vector2(57, 0.4), Color(ink, 0.53), 0.92, true)
	if season == InkPage.AUTUMN:
		for i in range(34):
			var t := float(i) / 34.0
			var x := 7.0 * sin(time * 2.1 + i * 1.93) - 10.0
			var width := (13.0 + sin(i * 3.64 + time * 0.8) * 7.0) * (1.0 - t)
			var center := Vector2(x, 6.0 + 40.0 * t)
			var hue := glint if i % 4 == 0 else Color("d49a65")
			draw_dab(center, Vector2(width * 1.38, 1.16), Color(hue, 0.47 * (1.0 - t)))
	for i in range(24):
		var depth := float(i) / 24.0
		var phase := time * 2.3 + i * 3.27
		var x := cos(i * 2.37) * (37.0 - depth * 16.0) + 4.3 * sin(phase)
		var center := Vector2(x, 1.8 + 19.0 * depth + 0.7 * sin(phase))
		var length := 1.2 + (10.0 + 3.5 * cos(phase * 0.7)) * (1.0 - depth)
		var color := glint.lerp(lamp, 1.0 - smoothstep(0.8, 5.6, absf(x + 10.0)))
		draw_dab(center, Vector2(length * 1.32, 1.34 - depth * 0.72), Color(color, 0.58 * (1.0 - depth)))
	pass


## The broad paper umbrella has ribs converging on a small wooden finial.
func draw_passenger() -> void:
	draw_colored_polygon(PackedVector2Array(CLOAK), ink)
	draw_circle(Vector2(-28, -22), 3.3, ink, true, -1.0, true)
	draw_circle(Vector2(-27, -25.3), 1.68, glint, true, -1.0, true)
	draw_line(Vector2(-30, -16), Vector2(-34, -14), ink, 2.55, true)
	draw_line(Vector2(-34, -13), Vector2(-29, -42.2), glint, 1.16, true)
	var top := Vector2(-29.7, -39.7)
	var red := Color("bc351d") if not ThemeColor.is_dark_theme() else Color("f06c43")
	var rim := Vector2(-51, -31.7)
	var rib := top.lerp(rim, 0.62) - Vector2(0, 1.38)
	for i in range(1, 13):
		var u := i / 6.0 - 1.0
		var next := Vector2(-31.0 + 20.0 * u, -30.6 + u * (3.85 + u * 2.75))
		var spar := top.lerp(next, 0.62) - Vector2(0, 1.38)
		var face := red.lerp(ink, 0.072 * (i % 3) + 0.068 * u)
		draw_colored_polygon(PackedVector2Array([top, rib, rim, next, spar]), face)
		draw_polyline(PackedVector2Array([top, spar, next]), Color(light, 0.21), 0.52, true)
		draw_line(rim, next, Color(ink, 0.56), 0.79, true)
		rib = spar
		rim = next
	draw_circle(top - Vector2(0, 0.73), 1.26, ink, true, -1.0, true)
	pass


## While the pole is planted, its foot moves aft relative to the hull. The
## boatman's shoulders and hands travel with it until he lifts and recovers.
func draw_boatman(tilt: float) -> void:
	var beat := time * 1.46
	var reach := sin(beat)
	var shoulder := Vector2(39.0 + reach * 2.8, -25.0 + 1.5 * cos(beat))
	var hand := shoulder + Vector2(-2.0, 5.0)
	var foot := Vector2(45.0 + 17.0 * reach, 2.0 - maxf(0.0, -cos(beat)) * 9.0).rotated(-tilt)
	var pole := hand.direction_to(foot)
	draw_line(foot, hand - pole * 24.0, glint, 0.98, true)
	if cos(beat) > 0.0:
		draw_line(foot - Vector2(5, 0), foot + Vector2(6, 0), Color(glint, 0.38), 0.78, true)
	draw_line(Vector2(35, -7), Vector2(38, -16), ink, 2.6, true)
	draw_line(Vector2(42, -7), Vector2(38, -16), ink, 2.7, true)
	var coat := PackedVector2Array([Vector2(34, -11), shoulder - Vector2(3, 0), shoulder + Vector2(3, 0), Vector2(44, -12)])
	draw_colored_polygon(coat, ink)
	draw_line(shoulder, hand - pole * 6.0, ink, 2.45, true)
	draw_line(shoulder + Vector2(2, 2), hand + pole * 3.0, ink, 2.3, true)
	draw_circle(shoulder + Vector2(0, -2), 2.8, ink, true, -1.0, true)
	var hat := PackedVector2Array([shoulder + Vector2(-6, -3), shoulder + Vector2(-1, -8), shoulder + Vector2(6, -4)])
	draw_colored_polygon(hat, ink)
	draw_polyline(hat, glint, 0.9, true)
	pass


## A battened junk sail. Each cloth panel bows between its bamboo spars.
func draw_sail() -> void:
	var top := Vector2(-12 + 0.8 * sin(time * 1.63), -92)
	var colour := Color("c6905c") if not ThemeColor.is_dark_theme() else Color("deb479")
	draw_line(top, Vector2(-17, -6), ink, 1.96, true)
	draw_line(top, Vector2(-52, -7), Color(glint, 0.64), 0.75, true)
	draw_line(top + Vector2(0, 4), Vector2(49, -9), Color(glint, 0.78), 0.81, true)
	var previous_l := top + Vector2(-4, 5)
	var previous_r := top + Vector2(14, 12)
	for i in range(1, 9):
		var u := i * 0.125
		var bell := sin(u * PI)
		var a := Vector2(-16 - u * 20.0 - 5.0 * bell, -87.0 + u * 72.0)
		var b := Vector2(2.0 + 13.0 * u - 3.0 * bell, -80.0 + u * 55.0)
		var belly := (1.0 + 0.41 * sin(time * 1.76 - 2.1 * u)) * bell
		var cloth := PackedVector2Array([previous_l, previous_r, (previous_r + b) * 0.5 - Vector2(belly, 0), b, a, (previous_l + a) * 0.5 - Vector2(belly * 1.6, 0)])
		var ochre := colour.lerp(light, 0.12 + 0.36 * u + 0.067 * sin(i * 4.22))
		draw_colored_polygon(cloth, ochre)
		for j in range(5):
			var t := fposmod(i * 0.73 + j * 0.384, 1.0)
			var start := previous_l.lerp(previous_r, t)
			var end := a.lerp(b, t * 0.95)
			draw_line(start, end, Color(ink if j % 2 == 0 else light, 0.092), 1.16 + t * 0.52, true)
		draw_polyline(cloth.slice(1, 4), Color(ink, 0.76), 0.86, true)
		draw_polyline(cloth.slice(4, 6), ink, 1.06, true)
		draw_line(cloth[5], previous_l, ink, 0.9, true)
		var bamboo := PackedVector2Array([a - Vector2(1, 0), a.lerp(b, 0.43) + Vector2(-0.18, 0.71 * belly), b + Vector2(1, 0)])
		draw_polyline(bamboo, Color(ink, 0.91), 0.86 + 0.21 * u, true)
		draw_line(a + Vector2(1, -1.2), b - Vector2(2, 0.92), Color(light, 0.59), 0.76, true)
		previous_l = a
		previous_r = b
	draw_line(top + Vector2(-4, 5), top + Vector2(14, 12), ink, 1.32, true)
	draw_line(top + Vector2(0, 6), Vector2(-16, -19), Color(ink, 0.78), 1.11, true)
	for i in range(14):
		var u := float(i) / 14.0
		var point := top + Vector2(-15.0 * u, 1.6 + u * sin(6.1 * u - time * 4.4) * 2.6)
		draw_line(point, point + Vector2(-1.45, 0), Color("ae3219"), 4.4 - 3.8 * u, true)
	draw_line(Vector2(39, -9), Vector2(39, -17), ink, 3.8, true)
	draw_circle(Vector2(39, -19), 2.3, ink, true, -1.0, true)
	pass


func draw_wake() -> void:
	for i in range(20):
		var u := fposmod(float(i) / 20.0 + time * 0.23, 1.0)
		var across := -1.0 if i % 2 == 0 else 1.0
		var point := Vector2(30.0 + 70.0 * u, across * (1.5 + 5.2 * u) + 0.75 * sin(time * 3.7 + i))
		var length := 5.4 + 3.1 * sin(i * 7.21)
		draw_dab(point + Vector2(length * 0.5, 0), Vector2(0.81 * length, 0.67), Color(glint, 0.43 * sin(PI * u)))
	pass
