extends "Brush.gd"

## The same trajectory owns a falling leaf and its mark on the river. Positions
## use page coordinates so a resize can never separate a petal from its ripple.
const InkPage := preload("InkPage.gd")
const PETALS := [
	Vector2(0.302, 0.122), Vector2(0.558, 0.338), Vector2(0.711, 0.168), Vector2(0.832, 0.173),
	Vector2(0.371, 0.537), Vector2(0.619, 0.493), Vector2(0.273, 0.28), Vector2(0.404, 0.625),
]
const LEAVES := [
	Vector2(0.785, 0.43), Vector2(0.339, 0.111), Vector2(0.635, 0.319), Vector2(0.211, 0.19),
	Vector2(0.345, 0.231), Vector2(0.607, 0.171), Vector2(0.748, 0.267), Vector2(0.081, 0.041),
]
const PEACH := [
	Vector2(0.14, 0.18), Vector2(0.42, 0.37), Vector2(0.63, 0.61), Vector2(0.17, 0.763),
	Vector2(0.203, 0.902), Vector2(0.788, 0.519), Vector2(0.235, 0.573), Vector2(0.053, 0.287),
]
const PLUM := [
	Vector2(0.252, 0.27), Vector2(0.46, 0.19), Vector2(0.32, 0.29), Vector2(0.618, 0.241),
	Vector2(0.67, 0.6), Vector2(0.116, 0.43), Vector2(0.782, 0.566), Vector2(0.515, 0.748),
]
const MAPLE := [
	Vector2(0, 3), Vector2(-4, 2), Vector2(-3, 0.6), Vector2(-7, -2), Vector2(-2, -1.5),
	Vector2(-3, -5), Vector2(-1, -3.2), Vector2(0, -8), Vector2(1.5, -2.7), Vector2(4, -5),
	Vector2(2.9, -1.7), Vector2(6.8, -2.6), Vector2(3, 0.6), Vector2(4.2, 1.9),
]
const BLOSSOM := [
	Vector2(0, 2.5), Vector2(-2.8, -0.5), Vector2(-3.0, -2.8), Vector2(-1.2, -4.2),
	Vector2(0, -3.5), Vector2(1.1, -4.3), Vector2(2.85, -3.4), Vector2(2.6, -0.7),
]

static var splash: ImageTexture

var current_page: InkPage
var last_page: InkPage
var passage := 1.0
var clock := 0.0
var extent := Vector2.ONE
var unit := 1.0
var night := false
var outgoing := false
var time := 0.0


func advance(page: InkPage, previous: InkPage, progress: float, opacity: float) -> void:
	current_page = page
	last_page = previous
	passage = progress
	self_modulate.a = opacity
	visible = opacity > 0.003 and page.size.x >= 200 and page.size.y >= 150
	if visible:
		queue_redraw()
	pass


func _draw() -> void:
	extent = current_page.size
	unit = clampf(minf(extent.x / 1140.0, extent.y / 810.0), 0.5, 3.0)
	night = ThemeColor.is_dark_theme()
	if is_instance_valid(last_page):
		outgoing = true
		draw_season(last_page)
	outgoing = false
	draw_season(current_page)
	if is_instance_valid(last_page):
		draw_passage()
	pass


func draw_season(page: InkPage) -> void:
	time = page.age
	clock = page.clock
	match page.season:
		InkPage.SPRING:
			draw_rain(page)
			draw_leaves(page, true)
			draw_swallows(page)
		InkPage.SUMMER:
			if night:
				draw_fireflies(page)
			else:
				draw_dragonfly()
		InkPage.AUTUMN:
			draw_leaves(page, false)
			maple_voyage(page)
		InkPage.WINTER, InkPage.HOME:
			draw_snow(page)
		InkPage.BAMBOO, InkPage.STUDY:
			draw_rain(page)
		InkPage.LOTUS:
			if night:
				draw_fireflies(page)
			draw_dragonfly()
		InkPage.PLUM:
			draw_snow(page)
			draw_leaves(page, true)
		InkPage.MOON_RIVER:
			draw_leaves(page, true)
		InkPage.TEMPLE:
			if night:
				draw_fireflies(page)
		InkPage.SHU:
			if page.weather.z > 0.1:
				draw_rain(page)
	draw_set_transform(Vector2.ZERO)
	pass


## Keep weather with its bank through the passing mist.
func strength(x: float, y: float = 0.5) -> float:
	if passage >= 1.0:
		return 1.0
	var distance := 1.0 - x
	if is_instance_valid(current_page):
		distance = current_page.distance_across(Vector2(x, y), extent.aspect())
	var progress := current_page.passage_front(passage) if is_instance_valid(current_page) else passage
	var reveal := smoothstep(-0.12, 0.12, 1.86 * progress - 0.43 - distance)
	return 1.0 - reveal if outgoing else reveal


func draw_rain(page: InkPage) -> void:
	if splash == null:
		splash = splash_tip()
	var colour := Color("ccdde0") if night else Color("4c7079")
	var breeze := 0.081 + 0.132 * page.breeze
	var density := 0.91 * page.weather.z
	if page.season == InkPage.BAMBOO:
		density += 0.32 * (1.0 - page.clearing)
	elif page.season == InkPage.SHU:
		density = 0.65 * smoothstep(0.12, 1.0, page.weather.z)
	var count := clampi(roundi(90 * extent.aspect()), 76, 224)
	var window := page.season == InkPage.STUDY
	var center := Vector2(page.window_uv.x, page.window_uv.y) * extent
	var opening := page.window_uv.z * extent.y
	if window:
		count *= 2
		density *= 1.52
	var angle := atan(breeze)
	var direction := Vector2(-breeze, 1.0)
	var strikes := PackedVector4Array()
	draw_set_transform(Vector2.ZERO, angle)
	for i in range(count):
		var depth := fposmod(i * 0.41421, 1.0)
		var run := 1.63 - 0.78 * depth
		var cycle := floorf(time / run + i * 0.239)
		var u := fposmod(time / run + i * 0.239, 1.0)
		var x := fposmod(i * 0.61803 + cycle * 0.371, 1.0)
		var landing := Vector2(x, 0.768 + 0.216 * depth) * extent
		var alpha := strength(x, landing.y / extent.y) * (0.091 + 0.155 * depth) * density
		if alpha < 0.006:
			continue
		if u < 0.78:
			var drop := landing - direction * (1.0 - u / 0.78) * extent.y
			var brush := Vector2(maxf(1.2, unit * (0.75 + 0.6 * depth)), (9.6 + 15.1 * depth) * unit)
			if window:
				var rim := (drop - direction * brush.y * 0.5).distance_to(center) / opening
				alpha *= 1.0 - smoothstep(0.76, 0.936, rim)
				if alpha < 0.006:
					continue
			var origin := drop.rotated(-angle) - brush * Vector2(0.5, 1.0)
			draw_texture_rect(dot, Rect2(origin, brush), false, Color(colour, alpha))
		elif page.season == InkPage.SPRING and (x > 0.23 or landing.y > 0.91 * extent.y):
			var age := (u - 0.78) / 0.22
			strikes.append(Vector4(landing.x, landing.y, 1.0 + age * (4.5 + 6.8 * depth), alpha * (1.0 - age) * 1.75))
	draw_set_transform(Vector2.ZERO)
	for hit in strikes:
		var radii := Vector2(hit.z * 1.27, maxf(hit.z * 0.24, 1.19)) * unit
		draw_texture_rect(splash, Rect2(Vector2(hit.x, hit.y) - radii, radii * 2.0), false, Color(colour, hit.w))
	pass


## A small splash is only a few pixels tall. Cache its broken outline once
## and batch every raindrop landing on the river in the same draw call.
static func splash_tip() -> ImageTexture:
	const PIXELS := 48
	var image := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	for y in range(PIXELS):
		for x in range(PIXELS):
			var p := (Vector2(x, y) - Vector2(23.5, 23.5)) / 24.0
			var rim := 1.0 - smoothstep(0.031, 0.211, absf(p.length() - 0.77))
			var angle := fposmod(p.angle() + 0.55, TAU)
			var gap := minf(absf(angle - 2.64), absf(angle - 5.85))
			image.set_pixel(x, y, Color(Color.WHITE, rim * smoothstep(0.15, 0.42, gap)))
	return ImageTexture.create_from_image(image)


## Two swallows skim the river in tandem. A few fast beats alternate
## with a banked glide. The forked tail opens as they turn.
func draw_swallows(page: InkPage) -> void:
	var tint := Color("d5e1df") if night else Color("192122")
	for i in range(2):
		var t := time - 0.91 * i
		var u := clampf((page.time_of_day() - 19.61 - 0.653 * i) / 8.69, 0.0, 1.0)
		var start := page.shore_point(Vector2(0.372, 0.721))
		var uv := start.bezier_interpolate(start + Vector2(-0.016, 0.047), Vector2(0.42, 0.253 - 0.116 * i), Vector2(-0.076, 0.371 - 0.049 * i), u)
		var x := uv.x
		var y := uv.y + 0.061 * sin(t * 1.41 - i) * sin(PI * u)
		var alpha := strength(x, y) * smoothstep(0.0, 0.105, u) * (1.0 - smoothstep(0.81, 1.0, u))
		if alpha < 0.01:
			continue
		var flutter := smoothstep(-0.37, 0.52, cos(3.24 * t + i))
		var beat := lerpf(0.55, sin(21.4 * t + i * 4.3), flutter)
		var bank := -0.32 * cos(t * 0.99 - 1.3) - 0.22 * cos(t * 0.57)
		var span := unit * (0.97 - 0.22 * i + 0.14 * sin(t * 0.57))
		draw_set_transform(Vector2(x, y) * extent, bank, Vector2.ONE * span)
		var ink := Color(tint, alpha * (0.95 - 0.23 * i))
		var body := PackedVector2Array([Vector2(-5.3, -1.5), Vector2(0.6, -2.43), Vector2(6.7, 0.55), Vector2(-1.7, 1.68), Vector2(-5.3, 0.88)])
		draw_colored_polygon(body, ink)
		for side: float in [-1.0, 1.0]:
			var tip := Vector2(7.8 + 3.6 * side - 2.1 * beat, -9.9 * beat + side * 10.9 - 2.5)
			var elbow := Vector2(-1.6 + side * 2.7, -9.1 * beat + side * 10.7 - 3.8)
			var wing := Color(ink, ink.a * (0.84 - 0.16 * side))
			var root := Vector2(-1.1, -0.48)
			stroke(root, elbow, tip, 3.73, wing, 0.94)
			var tail := Vector2(15.5 + 1.6 * side, 0.48 + (3.4 + 1.3 * bank) * side)
			draw_colored_polygon(PackedVector2Array([Vector2(0.8, -1.44), Vector2(2, 1.22), tail]), ink)
			draw_line(Vector2(3, 0.3), tail, ink, 0.52, true)
		draw_circle(Vector2(-4.0, -0.77), 1.94, ink, true, -1.0, true)
		draw_line(Vector2(-4.5, 0), Vector2(-7.9, -0.72), ink, 0.92, true)
		draw_line(Vector2(-4.4, 0.85), Vector2(-2.4, 1.3), Color("a23d2c", alpha * 0.89), 1.02, true)
	draw_set_transform(Vector2.ZERO)
	pass


func draw_snow(page: InkPage) -> void:
	var count := clampi(roundi(121 * extent.aspect()), 104, 310)
	match page.almanac.term:
		InkPage.Almanac.LIGHT_SNOW:
			count = roundi(count * 0.63)
		InkPage.Almanac.HEAVY_SNOW:
			count = roundi(count * 1.86)
		InkPage.Almanac.WINTER_BEGINS:
			count = roundi(count * 0.39)
	for i in range(count):
		var depth := fposmod((i + 1) * 0.41421356, 1.0)
		var turn := i * 2.27 + time * (0.83 + 0.44 * depth)
		var y := fposmod(i * 0.73205 + time * (0.041 + 0.092 * depth), 1.08) - 0.04
		var air := InkPage.Breeze.at(clock, Vector2(fposmod(i * 0.61803399, 1.0), y))
		var swing := (0.014 + 0.018 * depth) * sin(turn) - 0.037 * air
		var rush := 1.94 if page.almanac.term == InkPage.Almanac.HEAVY_SNOW else 1.0
		var drift := (swing - time * (0.014 + 0.02 * depth) * rush) * extent.y / extent.x
		var x := fposmod(i * 0.61803399 + drift, 1.08) - 0.04
		var alpha := strength(x, y) * (0.33 + 0.39 * depth) * (0.88 + 0.12 * sin(1.4 * turn))
		alpha *= 1.0 - page.quiet
		alpha *= (0.61 + 0.47 * page.weather.z) * (0.71 if page.season == InkPage.PLUM else 1.0)
		if alpha < 0.01:
			continue
		var p := Vector2(x, y) * extent
		var radius := (0.52 + depth * depth * 1.60) * unit
		if not night:
			draw_dot(p + Vector2(0.22, 0.55) * radius, radius * 1.19, Color(0.32, 0.43, 0.49, alpha * 0.42))
		draw_dot(p, radius, Color(0.945, 0.972, 1.0, alpha))
	pass


## Acceleration eases into a terminal speed. A crosswind flutters the blade
## until it touches the water, then the river takes over from the wind.
static func landing_time(index: int, blossom: bool) -> float:
	return (2.82 if blossom else 4.81) + 1.24 * fposmod(index * 0.4142, 1.0)


static func leaf_path(start: Vector2, finish: Vector2, index: int, progress: float, aspect: float, gust: float = 0.0) -> Vector2:
	var t := clampf(progress, 0.0, 1.0)
	var eased := t * t * (1.72 - 0.72 * t)
	var flutter := sin(PI * t) * (sin(t * 11.8 + index * 2.31) * 0.043 - 0.071 * gust)
	var point := start.lerp(finish, eased) + Vector2(flutter / aspect, flutter * 0.24)
	if progress > 1.0:
		var drift := progress - 1.0
		point += Vector2(drift * 0.044 / aspect, 0.0025 * sin(drift * 7.3))
	return point


func draw_leaves(page: InkPage, blossom: bool) -> void:
	var shape := PackedVector2Array(BLOSSOM if blossom else MAPLE)
	var sources: Array = PETALS if blossom else LEAVES
	if page.season == InkPage.MOON_RIVER:
		sources = PEACH
	elif page.season == InkPage.PLUM:
		sources = PLUM
	for i in range(sources.size()):
		var root: Vector2 = sources[i]
		var start := page.twig(root)
		var duration := landing_time(i, blossom)
		var period := duration + 3.6
		var age := fposmod(time + i * 0.618034 * period, period)
		var u := fposmod(i * 0.75491, 1.0)
		var right := blossom and page.season != InkPage.PLUM
		var target_x := start.x + (0.078 + 0.225 * u) * (1.0 if right else -1.0)
		var landing := Vector2(clampf(target_x, 0.218, 0.803), 0.843 + 0.11 * fposmod(i * 0.56984, 1.0))
		var gust := page.gust(start.lerp(landing, minf(1.0, age / duration)))
		var p := leaf_path(start, landing, i, age / duration, extent.aspect(), gust)
		var alpha := strength(p.x, p.y) * smoothstep(0.0, 0.43, age) * (1.0 - smoothstep(duration + 1.4, period, age))
		if alpha < 0.01:
			continue
		var colour := Color("db6654").lerp(Color("f2bbaf"), u) if blossom else Color("9d2818").lerp(Color("e77625"), u)
		if page.season == InkPage.PLUM:
			colour = Color("bc1511").lerp(Color("fa4940"), u)
		var turn := i * 5.7 + 0.53 * gust + minf(age, duration) * (2.13 + 0.84 * u)
		var soak := smoothstep(duration - 0.12, duration + 0.32, age)
		var angle := lerpf(0.42 + 1.32 * sin(turn), 0.028 * sin(age * 2.3), soak)
		var aspect := lerpf(0.29 + 0.70 * absf(sin(turn * 1.65)), 1.0, soak)
		var tilt := Vector2(aspect, lerpf(1.0, 0.255, soak)) * unit * (0.67 + 0.42 * u)
		draw_set_transform(p * extent, angle, tilt)
		draw_colored_polygon(shape, Color(colour, alpha * (0.87 - 0.32 * soak)))
		if not blossom:
			draw_line(Vector2(0, -4.7), Vector2(0.5, 6.2), Color("501c0e", 0.79 * alpha), 0.68, true)
		draw_set_transform(Vector2.ZERO)
		if age > duration and age < duration + 1.6:
			var wave := (age - duration) / 1.6
			var tint := Color("abc7cf") if night else Color("5b6965")
			draw_ring(landing * extent, 2.0 + wave * 22.0, Color(tint, 0.52 * alpha * (1.0 - wave)))
	pass


## Follow one leaf all the way from the near branch to the eddy astern.
## Only the direction of the current changes at contact. Position and
## tangent remain continuous while the leaf turns onto its wet face.
func maple_voyage(page: InkPage) -> void:
	const LAND := 14.73
	var t := page.time_of_day()
	if t < 3.2 or t >= 32.4:
		return
	var start := page.twig(Vector2(0.643, 0.304))
	var u := clampf((t - 3.2) / (LAND - 3.2), 0.0, 1.0)
	var hit := InkPage.ferry_course(LAND / InkPage.SECONDS)
	var scale_to_world := Vector2(unit, unit) / extent
	var water := hit + Vector2(112.1, 13.2) * scale_to_world
	var pos := start.bezier_interpolate(start + Vector2(-0.166, 0.113), water + Vector2(0.091, -0.313), water, u)
	var gust := page.gust(pos)
	var sway := sin(u * 19.21) + 0.304 * sin(u * 31.83) - gust * 0.44
	pos += Vector2(0.119 * sway, 0.078 * sin(u * 15.6 + 1.41)) * sin(PI * u) / Vector2(maxf(1.0, extent.aspect()), 1.0)
	var age := maxf(0.0, t - LAND)
	var keel := InkPage.ferry_course(t / InkPage.SECONDS)
	var suck := smoothstep(1.13, 5.14, age) * (1.0 - smoothstep(7.4, 10.51, age))
	if age > 0.0:
		pos = water + Vector2(-0.0137 * age, 0.0077 * age)
		var orbit := Vector2(21.0 * cos(age * 1.47), 6.49 * sin(age * 1.47))
		pos = pos.lerp(keel + (Vector2(89, 14.9) + orbit) * scale_to_world, suck)
	var alpha := strength(pos.x, pos.y) * smoothstep(3.2, 3.94, t) * (1.0 - smoothstep(28.46, 32.4, t))
	var settle := smoothstep(LAND - 0.14, LAND + 0.52, t)
	var roll := t * 2.54 + 0.47 * sin(1.74 * t) + 0.531 * gust
	var face := 0.236 + 0.764 * absf(cos(roll))
	var size := unit * lerpf(1.39 + 1.17 * sin(PI * u), 1.73, settle)
	var angle := lerpf(1.26 * sin(roll * 0.72), 0.082 * cos(age * 1.8) + 0.16 * suck * sin(age), settle)
	var scale_by := Vector2(lerpf(face, 1.0, settle), lerpf(1.0, 0.292, settle))
	var red := Color("bb2311").lerp(Color("ed8136"), 0.27 + 0.27 * cos(roll))
	red = red.lerp(Color("b53614"), settle * 0.76)
	draw_set_transform(pos * extent, angle, scale_by * size)
	draw_colored_polygon(PackedVector2Array(MAPLE), Color(red, alpha))
	stroke(Vector2(0.39, 6.21), Vector2.ZERO, Vector2(0, -7.1), 1.13, Color("652414", alpha))
	for side: float in [-1.0, 1.0]:
		stroke(Vector2(0, 0.17), Vector2(3.83 * side, -1.9), Vector2(5.72 * side, -1.69), 0.679, Color("ffc064", alpha))
		stroke(Vector2.ZERO, Vector2(2.64 * side, -1.72), Vector2(3.15 * side, -4.18), 0.68, Color("ffe2a3", alpha * 0.71))
	draw_set_transform(Vector2.ZERO)
	if age > 0.0 and age < 2.37:
		var wave := age / 2.37
		draw_ring(water * extent, 2.2 + 51.6 * wave, Color("914b22", alpha * 0.69 * (1.0 - wave)))
		draw_ring(water * extent, 1.3 + 36.1 * wave, Color("eeb047", alpha * 0.72 * (1.0 - wave)))
	pass


func draw_ring(point: Vector2, radius: float, colour: Color) -> void:
	draw_set_transform(point, 0.0, Vector2(1.0, 0.184) * unit)
	draw_arc(Vector2.ZERO, radius, -0.55, 1.79, 11, colour, 1.89, true)
	draw_arc(Vector2.ZERO, radius, 2.3, 4.91, 12, colour, 1.88, true)
	draw_set_transform(Vector2.ZERO)
	pass


func draw_fireflies(page: InkPage) -> void:
	var count := 13
	if page.almanac.term in [InkPage.Almanac.MINOR_HEAT, InkPage.Almanac.MAJOR_HEAT]:
		count = 27 if page.almanac.term == InkPage.Almanac.MINOR_HEAT else 43
	for i in range(count):
		var phase := time * (1.08 + 0.21 * cos(i * 1.27)) + i * 4.3
		var x := 0.037 + (0.293 if i < 13 else 0.66) * fposmod(i * 0.6253, 1.0) + 0.018 * sin(0.57 * phase)
		var y := 0.63 + 0.225 * fposmod(i * 0.392, 1.0) + 0.026 * sin(phase * 0.81)
		var glow := strength(x, y) * smoothstep(-0.11, 0.98, sin(phase + 0.26 * cos(phase)))
		if glow > 0.01:
			var point := Vector2(x, y) * extent
			for j in range(1, 4):
				draw_dot(point, unit * (2.5 * j), Color("e1da7a", 0.071 * glow))
			draw_dot(point, unit * 1.21, Color("fff997", 0.92 * glow))
	pass


func draw_dragonfly() -> void:
	const PERIOD := 4.19
	var beat := sin(time * 39.0)
	var cycle := floorf(time / PERIOD)
	var age := time - cycle * PERIOD
	var dive := 0.5 + 0.5 * cos(TAU * age / PERIOD)
	var x := dragonfly_x(time)
	var y := 0.772 + 0.072 * dive + (1.0 - dive) * 0.015 * cos(time * 3.26)
	var alpha := strength(x, y)
	var point := Vector2(x, y) * extent
	draw_set_transform(point, -0.22 + cos(time) * 0.14, Vector2.ONE * unit)
	draw_line(Vector2(-6.7, 0), Vector2(4.5, 0), Color("932814", 0.79 * alpha), 0.92, true)
	draw_circle(Vector2(4.74, 0), 1.05, Color("261b12", alpha), true, -1.0, true)
	for i in [-1, 1]:
		var edge := float(i) * (4.5 + 3.1 * beat)
		draw_line(Vector2(2.5, 0), Vector2(-1.4, edge), Color("26362d", 0.48 * alpha), 0.84, true)
		draw_line(Vector2(2, 0), Vector2(-5.6, edge * 0.79), Color("26362d", 0.41 * alpha), 0.77, true)
	draw_set_transform(Vector2.ZERO)
	for i in range(3):
		var u := (age - i * 0.241) / 1.42
		if u < 0.0 or u > 1.0:
			continue
		var contact := Vector2(dragonfly_x(cycle * PERIOD), 0.849) * extent
		var rim := Color("bde4dc" if night else "25312c", (0.54 - 0.115 * i) * alpha * (1.0 - u))
		draw_ring(contact, 1.3 + 26.8 * u, rim)
	pass


func dragonfly_x(t: float) -> float:
	var center := 0.572 if current_page.season == InkPage.LOTUS else 0.351
	return center + 0.054 * sin(t * 1.07) + 0.045 * sin(t * 0.358)


## Once, between summer and autumn, a close maple leaf beats the mist to
## the water. On leaving a snowy landscape the first petals ride the updraft.
func draw_passage() -> void:
	if current_page.transition == InkPage.Passage.PETAL:
		var root := last_page.twig(Vector2(0.711, 0.168))
		var end := Vector2(current_page.seam.z, current_page.seam.w)
		var u := smoothstep(0.0, 0.314, passage)
		var p := root.bezier_interpolate(root + Vector2(0.106, 0.071), end - Vector2(0.137, 0.206), end, u)
		var alpha := smoothstep(0.0, 0.089, passage) * (1.0 - smoothstep(0.47, 0.786, passage))
		var soak := smoothstep(0.28, 0.394, passage)
		draw_set_transform(p * extent, sin(u * 9.7) * (1.0 - soak), Vector2(1.0, 1.0 - 0.67 * soak) * 2.73 * unit)
		draw_colored_polygon(PackedVector2Array(BLOSSOM), Color("dc6254", alpha))
		draw_set_transform(Vector2.ZERO)
		if passage >= 0.312:
			for i in range(3):
				var age := clampf((passage - 0.312 - i * 0.073) * 2.6, 0.0, 1.0)
				draw_ring(end * extent, 5.0 + age * 110.0, Color("d99b84", 0.59 * (1.0 - age)))
	elif current_page.season == InkPage.AUTUMN:
		var flight := minf(1.0, passage / 0.77)
		var bend := sin(PI * flight) * 0.074 * cos(10.8 * flight)
		var x := 0.964 - 0.52 * flight + bend
		var y := lerpf(-0.03, 0.821, pow(flight, 1.26))
		var soak := smoothstep(0.735, 0.78, passage)
		var angle := lerpf(1.71 * sin(flight * 13.31), 0.083, soak)
		var width := 0.47 + 0.58 * absf(sin(14.5 * flight + 0.46))
		var tilt := Vector2(width, 1.0 - 0.74 * soak)
		var alpha := smoothstep(0.0, 0.16, passage) * (1.0 - smoothstep(0.83, 1.0, passage))
		draw_set_transform(Vector2(x, y) * extent, angle, tilt * unit * (1.15 + 1.07 * sin(flight * PI)))
		draw_colored_polygon(PackedVector2Array(MAPLE), Color("bc3819", alpha))
		stroke(Vector2(0.16, 6.05), Vector2(0, 0), Vector2(0, -6.63), 0.83, Color("601a11", alpha))
		for side: float in [-1.0, 1.0]:
			stroke(Vector2.ZERO, Vector2(side * 2.08, -1.79), Vector2(side * 5.46, -2.26), 0.58, Color("ffb048", alpha))
		draw_set_transform(Vector2.ZERO)
		if passage > 0.77:
			var wake := (passage - 0.77) / 0.23
			draw_ring(Vector2(x, y) * extent, 1.8 + 33.0 * wake, Color("a86430", 0.59 * (1.0 - wake)))
	elif current_page.transition == InkPage.Passage.FROST or current_page.transition == InkPage.Passage.BRANCH:
		for i in range(11):
			var age := clampf(passage * 1.61 - 0.53 * fposmod(i * 0.353, 1.0), 0.0, 1.0)
			var alpha := sin(PI * age)
			if alpha < 0.01:
				continue
			var x := fposmod(i * 0.7548, 1.0) - 0.18 * age + 0.09 * sin(i + 4.13 * age)
			var y := 0.99 - 0.66 * age - 0.28 * fposmod(i * 0.616, 1.0)
			var turn := i * 3.45 + 5.7 * age
			draw_set_transform(Vector2(x, y) * extent, turn, unit * Vector2(0.3 + absf(sin(turn)), 1.0))
			draw_colored_polygon(PackedVector2Array(BLOSSOM), Color("e8877e", 0.81 * alpha))
		draw_set_transform(Vector2.ZERO)
	pass
