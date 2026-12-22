extends "Detail.gd"

## Small signs of the solar year. Keep each one close to its subject, with
## the quieter parts of the paper left for the sky and thoughts of the reader.
const Year := InkPage.Almanac
const EAVES := [Vector2(0.236, 0.474), Vector2(0.274, 0.49), Vector2(0.302, 0.489), Vector2(0.393, 0.49), Vector2(0.429, 0.474)]
const TILES := [Vector2(0.587, 0.558), Vector2(0.689, 0.553), Vector2(0.769, 0.525), Vector2(0.931, 0.487)]
const STEMS := [
	Vector2(0.277, 0.861), Vector2(0.368, 0.771), Vector2(0.209, 0.662), Vector2(0.127, 0.591),
	Vector2(0.456, 0.706), Vector2(0.516, 0.792), Vector2(0.607, 0.849), Vector2(0.062, 0.486),
]


func _init() -> void:
	scenes.assign([InkPage.SPRING, InkPage.SUMMER, InkPage.AUTUMN, InkPage.BAMBOO, InkPage.STUDY, InkPage.REEDS,
		InkPage.LOTUS, InkPage.PLUM, InkPage.HOME, InkPage.MOON_RIVER, InkPage.ORCHID, InkPage.TEMPLE, InkPage.ISLE])
	pass


func _draw() -> void:
	var t := page.time_of_day()
	var term := page.almanac.term
	match page.season:
		InkPage.SPRING:
			roof(t, TILES, true)
			if term == Year.SPRING_BEGINS:
				willow_buds()
			elif term == Year.INSECTS:
				spring_flash(t)
		InkPage.STUDY:
			window_drips(t, term == Year.RAIN_WATER)
		InkPage.BAMBOO:
			roof(t, EAVES, false)
			if term == Year.GRAIN_RAIN:
				shoots(t)
		InkPage.SUMMER:
			if term in [Year.GRAIN_BUDS, Year.GRAIN_IN_EAR]:
				rice(term == Year.GRAIN_IN_EAR)
		InkPage.LOTUS:
			if term == Year.SUMMER_BEGINS:
				new_pad(t)
			elif term in [Year.MINOR_HEAT, Year.MAJOR_HEAT] and not night:
				butterflies(2 if term == Year.MINOR_HEAT else 5, page.twig(Vector2(0.48, 0.56)))
		InkPage.AUTUMN:
			if term in [Year.AUTUMN_BEGINS, Year.FROST]:
				maple_seeds(term == Year.FROST)
		InkPage.REEDS:
			reeds(term)
		InkPage.ORCHID:
			if term == Year.SPRING_EQUINOX:
				butterflies(4, page.shore_point(Vector2(0.247, 0.444)))
		InkPage.MOON_RIVER:
			if term == Year.AUTUMN_EQUINOX:
				equinox(t)
		InkPage.PLUM:
			if term == Year.MAJOR_COLD:
				blossoms(t)
		InkPage.HOME:
			if term == Year.WINTER_BEGINS:
				persimmons(t)
		InkPage.TEMPLE:
			shaken_pine(t)
		InkPage.ISLE:
			if page.vision != InkPage.Vision.DRAGON:
				cascades()
	draw_set_transform(Vector2.ZERO)
	pass


func roof(t: float, tiles: Array, bridge: bool) -> void:
	var level := 1.0 - smoothstep(21.0, 28.29, t)
	if level < 0.01:
		return
	for i in range(tiles.size()):
		var tip := page.shore_point(tiles[i])
		var age := fposmod(time + 0.9361 * i, 2.19 + 0.31 * i)
		var run := maxf(0.0, age - 1.01)
		var height := (0.109 + 0.019 * cos(1.97 * i)) * page.bank.size.y
		var gravity := 1.58 * run * run
		var drop := tip + Vector2(-0.019 * run, minf(height, gravity))
		var strength := level * smoothstep(0.0, 0.81, age) * (1.0 - smoothstep(height - 0.01, height, gravity))
		var radius := Vector2(1.16, 1.77 + 17.1 * run) * unit
		if strength > 0.01:
			draw_dab(drop * extent, radius + Vector2.ONE * unit, Color("435865", strength * 0.55))
			draw_dab(drop * extent, radius, Color("eefcff", strength * 0.94))
	if not bridge:
		var wet := smoothstep(4.6, 9.4, t) * (1.0 - smoothstep(20.73, 27.4, t))
		for i in range(8):
			var row := float(i) * 0.0143
			var stair := page.shore_point(Vector2(0.359 + row, 0.679 + row)) * extent
			var slip := fposmod(time * 0.57 - 0.106 * i, 1.0)
			var silver := Color("d4edec" if night else "49747a", wet * 0.73 * sin(slip * PI))
			var end := stair + Vector2(7.0, 5.64) * unit * slip
			stroke(stair - Vector2(1.57, 1.14) * unit, stair + Vector2(4.41, 0.0) * unit, end, unit * 1.67, silver)
			mark(end, unit * 4.14 * slip, silver, -0.107)
	pass


func window_drips(t: float, plentiful: bool) -> void:
	var center := Vector2(page.window_uv.x, page.window_uv.y) * extent
	var radius := page.window_uv.z * extent.y
	for i in range(13 if plentiful else 7):
		var u := fposmod(time * (0.27 + 0.02 * sin(i)) + i * 0.671, 1.0)
		var tilt := 0.77 * sin(i * 7.63)
		var run := maxf(0.0, (u - 0.58) / 0.42)
		var top := center + Vector2(tilt, -sqrt(1.0 - tilt * tilt)) * radius * 0.977
		var drop := top + Vector2(-run * 0.084, run * run * 1.11) * radius
		var weight := smoothstep(0.0, 0.57, u) * (1.0 - smoothstep(0.81, 0.976, u))
		weight *= 1.0 - smoothstep(20.82, 27.6, t)
		var size := Vector2(2.41, 4.07 + run * 7.39) * unit
		draw_dab(drop, size, Color("45939b", weight * 0.69))
		draw_dab(drop + Vector2(0.41, 0.13) * unit, size * 0.57, Color("e8fcf4", weight * 0.93))
	pass


func willow_buds() -> void:
	for i in range(33):
		var p := page.shore_point(Vector2(0.465 + 0.169 * sin(i * 1.98), 0.279 + 0.077 * cos(i * 8.7)))
		var end := p * extent + Vector2(-8 * page.gust(p) + 1.71 * sin(time * 4.11 + i), 13.4) * unit
		stroke(p * extent, p * extent + Vector2(0.0, 4.6) * unit, end, 1.14 * unit, Color("7f9657", 0.71))
		mark(end, 4.17 * unit, Color("8db24f", 0.89), -1.12)
	pass


func spring_flash(t: float) -> void:
	var flash := smoothstep(6.91, 7.09, t) * (1.0 - smoothstep(7.09, 7.66, t))
	if flash < 0.01:
		return
	var start := Vector2(0.307, 0.16)
	for i in range(16):
		var end := start + Vector2(0.0131 * sin(i * 2.15) - 0.00231, 0.0161)
		var opacity := flash * (1.0 - i * 0.061)
		var half := start.lerp(end, 0.56)
		stroke(start * extent, half * extent, end * extent, unit * 2.01, Color("f9faff", opacity))
		if i % 5 == 1:
			var tine := half + Vector2(-0.021, 0.023)
			stroke(half * extent, tine * extent, (tine + Vector2(0.011, 0.031)) * extent, unit, Color("e7f4ff", opacity * 0.71))
		start = end
	pass


func shoots(t: float) -> void:
	for i in range(6):
		var x := 0.787 + 0.153 * fposmod(i * 0.4137, 1.0)
		var base := Vector2(x, 0.897 + 0.01 * sin(4.18 * i)) * extent
		var height := (26.1 + 6.67 * i) * unit * (0.43 + 0.57 * smoothstep(4.79 + i, 21.3 + i, t))
		var tip := base + Vector2(-0.13 * height * page.breeze, -height)
		stroke(base, base.lerp(tip, 0.67), tip, 14.61 * unit, Color("273f37", 0.81), 1.22)
		stroke(base + Vector2(3.1, 0) * unit, base.lerp(tip, 0.61), tip, 6.74 * unit, Color("9f9862", 0.93), 1.0)
		for j in range(5):
			var node := base.lerp(tip, 0.14 + j * 0.139)
			var side := 1.0 if j % 2 else -1.0
			stroke(node, node + Vector2(4.31 * side, -3.15) * unit, node + Vector2(9.86 * side, -9.6) * unit, 2.93 * unit, Color("81733e"))
	pass


func rice(planting: bool) -> void:
	var aspect := extent.aspect()
	var height := lerpf(0.48, 0.645, smoothstep(0.59, 1.76, aspect))
	var dye := Color("57804c" if planting else "b88a39", 0.84)
	for i in range(98):
		var x := 0.09 + fposmod(0.271891 * i, 0.398)
		var y := 0.773 + 0.056 * fposmod(i * 0.9137, 1.0)
		var at := Vector2(x, page.river + (y - 0.939) * height)
		var stalk := (7.21 + 3.79 * sin(73.31 * i)) * unit
		var bend := -stalk * (page.gust(at) * 0.73 + 0.19 + 0.13 * sin(3.7 * i))
		var end := at * extent + Vector2(bend, -stalk)
		stroke(at * extent, at * extent - Vector2(0, stalk * 0.79), end, 1.31 * unit, dye)
		if not planting:
			mark(end, 3.39 * unit, dye, 0.94)
	pass


func new_pad(t: float) -> void:
	var foot := Vector2(0.344, 0.911) * extent
	var young := smoothstep(2.9, 24.6, t)
	var top := foot + Vector2(-0.173 * page.breeze, -1.0) * unit * (27.0 + 59.0 * young)
	var green := Color("598661" if night else "3c6349")
	stroke(foot, foot.lerp(top, 0.37) + Vector2(8.9 * unit, 0.0), top, 2.79 * unit, green)
	for j in range(31):
		var a := lerpf(-0.72, 4.29, float(j) / 30.0) * (0.12 + 0.88 * young)
		var tip := top + Vector2(cos(a), -0.41 * sin(a)) * unit * (18.6 + 9.3 * young)
		stroke(top, top.lerp(tip, 0.41) + Vector2(1.0, -5.87) * unit, tip, 6.73 * unit, Color(green.lightened(0.23 * sin(a)), 0.78), 1.04)
	draw_dot(top - Vector2(2.9, 3.4) * unit, 1.69 * unit, Color("daece3"))
	pass


func butterflies(number: int, center: Vector2) -> void:
	for i in range(number):
		var beat := time * (0.636 + 0.109 * i) + 2.4 * i
		var p := center + Vector2(0.13 * sin(beat), 0.066 * cos(1.61 * beat) + 0.029 * sin(2.93 * beat))
		var tint := Color("db992c" if i % 2 else "f6c65d")
		draw_set_transform(p * extent, 0.77 * cos(beat), Vector2.ONE * unit)
		for side: float in [-1.0, 1.0]:
			var edge := Vector2(side * (3.6 + 2.13 * sin(beat * 23.11)), -3.69)
			stroke(Vector2.ZERO, edge + Vector2(1.13 * side, -1.27), edge, 5.76, tint)
			stroke(Vector2.ZERO, Vector2(edge.x, 3.56), Vector2(edge.x, 1.61), 3.21, tint)
		stroke(Vector2(0, -3.91), Vector2.ZERO, Vector2(0, 3.51), 1.4, Color("512b1f"))
	pass


func maple_seeds(frost: bool) -> void:
	for i in range(6):
		var uv := page.twig(Vector2(0.547 + 0.276 * sin(4.13 * i), 0.24 + 0.112 * cos(i * 3.1)))
		var p := uv * extent
		var tint := Color("dbd9bc" if frost else "6d7132")
		var end := p + Vector2(-7.37 * page.gust(uv), 21.73) * unit
		stroke(p, p.lerp(end, 0.5), end, 1.26 * unit, Color("5b3825"))
		for side: float in [-1.0, 1.0]:
			var wing := end + Vector2(side * 6.87, -8.3) * unit
			stroke(end, wing + Vector2(0.61, -1.6) * unit, wing, 3.97 * unit, tint)
	pass


func reeds(term: int) -> void:
	for i in range(37):
		var uv: Vector2 = STEMS[i % STEMS.size()]
		var boot := page.shore_point(Vector2(uv.x * 0.79, 0.893)) * extent
		var wave := page.gust(boot / extent)
		var tip := page.shore_point(uv) * extent + Vector2(23.7 * sin(i * 2.64) + 27.9 * wave, 21.31 * cos(i * 0.837)) * unit
		var waist := boot.lerp(tip, 0.67) - Vector2(12.9 - 13.1 * wave, 16) * unit
		var seed := Color("d6a36c" if term == Year.END_OF_HEAT else "c8c5b6")
		var line := Color("b3c0be" if night else "4d4538", 0.6)
		stroke(boot, waist, tip, 1.36 * unit, line, 0.84)
		var blade := tip + (tip - waist).normalized() * (10.13 + 6.73 * sin(i * 0.813)) * unit
		stroke(tip, tip.lerp(blade, 0.4), blade, 4.76 * unit, Color(seed, 0.78))
		if term in [Year.WHITE_DEW, Year.COLD_DEW]:
			var gloss := 0.61 + 0.35 * sin(time * 1.71 + i * 1.69)
			draw_dot(tip + Vector2(0.0, 1.91 * unit), 2.27 * unit, Color("658893", gloss))
			draw_dot(tip, 1.96 * unit, Color("f7fffc" if term == Year.WHITE_DEW else "c8e9ff", gloss))
	pass


func equinox(t: float) -> void:
	for i in range(8):
		var u := (t - i * 0.49 - 3.5) / 19.0
		var y := 0.301 + 0.078 * sin(PI * u) + (-0.011 if i % 2 else 0.011) * i
		var at := Vector2(0.96 - u * 0.97, y) * extent
		var power := smoothstep(0.0, 0.33, u) * (1.0 - smoothstep(0.81, 1.0, u))
		var tint := Color("cad3d5" if night else "242d36", 0.81 * power)
		for side: float in [-1.0, 1.0]:
			var up := sin(time * 5.71 + i * 1.09) * 3.59
			stroke(at, at + Vector2(3.19 * side, -2.13 - up) * unit, at + Vector2(7.0 * side, -up) * unit, 1.46 * unit, tint)
	pass


func blossoms(t: float) -> void:
	for i in range(8):
		var center := page.twig(Vector2(0.487 + 0.211 * cos(i * 1.73), 0.303 + 0.15 * sin(i * 1.73))) * extent
		var growth := smoothstep(i * 2.36, i * 2.36 + 6.41, t)
		for j in range(5):
			var pos := center + Vector2.from_angle(TAU * j / 5.0) * (1.0 + 3.1 * growth) * unit
			draw_dot(pos, (0.97 + 2.71 * growth) * unit, Color("cf1621", 0.87))
		draw_dot(center, 1.53 * unit, Color("e7a135", growth))
	pass


func persimmons(t: float) -> void:
	var base := page.shore_point(Vector2(0.614, 0.144))
	var fall := clampf((t - 24.13) / 1.57, 0.0, 1.0)
	var uv := base.lerp(page.shore_point(Vector2(0.448, 0.849)), fall * fall)
	var bounce := maxf(0.0, t - 25.7)
	uv.x -= 0.034 * (1.0 - exp(-1.43 * bounce))
	uv.y -= 0.069 * absf(sin(5.71 * bounce)) * exp(-2.3 * bounce)
	if t < 24.13:
		stroke(uv * extent, uv * extent + Vector2(0, -6) * unit, uv * extent + Vector2(-6.3, -17.7) * unit, unit, Color("4a331f"))
	draw_dab(uv * extent, Vector2(9.18, 8.11) * unit, Color("d04a16"))
	draw_dab(uv * extent - Vector2(0.81, 3.13) * unit, Vector2(5.17, 3.1) * unit, Color("db8239"))
	pass


func shaken_pine(t: float) -> void:
	var root := page.twig(Vector2(0.427, 0.279)) * extent
	var response := maxf(0.0, t - 8.52)
	var tremble := sin(response * 17.23) * exp(-1.98 * response)
	var joint := root + Vector2(23.36, 6.31 + 2.19 * tremble) * unit
	var end := joint + Vector2(41.62, -5.62 + tremble * 4.61 + 2.61 * sin(time * 0.91)) * unit
	var ink := Color("29343c" if night else "283231")
	stroke(root, joint, end, 4.67 * unit, ink)
	for i in range(26):
		var ratio := fposmod(0.4136 * i, 1.0)
		var base := joint.lerp(end, ratio)
		var tip := base + Vector2.from_angle(-0.07 - 2.96 * fposmod(i * 0.612, 1.0)) * (9.41 + sin(i * 4.7) * 5.61) * unit
		tip.y += unit * tremble * 3.91 * ratio
		stroke(base, base.lerp(tip, 0.41), tip, unit * 1.61, Color(ink, 0.86))
	pass


func cascades() -> void:
	for j in range(2):
		var top := Vector2(0.292, 0.236) if j == 0 else Vector2(0.49, 0.57)
		var foot := Vector2(0.273, 0.412) if j == 0 else Vector2(0.487, 0.75)
		for i in range(21):
			var u := fposmod(time * 0.66 + i * 0.618, 1.0)
			var head := top.lerp(foot, u * u) + Vector2(0.0074 * sin(i * 8.17), 0.0)
			var pos := page.shore_point(head) * extent
			var end := pos + Vector2(-0.17 * j, 3.69 + 24.7 * u) * unit
			var opacity := 0.39 * sin(u * PI) * (1.0 - page.occlusion * 0.631 - j * 0.29)
			stroke(pos, pos.lerp(end, 0.27), end, 2.71 * unit, Color("e5f7fa", opacity))
	var gate := page.shore_point(Vector2(0.386, 0.136))
	lantern_glow(gate * extent, unit * 13.67, 0.4 + 0.336 * sin(time * 0.74))
	pass
