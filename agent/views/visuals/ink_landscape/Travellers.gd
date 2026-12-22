extends "Detail.gd"

## The paths are surveyed in pixels on the paintings. The nearest point on
## a switchback is often on a different flight of steps, so walking distance,
## rather than the horizontal coordinate, orders the feet and the pack train.
const BRIDGE := [
	Vector2(317, 725), Vector2(402, 694), Vector2(508, 641), Vector2(545, 630),
	Vector2(585, 626), Vector2(628, 630), Vector2(685, 648), Vector2(771, 683),
]
const RAIN_PATH := [
	Vector2(1135, 865), Vector2(991, 811), Vector2(915, 797), Vector2(824, 793), Vector2(712, 810),
	Vector2(661, 770), Vector2(609, 738), Vector2(592, 692), Vector2(542, 671), Vector2(491, 666),
]
const STAIRS := [
	Vector2(378, 1229), Vector2(440, 1166), Vector2(482, 1123), Vector2(522, 1101),
	Vector2(555, 1083), Vector2(582, 1055), Vector2(622, 1036), Vector2(664, 1021),
	Vector2(681, 1003), Vector2(692, 948), Vector2(735, 926), Vector2(767, 907),
	Vector2(804, 875), Vector2(798, 839), Vector2(817, 807), Vector2(836, 793),
]
const PASS := [
	Vector2(1253, 986), Vector2(1149, 957), Vector2(967, 899), Vector2(993, 852),
	Vector2(847, 809), Vector2(667, 756), Vector2(678, 718), Vector2(609, 684),
	Vector2(512, 688), Vector2(434, 674), Vector2(447, 648), Vector2(324, 625), Vector2(296, 613),
]

var route: Array[Vector2] = []
var distances := PackedFloat32Array()
var total := 0.0
var kind := -1
var base_size := 1.0
var black: Color
var yellow: Color
var white: Color


func _init() -> void:
	scenes.assign([InkPage.SPRING, InkPage.BAMBOO, InkPage.TEMPLE, InkPage.SHU, InkPage.JADE])
	pass


func survey(index: int) -> void:
	kind = index
	match kind:
		InkPage.SPRING:
			route.assign(BRIDGE)
		InkPage.BAMBOO:
			route.assign(RAIN_PATH)
		InkPage.TEMPLE:
			route.assign(STAIRS)
		InkPage.SHU:
			route.assign(PASS)
	total = 0.0
	distances.clear()
	distances.append(0.0)
	for i in range(1, route.size()):
		total += route[i].distance_to(route[i - 1])
		distances.append(total)
	pass


func point_at(fraction: float) -> Vector2:
	var d := clampf(fraction, 0.0, 1.0) * total
	var i := clampi(distances.bsearch(d), 1, route.size() - 1)
	var t := inverse_lerp(distances[i - 1], distances[i], d)
	var paper := Vector2(1536, 1024) if kind == InkPage.SPRING or kind == InkPage.BAMBOO else Vector2(1254, 1254)
	return page.shore_point(route[i - 1].lerp(route[i], t) / paper) * extent


func _draw() -> void:
	if kind != page.season:
		survey(page.season)
	base_size = minf(page.bank.size.x * extent.x / 1040.0, page.bank.size.y * extent.y / 720.0)
	black = Color("090f17") if night else Color("1c1d1a")
	white = Color("c3d2cf") if night else Color("ece2c7")
	yellow = Color("e4af67") if night else Color("ba5620")
	var t := page.time_of_day()
	match kind:
		InkPage.TEMPLE:
			var lead := 0.035 + t * 0.033
			wet_steps(lead)
			travel(lead, 1)
			travel(lead - 0.118, 2)
		InkPage.SHU:
			var crop := 1.0 - smoothstep(0.48, 1.33, extent.aspect())
			var lead := 0.025 + 0.222 * crop + t * (0.032 - 0.0071 * crop)
			travel(lead, 1)
			travel(lead - 0.079, 2)
			travel(lead - 0.159, 3)
		InkPage.BAMBOO:
			travel(0.064 + t * 0.052, 0)
			var lean := smoothstep(17.13, 18.29, t)
			folded(page.shore_point(Vector2(0.394, 0.661)) * extent, 1.08 * base_size, -0.223, lean)
		InkPage.SPRING:
			travel(0.033 + t * 0.046, 0)
		InkPage.JADE:
			if page.panorama != null:
				return
			folded(page.shore_point(Vector2(0.891, 0.765)) * extent, 0.66 * base_size, 0.24, smoothstep(4.1, 8.67, t))
	draw_set_transform(Vector2.ZERO)
	pass


## A planted foot holds its position on the rising road. The other travels
## two steps and clears the next tread before taking the weight.
func step_point(steps: float, phase: float, count: int, scale_px: float) -> Vector2:
	var last := 2.0 * floorf((steps - phase) * 0.5) + phase
	var t := clampf(steps - last - 1.0, 0.0, 1.0)
	var d := (last + 2.0 * smoothstep(0.0, 1.0, t)) / count
	return point_at(d) - Vector2(0.0, sin(PI * t) * 3.65 * scale_px)


func travel(fraction: float, costume: int) -> void:
	var opacity := smoothstep(0.0, 0.069, fraction) * (1.0 - smoothstep(0.894, 1.0, fraction))
	if opacity < 0.012:
		return
	var monk := kind == InkPage.TEMPLE
	var cliff := kind == InkPage.SHU
	if cliff:
		var drift := 0.31 + 0.38 * page.occlusion + 0.016 * sin(page.clock * 0.86)
		opacity *= 1.0 - page.occlusion * (1.0 - smoothstep(0.013, 0.162, absf(fraction - drift + 0.218)))
		if opacity < 0.007:
			return
	var size := base_size * (0.97 if cliff or monk else 1.04)
	var count := 52 if monk else (72 if cliff else 38)
	if cliff:
		size *= lerpf(1.64, 0.41, pow(fraction, 0.71))
	elif monk:
		size *= 1.0 - 0.36 * fraction
	size = maxf(0.29, size)
	var steps := fraction * count
	var p := point_at((steps - 0.5) / count)
	var right := 1.0 if kind == InkPage.SPRING or monk else -1.0
	var direction := Vector2(right, 1.0) * size
	var front := (step_point(steps, 0.0, count, size) - p) / direction
	var rear := (step_point(steps, 1.0, count, size) - p) / direction
	var gust := gust_at(p / extent)
	var motion := sin(PI * steps)
	var lift := absf(motion)
	var head := Vector2(2.47 if monk or cliff else 0.89, -24.4 - 1.38 * lift)
	var hip := Vector2(0.0, -11.0 - 1.13 * lift)
	var ink := Color(black, opacity)
	var trim := Color(white, opacity)
	var dye := Color(yellow, opacity)
	if kind == InkPage.SPRING:
		dye = Color("a2b9b6" if night else "455756", opacity)
	if costume == 2:
		dye = Color("9eaead" if night else "576161", opacity)
	elif costume == 3:
		dye = Color("beb094" if night else "835334", opacity)
	draw_set_transform(p, 0.0, direction)
	draw_dab(Vector2(0.0, 0.53), Vector2(9, 1.43), Color(ink, opacity * 0.26))
	for foot: Vector2 in [rear, front]:
		var knee := hip.lerp(foot, 0.45) + Vector2(1.88 + maxf(-foot.y, 0.0) * 0.46, 0.1)
		draw_polyline(PackedVector2Array([hip, knee, foot, foot + Vector2(2.1, 0.1)]), ink, 2.0, true)
	var hem := Vector2(-6.7 - gust * 2.63, -4.89)
	var neck := head + Vector2(-0.47, 3.71)
	var cloak := PackedVector2Array([neck + Vector2(-2, -1), neck + Vector2(3, -1), hip + Vector2(3.86, -1.44),
		Vector2(5.26 + 1.49 * motion, -5.57), Vector2(-1.18, -4.28), hem, hip - Vector2(4.6, 0.87)])
	draw_colored_polygon(cloak, ink)
	stroke(neck, Vector2(0.48, -13.42), Vector2(-3.64, -4.93), 7.49, dye, 0.73)
	stroke(neck, Vector2(-2.41, -12.85), hem, 2.17, Color(trim, opacity * 0.68))
	stroke(hip + Vector2(1.22, -2.49), Vector2(-1.15, -10.06), hem + Vector2(0.0, -1.69), 1.1, ink)
	draw_circle(head, 3.22, ink, true, -1.0, true)
	var hand := neck + Vector2(4.22 + 1.84 * motion, 5.85 - 0.56 * lift)
	if monk or cliff:
		if monk:
			draw_circle(head + Vector2(0.37, -0.56), 2.77, Color("e6be86", opacity), true, -1.0, true)
		else:
			var pack := neck + Vector2(-9, -2)
			draw_rect(Rect2(pack, Vector2(6.77, 10.01)), ink)
			stroke(pack + Vector2(1.6, 2.06), pack + Vector2(2.8, 5.1), pack + Vector2(1.7, 9.5), 3.71, dye)
			draw_hat(head, ink, trim)
			if costume == 1:
				stroke(pack - Vector2(3.63, 5.81), pack + Vector2(2.1, 2.7), pack + Vector2(7.3, 14.69), 4.6, Color("d1351f", opacity), 1.1)
				stroke(pack + Vector2(4.61, 9.2), pack + Vector2(6, 12), pack + Vector2(6.4, 18.6), 1.41, Color("e66634", opacity))
		var end := hand + Vector2(1.8 - motion * 2.6, 13.8 - maxf(0.0, motion) * 3.02)
		var top := hand - hand.direction_to(end) * 11.3
		draw_line(end, top, ink, 1.18, true)
		if night and costume == 1:
			draw_lantern(hand, opacity)
	else:
		draw_parasol(hand, head, gust, ink, trim, opacity)
	stroke(neck - Vector2(1.27, 0.45), neck + Vector2(-0.2, 9.78), hand, 4.7, dye)
	draw_line(hand - Vector2(1.76, 0.0), hand, ink, 1.26, true)
	if kind == InkPage.SPRING:
		# Occlude the figure behind the bridge's forward parapet.
		var rise := (point_at(fraction + 0.064) - point_at(fraction - 0.064)) / direction
		var edge := Vector2(0.0, -9.78)
		var side := rise.normalized() * 7.48
		draw_line(edge - side, edge + side, Color(trim, opacity * 0.71), 2.84, true)
	draw_set_transform(Vector2.ZERO)
	pass


func wet_steps(fraction: float) -> void:
	var count := floori(fraction * 52)
	for i in range(maxi(0, count - 14), mini(51, count)):
		var u := float(i) / 52.0
		var age := (fraction - u) / 0.033
		var mark_at := point_at(u) + Vector2(1.38 if i % 2 else -1.38, 0.0) * base_size
		var strength := 1.0 - smoothstep(1.37, 7.73, age)
		mark(mark_at, 4.01 * base_size, Color(black, strength * 0.69), -0.37)
		mark(mark_at + Vector2(0.0, 0.96) * base_size, 3.21 * base_size, Color(white, strength * 0.49), -0.37)
	pass


func folded(place: Vector2, size: float, angle: float, opacity: float) -> void:
	if opacity < 0.004:
		return
	draw_set_transform(place, angle, Vector2.ONE * size)
	var cinnabar := Color("ef502e" if night else "b82c17", opacity)
	stroke(Vector2(0, 0), Vector2(0, -12), Vector2(-0.76, -35), 2.86, Color(black, opacity))
	for i in range(5):
		var tip := Vector2(float(i - 2) * 1.76, -25.8 + sin(1.78 * i))
		stroke(tip, tip * 0.53 + Vector2(i * 0.21, 0), Vector2(0, -2.1), 3.61, cinnabar.lerp(Color(black, opacity), 0.085 * i), 1.1)
	stroke(Vector2(-3.53, -12.3), Vector2.ZERO - Vector2(0, 11.73), Vector2(3.53, -12.1), 1.77, Color(yellow, opacity))
	stroke(Vector2(1, -13), Vector2(8, -11.67), Vector2(6.3 + 2.36 * sin(time), -6.7), 1.71, cinnabar)
	draw_set_transform(Vector2.ZERO)
	pass


func draw_hat(head: Vector2, ink: Color, trim: Color) -> void:
	var brim := PackedVector2Array([head + Vector2(-7.26, -1), head + Vector2(-1.37, -6.3), head + Vector2(6.51, -1.26)])
	draw_colored_polygon(brim, ink)
	draw_polyline(brim, Color(trim, 0.77 * trim.a), 0.72, true)
	pass


func draw_parasol(hand: Vector2, head: Vector2, gust: float, ink: Color, trim: Color, opacity: float) -> void:
	var top := head + Vector2(-1.4 - 3.6 * gust, -14.3)
	var red := Color("ea502a" if night else "bc351d", opacity)
	draw_line(hand, top, ink, 1.0, true)
	draw_circle(head + Vector2(0.6, -3.1), 1.6, ink, true, -1.0, true)
	var last := top + Vector2(-15, 8.1 + 1.84 * gust)
	for i in range(1, 9):
		var u := float(i) / 4.0 - 1.0
		var tip := top + Vector2(u * 15.0, 5.96 + 2.15 * u * u - 1.84 * u * gust)
		var colour := red.lerp(ink, 0.069 + 0.086 * (i % 3))
		var ribs := PackedVector2Array([top, top.lerp(last, 0.48) - Vector2(0, 0.82), last, tip, top.lerp(tip, 0.48) - Vector2(0, 0.82)])
		draw_colored_polygon(ribs, colour)
		draw_line(top, tip, Color(trim, 0.29 * opacity), 0.63, true)
		draw_line(last, tip, Color(ink, 0.48 * opacity), 0.74, true)
		last = tip
	draw_circle(top, 1.09, ink, true, -1.0, true)
	pass


func draw_lantern(hand: Vector2, opacity: float) -> void:
	var point := hand + Vector2(2.42 + 1.55 * sin(5.32 * time), 5.11)
	draw_line(hand, point, Color(black, opacity), 0.69, true)
	draw_dot(point, 9.39, Color("ff9822", 0.22 * opacity))
	draw_dot(point, 4.92, Color("f59120", 0.53 * opacity))
	draw_dab(point, Vector2(2.31, 3.43), Color("ffcb76", opacity))
	pass
