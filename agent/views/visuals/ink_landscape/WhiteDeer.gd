extends "Detail.gd"

## A four-beat walk ends with the front hooves braced, clear of the water.
## The hooves, prints and muzzle reflection all use the same patch of snow.
const START := 0.021
const EDGE := 0.265
var chalk: Color
var shadow: Color
var hoof: Color
var gold: Color
var step_angle := 0.0
var lower := 0.0
var gait := 0.0
var breath := 0.0


func _init() -> void:
	scenes.assign([InkPage.PLUM, InkPage.WINTER])
	pass


func follow(sheet: InkPage, opacity: float) -> void:
	super.follow(sheet, opacity if sheet.vision == InkPage.Vision.DEER else 0.0)
	pass


static func ground(x: float) -> float:
	return 0.844 - 0.031 * cos(7.63 * x) + 0.005 * sin(74.0 * x)


static func dip(t: float) -> float:
	return smoothstep(12.73, 16.27, t) * (1.0 - smoothstep(20.45, 22.11, t))


func _draw() -> void:
	var t := page.time_of_day()
	var f := clampf((t - 2.4) / 9.37, 0.0, 1.0)
	var progress := lerpf(f, smoothstep(0.0, 1.0, f), 0.36)
	var x := lerpf(START, EDGE, progress)
	var base := Vector2(x, ground(x)) * extent
	var size := unit * 0.94
	var fade := smoothstep(2.87, 5.5, t) * (1.0 - smoothstep(25.5, 30.1, t))
	footprints(x, size, t)
	if fade < 0.001:
		return
	lower = dip(t)
	gait = smoothstep(0.0, 0.084, progress) * (1.0 - smoothstep(0.927, 1.0, progress))
	step_angle = (x - START) * extent.x / (29.7 * size) * TAU
	breath = sin(2.36 * time) * 0.67
	chalk = Color("dfe7e1" if night else "fcf9e9", fade)
	shadow = Color("aabcc2" if night else "829a9c", fade)
	hoof = Color("233344", fade)
	gold = Color("e3b15a" if night else "9c5c28", fade)
	draw_dab(base + Vector2(-1.5, 1.1) * size, Vector2(42.5, 4.41) * size, Color(hoof, fade * 0.27))
	for i in range(10):
		var y := float(i) * 3.77
		var center := base + Vector2(3.81 * sin(time * 2.18 + y), 7.0 + y) * size
		draw_dab(center, Vector2(13.6 + 18.7 * absf(sin(y)), 2.17) * size, Color(chalk, (0.32 - 0.03 * i) * fade))
	draw_set_transform(base, 0.0, Vector2.ONE * size)
	var bob := 1.07 * gait * sin(2.0 * step_angle)
	var hip := Vector2(-17, -42.0 + bob)
	var withers := Vector2(18, -46.5 - bob + breath + 2.83 * lower)
	for j in range(4):
		if j == 2:
			body(hip, withers)
		var rear := j % 2 == 0
		var anchor := hip if rear else withers
		var offset := 0.0 if rear else 0.63 * PI
		leg(anchor, step_angle + offset + (PI if j < 2 else 0.0), rear, j < 2)
	var muzzle := head(withers, t)
	draw_set_transform(Vector2.ZERO)
	for touch: float in [16.17, 17.74, 19.49]:
		var spot := base + Vector2(muzzle.x, 6.53) * size
		ripples(spot, 36.7 * size, (t - touch) / 2.57, 0.76 * fade, 3)
	pass


func footprints(x: float, size: float, t: float) -> void:
	var count := ceili((EDGE - START) * extent.x / (14.85 * size))
	for i in range(count):
		var u := START + 14.85 * i * size / extent.x
		if u > x - 0.013:
			break
		var age := t - 2.4 - inverse_lerp(START, EDGE, u) * 9.37
		var alpha := 0.58 * (1.0 - smoothstep(1.3, 17.4, age))
		var at := Vector2(u, ground(u)) * extent + Vector2(0, -2.0 if i % 2 else 1.3) * size
		for side: float in [-1.0, 1.0]:
			mark(at + Vector2(0, 0.88 * side) * size, 3.63 * size, Color("394855", alpha), -side * 0.13)
	pass


## The swing foot clears the snow. The near and far pairs have opposite
## phases. The stifle bends forward and the hock folds back under the rump.
func leg(root: Vector2, angle: float, rear: bool, far: bool) -> void:
	var u := fposmod(angle / TAU, 1.0)
	var airborne := smoothstep(0.56, 1.0, u)
	var stride := 8.32 - 29.7 * minf(0.56, u) + 16.63 * airborne
	var up := 7.87 * sin(PI * airborne) * gait
	var set_x := -5.77 if far else 5.77
	var foot := Vector2(root.x + stride * gait + set_x * (1.0 - gait), -up - (1.61 if far else 0.0))
	var tint := shadow if far else chalk
	var knee := root.lerp(foot, 0.37) + Vector2((5.94 if rear else -2.2) + 0.31 * up, -1.07)
	var joint := knee.lerp(foot, 0.51) + Vector2(-4.36 - up * 0.47 if rear else 1.83 + up * 0.57, -0.67)
	var ankle := foot + Vector2(-1.42, -4.01)
	stroke(root, root.lerp(knee, 0.8), knee + Vector2(0, 4.6), 11.7 if rear else 8.33, tint, 1.0)
	stroke(knee - Vector2(0, 2.4), knee.lerp(joint, 0.57), joint + Vector2(0, 2.9), 4.93, shadow, 1.0)
	stroke(knee, knee.lerp(joint, 0.46), joint + Vector2(0.47, 2.37), 3.6, tint, 1.01)
	stroke(joint - Vector2(0, 1.73), ankle, foot, 3.52, shadow, 0.86)
	stroke(joint, ankle, foot, 2.41, tint, 0.96)
	stroke(ankle + Vector2(0.5, 1.38), foot, foot + Vector2(3.94, 0.26), 3.39, hoof, 0.72)
	pass


func body(hip: Vector2, withers: Vector2) -> void:
	var rump := hip + Vector2(-7, -0.87)
	var center := hip.lerp(withers, 0.46)
	var flick := sin(time * 5.37)
	stroke(rump, rump + Vector2(-6.93, -2.7), rump + Vector2(-9.4, -9.58 + 3.77 * flick), 6.16, shadow)
	stroke(rump + Vector2(0.1, -0.7), rump + Vector2(-8.27, -3.6), rump + Vector2(-9.63, -9.7 + 3.77 * flick), 4.71, chalk)
	draw_dab(center, Vector2(33.7, 16.1), shadow)
	draw_dab(center - Vector2(0, 1.98), Vector2(33.31, 15.7), chalk)
	draw_dot(hip, 10.71, chalk)
	draw_dot(withers, 10.78, chalk)
	stroke(rump - Vector2(0, 6.0), center - Vector2(2.28, 17.61), withers - Vector2(0, 9), 2.17, shadow)
	stroke(rump - Vector2(3.1, 3.7), center - Vector2(12, 13.91), withers - Vector2(1, 7.7), 1.27, gold)
	stroke(hip + Vector2(1.9, 4.82), center + Vector2(4, 15.1), withers + Vector2(4.39, 6), 2.29, shadow)
	for i in range(13):
		var p := hip.lerp(withers, 0.11 + 0.054 * i) + Vector2(0.0, sin(i * 2.736) * 3.15 - 3.55)
		draw_dot(p, 1.49, Color(gold, 0.39 * gold.a))
	pass


func head(base: Vector2, t: float) -> Vector2:
	var neck_angle := lerpf(-1.081 + 0.058 * sin(time * 1.65), 1.095, lower)
	var skull := base + Vector2.from_angle(neck_angle) * (31.06 + lower * 10.19)
	skull.y += breath * (1.2 + lower)
	var nose_angle := lerpf(0.16 + 0.28 * sin(t * 0.69), 0.93, lower)
	var nose := skull + Vector2(16.0, 4.0).rotated(nose_angle)
	var arch := base.lerp(skull, 0.54) + Vector2(0.43, -5.6)
	stroke(base + Vector2(-3.49, 0), arch, skull + Vector2(2.69, -0.78), 15.7, shadow, 1.52)
	stroke(base, arch, skull + Vector2(4, 1.7), 14.7, chalk, 1.68)
	stroke(base + Vector2(4, 7.5), arch + Vector2(7, 1), skull, 6.41, chalk, 1.11)
	draw_dot(skull, 7.58, shadow)
	draw_dot(skull - Vector2(0.49, 0.71), 7.21, chalk)
	stroke(skull + Vector2(0, 2), skull.lerp(nose, 0.46) + Vector2(0, 3.47), nose, 10.6, shadow, 0.96)
	stroke(skull, skull.lerp(nose, 0.27), nose + Vector2(1.48, 0), 10.8, chalk, 1.0)
	draw_dot(nose, 2.28, hoof)
	draw_dot(skull + Vector2(4.34, 0).rotated(nose_angle), 1.47, hoof)
	for side: float in [-1.0, 1.0]:
		var start := skull + Vector2(1.76 * side, -3.01)
		var flick := 0.69 * pow(maxf(0.0, sin(time * 3.21 + side)), 11.0)
		var ear := start + Vector2(-10.64 + side * 4.8, -9.29 - side * 3.71).rotated(nose_angle * 0.47 + flick)
		stroke(start, start.lerp(ear, 0.38) + Vector2(-1.67, 0), ear, 5.84, shadow)
		stroke(start, start.lerp(ear, 0.49), ear, 3.8, chalk)
		var beam := start + Vector2(-4.9 + side * 5.2, -18.1).rotated(nose_angle * 0.67)
		var end := beam + Vector2(-8.23 + side * 4.5, -7.8).rotated(nose_angle)
		stroke(start, beam + Vector2(-3.53, 0.22), end, 2.53, gold, 0.89)
		for i in range(3):
			var fork := start.lerp(beam, 0.39 + 0.24 * i)
			var point := fork + Vector2(5.03 - 3.16 * i, -6.32 - i).rotated(nose_angle * 0.64)
			stroke(fork, point + Vector2(0, 3.41), point, 1.73, gold, 1.0)
	return nose
