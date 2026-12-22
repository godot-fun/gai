extends "Detail.gd"

## Birds that belong to a particular painting. They are independent of the
## flock that reports tool activity, so a quiet scene can still tell a story.
var ink: Color
var pearl: Color
var blue: Color


func _init() -> void:
	scenes.assign([InkPage.PLUM, InkPage.SUMMER])
	pass


func _draw() -> void:
	ink = Color("09131b") if night else Color("121d21")
	pearl = Color("dae2e1") if night else Color("faf7eb")
	blue = Color("42778a") if night else Color("23414b")
	match page.season:
		InkPage.PLUM:
			magpie()
		InkPage.SUMMER:
			egret()
	draw_set_transform(Vector2.ZERO)
	pass


## The feet land on the top edge of the branch. Both wings fold, the head
## turns independently of the body, and the long tail balances the bird.
func magpie() -> void:
	var landing := page.twig(Vector2(0.418, 0.319))
	var anchor := landing * extent
	var size := minf(page.branches.size.x * extent.x, page.branches.size.y * extent.y) / 623.0
	anchor = perch(anchor, size)
	var enter := smoothstep(1.97, 4.81, time)
	var leave := smoothstep(12.57, 16.75, time)
	if enter <= 0.0 or leave >= 1.0:
		return
	var root := anchor
	var flying := 1.0 - smoothstep(4.31, 5.06, time) + smoothstep(12.23, 12.73, time)
	var lift := sin(time * 14.7 - 0.13)
	if enter < 1.0:
		root = Vector2(extent.x + 0.106 * extent.y, -0.135 * extent.y).bezier_interpolate(
			anchor + Vector2(144, -146) * size, anchor + Vector2(17.0, -87.0) * size, anchor, enter)
	if leave > 0.0:
		root = anchor.bezier_interpolate(anchor + Vector2(-93.0, -129) * size,
			Vector2(extent.x * 0.339, 0.43 * extent.y), Vector2(-0.15 * extent.y, 0.113 * extent.y), leave)
	var breath := sin(time * 3.91) * 0.29
	var hop := smoothstep(12.09, 12.37, time) * (1.0 - smoothstep(12.37, 12.66, time))
	var pitch := lerpf(0.021 * sin(3.3 * time), -0.322, flying)
	root.y += size * (lift * flying * 2.52 + 1.56 * hop)
	draw_set_transform(root, pitch, Vector2.ONE * size)
	var dark := ink
	var body := Vector2(0.0, -13.26 + breath + 1.95 * hop)
	var balance := 0.16 * sin(0.92 * time + 1.41) + 0.069 * gust_at(landing)
	var tail := body + Vector2(54.0, 26.47 + balance * 39.0)
	stroke(body + Vector2(6.0, -0.99), body.lerp(tail, 0.62), tail, 6.38, dark, 1.16)
	stroke(body + Vector2(8.1, 0.53), body.lerp(tail, 0.58), tail + Vector2(-3, 4.89), 6.22, blue)
	stroke(body, body.lerp(tail, 0.68), tail - Vector2(3.16, 1.21), 1.18, Color(pearl, 0.45))
	for dx: float in [-3.63, 3.69]:
		var foot := Vector2(dx, (1.9 if dx > 0 else 0.0) - 6.41 * flying)
		var ankle := Vector2(dx + 1.94, -5.12 - 2.83 * flying)
		draw_polyline(PackedVector2Array([body + Vector2(dx, 3.42), ankle, foot, foot + Vector2(-3.2, 0.79)]), ink, 1.21, true)
		draw_line(foot, foot + Vector2(1.34, 1.19), ink, 0.93, true)
	draw_dab(body, Vector2(17.21, 11.23), dark)
	stroke(body - Vector2(6.4, 0.66), body + Vector2(-0.65, 7.11), body + Vector2(12.38, 4.09), 8.91, pearl)
	if flying < 1.0:
		var dark_wing := Color(dark, 1.0 - flying)
		stroke(body - Vector2(5.16, 1.3), body + Vector2(5.36, -8.64), body + Vector2(21.46, 5.21), 11.79, dark_wing)
		stroke(body - Vector2(3.66, 4.04), body + Vector2(8.49, -6.63), body + Vector2(14.52, -0.28), 3.63, Color(pearl, 1.0 - flying))
		stroke(body + Vector2(0.0, 0.1), body + Vector2(12.24, -1.22), body + Vector2(22.94, 6.17), 3.97, Color(blue, 1.0 - flying))
	if flying > 0.0:
		wings(body, lift, 41.0, ink, pearl, flying)
	var glance := smoothstep(6.31, 6.62, time) * (1.0 - smoothstep(8.18, 8.54, time))
	glance += smoothstep(9.33, 9.48, time) * (1.0 - smoothstep(9.81, 10.07, time))
	var head := body + Vector2(-10.63 + 1.72 * glance, -8.94 - 0.98 * glance + 1.31 * hop)
	stroke(head, body - Vector2(8.89, 1.54), body, 12.41, ink, 0.85)
	draw_circle(head, 6.49, dark, true, -1.0, true)
	var bill := head + Vector2(-13.36 + 5.33 * glance, lerpf(2.26, 8.06, glance))
	stroke(head + Vector2(-3.29, 0.94), head.lerp(bill, 0.78), bill, 3.06, dark, 1.1)
	stroke(head + Vector2(0, -5.6), head + Vector2(4.3, -5.3), head + Vector2(6.46, -0.8), 1.42, blue)
	draw_dot(head + Vector2(-2.68 + 1.5 * glance, -0.23), 0.91, pearl)
	pass


## The elbow leads the long outer primaries. Their tips lag the joint at
## each reversal, making the silhouette narrow on the upstroke.
func wings(root: Vector2, beat: float, span: float, base: Color, bar: Color, alpha: float) -> void:
	var reach := span / 41.0
	for sign_y: float in [-1.0, 1.0]:
		var away := sign_y < 0.0
		var elbow := root + Vector2(5.6 + sign_y * 7.22, -13.1 * beat + 7.6 * sign_y) * reach
		var joint := root + Vector2(5.6 + sign_y * 13.7, -22.7 * beat + 12.31 * sign_y) * reach
		var tip := root + Vector2(18.5 + sign_y * 13.1, -31.72 * beat + 19.14 * sign_y) * reach
		var colour := base.lerp(blue, 0.33 if away else 0.07)
		colour.a = alpha
		stroke(root, elbow, joint, 13.36 * reach, colour, 1.21)
		stroke(elbow, joint, tip, 8.81 * reach, colour, 1.16)
		for i in range(5):
			var feather := tip + Vector2(1.67 * i, sign_y * (i * 1.2) + 0.49 * i * beat) * reach
			var root_tip := elbow + Vector2(i * 1.3, 0.0) * reach
			var mid := joint + Vector2(i, i * 0.47) * reach
			stroke(root_tip, mid, feather, 3.19 * reach, colour, 1.1)
		stroke(root, elbow, joint + Vector2(0.0, 0.46), 4.71 * reach, Color(bar, 0.88 * alpha))
	pass


## An egret waits in the shallows and pushes off, legs unfolding behind it.
## The reflection shortens rapidly as it climbs away from the surface.
func egret() -> void:
	var progress := clampf((time - 7.31) / 10.68, 0.0, 1.0)
	if progress >= 1.0:
		return
	var scale_px := unit * 0.76
	var air := smoothstep(6.81, 7.87, time)
	var beat := sin((time - 7.09) * 6.57)
	var neck := smoothstep(3.46, 4.81, time) * (1.0 - smoothstep(5.84, 6.16, time))
	var point := Vector2(0.78, 0.834) * extent
	var contact := time - (7.36 if time > 7.36 else 4.98)
	if contact >= 0.0 and contact < 1.98:
		var landing := point + Vector2(-25.0 * scale_px if time < 7.36 else 0.0, 0.0)
		var r := contact / 1.98
		draw_set_transform(landing, 0.0, Vector2(1.0, 0.21) * scale_px)
		var ring := Color("add3d5" if night else "48615b", 0.53 * (1.0 - r))
		draw_arc(Vector2.ZERO, 2.8 + 24.5 * r, 1.37, 6.81, 22, ring, 1.91, true)
		draw_set_transform(Vector2.ZERO)
	var target := Vector2(-0.115, 0.301) * extent
	point = point.bezier_interpolate(extent * Vector2(0.636, 0.635), extent * Vector2(0.333, 0.706), target, progress)
	point.y += (3.2 * beat - 4.6) * scale_px * air
	scale_px *= 1.0 - 0.36 * progress
	var leg := Color("1e2927")
	var chalk := pearl.lerp(Color("b3c7c6"), 0.19)
	var shadow := Color("576a68" if not night else "b3c4cd")
	if progress < 0.092:
		var amount := 1.0 - smoothstep(0.0, 0.091, progress)
		for i in range(10):
			var u := i / 10.0
			var drift := 2.17 * sin(i * 2.37 + time * 2.79)
			var center := point + Vector2(drift, (3.0 + 21.0 * u + 783.0 * progress)) * scale_px
			draw_dab(center, Vector2(3.61 + sin(PI * u) * 6.0, 1.73) * scale_px, Color(shadow, amount * 0.28))
	draw_set_transform(point, -0.13 * air, Vector2.ONE * scale_px)
	var body := Vector2(0.0, -23.0 + neck * 3.37)
	for stilt: float in [-1.0, 1.0]:
		var knee := body + Vector2(1.31 * stilt + 13.0 * air, 13.63 - 10.17 * air)
		var toe := Vector2(2.11 * stilt, 0.21).lerp(body + Vector2(32.1 + stilt, 4.26 * stilt), air)
		draw_polyline(PackedVector2Array([body, knee, toe, toe + Vector2(lerpf(-3.1, 3.17, air), 0.11)]), leg, 1.12, true)
	var head := body + Vector2(-9.31 - 11.97 * neck - air * 5.67, -22.1 + 33.21 * neck + 18.46 * air)
	var elbow := body + Vector2(-16.44, 1.41)
	var curve := body + Vector2(6.37, -20.71 + 16.3 * neck + 13.71 * air)
	var line := PackedVector2Array()
	for i in range(14):
		line.append(body.bezier_interpolate(elbow, curve, head, i / 13.0))
	draw_polyline(line, shadow, 4.76, true)
	draw_polyline(line, chalk, 3.51, true)
	var tail := body + Vector2(17.3, 0.32)
	stroke(body - Vector2(7.31, 2.01), body + Vector2(4.13, 3.81), tail, 11.67, shadow, 0.78)
	stroke(body - Vector2(7.17, 2.41), body + Vector2(5.04, 1.68), tail, 10.81, chalk, 0.81)
	if air > 0.0:
		wings(body, beat, 51.0, chalk, shadow, air)
	else:
		stroke(body - Vector2(3.76, 1.3), body + Vector2(5.17, -4.99), tail, 4.91, Color(shadow, 0.51))
	draw_circle(head, 3.19, shadow, true, -1.0, true)
	draw_circle(head, 2.81, pearl, true, -1.0, true)
	draw_dot(head - Vector2(1, 0.5), 0.83, ink)
	var bill := head + Vector2(-10.32 + 6.07 * neck, 1.95 + 6.1 * neck)
	stroke(head - Vector2(1.83, -0.5), head.lerp(bill, 0.56), bill, 1.87, Color("b76b21"))
	pass


## The bird actually stands on the tip that bends. Snow sheds from the
## branch on landing and a second, smaller shower follows the rebound.
static func bend(t: float) -> float:
	var load_at := smoothstep(4.48, 4.96, t) * (1.0 - smoothstep(12.39, 12.81, t))
	var contact := maxf(0.0, t - 4.74)
	var takeoff := maxf(0.0, t - 12.58)
	return 6.93 * load_at + 5.6 * sin(12.7 * contact) * exp(-4.1 * contact) - 6.21 * sin(14.3 * takeoff) * exp(-3.87 * takeoff)


func perch(anchor: Vector2, size: float) -> Vector2:
	var root := anchor + Vector2(28, 19) * size
	var perch_at := anchor + Vector2(-21.0, -9.11 + bend(time)) * size
	var edge := perch_at + Vector2(-21.7, -5.3 + 0.81 * bend(time)) * size
	var bark := Color("533e34" if night else "35291f")
	var tip := root.lerp(perch_at, 0.46) + Vector2(-3.0, -6.1) * size
	stroke(root, tip, perch_at, 6.41 * size, bark, 0.87)
	stroke(perch_at.lerp(root, 0.28), perch_at, edge, 3.46 * size, bark)
	var cover := 1.0 - 0.57 * smoothstep(4.65, 4.85, time) - 0.43 * smoothstep(12.53, 12.94, time)
	stroke(root - Vector2(0, 3.61) * size, tip - Vector2(0, 3.18) * size, perch_at, 4.8 * size, Color("e7eef0", cover))
	draw_dot(edge, 4.72 * size, Color("bd211b"))
	for i in range(24):
		var age := time - (4.71 if i < 14 else 12.68) - fposmod(i * 0.618, 1.0) * 0.46
		if age < 0.0 or age > 1.74:
			continue
		var at := root.lerp(edge, fposmod(i * 0.3819, 1.0))
		at += Vector2(8.73 * sin(age * 3.68 + i * 2.31) - 18.11 * age, 96.33 * age * age / (0.46 + age)) * size
		var opacity := 0.84 * (1.0 - smoothstep(0.47, 1.73, age))
		draw_dot(at + Vector2(0.51, 1.13) * size, size * 3.08, Color("657b87", opacity * 0.49))
		draw_dot(at, size * (2.16 + sin(i * 2.31)), Color("fffdfa", opacity))
	return perch_at
