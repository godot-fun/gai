extends RefCounted

## The foreground stays in canvas space so fine ink edges and silhouettes
## remain crisp over the moving lake. Positions are functions of scroll time.
const StarTrails := preload("res://agent/views/visuals/tai_chi/TaiChiStarTrails.gd")
const LANTERN := Color("ffad45")
const ROUGE := Color("e95632")
const GLOW := Color("fff2b2")


static func draw(canvas: Control, t: float, water: float, spread: float, sky: float, closing: float,
		carousel: TaiChiCarouselFlow, sky_time: float) -> void:
	var size := canvas.size
	var side := minf(size.x, size.y)
	var wide := smoothstep(0.86, 1.46, size.x / size.y)
	var arrival := smoothstep(0.84, 1.48, t)
	var scenery := arrival * (1.0 - carousel.scenery_opacity()) * (1.0 - maxf(sky, carousel.lotus_release()) * (1.0 - closing))
	if scenery > 0.01:
		draw_petals(canvas, t, side, water, scenery * (1.0 - spread * 0.45))
		var skiff := (1.0 - smoothstep(9.1, 11.45, t)) + closing
		if skiff * wide > 0.01:
			var x := 0.131 + t * 0.0105 if closing <= 0.0 else 0.81 + (t - 96.0) * 0.012
			draw_skiff(canvas, size * Vector2(x, water + 0.090), side / 1050.0, t, skiff * scenery * wide)
	if carousel.scenery_opacity() > 0.0:
		draw_weather(canvas, carousel, side, wide)
	draw_fireflies(canvas, sky_time, side)
	pass


static func draw_petals(canvas: Control, t: float, side: float, water: float, opacity: float) -> void:
	var size := canvas.size
	var hue := Color("ffad89") if ThemeColor.is_dark_theme() else Color("cf3d51")
	var span := minf(size.x * 0.27, size.y * 0.49)
	for i in 15:
		var seed := i * 7.114
		var age := fposmod(t * (0.101 + 0.027 * sin(seed)) + i * 0.618, 1.0)
		var sway := sin(5.0 * age + seed) * 0.095 + cos(11.0 * age + seed) * 0.078
		var x := size.x - span * (0.21 + 0.19 * sin(seed * 3.0) + 0.68 * age + sway)
		var y := size.y * lerpf(0.077, water + 0.12, smoothstep(-0.14, 1.06, age))
		var angle := seed + t * 1.69
		var alpha := opacity * smoothstep(0.0, 0.17, age) * (1.0 - smoothstep(0.71, 0.95, age))
		alpha *= smoothstep(0.15, 0.31, absf(x / size.x - 0.5))
		var radius := side * (0.0034 + 0.0021 * cos(seed))
		var axis := Vector2.from_angle(angle) * radius
		var normal := axis.orthogonal() * (0.36 + 0.29 * sin(angle * 1.6))
		var pos := Vector2(x, y)
		canvas.draw_colored_polygon(PackedVector2Array([pos - axis, pos + normal, pos + axis * 0.81 + normal * 0.56,
			pos + axis, pos + axis * 0.3 - normal]), Color(hue, alpha * 0.8))
	pass


## The pole, hat, gunwale and lamp share the hull's heave. Reflected streaks
## remain level on the water instead of rotating with the boat.
static func draw_skiff(canvas: Control, origin: Vector2, scale: float, t: float, alpha: float) -> void:
	var heave := 1.35 * sin(t * 1.73)
	var roll := 0.012 * sin(t * 1.32)
	var dark := ThemeColor.is_dark_theme()
	var ink := Color(Color("091c23") if dark else Color("183a3b"), alpha * 0.94)
	var rim := Color(TaiChiGlowDrawing.gold(), alpha * 0.84)
	var cloth := Color(Color("376069") if dark else Color("5a7775"), alpha * 0.86)
	var lamp := Vector2(56, -30 + sin(1.86 * t))
	canvas.draw_set_transform(origin, 0.0, Vector2.ONE * scale)
	for i in 31:
		var u := float(i) / 31.0
		var x := lamp.x + (5.0 + 19.0 * u) * sin(7.36 * i + t * 1.14)
		var y := 2.0 + u * 53.0
		var line := 3.0 + 12.0 * absf(sin(t * 1.67 - i * 5.4))
		canvas.draw_line(Vector2(x - line, y), Vector2(x + line, y), Color(LANTERN, alpha * 0.55 * (1.0 - u)), 1.23, true)
	for i in 12:
		var u := float(i) / 12.0
		var start := Vector2(-85.0 - u * 115.0 + 16.0 * sin(t * 1.92 + i * 3.3), 1.0 + 10.0 * u + sin(i * 13.1))
		canvas.draw_line(start, start + Vector2.RIGHT * (180.0 - u * 88.0), Color(rim, alpha * (1.0 - u) * 0.28), 1.1, true)
	canvas.draw_set_transform(origin + Vector2.DOWN * heave * scale, roll, Vector2.ONE * scale)
	var keel := PackedVector2Array([Vector2(-96, -19), Vector2(-77, -15), Vector2(-25, -12), Vector2(53, -12), Vector2(99, -21),
		Vector2(82, -7), Vector2(67, -2), Vector2(10, 0), Vector2(-64, -1), Vector2(-79, -7)])
	canvas.draw_colored_polygon(keel, ink)
	canvas.draw_polyline(keel.slice(0, 5), rim, 1.9, true)
	canvas.draw_line(Vector2(-68, -7), Vector2(77, -8), cloth, 1.6, true)
	canvas.draw_line(Vector2(-76, -1), Vector2(68, 0), Color(rim, alpha * 0.52), 1.0, true)
	# A shallow arch repeated along the boat forms the ribs of the reed canopy.
	var shade := PackedVector2Array()
	for i in 9:
		shade.append(Vector2(-25, -12).bezier_interpolate(Vector2(-25, -29), Vector2(-21, -39), Vector2(-16, -39), i / 8.0))
	for i in 13:
		shade.append(Vector2(27, -39).bezier_interpolate(Vector2(34, -39), Vector2(38, -28), Vector2(38, -12), i / 12.0))
	canvas.draw_colored_polygon(shade, ink)
	canvas.draw_polyline(shade, rim, 1.35, true)
	for rib in 7:
		var foot := Vector2(-24 + 7 * rib, -13)
		var arch := PackedVector2Array()
		for j in 9:
			arch.append(foot.bezier_interpolate(foot + Vector2(0, -15), foot + Vector2(4, -25), foot + Vector2(8, -25), j / 8.0))
		canvas.draw_polyline(arch, cloth, 1.72, true)
	var door := PackedVector2Array()
	for i in 19:
		door.append(Vector2(19, -13).bezier_interpolate(Vector2(20, -44), Vector2(35, -44), Vector2(36, -13), i / 18.0))
	canvas.draw_colored_polygon(door, Color(LANTERN, alpha * 0.64))
	canvas.draw_polyline(door, rim, 1.1, true)
	canvas.draw_line(Vector2(28, -36), Vector2(28, -13), cloth, 1.5, true)
	# Anchor the immersed end at lake level as the ferryman shifts his grip.
	var hand := Vector2(-66.0 + 3.1 * cos(t * 1.32), -33.0)
	var pole := Vector2.from_angle(-0.95 + 0.14 * sin(t * 1.32))
	var tip := hand + pole * ((4.0 - hand.y - heave) / pole.y)
	canvas.draw_line(tip, hand + pole * 19.0, rim, 1.28, true)
	canvas.draw_line(tip - Vector2(7, 0), tip + Vector2(6, 0), Color(rim, alpha * 0.64), 1.0, true)
	var shoulder := Vector2(-48, -37) + Vector2.RIGHT * 1.4 * cos(t * 1.32)
	canvas.draw_line(shoulder, hand + pole * 10.0, cloth, 4.3, true)
	var robe := PackedVector2Array([Vector2(-57, -14), Vector2(-52, -28), shoulder - Vector2(3, 2),
		shoulder + Vector2(3, -3), Vector2(-40, -29), Vector2(-39, -22), Vector2(-32, -14)])
	canvas.draw_colored_polygon(robe, cloth)
	canvas.draw_polyline(robe.slice(3), rim, 1.0, true)
	canvas.draw_line(Vector2(-47, -26), Vector2(-51, -15), ink, 1.8, true)
	canvas.draw_line(Vector2(-47, -27), Vector2(-41, -16), ink, 1.3, true)
	canvas.draw_line(Vector2(-51, -27), Vector2(-41, -28), rim, 1.2, true)
	var sleeve := PackedVector2Array([shoulder, Vector2(-55, -30), hand])
	canvas.draw_polyline(sleeve, cloth, 5.9, true)
	canvas.draw_polyline(sleeve, ink, 1.0, true)
	var head := shoulder - Vector2(1, 6)
	canvas.draw_circle(head, 5.1, ink, true, -1.0, true)
	canvas.draw_line(head - Vector2(4, 2), head + Vector2(-3, 2), rim, 1.3, true)
	var hat := PackedVector2Array([head + Vector2(-12, -1), head + Vector2(-1, -10), head + Vector2(7, -6),
		head + Vector2(13, -4), head + Vector2(0, -2)])
	canvas.draw_colored_polygon(hat, rim)
	canvas.draw_line(hat[0], hat[3], ink, 1.3, true)
	canvas.draw_line(Vector2(64, -16), Vector2(64, -45), rim, 1.6, true)
	canvas.draw_line(Vector2(65, -45), Vector2(52, -45), rim, 1.2, true)
	canvas.draw_line(Vector2(56, -45), lamp, rim, 1.0, true)
	TaiChiGlowDrawing.draw_halo(canvas, lamp, 39.0, Color(LANTERN, alpha * 0.41))
	canvas.draw_line(lamp, lamp + Vector2(1.5 * sin(2.6 * t), 13), Color(ROUGE, alpha), 1.8, true)
	canvas.draw_rect(Rect2(lamp - Vector2(4, 8), Vector2(8, 16)), rim)
	canvas.draw_circle(lamp, 7.0, Color(ROUGE, alpha), true, -1.0, true)
	canvas.draw_line(lamp - Vector2(0, 6), lamp + Vector2(0, 6), Color(LANTERN, alpha), 8.5, true)
	canvas.draw_line(lamp - Vector2(0, 6), lamp + Vector2(0, 6), Color(GLOW, alpha), 5.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


static func draw_weather(canvas: Control, carousel: TaiChiCarouselFlow, side: float, wide: float) -> void:
	var t := carousel.item_phase() * TaiChiCarouselFlow.ITEM_SECONDS
	var phase := carousel.item_phase()
	var alpha := carousel.scenery_opacity() * smoothstep(0.0, 0.13, phase) * (1.0 - smoothstep(0.87, 1.0, phase))
	match carousel.selected_index():
		0:
			draw_cranes(canvas, t, side, alpha * wide)
		1:
			draw_rings(canvas, t, side, alpha, 7)
		2:
			draw_lanterns(canvas, t, side, alpha, wide)
		3:
			draw_lightning(canvas, t, side, alpha, wide)
		4:
			draw_wind(canvas, t, side, alpha)
		5:
			draw_rings(canvas, t, side, alpha, 29)
	pass


## A lifted elbow leads the wrist; the black primaries trail the wrist by
## another part of the wingbeat. Paired legs and the bill stay level.
static func draw_cranes(canvas: Control, t: float, side: float, alpha: float) -> void:
	if alpha < 0.01:
		return
	for i in 3:
		var u := t - i * 0.37
		var beat := u * 3.64 + i * 0.29
		var pos := canvas.size * Vector2(0.807 + 0.04 * u - i * 0.028, 0.30 - u * 0.042 + sin(i * 3.96) * 0.055)
		var clear := smoothstep(0.46, 0.54, pos.distance_to(canvas.size * 0.5) / side)
		if clear <= 0.0:
			continue
		pos.y += side * 0.008 * sin(beat - 1.07)
		var unit := side * 0.0011 * (1.0 - 0.18 * i)
		canvas.draw_set_transform(pos, -0.1, Vector2.ONE * unit)
		var opacity := alpha * clear * (0.96 - 0.1 * i)
		var ink := Color(Color("172632"), opacity)
		var ivory := Color(Color("fff7d9") if ThemeColor.is_dark_theme() else Color("73868c"), opacity)
		var shadow := Color(Color("aec3c7") if ThemeColor.is_dark_theme() else Color("486166"), opacity)
		for leg in 2:
			canvas.draw_line(Vector2(-9, 1), Vector2(-35, 2 + leg * 2), ink, 1.15, true)
		draw_wing(canvas, beat + 0.24, 0.76, shadow, ink)
		var body := PackedVector2Array()
		for j in 24:
			var unit_circle := Vector2.from_angle(TAU * j / 24.0)
			body.append(Vector2(-4.0 + unit_circle.x * 14.0, unit_circle.y * 4.1 * (1.0 + 0.24 * unit_circle.x)))
		canvas.draw_colored_polygon(body, ivory)
		canvas.draw_polyline(PackedVector2Array([Vector2(-17, 1), Vector2(-9, 3), Vector2(5, 3)]), shadow, 1.1, true)
		var neck := PackedVector2Array()
		for j in 13:
			neck.append(Vector2(7, 0).bezier_interpolate(Vector2(16, 2), Vector2(22, -4), Vector2(29, -3), j / 12.0))
		canvas.draw_polyline(neck, shadow, 3.2, true)
		canvas.draw_polyline(neck, ink, 1.8, true)
		draw_wing(canvas, beat, 1.0, ivory, ink)
		canvas.draw_line(Vector2(30, -3), Vector2(41, -3), shadow, 1.35, true)
		canvas.draw_circle(Vector2(29, -3.3), 2.55, ivory, true, -1.0, true)
		canvas.draw_line(Vector2(27, -5.5), Vector2(30, -5.5), Color(ROUGE, opacity), 1.9, true)
		canvas.draw_circle(Vector2(30.1, -3.2), 0.68, ink, true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


static func draw_wing(canvas: Control, beat: float, plane: float, plumage: Color, ink: Color) -> void:
	var sweep := sin(beat - 0.8)
	var root := Vector2(3, 0)
	var elbow := Vector2(9, -15.5 * sin(beat) * plane)
	var wrist := Vector2(2 - (1.0 - plane) * 38.0, -32 * sin(beat - 0.46) * plane)
	var tip := Vector2(-17, -38.0 * sweep * plane)
	var ridge := PackedVector2Array()
	for i in 15:
		var u := i / 14.0
		var point := root.bezier_interpolate(elbow, wrist, tip, u)
		ridge.append(point)
		var end := point + Vector2(-11.0 + u * 3.0, (5.5 - u * 10.0) * sweep)
		var width := lerpf(4.5, 2.3, u)
		canvas.draw_line(point, end, plumage, width, true)
		if u > 0.45:
			var feather := end + Vector2(-9.4 * sin(PI * u), -4.2 * sweep)
			canvas.draw_line(end, feather, ink, width * 0.83, true)
	canvas.draw_polyline(ridge, plumage, 2.8, true)
	pass


static func draw_rings(canvas: Control, t: float, side: float, alpha: float, count: int) -> void:
	var tint := TaiChiGlowDrawing.rice_paper()
	var quote := TaiChiCarouselFlow.lake_quote_y(canvas.size)
	for i in count:
		var age := fposmod(t * (1.23 if count > 10 else 0.65) + i * 0.613, 1.0)
		var pos := canvas.size * Vector2(0.5 + sin(i * 71.2) * 0.47, 0.85 + 0.127 * cos(i * 31.1))
		var weight := smoothstep(0.464, 0.52, pos.distance_to(canvas.size * 0.5) / side)
		weight *= alpha * (1.0 - age) * 0.48 * clear_of_quote(pos, quote)
		if weight < 0.01:
			continue
		var radius := side * (0.004 + 0.066 * age) * (1.0 if count <= 10 else 0.52)
		canvas.draw_set_transform(pos, 0.0, Vector2(1.0, 0.21))
		canvas.draw_arc(Vector2.ZERO, radius, 0.1, PI + 1.1, 24, Color(tint, weight), 3.3, true)
		canvas.draw_arc(Vector2.ZERO, radius * 0.67, PI + 0.3, TAU + 0.9, 17, Color(tint, weight), 3.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


static func clear_of_quote(pos: Vector2, baseline: float) -> float:
	return smoothstep(14.0, 36.0, absf(pos.y - baseline)) if baseline > 0.0 else 1.0


## Keep the original fireflies alive across the scene boundary. Their loose
## orbit tightens into eight groups as the lotus opens into the sky.
static func firefly_position(size: Vector2, side: float, clock: float, index: int) -> Vector2:
	var seed := index * 9.715
	var t := clock + TaiChiCarouselFlow.ITEM_SECONDS
	var start := size * Vector2(0.5 + 0.44 * sin(seed), 0.61 + 0.23 * cos(seed * 5.14))
	start += Vector2(cos(seed + t), sin(seed + 1.6 * t)) * side * 0.034
	var rise := smoothstep(-1.15 + 0.38 * sin(seed), 1.17 + 0.17 * cos(seed), clock)
	var angle := TAU * float(index % 8) / 8.0
	var target := Vector2.from_angle(angle) * (0.166 + 0.181 * smoothstep(0.52, 1.79, clock))
	var delta := (start - size * 0.5) / side
	var mid := Vector2(delta.x * 0.67, delta.y - 0.38)
	var point := delta.bezier_interpolate(mid, target.rotated(-2.2) * 1.75, target, rise)
	return size * 0.5 + side * point


static func draw_fireflies(canvas: Control, clock: float, side: float) -> void:
	if clock <= -TaiChiCarouselFlow.ITEM_SECONDS or clock >= 2.0:
		return
	var tint := Color("ecff91") if ThemeColor.is_dark_theme() else Color("ba8019")
	var quote := TaiChiCarouselFlow.lake_quote_y(canvas.size)
	var t := clock + TaiChiCarouselFlow.ITEM_SECONDS
	var rise := smoothstep(-1.17, -0.14, clock)
	var alpha := smoothstep(0.0, 0.67, t) * (1.0 - smoothstep(1.23, 1.85, clock))
	tint = tint.lerp(TaiChiGlowDrawing.gold(), rise)
	for i in 35:
		var seed := i * 9.715
		var pos := firefly_position(canvas.size, side, clock, i)
		var light := smoothstep(0.44, 0.54, pos.distance_to(canvas.size * 0.5) / side)
		light = lerpf(light * (0.54 + 0.46 * sin(seed + t * 2.42)), 0.87, rise)
		light *= alpha * clear_of_quote(pos, quote)
		if light < 0.04:
			continue
		var radius := side * (0.0019 + 0.001 * sin(seed) + 0.00131 * rise)
		if rise > 0.01:
			var trail := PackedVector2Array()
			for j in 15:
				trail.append(firefly_position(canvas.size, side, clock - 0.024 * j, i))
			StarTrails.trail(canvas, trail, tint, maxf(1.0, radius * 0.56), light * rise, false)
		TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 9.0, Color(tint, light * 0.56))
		TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 2.79, Color(tint, light * 1.89))
	pass


static func draw_lanterns(canvas: Control, t: float, side: float, alpha: float, wide: float) -> void:
	var quote := TaiChiCarouselFlow.lake_quote_y(canvas.size)
	for i in 24:
		var seed := 7.08 * i
		var depth := 0.38 + 0.62 * pow(0.5 + 0.5 * cos(i * 3.58), 2.0)
		var height := fposmod(i * 0.382 + 0.126 * t * (0.69 + depth), 1.0)
		var pos := canvas.size * Vector2(0.5 + sin(seed) * 0.46, 1.0 - 1.1 * height)
		pos.x += side * (sin(t * 1.34 + seed) * 0.019 + 0.023 * t)
		var intensity := alpha * smoothstep(0.45, 0.51, pos.distance_to(canvas.size * 0.5) / side)
		intensity *= smoothstep(0.0, 0.18, height) * (0.37 + 0.63 * depth) * clear_of_quote(pos, quote)
		if intensity < 0.02:
			continue
		var unit := side * depth * lerpf(0.001, 0.0015, wide)
		canvas.draw_set_transform(pos, 0.11 * sin(seed + t * 1.82), Vector2.ONE * unit)
		TaiChiGlowDrawing.draw_halo(canvas, Vector2.ZERO, 32.0, Color(LANTERN, intensity * 0.44))
		var paper := PackedVector2Array([Vector2(-8, -8), Vector2(-6, -11), Vector2(6, -11), Vector2(8, -8), Vector2(5, 9), Vector2(-5, 9)])
		var dark := Color(ROUGE, intensity)
		var hot := Color(GLOW, intensity)
		var lit := Color(LANTERN, intensity)
		canvas.draw_polygon(paper, PackedColorArray([dark, dark, dark, dark, lit, lit]))
		canvas.draw_line(Vector2(-5, 9), Vector2(5, 9), dark, 1.7, true)
		canvas.draw_line(Vector2(-4, -10), Vector2(-2, 8), Color(GLOW, intensity * 0.56), 1.0, true)
		canvas.draw_circle(Vector2(0, 5), 2.9, hot, true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


static func draw_wind(canvas: Control, t: float, side: float, alpha: float) -> void:
	var tint := Color("ace396") if ThemeColor.is_dark_theme() else Color("2e7161")
	var quote := TaiChiCarouselFlow.lake_quote_y(canvas.size)
	for i in 22:
		var seed := i * 8.975
		var speed := 0.153 + 0.045 * sin(seed)
		var u := fposmod(t * speed + 0.38 * i, 1.0)
		var path := PackedVector2Array()
		var colors := PackedColorArray()
		var strength := 0.0
		for step in 23:
			var time := u - float(step) * 0.007
			var pos := canvas.size * Vector2(1.02 - time * 1.04, 0.11 + 0.61 * fposmod(i * 0.67, 1.0) + time * 0.18)
			pos.y += side * (0.083 * sin(seed + 7.9 * time) + 0.028 * sin(14.3 * time + seed * 5.97))
			var a := smoothstep(0.06, 0.16, time) * (1.0 - smoothstep(0.89, 1.0, time))
			a *= alpha * smoothstep(0.355, 0.54, pos.distance_to(canvas.size * 0.5) / side) * clear_of_quote(pos, quote)
			if step == 0:
				strength = a
			path.append(pos)
			colors.append(Color(tint, a * 0.57 * (1.0 - float(step) / 22.0)))
		canvas.draw_polyline_colors(path, colors, 1.1, true)
		if strength < 0.01:
			continue
		var axis := (path[0] - path[1]).normalized().rotated(0.44 * sin(t * 6.0 + seed)) * side * 0.017
		var mid := path[0] + axis.orthogonal() * (0.17 + sin(seed + t * 5.2) * 0.11)
		var leaf := PackedVector2Array([path[0] - axis, mid, path[0] + axis, path[0] - axis.orthogonal() * 0.12])
		canvas.draw_colored_polygon(leaf, Color(tint.lerp(TaiChiGlowDrawing.gold(), 0.23), strength))
	pass


## A discharge grows downwards, then fades along the same branches. The
## bends depend only on the strike number, never on the rendering frame.
static func draw_lightning(canvas: Control, t: float, side: float, alpha: float, wide: float) -> void:
	var tint := Color("cfdeff") if ThemeColor.is_dark_theme() else Color("4b388d")
	for i in 3:
		var age := t - (0.57 + 1.19 * i)
		if age <= 0.0 or age >= 1.08:
			continue
		var strength := alpha * smoothstep(0.0, 0.12, age) * exp(-maxf(0.0, age - 0.18) * 4.1)
		var direction := -1.0 if i == 1 else 1.0
		var x := 0.5 - direction * (0.424 - wide * 0.053 + 0.044 * sin(i * 8.5))
		var start := Vector2(canvas.size.x * x, 0.0)
		var end := start + Vector2(side * direction * 0.051, canvas.size.y * lerpf(0.29, 0.65, wide))
		var seed := i * 9.22 + 16.71
		var radius := clampf(side / 530.0, 1.0, 2.65)
		var path := bolt_path(start, end, seed)
		var count := clampi(ceili(age * 320.0), 2, path.size())
		var revealed := path.slice(0, count)
		for branch in range(5, count - 1, 6):
			var drift := Vector2(sin(seed * branch) * 0.12, 0.105) * side
			var fork := bolt_path(path[branch], path[branch] + drift, seed + branch)
			canvas.draw_polyline(fork, Color(tint, strength * 0.58), radius * 0.62, true)
		canvas.draw_polyline(revealed, Color(tint, strength * 0.078), radius * 7.5, true)
		canvas.draw_polyline(revealed, Color(tint, strength * 0.24), radius * 2.9, true)
		canvas.draw_polyline(revealed, Color(tint, strength), radius, true)
		TaiChiGlowDrawing.draw_halo(canvas, revealed[-1], side * 0.109, Color(tint, strength * 0.26))
	pass


static func bolt_path(start: Vector2, end: Vector2, seed: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var normal := (end - start).orthogonal()
	for step in 41:
		var u := float(step) / 40.0
		var offset := sin(u * 13.2 + seed) * 0.048 + sin(u * 48.0 - seed) * 0.021
		offset += sin(seed * 21.0 + u * 337.0) * 0.012
		points.append(start.lerp(end, u) + normal * offset * sin(PI * u))
	return points
