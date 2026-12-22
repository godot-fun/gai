extends "Detail.gd"

## New growth starts at fixed branch joints. The outer leaves bend further
## and a little later than the twigs. No part of the painting is displaced.
const BAMBOO_TIPS := [
	Vector2(0.143, 0.461), Vector2(0.345, 0.302), Vector2(0.738, 0.326),
	Vector2(0.584, 0.171), Vector2(0.778, 0.611), Vector2(0.405, 0.164),
]
const WILLOW := [
	Vector2(0.442, 0.201), Vector2(0.458, 0.194), Vector2(0.478, 0.183),
	Vector2(0.592, 0.224), Vector2(0.632, 0.224), Vector2(0.657, 0.242),
]
const LOTUS_DROPS := [
	Vector2(0.432, 0.907), Vector2(0.562, 0.854), Vector2(0.378, 0.861), Vector2(0.311, 0.725)
]


func _init() -> void:
	scenes.assign([InkPage.SPRING, InkPage.BAMBOO, InkPage.LOTUS, InkPage.AUTUMN, InkPage.WINTER])
	pass


func _draw() -> void:
	match page.season:
		InkPage.SPRING:
			draw_willow()
		InkPage.BAMBOO:
			draw_bamboo()
		InkPage.LOTUS:
			draw_dew()
		InkPage.AUTUMN, InkPage.WINTER:
			self_modulate.a *= 1.0 - page.quiet
			draw_grasses()
	draw_set_transform(Vector2.ZERO)
	pass


func draw_willow() -> void:
	var green := Color("9baf81") if night else Color("50632a")
	var tint := green.lerp(Color("bfd36b"), 0.25)
	begin_strokes(WILLOW.size() * 20)
	for i in range(WILLOW.size()):
		var anchor := page.shore_point(WILLOW[i])
		var length := page.bank.size.y * extent.y * (0.18 + 0.147 * fposmod(i * 0.641, 1.0))
		var up := anchor * extent
		var gust := gust_at(anchor)
		var strand := Vector2.DOWN.rotated(0.09 + 0.131 * sin(i * 1.92))
		var width := maxf(0.67, length * 0.0058)
		for j in range(1, 11):
			var t := j * 0.1
			var sway := InkPage.Breeze.at(page.clock - 0.83 * t, anchor + Vector2(0.0, 0.14 * t))
			var tangent := 0.16 * sin(1.23 * time - 2.87 * t + i) + 0.47 * sway * t
			var tip := up + strand.rotated(tangent) * (0.1 * length)
			stroke(up, up.lerp(tip, 0.46), tip, width * 1.29, Color(green, 0.58), 1.14)
			var side := 1.0 if (j + i) % 2 == 0 else -1.0
			var vein := Vector2(0.036 * side - 0.04 * gust, 0.124) * length
			var bend := (up + tip) * 0.5 + Vector2(side * 0.087, 0.06) * length
			stroke(up, bend, tip + vein, width * (2.16 - t * 0.73), Color(tint, 0.57))
			up = tip
	finish_strokes()
	pass


func draw_bamboo() -> void:
	var colour := Color("0a1519") if night else Color("111c1b")
	var edge := Color("aecacb") if night else Color("375244")
	begin_strokes(BAMBOO_TIPS.size() * 7)
	for i in range(BAMBOO_TIPS.size()):
		var anchor := page.twig(BAMBOO_TIPS[i])
		var root := anchor * extent
		var gust := gust_at(anchor)
		var length := page.branches.size.y * extent.y * (0.057 + fposmod(i * 0.427, 1.0) * 0.052)
		length = minf(length, 95.0 * unit)
		var free := Vector2(-0.088 - 0.123 * gust, 0.158 - 0.026 * gust) * length
		var joint := root + free
		stroke(root, root + free * Vector2(0.61, 0.12), joint, 1.32 * unit, colour)
		for j in range(3):
			var phase := 1.3 * j + 1.4 * i
			var flutter := 0.064 * sin(page.clock * 3.19 + phase)
			var angle := 0.87 - j * 0.61 + 0.29 * gust + flutter
			var direction := Vector2.DOWN.rotated(angle)
			var end := joint + direction * length * (0.63 + 0.33 * sin(phase))
			var bend := joint.lerp(end, 0.47) + Vector2(-0.076 - 0.062 * gust, -0.157) * length
			var width := (0.056 + 0.021 * sin(phase)) * length
			stroke(joint + Vector2(1.0, 0.0), bend, end, width + unit * 0.83, Color(edge, 0.54), 0.09)
			stroke(joint, bend, end, width, Color(colour, 0.956), 0.06)
			if j == 0:
				draw_drip(anchor, length, i, page.weather.z)
	finish_strokes()
	pass


## A drop accumulates, stretches under its weight, then accelerates until
## it has cleared the tip. Its horizontal velocity is sampled at release.
func draw_drip(anchor: Vector2, length: float, index: int, rain: float) -> void:
	var cycle := 2.49 + 0.32 * (index % 3)
	var age := fposmod(time + index * 0.69, cycle)
	var free := maxf(0.0, age - 1.34)
	var swell := smoothstep(0.0, 1.35, age) * (1.0 - smoothstep(0.37, 0.81, free))
	if swell < 0.019:
		return
	var stamp := page.clock - free
	var gust := InkPage.Breeze.at(stamp, anchor, page.sweep - free * InkPage.SECONDS / page.day_length)
	var joint := anchor * extent + Vector2(-0.088 - 0.123 * gust, 0.158 - 0.026 * gust) * length
	var angle := 0.87 + 0.29 * gust + 0.064 * sin(stamp * 3.19 + index * 1.4)
	var point := joint + Vector2.DOWN.rotated(angle) * length * (0.63 + 0.33 * sin(1.4 * index))
	var fall := Vector2(-51.17 * gust * free, 932.0 * free * free)
	var radius := Vector2(1.82 - free, 2.19 + free * 6.41) * (swell * unit)
	var pos := point + (fall + Vector2(0, 1.27)) * unit
	var alpha := (0.49 + 0.5 * rain) * (1.0 - smoothstep(22.13, 26.4, page.time_of_day()))
	draw_dab(pos, radius + Vector2.ONE * unit * 0.8, Color("284445", alpha * 0.68))
	draw_dab(pos, radius, Color("deeff2", alpha))
	draw_dot(pos - Vector2(0.38, 0.77) * unit, 0.54 * unit, Color(Color.WHITE, alpha))
	pass


func draw_dew() -> void:
	var silver := Color("bdd6d3") if night else Color("437070")
	for i in range(LOTUS_DROPS.size()):
		var edge := page.twig(LOTUS_DROPS[i]) * extent
		var age := fposmod(time + i * 2.37, 7.41)
		var height := maxf(19.0 * unit, (page.near_line + 0.054 + i * 0.0057) * extent.y - edge.y)
		var free := sqrt(height / (1097.0 * unit))
		var t := minf(1.0, maxf(0.0, age - 1.65) / free)
		var p := edge + Vector2(4.06 * unit * t, height * t * t)
		if t < 1.0:
			var radius := (2.19 + 1.47 * i * 0.31) * smoothstep(0.0, 1.45, age)
			draw_dot(p + Vector2(0.0, 0.83), radius * unit, Color(silver, 0.66))
			draw_dot(p, radius * unit * 0.82, Color("f1fbfb", 0.88))
			continue
		var wave := (age - 1.65 - free) / 1.92
		if wave >= 1.0:
			continue
		draw_set_transform(p, 0.0, Vector2(1.0, 0.18) * unit)
		var radius := 1.8 + 32.0 * wave
		var colour := Color(silver, 0.71 * (1.0 - wave))
		draw_arc(Vector2.ZERO, radius, -1.37, 2.19, 20, colour, 1.82, true)
		draw_arc(Vector2.ZERO, radius, 2.43, 4.49, 12, colour, 1.24, true)
		draw_arc(Vector2.ZERO, radius * 0.61, 1.87, 5.92, 20, Color(colour, colour.a * 0.67), 1.38, true)
		draw_set_transform(Vector2.ZERO)
	pass


func draw_grasses() -> void:
	var autumn := page.season == InkPage.AUTUMN
	var ink := Color("647277") if night else Color("423728")
	var ear := Color("9d9072") if autumn else Color("a3a6a1")
	begin_strokes(14)
	for i in range(9):
		var u := fposmod(0.618034 * i, 1.0)
		var x := (0.003 + 0.20 * u) * page.branches.size.x
		var uv := Vector2(1.0 - x if autumn else x, page.near_line - 0.011 - 0.016 * sin(PI * u))
		var root := uv * extent
		var height := (23.0 + 49.0 * fposmod(i * 0.4142, 1.0)) * unit
		var sway := -0.43 * gust_at(uv) + cos(3.31 * i) * 0.63
		var ear_tip := root + Vector2(sway, -0.85 + 0.158 * absf(sway)) * height
		var middle := root + Vector2(0.39 * sway, -0.68) * height
		stroke(root, middle, ear_tip, 1.41 * unit, Color(ink, 0.81))
		if i % 2 == 0:
			var end := ear_tip + (ear_tip - middle) * 0.59
			stroke(ear_tip, ear_tip.lerp(end, 0.71), end, 3.61 * unit, Color(ear, 0.89))
	finish_strokes()
	pass
