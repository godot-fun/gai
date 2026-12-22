extends "Brush.gd"

## The studio child contains pigment only. Its texture is composited through
## the same desktop mask as the rest of the scroll, including the reflection.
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
var gust := 0.0
var quiet := 0.0
var bite := -10.0
var season := InkPage.SUMMER
var ink: Color
var light: Color
var lamp: Color
var glint: Color


func _ready() -> void:
	super._ready()
	use_parent_material = false
	pass


func _draw() -> void:
	var night := ThemeColor.is_dark_theme()
	ink = Color("050c13") if night else Color("161b1c")
	light = Color("becfd2") if night else Color("efece2")
	glint = Color("879ea6") if night else ink
	lamp = Color("ffba61") if night else Color("c03921")
	var tilt := 0.012 * sin(time * 1.83 + 0.56) + 0.006 * sin(time * 2.41)
	var under_sail := season == InkPage.AUTUMN or season == InkPage.JADE
	var ferry := season == InkPage.SPRING or season == InkPage.MOON_RIVER
	if under_sail or ferry:
		draw_set_transform(Vector2.ZERO, tilt)
		draw_canopy()
		if under_sail:
			draw_sail()
			if season == InkPage.AUTUMN:
				draw_passenger()
		else:
			if season == InkPage.MOON_RIVER:
				draw_flautist()
			draw_boatman(tilt)
	else:
		var nibble := smoothstep(0.59, 1.0, sin(time * 0.63)) * sin(time * 6.2)
		if season == InkPage.WINTER:
			nibble *= 1.0 - quiet
			if bite >= 0.0 and bite < 1.0:
				nibble += 2.63 * sin(bite * 16.81) * exp(-4.8 * bite)
		var tip := Vector2(-82, -28 + sin(time * 1.23) + 1.6 * nibble)
		var bob := Vector2(-85 + 1.2 * sin(time * 1.2), 3.4 - 0.5 * sin(time * 1.72) + 1.2 * nibble)
		draw_float(bob)
		draw_line(tip.rotated(tilt), bob, Color(glint, 0.62), 0.55, true)
		draw_set_transform(Vector2.ZERO, tilt)
		draw_canopy()
		draw_angler(tip)
	draw_colored_polygon(PackedVector2Array(HULL), ink)
	draw_polyline(PackedVector2Array(HULL).slice(0, 6), glint, 0.91, true)
	draw_line(Vector2(-49, -5.6), Vector2(-8, -3.1), Color(light, 0.66), 0.64, true)
	draw_line(Vector2(2, -3.1), Vector2(43, -6.2), Color(light, 0.48), 0.55, true)
	stroke(Vector2(-55, -7.8), Vector2(-45, 0.8), Vector2(9, -1), 2.7, Color(ink, 0.65))
	stroke(Vector2(-38, -3.6), Vector2(-23, -1.5), Vector2(31, -3.1), 1.08, Color(light, 0.48))
	for i in range(4):
		var x := 9.5 * i
		stroke(Vector2(-45 + x, -5.8), Vector2(-34 + x, -3), Vector2(-23 + x, -3.1), 0.89, Color(light, 0.29))
	if not ferry:
		draw_line(Vector2(39, -9), Vector2(64, 1.5), ink, 1.1, true)
	draw_set_transform(Vector2.ZERO)
	pass


func draw_cloak() -> void:
	draw_colored_polygon(PackedVector2Array(CLOAK), ink)
	for i in range(7):
		var a := Vector2(-26 + i * 0.47, -18.6)
		var b := Vector2(-34.1 + i * 3.17, -6.2)
		stroke(a, a.lerp(b, 0.35) + Vector2(-0.58, 0), b, 2.4, Color(ink.lerp(light, 0.08 + 0.16 * (i % 2)), 0.85))
	pass


func draw_flautist() -> void:
	draw_cloak()
	var robe := Color("8ebbbb") if ThemeColor.is_dark_theme() else Color("375355")
	stroke(Vector2(-26, -19), Vector2(-23, -11), Vector2(-14, -7), 7.0, robe)
	draw_circle(Vector2(-27, -22), 3.36, ink, true, -1.0, true)
	draw_circle(Vector2(-25.4, -25.2), 1.84, ink, true, -1.0, true)
	stroke(Vector2(-24, -24.5), Vector2(-20, -21), Vector2(-18 + gust * 5.0, -12), 1.93, ink)
	draw_line(Vector2(-28, -20.7), Vector2(-47, -23.8), glint, 0.89, true)
	stroke(Vector2(-25, -17), Vector2(-35, -8.1), Vector2(-39, -21.5), 4.92, robe)
	stroke(Vector2(-28, -16), Vector2(-34, -14), Vector2(-34, -22), 3.5, glint)
	draw_line(Vector2(-44, -23.1), Vector2(-44 + 1.81 * sin(time * 1.87), -19), lamp, 0.78, true)
	pass


func draw_angler(tip: Vector2) -> void:
	var arm := Vector2(-35, -13)
	draw_cloak()
	draw_line(Vector2(-29, -17), arm, ink, 3.1, true)
	draw_line(Vector2(-23, -17), Vector2(-18, -7), Color(light, 0.45), 0.77, true)
	draw_line(Vector2(-26, -16), Vector2(-22, -9), Color(light, 0.62), 0.61, true)
	draw_circle(Vector2(-28, -22), 3.1, ink, true, -1.0, true)
	# Bamboo hat, a bent rod, and the fine line below its tip.
	stroke(Vector2(-26, -21), Vector2(-33, -19), Vector2(-34, -12), 2.32, ink)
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
	draw_line(Vector2(-10, -20), Vector2(-10.3 - 1.5 * gust, -17), ink, 0.71, true)
	var flame := Vector2(-10.3 - 1.5 * gust, -15.0 + 0.39 * sin(time * 2.26))
	if ThemeColor.is_dark_theme():
		for i in range(5):
			draw_circle(flame, 2.4 + 1.84 * i, Color(lamp, 0.085 - 0.014 * i), true, -1.0, true)
	draw_circle(flame, 4.7, Color(lamp, 0.09 + 0.03 * sin(time * 4.5)))
	draw_line(flame - Vector2(0, 1.9), flame + Vector2(0, 1.8), lamp, 2.9, true)
	pass


func draw_float(bob: Vector2) -> void:
	draw_line(bob, bob - Vector2(0, 3.6), lamp, 1.49, true)
	draw_set_transform(bob, 0.0, Vector2(1.0, 0.19))
	for index in range(2):
		var progress := fposmod(time * 0.32 + 0.5 * index, 1.0)
		var alpha := sin(progress * PI) * 0.36 * (1.0 - quiet)
		if quiet > 0.0 and bite > 0.0 and bite < 1.89:
			progress = clampf((bite - 0.248 * index) / 1.49, 0.0, 1.0)
			alpha += quiet * smoothstep(0.0, 0.169, progress) * (1.0 - progress) * 0.97
		draw_arc(Vector2.ZERO, 2.0 + 19.0 * progress, -0.72, 3.82, 24, Color(glint, alpha), 1.6, true)
	draw_set_transform(Vector2.ZERO)
	pass


## The broad paper umbrella has ribs converging on a small wooden finial.
func draw_passenger() -> void:
	draw_cloak()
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
	stroke(foot + pole * 1.2, foot - pole * 4.0, foot - pole * 12.0, 2.6, glint)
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
	var top := Vector2(-12 + 0.8 * sin(time * 1.63) - gust * 1.36, -92)
	var colour := Color("c6905c") if not ThemeColor.is_dark_theme() else Color("deb479")
	if season == InkPage.JADE:
		colour = Color("c5d1ba") if ThemeColor.is_dark_theme() else Color("e5d9b9")
	draw_line(top, Vector2(-17, -6), ink, 1.96, true)
	draw_line(top, Vector2(-52, -7), Color(glint, 0.64), 0.75, true)
	draw_line(top + Vector2(0, 4), Vector2(49, -9), Color(glint, 0.78), 0.81, true)
	var previous_l := top + Vector2(-4, 5)
	var previous_r := top + Vector2(14, 12)
	begin_strokes(8 * 5 + 14)
	for i in range(1, 9):
		var u := i * 0.125
		var bell := sin(u * PI)
		var a := Vector2(-16 - u * 20.0 - 5.0 * bell, -87.0 + u * 72.0)
		var b := Vector2(2.0 + 13.0 * u - 3.0 * bell, -80.0 + u * 55.0)
		var belly := (1.0 + 2.16 * gust + 0.41 * sin(time * 1.76 - 2.1 * u)) * bell
		a.x -= gust * bell * 2.81
		b.x -= gust * bell * 2.47
		var cloth := PackedVector2Array([previous_l, previous_r, (previous_r + b) * 0.5 - Vector2(belly, 0), b, a, (previous_l + a) * 0.5 - Vector2(belly * 1.6, 0)])
		var ochre := colour.lerp(light, 0.12 + 0.36 * u + 0.067 * sin(i * 4.22))
		draw_colored_polygon(cloth, ochre)
		for j in range(5):
			var t := fposmod(i * 0.73 + j * 0.384, 1.0)
			var start := previous_l.lerp(previous_r, t)
			var end := a.lerp(b, t * 0.95)
			stroke(start, start.lerp(end, 0.49) - Vector2(belly, 0.0), end, 1.56 + t * 0.52, Color(ink if j % 2 == 0 else light, 0.151), 1.0)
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
		var sag := 5.31 * (1.0 - gust) * u * u
		var point := top + Vector2(-(11.0 + 6.79 * gust) * u, 1.6 + sag + u * sin(6.1 * u - time * 4.4) * (1.4 + 1.75 * gust))
		stroke(point, point + Vector2(-0.87, 0), point + Vector2(-2.61, 0), 3.9 - 3.1 * u, Color("a9311a"), 1.09)
	finish_strokes()
	stroke(Vector2(39, -17), Vector2(38, -11), Vector2(44, -8), 4.31, ink)
	draw_line(Vector2(39, -9), Vector2(39, -17), ink, 3.8, true)
	draw_circle(Vector2(39, -19), 2.3, ink, true, -1.0, true)
	pass
