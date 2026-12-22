extends "Detail.gd"

## The fish turn along an ellipse. Sample the same centreline at successive
## instants along the spine, so a wave from the gills reaches the forked tail
## later. Their shadow and the little surface eddies fade as the fish dive.
const WIDTH := [0.8, 3.71, 5.36, 6.19, 6.34, 6.05, 5.74, 5.05, 4.14, 3.27, 2.46, 1.93, 1.48]
const BANKS := [0.035, 0.194, 0.373, 0.581, 0.703, 0.879]
const RUST := Color("c5381b")
const GOLD := Color("d97928")


func _init() -> void:
	scenes.assign([InkPage.LOTUS, InkPage.MOON_RIVER])
	pass


func _draw() -> void:
	if page.season == InkPage.MOON_RIVER:
		var visit := smoothstep(6.0, 8.6, time) * (1.0 - smoothstep(13.7, 17.6, time))
		if visit > 0.001:
			swim(2, time + 3.6, visit * 0.68)
		return
	swim(1, time, 0.82)
	swim(0, time, 1.0)
	pass


static func course(t: float, index: int) -> Vector2:
	var a := t * 0.257 + index * 0.814 - 0.243
	var x := 0.687 + (0.189 - 0.051 * index) * cos(a) + 0.023 * sin(2.0 * a)
	var y := 0.767 + 0.085 * sin(a) + 0.017 * cos(2.0 * a + 1.32) - 0.042 * index
	if index == 2:
		return Vector2(0.254 + 0.127 * cos(a), 0.851 + 0.076 * sin(a))
	return Vector2(x, y)


func swim(index: int, t: float, opacity: float) -> void:
	var here := course(t, index)
	var next := course(t + 0.036, index)
	var facing := ((next - here) * extent).angle()
	var pulse := t * 4.41 - index + 0.27 * sin(t * 1.73)
	var surface := smoothstep(-0.92, 0.78, sin(0.72 * t - 1.44 + 2.69 * index))
	var size := unit * (1.21 - 0.199 * index) * (0.91 + 0.09 * surface)
	var alpha := (0.28 + 0.62 * surface) * opacity
	var p := here * extent
	var tilt := Vector2(size, size * (0.89 + 0.11 * sin(t * 2.11)))
	var ink := Color("242c32" if not night else "81a19e", alpha)
	var coral := RUST.lerp(GOLD, 0.27 + 0.13 * sin(0.76 * pulse))
	var back := Color(coral, alpha) if index != 1 else ink
	var pearl := Color("f4e8c2", alpha)
	if night:
		back = back.lightened(0.136)
	draw_set_transform(p + Vector2(0.0, (3.8 + 5.6 * surface) * size), facing, tilt)
	draw_dab(Vector2(-17.0, 0.0), Vector2(28, 7.51), Color(ink, 0.135 * alpha))
	draw_set_transform(p, facing, tilt)
	var path := PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in range(WIDTH.size()):
		var u := float(i) / (WIDTH.size() - 1)
		var s := sin(pulse - 4.42 * u)
		var center := Vector2(-37.0 * u, s * (0.24 + 9.0 * u * u))
		var slope := Vector2(0.12 * s * u + 0.44 * cos(pulse - 4.42 * u) * u * u, 1.0).normalized()
		var reach := slope * float(WIDTH[i])
		left.append(center - reach)
		right.append(center + reach)
		path.append(center)
	for side: float in [-1.0, 1.0]:
		var tip := path[12] + Vector2(-14.2, 7.46 * side + 5.4 * sin(pulse - 5.62))
		var bend := path[12].lerp(tip, 0.71) + Vector2(-1, 2.22 * side)
		stroke(path[11], bend, tip, 5.41, Color(back, alpha * 0.81), 0.55)
		stroke(path[12], bend, tip, 0.71, pearl)
		var flare := 4.7 + 2.1 * cos(pulse + side)
		var base := path[3] + Vector2(0, side * 3.61)
		var fin := base + Vector2(-10.6, side * flare)
		stroke(base, base + Vector2(-3.8, side * 8.68), fin, 4.52, Color(back, alpha * 0.61), 0.21)
	var reverse := right.duplicate()
	reverse.reverse()
	draw_colored_polygon(left + reverse, back)
	# Short markings bend with the back. Keep open gaps of bare paper.
	stroke(path[0], path[2], path[4], 7.8, pearl)
	stroke(right[4], path[5], left[6], 3.68, pearl)
	stroke(left[9], path[8], right[7], 2.91, Color(pearl, 0.86 * alpha))
	stroke(path[2], path[5], path[8], 2.36, Color(back, alpha * 0.89))
	stroke(path[4], left[7], path[11], 1.42, Color(ink, alpha * 0.58))
	draw_dot(path[1] + Vector2(-0.6, -2.6), 0.88, Color(ink, alpha))
	draw_dot(path[1] + Vector2(-0.6, 2.6), 0.88, Color(ink, alpha))
	draw_set_transform(Vector2.ZERO)
	# A few unbroken crests pass in front of the fish.
	var gleam := Color("afc8bd" if night else "fffefd", 0.53 * alpha)
	for i in range(BANKS.size()):
		var u := fposmod(t * 0.33 + BANKS[i], 1.0)
		var water := p + Vector2(8.5 * cos(t * 1.3 + 23.0 * i), (u - 0.5) * 36.0) * size
		mark(water, 12.61 * size, Color(gleam, gleam.a * sin(u * PI)))
	var breath := fposmod(t - 4.29 + 3.73 * index, 8.73)
	if breath < 1.96:
		var center := course(t - breath, index) * extent
		var progress := breath / 1.96
		var grey := Color("95bcc2" if night else "527271", 0.48 * opacity * (1.0 - progress))
		draw_set_transform(center, 0.0, Vector2(1.0, 0.243) * unit)
		draw_arc(Vector2.ZERO, 3 + progress * 31.0, -0.36, 4.62, 28, grey, 1.67, true)
		draw_arc(Vector2.ZERO, 2 + progress * 21.0, PI, 6.81, 22, grey, 1.42, true)
		draw_set_transform(Vector2.ZERO)
	pass
