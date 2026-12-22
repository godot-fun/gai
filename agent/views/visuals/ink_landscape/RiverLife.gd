extends "Detail.gd"

## Qu Shui and the harbour are painted at very different distances. The
## lacquer cup and its petals follow the same bends as the watercolour.
const WINDOWS := [
	Vector2(143, 429), Vector2(183, 438), Vector2(285, 442), Vector2(339, 483), Vector2(405, 350),
	Vector2(327, 373), Vector2(484, 170), Vector2(513, 126), Vector2(481, 122), Vector2(558, 270),
	Vector2(666, 499), Vector2(671, 418), Vector2(579, 273), Vector2(631, 265), Vector2(753, 177),
	Vector2(807, 525), Vector2(826, 533), Vector2(824, 452), Vector2(898, 498), Vector2(1071, 422),
	Vector2(1739, 496), Vector2(1751, 495), Vector2(1815, 493), Vector2(1868, 517), Vector2(1929, 442),
]
const SHIPS := [
	Vector2(0.11, 0.714), Vector2(0.143, 0.719), Vector2(0.194, 0.711), Vector2(0.377, 0.73),
	Vector2(0.416, 0.729), Vector2(0.783, 0.702), Vector2(0.861, 0.74), Vector2(0.916, 0.726),
	Vector2(0.081, 0.78), Vector2(0.302, 0.805), Vector2(0.692, 0.824), Vector2(0.886, 0.867),
]
const CAUSEWAY := [
	Vector2(0.868, 0.701), Vector2(0.797, 0.689), Vector2(0.717, 0.644), Vector2(0.662, 0.621),
	Vector2(0.619, 0.627), Vector2(0.563, 0.659), Vector2(0.493, 0.691), Vector2(0.425, 0.706), Vector2(0.341, 0.708),
]
const RIVER := InkPage.STREAM
const PLUM := [Vector2(0.193, 0.386), Vector2(0.139, 0.347), Vector2(0.69, 0.381), Vector2(0.603, 0.401)]
const FISHING := Color(1.0, 0.49, 0.084)
var ink: Color


func _init() -> void:
	scenes.assign([InkPage.HARBOR, InkPage.ORCHID])
	pass


func _draw() -> void:
	ink = Color("070b10") if night else Color("1e2021")
	var t := page.time_of_day()
	if page.season == InkPage.ORCHID:
		petal_current(t)
	else:
		town(t)
		fleet(t)
	draw_set_transform(Vector2.ZERO)
	pass


static func light_in(index: int) -> float:
	if index == 10:
		return 22.72
	return 0.73 + 0.641 * posmod(7 * index + 13, WINDOWS.size()) + 0.64 * sin(index * 13.2)


func town(t: float) -> void:
	var dusk := (0.77 + 0.23 * page.weather.y) if night else (0.28 + 0.49 * page.weather.y)
	var size := page.bank.size.y * extent.y / 778.0
	for i in range(WINDOWS.size()):
		var at := page.shore_point(WINDOWS[i] / Vector2(2021, 778)) * extent
		if at.x < -12.0 or at.x > extent.x + 12.0:
			continue
		var delay := light_in(i)
		var close := 28.3 + 0.97 * posmod(i * 3, 14)
		var power := smoothstep(delay, delay + 0.84, t) * (1.0 - smoothstep(close, close + 0.63, t))
		var inner := 0.953 + 0.044 * sin(4.7 * time + 2.4 * i) + 0.029 * sin(11.7 * time)
		var radius := size * (9.3 + 4.7 * sin(51.6 * i))
		if i == 10 or i == 2:
			radius = 16.7 * size
		if power < 1.0 and night:
			draw_dab(at, Vector2.ONE * radius, Color(ink, 0.69 * (1.0 - power)))
		var flame := inner * power * dusk
		lantern_glow(at, radius, flame, FISHING.lerp(Color("ffa249"), 0.5 * sin(i)))
		if i in [2, 4, 10]:
			var visit := smoothstep(delay + 1.3, delay + 3.64, t)
			var x := radius * (visit - 0.5)
			var outline := Color(ink, (1.0 - smoothstep(0.29, 0.5, absf(visit - 0.5))) * 0.79)
			draw_dot(at + Vector2(x, -radius * 0.13), 0.154 * radius, outline)
			draw_dab(at + Vector2(x, radius * 0.23), Vector2(0.22, 0.28) * radius, outline)
		if WINDOWS[i].y > 421:
			shimmer(Vector2(at.x, 0.689 * extent.y), size * 0.76, flame * 0.69, float(i), 9)
	var progress := clampf((t - 3.55) / 19.19, 0.0, 1.0)
	var person := page.shore_point(follow_path(CAUSEWAY, progress)) * extent
	var alpha := smoothstep(0.0, 0.04, progress) * (1.0 - smoothstep(0.96, 1.0, progress))
	var lamp := person + Vector2(-7.8 + 1.7 * sin(time * 4.79), -7.8 + 1.3 * sin(time * 9.58)) * size
	lantern_glow(lamp, size * 10.81, alpha * dusk)
	draw_dot(person - Vector2(0, size * 15.3), 2.1 * size, Color(ink, alpha))
	stroke(person - Vector2(0, size * 13.6), person - Vector2.ONE * size * 5.3, person, 6.7 * size, Color(ink, alpha))
	shimmer(Vector2(lamp.x, 0.691 * extent.y), size, 0.61 * dusk * alpha, 0.53, 10)
	pass


func shimmer(start: Vector2, size: float, power: float, seed: float, count: int) -> void:
	if power < 0.01:
		return
	for j in range(count):
		var u := float(j) / count
		var t := time * 1.79 - j * 2.63 + seed * 2.67
		var center := start + Vector2((2.61 + 7.3 * u) * sin(t), 3.8 + j * 5.77 + 1.17 * sin(t * 0.6)) * size
		var light := (0.52 + 0.39 * sin(t * 0.89)) * (1.0 - u)
		var width := size * (5.87 + 4.81 * sin(t * 0.65) + 0.25 * j)
		draw_dab(center, Vector2(width, 1.94 * size), Color("ffb045", power * light))
		if j < 5:
			draw_dab(center, Vector2(width * 0.44, 1.08 * size), Color("ffecac", power * light))
	pass


func fleet(t: float) -> void:
	for i in range(SHIPS.size() + 1):
		var moving := i == SHIPS.size()
		var uv: Vector2 = Vector2(0.806 - 0.017 * t, 0.876 - 0.091 * sin(0.087 * t)) if moving else SHIPS[i]
		var away := (uv.y - 0.681) / 0.214
		uv += Vector2(0.0038 * sin(time * 0.41 + i * 3.27), 0.0013 * sin(time * 1.76 - i))
		var size := (0.49 + 1.1 * away + 0.069 * sin(i)) * unit
		var at := uv * extent + Vector2(0, size * 0.293 * sin(i + 2.11 * time))
		var visible_at := 0.61 + 0.43 * sin(0.29 * time + i * 0.31)
		var clarity := (0.391 + 0.58 * away) + smoothstep(0.17, 0.78, visible_at) * 0.34
		var power := smoothstep(2.1, 4.7, t - 0.737 * posmod(7 * i, 13)) if not moving else 1.0
		power *= (1.0 - smoothstep(25.3 + i * 0.79, 26.5 + i * 0.79, t)) if not moving else 1.0
		power *= 0.97 if night else 0.33 + 0.547 * page.weather.y
		var facing := 1.0 if (i % 3 != 0 or moving) else -1.0
		var lean := 0.028 * sin(time * 1.2 + i)
		var light := at + Vector2(-13.7 * facing, -8.5) * size
		shimmer(Vector2(light.x, at.y), size, power, 1.17 * i, 13)
		var tone := Color(ink, clampf(clarity, 0.0, 1.0))
		draw_set_transform(at, lean, Vector2(facing, 1.0) * size)
		draw_dab(Vector2(0, 1.71), Vector2(30, 2.56), Color(tone, 0.25))
		stroke(Vector2(-26, -6.2), Vector2(0, 4.37), Vector2(26.0, -6.7), 6.71, tone, 0.57)
		stroke(Vector2(-26, -6.0), Vector2(6, -2.7), Vector2(27, -6.6), 2.09, tone, 0.8)
		if i in [1, 5, 8, 10]:
			var mast := Vector2(-3.2, -42.0 + 5.7 * sin(i))
			var head := Vector2(-1.0, -5.0)
			var tie := Vector2(4, -13.0)
			stroke(head, head.lerp(mast, 0.58), mast, 1.72, tone, 0.74)
			stroke(mast + Vector2(1.1, 5.8), tie, Vector2(21, -5.6), 3.29, Color("bfaa82", 0.77))
			for n in range(7):
				var a := Vector2(-3.3 + n * 0.88, -14 - n * 0.58)
				stroke(a, a + Vector2(8.1, -1.4), Vector2(19, -5.2), 1.98, Color("b7976d", 0.79))
			stroke(mast, mast + Vector2(7.1, -1.46), mast + Vector2(14.6, 1.9 * sin(1.79 * time + i)), 2.5, Color("bc361e"))
		elif i in [3, 6, 9]:
			stroke(Vector2(-5, -4), Vector2(-2, -16), Vector2(21, -5), 8.1, tone)
			stroke(Vector2(-10, -9), Vector2(5, -15), Vector2(23, -11), 3.17, Color("be9c6f", clarity))
			for n in range(4):
				stroke(Vector2(n * 6, -11), Vector2(n * 6, -6), Vector2(n * 6, -4), 1.3, tone)
			stroke(Vector2(14.2, -6), Vector2(28.4, -13), Vector2(32.5, 0), 1.54, tone)
		else:
			stroke(Vector2(-6, -4), Vector2(1, -21.6), Vector2(16, -5), 9.17, tone, 0.51)
			stroke(Vector2(-6, -4), Vector2(2, -22.9), Vector2(17, -5), 3.17, Color("ab8454", clarity * 0.8))
		stroke(Vector2(-15, -3.4), Vector2(-14, -11), Vector2(-14, -17), 1.27, tone)
		stroke(Vector2(-16, -11), Vector2(-12, -11.5), Vector2(-10, -11), 1.5, tone)
		if moving:
			draw_dot(Vector2(18.0, -15.0), 2.27, tone)
			stroke(Vector2(18, -13), Vector2(20, -9), Vector2(16.4, -4), 5.78, tone)
			var oar := sin(time * 1.78)
			stroke(Vector2(16.5, -11), Vector2(30 + 4 * oar, -4), Vector2(41.7 + 7.1 * oar, 2 + 2.9 * cos(time * 1.78)), 1.91, tone)
			for j in range(4):
				stroke(Vector2(15, 0), Vector2(35 + j * 7, 0.37 * j), Vector2(57 + j * 17, j * 1.92), 1.31, Color("fff4c7", 0.47 - 0.065 * j))
		draw_set_transform(Vector2.ZERO)
		lantern_glow(light, 10.91 * size, power * (0.89 + 0.082 * sin(i * 31.7 + time * 7.87)))
	pass


func petal_current(t: float) -> void:
	var span := page.bank.size * extent
	var scale_at := minf(span.x / 1390.0, span.y / 795.0)
	for i in range(47):
		var u := fposmod(t * (0.029 + 0.003 * sin(i)) + i * 0.41317, 1.0)
		var point := follow_path(RIVER, u)
		point.x += (0.005 + 0.064 * u * u) * sin(i * 4.61 + u * 7.8)
		var at := page.shore_point(point) * extent
		var phase := 0.96 * time + 3.21 * i
		var size := scale_at * (1.87 + 3.17 * u)
		var tint := Color("b73a36" if i % 4 == 0 else "e78580", 0.62 + 0.22 * sin(i))
		mark(at + Vector2(2, 2) * scale_at, size * 1.91, Color("48676b", 0.23), 0.11 * sin(phase))
		draw_dab(at, Vector2(1.27, 0.54) * size, tint)
		mark(at, size, Color("fff1db", 0.81), 0.34 * cos(phase))
	for i in range(21):
		var u := fposmod(0.136 * time + i * 0.683, 1.0)
		var start: Vector2 = PLUM[i % PLUM.size()]
		var pos := start + Vector2(0.068 * u + 0.023 * sin(time + 9.1 * i), 0.27 * u)
		var fade := smoothstep(0.0, 0.11, u) * (1.0 - smoothstep(0.71, 1.0, u))
		mark(page.shore_point(pos) * extent, 4.7 * scale_at, Color("d85e52", fade), 1.9 * sin(time * 2.37 + i))
	var progress := clampf((t - 1.72) / 32.0, 0.0, 1.0)
	var position_uv := follow_path(RIVER, progress)
	var whirl := sin(progress * PI) * cos(progress * 22.0) * 0.0068
	position_uv += Vector2(whirl, 0.003 * sin(time * 1.1))
	var center := page.shore_point(position_uv) * extent
	var radius := (0.37 + 0.91 * progress) * scale_at
	for i in range(4):
		var age := fposmod(time * 0.71 + i * 0.25, 1.0)
		var past := page.shore_point(follow_path(RIVER, progress - age * 0.037)) * extent
		ripples(past, radius * 29.0, age, 0.59, 1)
	var yaw := sin(0.87 * time) * 0.12
	draw_set_transform(center, yaw, Vector2.ONE * radius)
	draw_dab(Vector2(0, 1.7), Vector2(22, 5.2), Color("28484a", 0.38))
	draw_dab(Vector2(0, -3.81), Vector2(13.7, 6.44), Color("502520"))
	draw_dab(Vector2(0, -5.0), Vector2(13.0, 5.37), Color("c23920"))
	draw_dab(Vector2(0, -5.4), Vector2(10.8, 3.56), Color("f5c56a"))
	draw_dab(Vector2(0, -5.7), Vector2(9.47, 2.71), Color("903315"))
	for side: float in [-1.0, 1.0]:
		stroke(Vector2(side * 9, -5.1), Vector2(side * 21.7, -7.8), Vector2(side * 8.8, -1.4), 3.67, Color("9e341d"))
	draw_dot(Vector2(-6, -6.64), 1.41, Color("ffeeb9"))
	pass
