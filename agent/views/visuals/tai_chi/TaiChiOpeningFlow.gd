class_name TaiChiOpeningFlow
extends RefCounted

## The opening stroke spreads across the lake while the four characters are written.

const Brush := preload("res://agent/views/visuals/tai_chi/TaiChiBrush.gd")
const REVEAL_SECONDS := 2.25
const TITLE := "一画开天"

var elapsed: float = 0.0
var brush := Brush.new()


func reset() -> void:
	elapsed = 0.0
	pass


func advance(delta: float) -> bool:
	var previous := elapsed
	elapsed = minf(elapsed + delta, REVEAL_SECONDS)
	return previous != elapsed


func line_progress() -> float:
	return ease(clampf(elapsed / REVEAL_SECONDS, 0.0, 1.0), -1.8)


func title_progress() -> float:
	return ease(clampf(elapsed / REVEAL_SECONDS, 0.0, 1.0), -1.8)


func draw(canvas: Control, center: Vector2, available_width: float) -> void:
	var line_y := center.y + minf(132.0, canvas.size.y * 0.17)
	draw_first_light(canvas, Vector2(center.x, line_y))
	var half_width := minf(available_width * 0.38, 620.0) * line_progress()
	if half_width > 0.5:
		TaiChiGlowDrawing.draw_current(canvas, Vector2(center.x, line_y), half_width, elapsed, smoothstep(0.0, 0.24, line_progress()))
		draw_horizon_line(canvas, Vector2(center.x - half_width, line_y), Vector2(center.x + half_width, line_y))
	draw_title(canvas, Vector2(center.x, line_y - minf(170.0, canvas.size.y * 0.22)))
	pass


## The first point of light passes between the middle characters and lands
## on the horizontal stroke. Three ripples widen from the same point.
func draw_first_light(canvas: Control, target: Vector2) -> void:
	var side := minf(canvas.size.x, canvas.size.y)
	var gold := TaiChiGlowDrawing.gold()
	var arrival := 0.78
	if elapsed < arrival + 0.21:
		var tip := minf(1.0, elapsed / arrival)
		var tail := PackedVector2Array()
		var colors := PackedColorArray()
		var alpha := smoothstep(0.0, 0.12, elapsed) * (1.0 - smoothstep(arrival, arrival + 0.21, elapsed))
		for i in 36:
			var u := float(i) / 35.0
			var t := maxf(0.0, tip - u * 0.43)
			var x := target.x + side * 0.18 * pow(1.0 - t, 3.0)
			tail.append(Vector2(x, lerpf(-0.05 * side, target.y, t * t)))
			colors.append(Color(gold, (1.0 - u) * alpha * 0.89))
		canvas.draw_polyline_colors(tail, colors, maxf(1.0, side * 0.0021), true)
		TaiChiGlowDrawing.draw_star(canvas, tail[0], maxf(1.6, side * (0.004 + tip * 0.002)), alpha)
	if elapsed < arrival:
		return
	canvas.draw_set_transform(target, 0.0, Vector2(1.0, 0.16))
	for i in 3:
		var t := clampf((elapsed - arrival - i * 0.115) / 1.11, 0.0, 1.0)
		if t <= 0.0 or t >= 1.0:
			continue
		var radius := side * 0.29 * (1.0 - pow(1.0 - t, 2.0))
		var alpha := (1.0 - t) * 0.74
		canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 116, Color(gold, alpha), 2.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


func draw_horizon_line(canvas: Control, start: Vector2, finish: Vector2) -> void:
	TaiChiGlowDrawing.draw_line(canvas, start, finish, 2.0, 0.62)
	pass


func draw_title(canvas: Control, center: Vector2, opacity: float = 1.0) -> void:
	brush.wet_strokes.clear()
	if opacity <= 0.0:
		return
	var side := minf(canvas.size.y * 0.149, canvas.size.x * 0.157)
	var ink := TaiChiGlowDrawing.rice_paper()
	for index in TITLE.length():
		var local := clampf((elapsed - 0.06 - index * 0.24) / (0.52 if index == 0 else 0.87), 0.0, 1.0)
		if local <= 0.0:
			continue
		var offset := Vector2((index - 1.5) * side * 1.28, (1.0 - local) * side * 0.08)
		var origin := center + offset - Vector2.ONE * side * 0.5
		brush.draw_glyph(canvas, Brush.STROKES[index], origin, side, local, Color(ink, opacity))
	var seal_alpha := smoothstep(1.48, 1.88, elapsed) * opacity
	TaiChiGlowDrawing.draw_seal(canvas, center + Vector2(2.67, 0.24) * side, side * 0.35, seal_alpha)
	pass


## A small flight crosses the valley while the sun rises. The leading edge
## moves first and the tips follow, with a longer glide between downstrokes.
static func draw_flock(canvas: Control, time: float) -> void:
	var w := canvas.size.x
	var h := canvas.size.y
	var alpha := smoothstep(0.82, 1.68, time) * (1.0 - smoothstep(4.0, 5.6, time)) * smoothstep(0.9, 1.35, w / h)
	if alpha <= 0.0:
		return
	var ink := TaiChiGlowDrawing.rice_paper()
	for index in 5:
		var t := time - float(index) * 0.15
		var beat := t * 5.5 + index * 0.43
		var span := minf(h * 0.017, 19.0) * (1.0 - index * 0.095)
		var center := Vector2(w * (0.244 + t * 0.067), h * (0.217 - 0.019 * t + index * 0.013))
		center += Vector2(-index * span * 1.6, span * (sin(beat) * 0.19 + sin(index * 4.8)))
		for side: float in [-1.0, 1.0]:
			var elbow := Vector2(side * 0.46, -0.23 - 0.2 * sin(beat))
			var tip := Vector2(side, -0.16 - 0.44 * sin(beat - 0.7))
			var points := PackedVector2Array()
			for sample in 9:
				var u := float(sample) / 8.0
				points.append(center + span * Vector2.ZERO.bezier_interpolate(elbow, elbow, tip, u))
			canvas.draw_polyline(points, Color(ink, alpha * (0.79 - index * 0.08)), maxf(1.0, span * 0.115), true)
	pass
