extends Node2D

## Sparse accents behind the stage. The parent supplies the same clock as the pose.
const Mood := preload("res://agent/views/visuals/cat_3d/CatActor.gd").Mood
const GOLD := Color("ffcf63")
const MINT := Color("62edbc")
const CORAL := Color("ff7979")
const BLUE := Color("63cfff")
const VIOLET := Color("a593ff")
const PAPER := Color("fff6cf")
const PALETTE := [GOLD, MINT, PAPER, CORAL]
var halo := GradientTexture2D.new()
var bounds := Vector2.ZERO
var origin := Vector2.ZERO
var paw := Vector2.ZERO
var impact_age := 1.0
var key_position := Vector2.ZERO
var hit := 0.0
var unit := 1.0
var drift := 0.0
var clock := 0.0
var age := 0.0
var mood := Mood.REST
var light := Color("ffb35c", 0.0)
var edge := 0.0
var relief := 0.0
var ideas := 0.0
var insight_at := -10.0
var burst := -1.0
var paw_trail := false
var quiet_finish := false


func _ready() -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	gradient.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	gradient.set_color(1, Color(Color.WHITE, 0.42))
	gradient.set_color(2, Color(Color.WHITE, 0.0))
	halo.gradient = gradient
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1, 0.5)
	halo.width = 128
	halo.height = 128
	pass


func present(next: Mood, seconds: float, pose_age: float, delta: float, sleep: float) -> void:
	if mood == Mood.THINK and age >= 2.0 and next in [Mood.TYPE, Mood.PRESS, Mood.WAIT] and seconds - insight_at > 8.0:
		insight_at = seconds
	mood = next
	clock = seconds
	age = pose_age
	drift += delta * (1.0 - 0.83 * sleep)
	var target := Color("ffb35c", 0.075).lerp(Color(VIOLET, 0.042), sleep)
	var rim := 0.0
	match mood:
		Mood.THINK:
			target = Color(VIOLET, 0.15)
			rim = 0.055
		Mood.TYPE, Mood.WAIT, Mood.PRESS:
			target = Color(BLUE, 0.12)
			rim = 0.042
		Mood.NOD:
			target = Color(MINT, 0.16)
		Mood.STARTLED, Mood.SAD:
			target = Color(CORAL, 0.16 * exp(-age))
			rim = 0.1 * exp(-age * 2.0)
		Mood.CELEBRATE:
			target = Color(GOLD, 0.21)
			rim = 0.14 * exp(-age * 1.8)
	var blend := 1.0 - exp(-delta * 6.0)
	light = light.lerp(target, blend)
	edge = lerpf(edge, rim, blend)
	ideas = lerpf(ideas, smoothstep(0.35, 1.1, age) if mood == Mood.THINK else 0.0, blend)
	burst = (age - 0.18) / 1.68 if mood == Mood.CELEBRATE else -1.0
	queue_redraw()
	pass


func _draw() -> void:
	if unit <= 0.0:
		return
	if edge > 0.002:
		draw_rim()
	if burst >= 0.0 and burst < 1.0 and not quiet_finish:
		if burst < 0.5:
			draw_sweep(burst * 2.0)
		if paw_trail:
			draw_tracks()
		else:
			draw_burst()
	draw_set_transform(origin, 0.0, Vector2.ONE * unit)
	var radius := 269.0 + 10.0 * sin(drift * 1.7)
	var center := Vector2(344, 218)
	draw_texture_rect(halo, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2), false, light)
	draw_texture_rect(halo, Rect2(35, 185, 330, 255), false, Color(light, light.a * 0.62))
	draw_texture_rect(halo, Rect2(46, 427, 518, 45), false, Color("281727", 0.31))
	draw_dust()
	if mood == Mood.CELEBRATE and not quiet_finish and age > 0.76 and age < 1.19:
		var landing := (age - 0.76) / 0.43
		var fade := sin(PI * landing) * 0.62
		for side in [-1.0, 1.0]:
			var p := Vector2(347 + side * (117 + 79 * landing), 409 - 21 * sin(PI * landing))
			draw_star(p, 7.0 * fade, Color(GOLD, fade))
			draw_line(p + Vector2(7 * side, 10), p + Vector2(22 * side, 6), Color(PAPER, fade), 2.4, true)
	if relief > 0.02:
		var ring := 0.5 + 0.5 * relief
		draw_texture_rect(halo, Rect2(Vector2(345, 201) - Vector2.ONE * 212 * ring, Vector2.ONE * 424 * ring), false, Color(MINT, relief * 0.24))
		for i in 3:
			var breath := Vector2(211 - 13 * i, 244 - 7 * i - 14 * minf(age, 0.7))
			draw_circle(breath, 10 - 2 * i, Color(PAPER, relief * 0.72), true, -1, true)
	var flash := clock - insight_at
	if ideas > 0.01 or flash < 0.37:
		var merge := smoothstep(0.0, 0.37, flash) if flash < 0.37 else 0.0
		var previous := Vector2.ZERO
		for i in 6:
			var p := Vector2(213 + 57 * i, 34 + 18 * sin(clock * 1.4 + i * 2.4))
			p = p.lerp(Vector2(509, 65), merge)
			if i > 0:
				draw_line(previous, p, Color(VIOLET, 0.49 * ideas * smoothstep(1.7, 2.7, age)), 1.5, true)
			draw_star(p, 4.4 + sin(clock * 2.0 + i), Color(PAPER, maxf(ideas, sin(PI * merge)) * 0.8))
			previous = p
	if hit > 0.05:
		for i in 3:
			var ray := Vector2.RIGHT.rotated(-0.58 + i * 0.52)
			draw_line(paw + ray * 44, paw + ray * (45 + 14 * hit), Color(GOLD, hit), 3.0, true)
	if mood in [Mood.WAIT, Mood.TYPE] and age > 0.8:
		var t := fmod(age - 0.8, 3.6)
		for i in 3:
			var u := t - i * 0.14
			if u > 0.0 and u < 1.0:
				var p := Vector2(127, 273).lerp(Vector2(212, 228), u if mood == Mood.WAIT else 1.0 - u)
				p.y -= sin(PI * u) * 22
				draw_circle(p, 3.2 - i * 0.55, Color(PAPER, sin(PI * u) * 0.78), true, -1, true)
	draw_symbol()
	pass


## Keep the brighter motes outside the face and the text bubble.
func draw_dust() -> void:
	for i in 12:
		var layer := i % 3
		var phase := fposmod(drift * (0.067 + 0.034 * layer) + i * 0.38197, 1.0)
		var p := Vector2(305 + 267 * sin(i * 7.6 + phase * 0.52), 445 - 420 * phase)
		var alpha := sin(phase * PI) * light.a
		if layer == 0:
			draw_circle(p, 1.35, Color(PAPER, alpha * 1.75), true, -1, true)
		elif layer == 1:
			draw_star(p, 2.7 + sin(drift * 2.3 + i), Color(PAPER, alpha * 2.45))
		else:
			draw_texture_rect(halo, Rect2(p - Vector2.ONE * 8, Vector2.ONE * 16), false, Color(light, alpha * 1.24))
	pass


## Draw only narrow edge strips, leaving all text in the middle untouched.
func draw_rim() -> void:
	var corners := [Vector2.ZERO, Vector2(bounds.x, 0), bounds, Vector2(0, bounds.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var normal := (b - a).normalized().rotated(PI / 2)
		for j in 5:
			var offset := normal * (j * 3.0 + 1.5)
			draw_line(a + offset, b + offset, Color(light, edge * pow(1.0 - j * 0.2, 2)), 3.0)
		var t := fposmod(clock * 0.24 - i, 4.0)
		if t < 1.0:
			var p := a.lerp(b, t)
			var span := Vector2(260, 30) if i % 2 == 0 else Vector2(30, 260)
			draw_texture_rect(halo, Rect2(p - span * 0.5, span), false, Color(light, edge * 2.4))
	pass


func draw_star(p: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 8:
		points.append(p + Vector2.RIGHT.rotated(i * PI / 4) * (r if i % 2 == 0 else r * 0.32))
	draw_colored_polygon(points, color)
	pass


## Follow a shallow arc above the bubble, alternating left and right prints.
func draw_tracks() -> void:
	var start := origin + Vector2(305, 52) * unit
	var end := Vector2(bounds.x * 0.07, bounds.y * 0.18)
	var count := clampi(roundi(start.distance_to(end) / (59.0 * unit)), 5, 12)
	for i in count:
		var u := float(i) / (count - 1)
		var t := (burst - 0.61 * u) / 0.39
		if t <= 0.0 or t >= 1.0:
			continue
		var side := 1.0 if i % 2 == 0 else -1.0
		var p := start.lerp(end, u)
		p.y += unit * (side * 10.0 - 20.0 * sin(PI * u))
		var fade := smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.42, 1.0, t))
		var ink := Color(GOLD.lerp(PAPER, 0.35), fade * 0.64)
		var r := unit * (0.74 + 0.26 * smoothstep(0.0, 0.13, t))
		draw_set_transform(p, (end - start).angle() + PI * 0.5 + side * 0.16, Vector2.ONE * r)
		draw_circle(Vector2(0, 4), 7.0, ink, true, -1, true)
		for toe in 4:
			var angle := (toe - 1.5) * 0.67
			draw_circle(Vector2.UP.rotated(angle) * 12, 3.4, ink, true, -1, true)
	pass


func draw_burst() -> void:
	var start := origin + Vector2(354, 170) * unit
	for i in 46:
		var t := clampf((burst - 0.03 * (i % 6)) / 0.85, 0.0, 1.0)
		if t <= 0.0 or t >= 1.0:
			continue
		var end := bounds * Vector2(fmod(i * 0.618, 1.0), 0.16 + 0.8 * fmod(i * 0.413, 1.0))
		var p := start.lerp(end, 1.0 - pow(1.0 - t, 3)) - Vector2.DOWN * bounds.y * 0.17 * sin(PI * t)
		var color := Color(PALETTE[i % 4], 0.83 * sin(PI * pow(t, 0.66)))
		var r := (3 + i % 5) * minf(unit * 1.5, 1.0)
		if i % 3 == 0:
			draw_star(p, r * 1.4, color)
		else:
			draw_line(p, p + Vector2.RIGHT.rotated(i + t * 9) * r * 1.6, color, r * 0.6, true)
	pass


## A single soft diagonal highlight behind the stage, clipped to its bounds.
func draw_sweep(progress: float) -> void:
	var width := bounds.x * 0.19
	var center := lerpf(width, bounds.x - width, progress)
	var tilt := width * 0.52 * sin(PI * progress)
	var clear := Color(PAPER, 0.0)
	var peak := Color(PAPER, 0.052 * sin(PI * progress))
	for side in [-1.0, 1.0]:
		var top := Vector2(center + tilt, 0.0)
		var bottom := Vector2(center - tilt, bounds.y)
		var offset: Vector2 = Vector2.RIGHT * (width - tilt * 0.5) * side
		var points := PackedVector2Array([top, top + offset, bottom + offset, bottom])
		draw_polygon(points, PackedColorArray([peak, clear, clear, peak]))
	pass


func draw_symbol() -> void:
	var p := Vector2(509, 65 + 4 * sin(clock * 4))
	var flash := clock - insight_at
	if flash < 0.76 and mood in [Mood.TYPE, Mood.PRESS, Mood.WAIT, Mood.NOD]:
		var fade := 1.0 - smoothstep(0.46, 0.76, flash)
		var gold := Color(GOLD, fade)
		p.y -= 20.0 * flash
		var r := 13.0 * (1.0 - exp(-flash * 16.0) * cos(flash * 26.0))
		draw_texture_rect(halo, Rect2(p - Vector2.ONE * 43, Vector2.ONE * 86), false, Color(GOLD, fade * 0.4))
		draw_circle(p, r, gold, true, -1, true)
		draw_line(p, p + Vector2.DOWN * r * 1.19, gold, 12.0, true)
		draw_line(p + Vector2(-5, 20), p + Vector2(5, 20), Color(PAPER, fade), 4.0, true)
		for i in 5:
			var ray := Vector2.LEFT.rotated(i * PI / 4)
			draw_line(p + ray * 19, p + ray * 26, gold, 3, true)
	elif mood == Mood.THINK and age > 1.6:
		var c := Color(GOLD, ideas)
		draw_arc(p, 10, -PI, 1.1, 22, c, 5, true)
		draw_line(p + Vector2(5, 8), p + Vector2(0, 16), c, 5, true)
		draw_circle(p + Vector2(0, 25), 3, c)
	elif mood == Mood.STARTLED:
		if age < 0.23:
			for i in 2:
				var direction := Vector2.UP.rotated(0.38 + 0.63 * i)
				var start := Vector2(475, 83) + direction * (12 + 34 * age)
				draw_line(start, start + direction * 18, Color(CORAL, 1.0 - age / 0.23), 5, true)
		p.y += 42 * age
		var c := Color(BLUE, sin(PI * clampf(age / 0.65, 0, 1)))
		draw_colored_polygon(PackedVector2Array([p + Vector2.UP * 22, p + Vector2(-9, -3), p + Vector2(9, -3)]), c)
		draw_circle(p, 9, c, true, -1, true)
		draw_circle(p + Vector2(-3, -2), 2.5, Color(PAPER, c.a))
	elif mood == Mood.SAD:
		for i in 3:
			var start := p + Vector2(i * 10, i * 4)
			draw_line(start, start + Vector2.DOWN * (23 - i * 4), Color(VIOLET, 0.8), 4, true)
	if impact_age < 0.2:
		var progress := impact_age / 0.2
		for i in 3:
			var ray := Vector2.UP.rotated(0.45 + i * 0.5)
			var base := key_position + ray * (27 + 18 * progress)
			draw_line(base, base + ray * 14, Color(GOLD, 1.0 - progress), 3, true)
	pass
