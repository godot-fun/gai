extends "Detail.gd"

## A single file follows the crest below the watchtower. Tethers connect the
## moving muzzles to the preceding load, even as the procession recedes.
const BODY := [
	Vector2(-15.8, -15), Vector2(-15, -21.4), Vector2(-12.6, -24.5), Vector2(-11.1, -25.2),
	Vector2(-9.3, -29.8), Vector2(-7.7, -31.4), Vector2(-5.65, -31.7), Vector2(-4.1, -30.8),
	Vector2(-2, -26.3), Vector2(-0.4, -25.4), Vector2(1.56, -26.9), Vector2(3.48, -30.8),
	Vector2(5.47, -32.45), Vector2(7, -31.85), Vector2(9.64, -26.5), Vector2(12.74, -24.4),
	Vector2(13.54, -20.1), Vector2(11.8, -14.9), Vector2(7.24, -14.3), Vector2(2.8, -13.37),
	Vector2(-6.0, -13.89), Vector2(-10.2, -13.3),
]

var ink: Color
var fur: Color
var trim: Color
var rust: Color


func _init() -> void:
	scenes.assign([InkPage.DESERT])
	pass


func _draw() -> void:
	ink = Color("110f17") if night else Color("302018")
	fur = Color("cb9262") if night else Color("82452a")
	trim = Color("f2d5a6") if night else Color("f2c390")
	rust = Color("da6836") if night else Color("9b3416")
	var march := page.time_of_day()
	var lead := 0.409 + march * 0.0127
	var size := unit * 1.24 * (1.0 - 0.23 * clampf(march / InkPage.SECONDS, 0.0, 1.0))
	var interval := 50.5 * size / extent.x
	var t := time * 3.52
	hoofprints(lead - 4.92 * interval, size, march)
	var handler := trail(lead)
	draw_set_transform(handler, 0.0, Vector2.ONE * size)
	var knot := handler + guide(t * 1.47, gust_at(handler / extent)) * size
	for i in range(5):
		var x := lead - (0.92 + i) * interval
		var origin := trail(x)
		var beat := t - 1.41 * i
		var muzzle := head_at(beat)
		draw_set_transform(Vector2.ZERO)
		var start := origin + (muzzle + Vector2(0.8, 0.19)) * size
		var slack := start.lerp(knot, 0.51) + Vector2(0, 5.4 * size)
		stroke(start, slack, knot, size * 0.68, Color(ink, 0.91), 0.98)
		draw_set_transform(origin, 0.0, Vector2.ONE * size)
		draw_camel(i, beat, muzzle)
		knot = origin + Vector2(-11.0, -19.9 + 0.7 * sin(beat)) * size
	draw_set_transform(Vector2.ZERO)
	pass


## The last animal leaves the clearest prints. The following wind front
## fills the windward halves with sand before the leeward edges disappear.
func hoofprints(x: float, size: float, t: float) -> void:
	var step := 8.79 * unit / extent.x
	var start := 0.409 - 4.92 * 50.5 * unit * 1.24 / extent.x
	var last := floori((x - start) / step)
	for i in range(maxi(0, last - 29), last + 1):
		var at := start + i * step
		var age := (x - at) / 0.014
		var fade := 1.0 - smoothstep(1.36, 9.64, age + 1.37 * sin(time * 1.7 + at * 9.66))
		if fade < 0.03:
			continue
		var side := 1.74 if i % 2 else -1.74
		var p := trail(at) + Vector2(0.0, side) * size
		mark(p, 3.69 * size, Color(ink, 0.48 * fade), -side * 0.12)
		mark(p + Vector2(0, 0.94) * size, 3.31 * size, Color(trim, 0.47 * fade), -side * 0.11)
		var drift := fposmod(t * 0.47 + i * 0.6173, 1.0)
		mark(p + Vector2(-9.74 * drift, -1.96 * sin(PI * drift)) * size, size * 4.87, Color(fur, 0.23 * fade * sin(PI * drift)))
	pass


func trail(x: float) -> Vector2:
	var y := 0.912 - 0.092 * smoothstep(0.097, 0.579, x) + 0.031 * smoothstep(0.45, 0.69, x)
	var narrow := 1.0 - smoothstep(0.48, 1.33, extent.aspect())
	var near := 0.946 - 0.035 * smoothstep(0.109, 0.59, x)
	return Vector2(x, lerpf(y, near, narrow) + 0.004 * sin(18.0 * x)) * extent


static func head_at(beat: float) -> Vector2:
	return Vector2(21.9 + 0.81 * sin(beat), -29.1 + 0.94 * cos(beat * 2.0 + 0.28))


func guide(t: float, wind: float) -> Vector2:
	draw_dab(Vector2(-3.0, 0.8), Vector2(12.54, 1.2), Color(ink, 0.53))
	var bob := sin(t * 2.0) * 0.57
	for side in [-1.0, 1.0]:
		var toe := Vector2(float(side) * sin(t) * 4.5, -2.2 * maxf(0.0, float(side) * cos(t)))
		draw_line(Vector2(0, -10 + bob), toe, ink, 2.16, true)
		draw_line(toe, toe + Vector2(2.0, 0.0), ink, 1.31, true)
	var shoulder := Vector2(1.01, -16 + bob)
	stroke(shoulder, Vector2(0.06, -7), Vector2(-7.4 - wind * 3.3, -3.24), 8.39, ink)
	stroke(shoulder + Vector2(1.0, 0.0), Vector2(0, -7), Vector2(4.9, -4.2), 6.31, ink)
	stroke(shoulder, Vector2(-0.25, -11), Vector2(-4.51, -4.32), 3.2, fur)
	var hand := Vector2(5.92 + 1.66 * sin(t), -11.21 + bob)
	draw_line(shoulder, hand, ink, 2.21, true)
	draw_line(hand + Vector2(0, -6), Vector2(6, 0), ink, 0.87, true)
	draw_circle(shoulder - Vector2(-1.3, 2.7), 2.64, ink, true, -1.0, true)
	stroke(shoulder + Vector2(3, -4), shoulder + Vector2(0, -5), shoulder + Vector2(-2.6, -3), 2.6, trim)
	stroke(shoulder, Vector2(-7, -17 + wind * 1.33), Vector2(-11, -15 - wind * 2.61), 2.72, rust)
	if night:
		var lamp := hand + Vector2(1.25, 3.6)
		draw_dot(lamp, 9.12, Color("ff8034", 0.19))
		draw_dot(lamp, 2.12, Color("ffbd63"))
	return shoulder + Vector2(-3.0, 5.2)


func draw_camel(index: int, beat: float, head: Vector2) -> void:
	var bob := -0.72 * absf(sin(beat)) + 0.24
	var pelt := ink.lerp(fur, 0.26 + 0.17 * (index % 3))
	draw_dab(Vector2(-4.0, 0.6), Vector2(23.0, 1.67), Color(ink, 0.48))
	begin_strokes(16)
	for i in range(4):
		var fore := i % 2 == 0
		var phase := beat + (0.0 if i < 2 else PI) + (0.0 if fore else 0.43)
		var shoulder := Vector2(9.74 if fore else -10.26, -17.0 + bob)
		var lift := maxf(cos(phase), 0.0)
		var toe := Vector2(shoulder.x + 6.1 * sin(phase), -3.38 * lift)
		var bend := Vector2(2.11 + lift * 1.72 if fore else -3.79, -0.67)
		var knee := shoulder.lerp(toe, 0.403) + bend
		var joint := knee.lerp(toe, 0.72) + Vector2(-1.3, -0.31)
		var leg := ink if i < 2 else pelt
		stroke(shoulder, shoulder.lerp(knee, 0.65), knee + Vector2(0, 1.5), 2.52, leg, 1.0)
		stroke(knee, joint, toe + Vector2(0.25, 1.83), 1.96, leg, 1.12)
		stroke(toe - Vector2(0.83, 0.32), toe, toe + Vector2(3.47, 0.4), 1.7, ink, 1.12)
		stroke(shoulder, shoulder.lerp(knee, 0.714), joint, 3.29, leg, 1.07)
		if lift < 0.34:
			var dust := toe - Vector2(3.7, 1.03)
			draw_dab(dust, Vector2(5.62, 1.58), Color(trim, 0.43 * (1.0 - lift / 0.34)))
	finish_strokes()
	stroke(Vector2(-13, -19), Vector2(-17.4, -14), Vector2(-17.0 + sin(beat) * 4.6, -8), 1.82, ink)
	var back := PackedVector2Array(BODY)
	for j in range(back.size()):
		back[j].y += bob
	draw_colored_polygon(back, pelt)
	draw_polyline(back.slice(0, 17), ink, 1.13, true)
	stroke(Vector2(10, -20), Vector2(17.42, -16.3), head + Vector2(-1.7, -2.62), 7.13, pelt, 1.06)
	stroke(Vector2(9.1, -21), Vector2(15.32, -16.01), head, 3.8, pelt, 1.02)
	stroke(head + Vector2(-0.67, -1.31), head + Vector2(0.01, 0.41), Vector2(15, -17.9), 4.24, pelt)
	draw_dab(head, Vector2(4.32, 2.37), ink)
	stroke(head + Vector2(1.91, 0.68), head - Vector2(1.62, 1.31), head - Vector2(2.93, 3.75), 1.79, pelt)
	draw_line(head + Vector2(0.0, -1.56), head + Vector2(0.93, 1.43), trim, 0.63, true)
	draw_dot(head - Vector2(0.88, 0.56), 0.42, Color(trim, 0.82))
	var load_at := Vector2(-2.16, -25.33 + bob)
	var saddle := rust if index % 2 == 0 else fur
	stroke(load_at + Vector2(-4.6, 1.13), load_at + Vector2(0.0, 5.6), load_at + Vector2(7, 0.85), 4.61, saddle)
	stroke(load_at + Vector2(-0.9, 4.3), load_at + Vector2(3.3, 5.79), load_at + Vector2(8.71, 5.74), 6.27, saddle, 1.21)
	draw_line(load_at + Vector2(1.31, 0.0), load_at + Vector2(0.47, 9.58), Color(trim, 0.69), 1.12, true)
	if index == 1 or index == 4:
		var rider := load_at + Vector2(3.17, -7.03)
		stroke(rider, load_at + Vector2(3.2, -1.62), load_at + Vector2(9.37, 4.4), 5.79, ink, 0.92)
		draw_circle(rider - Vector2(0.0, 2.32), 2.18, ink, true, -1.0, true)
		draw_line(rider - Vector2(1.89, 2.89), rider + Vector2(2.8, -2.53), trim, 1.59, true)
		stroke(rider, rider + Vector2(3.31, 5.19), rider + Vector2(7.0, 3.39), 2.0, ink)
	pass
