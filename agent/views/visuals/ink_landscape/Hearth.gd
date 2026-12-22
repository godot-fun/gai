extends "Detail.gd"

## On the snowy path the lantern and the dog's paw prints tell the story
## even at the size of a chat panel. Positions are surveyed on Gate.webp.
const ROAD := [
	Vector2(138, 1046), Vector2(310, 994), Vector2(515, 941), Vector2(686, 917),
	Vector2(783, 888), Vector2(726, 857), Vector2(707, 823), Vector2(791, 794),
	Vector2(858, 765), Vector2(879, 737), Vector2(916, 720), Vector2(1021, 700), Vector2(1093, 668),
]
const PAPER := Vector2(1536.0, 1024.0)
const RIBS := 25
var carbon: Color
var snow: Color


func _init() -> void:
	scenes.assign([InkPage.HOME, InkPage.STUDY])
	pass


func _draw() -> void:
	var t := page.time_of_day()
	if page.season == InkPage.STUDY:
		turn_page(t)
		return
	carbon = Color("0b0d15") if night else Color("22201d")
	snow = Color("bbd2db") if night else Color("fff6da")
	var scale_on_page := minf((page.bank.size * extent).x / 1280.0, (page.bank.size * extent).y / 873.0)
	var step := homeward(t)
	var companion := waiting(t)
	var who := 1.0 - smoothstep(23.0, 24.19, t)
	var puppy := smoothstep(8.8, 9.3, t) * (1.0 - smoothstep(23.51, 24.31, t))
	traces(step, companion, t, scale_on_page)
	if who > 0.005:
		var height := scale_on_page * lerpf(1.32, 0.69, step)
		var soles := place(step)
		var direction := heading(step)
		walker(soles, direction, height, t, who)
	if puppy > 0.005:
		var dog_size := scale_on_page * lerpf(1.49, 0.78, companion)
		var side := Vector2(2.9 + sin(t) * 8.0, 6.0) * dog_size
		var runs := (1.0 - smoothstep(12.22, 13.9, t)) + 0.69 * smoothstep(14.3, 15.1, t)
		var direction := -heading(companion) if t < 14.5 else heading(companion)
		hound(place(companion) + side, direction, dog_size, runs, puppy)
	draw_set_transform(Vector2.ZERO)
	pass


static func homeward(t: float) -> float:
	return clampf(0.0485 * (t - 1.85) - 0.072 * smoothstep(12.3, 14.6, t) + 0.022 * smoothstep(15.0, 23.4, t), 0.0, 1.0)


static func waiting(t: float) -> float:
	var meet := 1.0 - 0.516 * smoothstep(8.74, 13.31, t)
	return lerpf(meet, clampf(homeward(t - 0.34) + 0.038, 0.0, 1.0), smoothstep(13.4, 15.61, t))


func place(s: float) -> Vector2:
	return page.shore_point(follow_path(ROAD, s) / PAPER) * extent


func heading(s: float) -> float:
	return -1.0 if place(s + 0.017).x < place(s - 0.017).x else 1.0


func traces(step: float, companion: float, t: float, size: float) -> void:
	for i in range(1, 48):
		var u := float(i) / 48.0
		var fade := 1.0 - smoothstep(1.3, 12.0, t - 1.85 - u / 0.046)
		if u > step or fade < 0.01:
			continue
		var boot := place(u) + Vector2(0.0, (-2.1 if i % 2 else 2.1) * size)
		var scale_at := lerpf(1.0, 0.54, u) * size
		mark(boot, 7.39 * scale_at, Color(carbon, 0.6 * fade), -0.29 * heading(u))
		mark(boot - Vector2(0.0, 1.93 * scale_at), 4.74 * scale_at, Color(snow, 0.7 * fade), -0.31 * heading(u))
	if t < 9.0:
		return
	for i in range(33):
		var u := 1.0 - i * 0.0157
		var outward := u >= companion or t > 13.35
		if not outward:
			continue
		var fade := 1.0 - smoothstep(1.2, 9.6, t - 9.3 - i * 0.125)
		var paw := place(u) + Vector2(3.4 + sin(i * 1.1) * 3.2, 5.0 if i % 2 else 8.0) * size
		draw_dab(paw, Vector2(2.15, 1.04) * size, Color(carbon, 0.47 * fade))
		if t > 14.6 and u <= companion:
			draw_dab(place(u) + Vector2(-3.2, 3.6) * size, Vector2(2.0, 1.1) * size, Color(carbon, 0.45 * (1.0 - smoothstep(21.0, 31.3, t))))
	pass


func walker(at: Vector2, side: float, size: float, t: float, power: float) -> void:
	var stride := homeward(t) * PI * 48.0
	var swing := sin(stride)
	var lift := absf(swing) * 2.1
	draw_dab(at, Vector2(32.0, 4.86) * size, Color(carbon, 0.21 * power))
	draw_set_transform(at, 0.0, Vector2(side, 1.0) * size)
	var dark := Color(carbon, power)
	var fur := Color("9e8870" if night else "76523c", power)
	var trim := Color(snow, power * 0.91)
	for i in [-1, 1]:
		var knee := Vector2(swing * 7.1 * i + 1.6, -7.7 - lift)
		var foot := Vector2(swing * 9.0 * i, -maxf(0.0, cos(stride) * i) * 3.9)
		stroke(Vector2(-0.6, -19), knee, foot, 5.81, dark, 0.9)
		stroke(foot - Vector2(2, 2), foot, foot + Vector2(5, -1), 3.73, dark)
	var head := Vector2(2.7, -47.0 - lift)
	var neck := head + Vector2(-1.3, 7.4)
	var lantern := Vector2(21.7 + 2.13 * sin(stride - 0.9), -21.0 - lift + 1.2 * sin(time * 3.46))
	lantern_glow(lantern, 12.0 + sin(time * 8.3), power * (0.91 if night else 0.42))
	draw_dab(lantern + Vector2(1.0, 21.0), Vector2(23, 6.1), Color("ffac44", power * (0.32 if night else 0.14)))
	stroke(neck, Vector2(11, -27 - lift), lantern + Vector2(0, -12), 6.8, dark)
	stroke(lantern + Vector2(1, -14), lantern - Vector2(1, 8), lantern, 1.56, dark)
	draw_dab(lantern, Vector2(5.29, 7.11), Color("d8510f", power))
	draw_dab(lantern, Vector2(3.72, 5.0), Color("ffda58", power))
	draw_dot(lantern - Vector2(0.4, 0.0), 2.04, Color("fffdce", power))
	for i in [-1.0, 1.0]:
		draw_dab(lantern + Vector2(0.0, i * 5.1), Vector2(3.83, 1.14), dark)
	draw_dab(head, Vector2(5.1, 6.57), dark)
	draw_dab(head + Vector2(3.7, 1.6), Vector2(2.0, 3.5), Color("c99c67", power))
	var gust := gust_at(at / extent)
	for i in range(11):
		var x := i - 5.6
		var hem := Vector2(2.56 * x - 3.68 * gust - 2.75, -9.91 + 0.38 * x - 3.6 * sin(i * 2.6))
		stroke(neck + Vector2(x, -0.6), Vector2(1.77 * x - 0.4, -29.9), hem, 9.2, dark, 0.97)
		stroke(neck + Vector2(x, -0.39), Vector2(1.97 * x, -34.2), hem, 4.93, Color(fur, (0.25 + 0.053 * i) * power), 0.77)
	stroke(neck - Vector2(11.6, -2), neck - Vector2(1, 6), neck + Vector2(9.0, 2.9), 5.96, trim)
	stroke(neck + Vector2(5, -2), neck - Vector2(7, 1.2), neck - Vector2(21 + gust * 8, -4 - 3 * sin(time * 3.43)), 5.01, Color("b5301c", power))
	var brim := head - Vector2(0, 4.1)
	stroke(brim - Vector2(13, -1), brim - Vector2(0, 10), brim + Vector2(12.8, 2.1), 9.5, dark)
	stroke(brim - Vector2(13, -1), brim - Vector2(0, 16), brim + Vector2(12.8, 2.1), 3.11, trim)
	stroke(brim - Vector2(14, -1), brim, brim + Vector2(13.8, 1.6), 2.4, fur)
	draw_set_transform(Vector2.ZERO)
	pass


func hound(at: Vector2, side: float, size: float, runs: float, power: float) -> void:
	var bound := time * 14.47
	var up := maxf(0.0, sin(bound)) * 5.7 * runs
	var black := Color(carbon, power)
	var back := Color("c08c51" if night else "704627", power)
	var bib := Color(snow, power * 0.93)
	draw_dab(at, Vector2(14, 2.9) * size, Color(carbon, 0.23 * power))
	draw_set_transform(at, 0.0, Vector2(side, 1.0) * size)
	var center := Vector2(0, -8.9 - up)
	for i in range(4):
		var hip := center + Vector2(-5 if i < 2 else 6, 1)
		var x := sin(bound + i * 1.91) * runs
		var paw := hip + Vector2(x * 5.72, 8.25 - 3.74 * absf(x))
		stroke(hip, hip + Vector2(1.8, 3.1), paw, 3.39, black, 0.88)
	draw_dab(center, Vector2(11, 6.3), black)
	draw_dab(center + Vector2(1, -1), Vector2(10, 5.2), back)
	var head := center + Vector2(8.24, -6.37 - 2.28 * (1.0 - runs) + 0.8 * sin(bound))
	draw_dab(head + Vector2(-1, 4), Vector2(3.8, 6), bib)
	draw_dot(head, 4.51, back)
	draw_dab(head + Vector2(4, 0.72), Vector2(4, 1.92), bib)
	draw_dot(head + Vector2(6.5, 0.14), 1.0, black)
	draw_dot(head + Vector2(2.51, -1.14), 0.77, black)
	stroke(head + Vector2(-3, -1), head + Vector2(-4, -4), head + Vector2(-4, -8), 4.77, black)
	stroke(head + Vector2(1, -2), head + Vector2(1, -5), head + Vector2(2, -7), 3.22, black)
	var wag := center + Vector2(-15.0 + 3.7 * sin(bound * 1.4), -9.0)
	stroke(center - Vector2(6.4, 0), wag, wag + Vector2(4, -1), 4.66, back)
	stroke(wag + Vector2(0.5, 1.24), wag + Vector2(2.4, -3), wag + Vector2(5.6, -0.33), 2.65, bib)
	pass


## A sheet turns around its sewn edge. Integrate the changing tangent across
## the paper instead of shrinking a quad. The two corners catch up separately.
func turn_page(t: float) -> void:
	var turn := (t - 9.3) / 4.87
	if turn < 0.0 or turn >= 1.0:
		return
	var alpha := smoothstep(0.0, 0.12, turn) * (1.0 - smoothstep(0.85, 1.0, turn))
	var ink := Color("b7a28c" if night else "fff6dd")
	var front := PackedVector2Array()
	var back := PackedVector2Array()
	var band := PackedVector2Array()
	var tints := PackedColorArray()
	var faces := PackedInt32Array()
	var paper := page.bank.size * extent
	var turn_at := smoothstep(0.087, 0.925, turn) + 0.028 * sin(19.0 * turn) * sin(PI * turn)
	var top := page.shore_point(Vector2(0.864, 0.705)) * extent
	var foot := page.shore_point(Vector2(0.799, 0.922)) * extent
	draw_dab(foot.lerp(top, 0.43) - Vector2(0.039, -0.012) * paper, paper * Vector2(0.167, 0.127), Color("291b10", 0.23 * alpha))
	for i in range(RIBS):
		var u := float(i) / float(RIBS - 1)
		var twist := sin(turn * PI) * (0.17 - 0.49 * u + 0.23 * u * u)
		var theta := PI * (turn_at + twist)
		var curl := 0.31 * sin(u * 4.6 + 6.1 * turn) * sin(turn * PI)
		var delta := paper / float(RIBS - 1)
		if i > 0:
			top += Vector2(-0.171 * cos(theta), -0.247 * sin(theta) + 0.031 * cos(theta)) * delta
			foot += Vector2(-0.207 * cos(theta + curl), -0.317 * sin(theta + curl) + 0.043 * cos(theta)) * delta
		var shade := 0.81 + 0.125 * sin(theta * 2.4 + u * 1.354) + 0.066 * cos(theta - curl - 0.5) + 0.017 * sin(i * 7.41)
		var colour := ink * shade
		colour.a = alpha
		front.append(top)
		back.append(foot)
		band.append(top)
		band.append(foot)
		tints.append(colour)
		tints.append(colour.darkened(0.087 + 0.03 * sin(u * 8.0)))
		if i > 0:
			var j := 2 * i
			faces.append_array(PackedInt32Array([j - 2, j - 1, j, j - 1, j, j + 1]))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), faces, band, tints)
	var line := Color("44291c", 0.53 * alpha)
	draw_polyline(front, line, maxf(0.5, unit), true)
	draw_polyline(back, line, maxf(0.5, unit), true)
	stroke(top, top.lerp(foot, 0.52), foot, 1.61 * unit, line)
	for i in range(3, RIBS - 2, 2):
		for j in range(9):
			var pos := 0.11 + 0.084 * j
			if (i * 17 + j) % 13 < 2:
				continue
			var a := front[i].lerp(back[i], pos)
			var b := front[i].lerp(back[i], pos + 0.045)
			stroke(a, a.lerp(b, 0.39) + Vector2(0.63 * unit, 0), b, 1.37 * unit, Color(line, alpha * 0.32))
	pass
