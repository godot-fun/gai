extends RefCounted

## Paint the brief interval between two written characters on a 1000-unit
## compass. Each subject has an articulated motion driven by the same clock
## as the two landscapes. No particle or joint has to survive a skipped frame.
const Koi := preload("res://agent/views/visuals/tai_chi/TaiChiKoi.gd")

var canvas: Control
var alpha := 0.0
var dark := false
var pearl: Color
var gold: Color
var shade: Color


func draw(view: Control, slot: int, crossing: float) -> void:
	if crossing <= 0.239 or crossing >= 0.761:
		return
	canvas = view
	dark = ThemeColor.is_dark_theme()
	gold = TaiChiGlowDrawing.gold()
	pearl = TaiChiGlowDrawing.rice_paper()
	shade = Color("14212b") if dark else Color("fcf7ea")
	var u := (crossing - 0.16) / 0.68
	alpha = smoothstep(0.12, 0.332, u) * (1.0 - smoothstep(0.667, 0.88, u))
	var side := minf(view.size.x, view.size.y)
	var scale := Vector2.ONE * (side / 1000.0)
	var center := view.size * 0.5
	canvas.draw_set_transform(center, 0.0, scale)
	draw_pollen(slot, u)
	match slot:
		0:
			draw_crane(u)
		1:
			draw_carp(u)
		2:
			draw_frost(u)
		3:
			draw_sunrise(u)
		4:
			draw_dragon(u)
		5:
			draw_phoenix(u)
		6:
			draw_lotus(u)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


func glow(pos: Vector2, radius: float, hue: Color, strength: float) -> void:
	TaiChiGlowDrawing.draw_halo(canvas, pos, radius, Color(hue, strength * alpha))
	pass


func dot_at(pos: Vector2, radius: float, hue: Color, strength: float = 1.0) -> void:
	canvas.draw_circle(pos, radius, Color(hue, strength * alpha), true, -1.0, true)
	pass


func stroke(points: PackedVector2Array, hue: Color, width: float, strength: float = 1.0) -> void:
	canvas.draw_polyline(points, Color(hue, strength * alpha), width, true)
	pass


func curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, hue: Color, width: float, strength: float = 1.0) -> void:
	var path := PackedVector2Array()
	for i in 25:
		path.append(a.bezier_interpolate(b, c, d, i / 24.0))
	stroke(path, hue, width, strength)
	pass


## The chord is monotone, even in a deep bend. Render both halves with a
## continuous rim, then put a single glint along the raised central vein.
func plume(root: Vector2, tip: Vector2, width: float, bend: float, body: Color, edge: Color, opacity: float) -> void:
	var axis := tip - root
	if axis.length_squared() < 1.0:
		return
	var normal := axis.normalized().orthogonal()
	var outline := PackedVector2Array()
	var colors := PackedColorArray()
	var spine := PackedVector2Array()
	for j in 28:
		var u := (14.0 - absf(j - 14.0)) / 14.0
		var curve_y := 4.0 * u * (1.0 - u)
		var pos := root + axis * u + normal * (curve_y * bend)
		var breadth := curve_y * (0.58 + 0.78 * u)
		outline.append(pos + normal * breadth * width * (1.0 if j < 14 else -1.0))
		colors.append(Color(body.lerp(edge, u * u * 0.65), alpha * opacity * (1.0 - 0.24 * u)))
		if j <= 14:
			spine.append(pos)
	canvas.draw_polygon(outline, colors)
	outline.append(root)
	stroke(outline, edge, 1.48, 0.95)
	stroke(spine, edge, 1.05, 0.69)
	pass


func draw_pollen(slot: int, u: float) -> void:
	for i in 100:
		var id := i * 5.77 + slot
		var t := clampf(u + 0.105 * cos(id), 0.0, 1.0)
		var angle := i * 2.4 + t * (2.3 + sin(id)) + slot
		var r := (219.0 - (89.0 + 83.0 * sin(id * 0.73)) * sin(t * PI)) + 62.0 * (t - 0.5)
		var pos := Vector2.from_angle(angle) * r
		var size := 1.42 + 0.98 * cos(id * 1.98)
		var hue := gold if i % 3 != 0 else pearl
		var strength := 0.26 + 0.52 * pow(0.5 + 0.5 * sin(id * 1.36 + u * 7.6), 2.0)
		glow(pos, size * 3.17, hue, strength * 1.52)
		if size > 1.95:
			glow(pos, size * 7.0, hue, strength * 0.76)
	pass


## The near wing unfolds from elbow to wrist. The black primaries lag the
## white coverts. The trailing legs, neck and vermilion crown move together.
func draw_crane(u: float) -> void:
	var beat := (u - 0.47) * 5.6
	var pos := Vector2((u - 0.5) * 164.0, 24.0 - 92.0 * (u - 0.46) + 6.0 * sin(beat))
	var silver := Color("b3dede") if dark else Color("247383")
	var black := Color("192940")
	var ivory := Color("fff5cf") if dark else Color("eef0e6")
	var rim := pearl if dark else Color("214655")
	glow(pos, 174.0, silver, 0.29)
	for limb in 2:
		var root := pos + Vector2(-37, 12)
		var ankle := pos + Vector2(-88, 26 + limb * 2)
		stroke([root, ankle, pos + Vector2(-147, 49 + limb * 4)], gold, 2.1, 0.93)
	for plane in 2:
		var near := plane == 1
		var stretch := cos(beat + (0.0 if near else 0.41))
		var elbow := pos + Vector2(-28 if near else 4, 0.0 - 26.0 * stretch)
		var wrist := pos + Vector2(-24 if near else 54, -13.0 - 86.0 * stretch)
		var facing := -1.0 if near else 1.0
		var hue := ivory if near else silver
		var pivot := pos + Vector2(-9, 0)
		plume(pivot, wrist, 15.0, facing * 9.0, hue, rim, 0.95)
		for j in 10:
			var f := j / 9.0
			var spread := Vector2(facing * (82.0 - f * 56.0) - 34.0 * f, -14.0 - stretch * (42.0 - f * 77.0))
			spread = spread.rotated(facing * 0.13 * sin(beat - 0.44))
			var base := wrist.lerp(elbow, f * f * 0.82)
			var tip := base + spread
			plume(base, tip, 7.9 + 3.8 * f, facing * (-7.0 + 5.0 * f), black, gold if j < 4 else rim, 0.93)
			plume(pivot.lerp(elbow, 0.6), base.lerp(tip, 0.58), 9.2, -facing * 6.0, hue, rim, 0.91)
		if near:
			break
		for j in 4:
			plume(pos, pos + Vector2(-77.0 + j * 5.0, 9.0 + j * 8.0), 6.0, 4.0, black, gold, 1.0)
		plume(pos + Vector2(-62, 15), pos + Vector2(27, -3), 15.4, 1.7, ivory, rim, 1.0)
	var head := pos + Vector2(95, -45 + 3.0 * sin(beat))
	for pen in 3:
		var ink: Color = [rim, ivory, black][pen]
		curve(pos + Vector2(12, -2), pos + Vector2(67, -5), head + Vector2(-32, -3), head, ink, 10.0 - 3.0 * pen)
	dot_at(head, 8.0, ivory)
	dot_at(head + Vector2(1.3, 0.4), 5.1, black)
	stroke([head - Vector2(5, 6), head - Vector2(1, 8), head + Vector2(5, -7)], Color("f12f23"), 4.4)
	dot_at(head + Vector2(3, -1), 1.59, gold)
	plume(head + Vector2(5, 1), head + Vector2(53, -14), 1.91, 0.1, gold, rim, 0.96)
	pass


## The same jointed koi as the opening scroll return to the dial.
func draw_carp(u: float) -> void:
	var sea := Color("60dcd9") if dark else Color("167477")
	var blush := Color("f3582f")
	glow(Vector2.ZERO, 195.0, sea, 0.38)
	for i in 2:
		var theta := u * 4.7 + i * PI - 2.6
		var axis := Vector2.from_angle(theta)
		var radius := 83.0 + 59.0 * pow(2.0 * u - 1.0, 2.0)
		var size := 134.0 + sin(PI * u) * 17.0
		var ink := pearl if i == 0 else gold
		for band in 4:
			var r := radius + 23.0 + band * 12.0
			var start := theta - 2.68 + band * 0.16
			canvas.draw_arc(Vector2.ZERO, r, start, theta - 0.37 * band, 56,
				Color(sea if band % 2 == 0 else gold, alpha * 0.49), 1.36, true)
		Koi.draw_fish(canvas, axis * radius, theta + 1.06, size, u * 8.0 + i, ink, blush if i == 0 else sea, alpha)
		TaiChiGlowDrawing.draw_star(canvas, axis.rotated(0.37) * radius, 3.2, alpha)
	pass


func draw_frost(u: float) -> void:
	var ice := Color("9aeaff") if dark else Color("1b5793")
	var open := smoothstep(0.0, 0.53, u)
	var r := 58.0 + 93.0 * open
	var twist := -0.74 + 0.97 * u + 0.27 * u * u
	glow(Vector2.ZERO, r * 1.24, ice, 0.51)
	for arm in 6:
		var axis := Vector2.from_angle(arm * TAU / 6.0 + twist)
		var tip := axis * r
		plume(axis * 6.0, tip, 6.0, 0.0, ice, pearl, 0.44)
		var joint := axis * r * 0.52
		var facet := axis.rotated(PI / 6.0) * r * 0.76
		stroke([joint, facet, joint.rotated(PI / 3.0)], ice, 1.6, 0.9)
		stroke([joint * 0.79, facet * 0.65, joint.rotated(PI / 3.0) * 0.79], gold, 1.1)
		plume(facet * 0.25, facet * 0.88, 9.5, 0.0, ice, pearl, 0.51)
		for i in 3:
			var grow := smoothstep(0.1 * i, 0.29 + 0.11 * i, u)
			if grow < 0.04:
				continue
			var pivot := axis * (0.47 + i * 0.166) * r
			for direction: float in [-1.0, 1.0]:
				var end := pivot + axis.rotated(direction * PI / 3.0) * r * (0.31 - i * 0.07) * grow
				plume(pivot, end, 3.6 * grow, 0.0, ice, pearl, 0.69)
				dot_at(end, 1.88, pearl)
		TaiChiGlowDrawing.draw_star(canvas, tip, 3.4 * open, alpha)
		dot_at(facet * 1.13, 2.8, gold)
	TaiChiGlowDrawing.draw_star(canvas, Vector2.ZERO, 8.0, alpha)
	pass


func draw_sunrise(u: float) -> void:
	var sky := Color("f07136") if dark else Color("cd3823")
	var sun := Vector2(10.0, 34.0 - 151.0 * smoothstep(0.0, 0.94, u))
	glow(sun, 157.0, sky, 0.84)
	dot_at(sun, 46.0, sky)
	dot_at(sun, 42.0, sky.lerp(gold, 0.62))
	for i in 3:
		canvas.draw_arc(sun, 48.0 + i * 5.0, 0.0, TAU, 96, Color(gold, alpha * (0.86 - 0.21 * i)), 1.4, true)
	for i in 48:
		var axis := Vector2.from_angle(i * TAU / 48.0)
		var length := 66.0 + (13.0 if i % 3 == 0 else 4.0) + 6.0 * sin(i + 12.0 * u)
		stroke([sun + axis * 58.0, sun + axis * length], gold, 1.1, 0.74)
	for lane in 5:
		var edge := PackedVector2Array()
		for j in 111:
			var t := j / 110.0
			var x := (t - 0.5) * (331.0 - 8.0 * lane)
			var advance := u * 44.0 * (0.8 + 0.27 * lane) * (1.0 if lane % 2 == 0 else -1.0)
			var phase := lane * 33.0 + (x + advance) * 0.046
			var shape := 14.0 * sin(phase) + 6.5 * sin(phase * 2.18) + sin(phase * 9.0) * 2.0
			var y := 53.0 - sin(PI * t) * maxf(6.0, 96.0 + shape - lane * 18.0 - 21.0 * cos(phase * 0.6))
			edge.append(Vector2(x, y))
		var bank := edge.duplicate()
		bank.append(Vector2(0, 64))
		var color := shade.lerp(gold, 0.39 - 0.086 * lane)
		canvas.draw_colored_polygon(bank, Color(color, alpha))
		stroke(edge, gold, 1.6 + lane * 0.12, 0.94)
		stroke(edge.slice(10, 100), pearl, 0.76, 0.6)
	glow(Vector2(7, 70), 88, gold, 0.37)
	for j in 15:
		var x := sin(j * 6.92 + u * 2.64) * 22.0
		var v := Vector2(x, 58.0 + j * 4.7)
		var w := (1.0 - j * 0.064) * (146.0 + 24.0 * cos(j * 4.0 + 6.0 * u))
		stroke([v - Vector2.RIGHT * w, v + Vector2.RIGHT * w], gold, 1.3, 0.55)
	pass

## A horned dragon chases a thunder pearl. The wave passes from nape to tail,
## so the crest, belly plates and whiskers all belong to the same body.
func draw_dragon(u: float) -> void:
	var blue := Color("79b8ff") if dark else Color("324989")
	var storm := Color("534587") if dark else Color("b0a7dd")
	var body := PackedVector2Array()
	var crests := PackedVector2Array()
	var belly := PackedVector2Array()
	var pulse := (u - 0.42) * 5.9
	var head := Vector2(-22 + 34 * sin(pulse), -65 - 20 * cos(pulse))
	var orb := Vector2(97 - 26 * cos(pulse), -4 + 22 * sin(pulse))
	glow(orb, 124.0, blue, 0.63)
	glow(Vector2.ZERO, 193.0, storm, 0.45)
	for j in 101:
		var v := j * 0.01
		var angle := -PI - (v - 0.30) * (4.65 + 0.34 * sin(pulse - 2.0))
		var r := 129.0 + 15.0 * sin((v - 0.30) * PI * 4.0) * sin(pulse)
		var pos := Vector2.from_angle(angle) * Vector2(r, r * 0.91)
		if j < 30:
			pos = (head + Vector2(-18, -1)).bezier_interpolate(head + Vector2(-80, -33),
				Vector2(-129, -74), Vector2(-129, 0), v / 0.3)
		body.append(pos)
	var ribs := PackedVector2Array()
	var scales := PackedVector2Array()
	for j in body.size():
		var v := j * 0.01
		var axis := (body[mini(j + 1, 100)] - body[maxi(0, j - 1)]).normalized()
		var out := axis.orthogonal()
		var width := (23.0 + 4.0 * sin(9.3 * v - pulse)) * (1.0 - pow(v, 2.3)) + 1.0
		var pos := body[j]
		var top := pos + out * width
		crests.append(top)
		belly.append(pos - out * width * 0.74)
		ribs.append(belly[j])
		ribs.append(top)
		if j % 3 == 0:
			var barb := out * (0.58 + 0.16 * sin(36.0 * v - pulse))
			plume(pos + out * width * 0.74, top + (barb + axis * 1.1) * width, width * 0.24, width * 0.23, storm, gold, 0.94)
	canvas.draw_multiline(ribs, Color(shade, alpha), 7.2, true)
	ribs.clear()
	for j in range(0, 100, 2):
		var pos := body[j]
		var width := pos.distance_to(crests[j])
		var out := (crests[j] - pos).normalized()
		var axis := -out.orthogonal()
		if width > 3.3:
			var inner := pos - out * width * 0.26
			ribs.append(belly[j])
			ribs.append(inner + axis * 2.6)
			for k in 3:
				var scale := inner + out * width * (k * 0.41) + axis * (3.0 if k == 1 else 0.0)
				var bump := scale + out * width * 0.39
				var a := scale
				for tick in range(1, 5):
					var t := tick * 0.25
					var b := scale.lerp(bump, t) + axis * 16.0 * t * (1.0 - t)
					scales.append(a)
					scales.append(b)
					a = b
	canvas.draw_multiline(ribs, Color(gold, alpha * 0.84), 1.76, true)
	canvas.draw_multiline(scales, Color(blue, alpha * 0.94), 1.36, true)
	stroke(crests, gold, 2.25)
	stroke(belly, gold, 1.81)
	for j in 3:
		var end := body[-1] + Vector2(-33.0 + 21.0 * j, -49.0 + j * 9.0)
		plume(body[92], end, 5.0, 14.0, storm, gold, 0.92)
	var pearl_size := 17.0 + 4.1 * sin(8.2 * u)
	dot_at(orb, pearl_size, blue, 0.83)
	canvas.draw_arc(orb, pearl_size + 6.0, 0, TAU, 48, Color(gold, alpha), 1.8, true)
	TaiChiGlowDrawing.draw_star(canvas, orb, 6.5, alpha)
	for j in 3:
		var start := orb + Vector2.from_angle(j * TAU / 3 + pulse) * pearl_size
		var end := body[25 + j * 29]
		var bolt := PackedVector2Array()
		for k in 15:
			var t := k / 14.0
			var jump := sin(244.0 * t + 2.76 * j + 5.0 * u) * t * (1.0 - t)
			bolt.append(start.lerp(end, t) + Vector2(29, 58) * jump)
		stroke(bolt, blue, 4.9, 0.32)
		stroke(bolt, pearl, 1.37, 0.98)
	draw_dragon_head(head, pulse, storm)
	pass


func draw_dragon_head(head: Vector2, pulse: float, storm: Color) -> void:
	for i in 2:
		var base := head + Vector2(-32 + 24 * i, -13)
		var tip := base + Vector2(-52 + 27 * i, -64 - 11 * i)
		var elbow := base + Vector2(-14 + 10 * i, -27)
		stroke([base, elbow, elbow + Vector2(-24, -10), tip], gold, 3.6)
		stroke([elbow, elbow + Vector2(4, -11), elbow + Vector2(2, -31)], gold, 2.8)
		stroke([elbow + Vector2(-24, -10), elbow + Vector2(-41, -23)], gold, 2.8)
	for j in 10:
		var f := j / 9.0
		var base := head + Vector2(-18, -23 + 51 * f)
		var tip := head + Vector2(-87.0 + 68.0 * f * f, -38 + f * 125 + sin(j + pulse) * 8.0)
		plume(base, tip, 9.0, -13.0, storm, gold, 0.96)
	var jaw := PackedVector2Array([Vector2(-49, 1), Vector2(-18, -31), Vector2(8, -29), Vector2(27, -10),
		Vector2(51, -4), Vector2(64, -13), Vector2(77, 2), Vector2(58, 12), Vector2(16, 11),
		Vector2(35, 29), Vector2(61, 30), Vector2(43, 40), Vector2(4, 32), Vector2(-21, 22)])
	for j in jaw.size():
		jaw[j] += head
	canvas.draw_colored_polygon(jaw, Color(shade, alpha))
	stroke(jaw, gold, 2.9)
	var eye := head + Vector2(9, -4)
	plume(head - Vector2(9, 11), head + Vector2(20, -5), 7.0, 4.0, gold, pearl, 1.0)
	dot_at(eye, 4.5, shade)
	dot_at(eye + Vector2(2, 0), 1.9, pearl)
	dot_at(head + Vector2(62, -2), 3.6, gold)
	plume(head + Vector2(48, 10), head + Vector2(45, 23), 3.2, -1.0, gold, pearl, 0.96)
	for j in 3:
		var start := head + Vector2(38 + j * 12, 4)
		var tip := head + Vector2(7 - 29 * j, 89.0 + 26.0 * cos(pulse + j))
		curve(start, head + Vector2(171, 37 - j * 12), tip + Vector2(48, -58), tip, gold if j != 1 else pearl, 1.92 - j * 0.42)
	pass


## The phoenix opens from the shoulders. Each row of coverts uncurls a
## little later and each long tail feather ends in a moving eye of gold.
func draw_phoenix(u: float) -> void:
	var fire := Color("fa4521") if dark else Color("cd200e")
	var sun := Color("ffb41b") if dark else Color("d7650f")
	var spread := 0.28 + 0.72 * smoothstep(0.0, 0.49, u)
	var pitch := -0.31 + 0.82 * sin(u * PI)
	var root := Vector2(0, 63.0 - 146.0 * u)
	glow(root, 186.0, fire, 0.69)
	for k in 9:
		var j := (k - 4.0) / 4.0
		var drift := sin(7.0 * u + k * 0.74) * 14.0
		var tip := root + Vector2(121 * j * spread + drift, 172.0 - 108.0 * j * j + 11.0 * cos(k * 3.1))
		var bend := j * 12.0 + 13.0 * cos(k * 0.46 + u * 9.8)
		plume(root, tip, 7.0 + 3.2 * sin(k), bend, fire, sun, 0.82)
		var axis := tip - root
		var eye := root.lerp(tip, 0.92) + axis.normalized().orthogonal() * (4.0 * 0.92 * 0.08) * bend
		glow(eye, 22.0, sun, 0.59)
		dot_at(eye, 3.1, gold)
	for lane: float in [-1.0, 1.0]:
		var elbow := root + Vector2(lane * 50.0 * spread, -62.0 * pitch)
		var wrist := root + Vector2(lane * 82.0 * spread, -91.0 * pitch - 5.0)
		for k in 14:
			var f := k / 13.0
			var from := root.lerp(wrist, 0.91 - f * 0.8)
			var reach := (154.0 + 35.0 * sin(f * 4.64) - 47.0 * f) * spread
			var end := root + Vector2(lane * reach, -113.0 * pitch - 51.0 + f * 159.0 + 8.0 * sin(6.1 * u - f * 3.2))
			plume(from, end, 9.4 + 2.0 * sin(k), lane * 24.0, fire, gold, 0.89)
			plume(root, end.lerp(from, 0.47), 12.0, -lane * 7.0, sun, pearl, 0.93)
		curve(root, elbow, wrist, wrist + Vector2(lane * 52, -53.0 + 21.0 * sin(7.7 * u)), gold, 3.1)
		plume(root, elbow + Vector2(0, -22), 12.0, -lane * 9.0, fire, gold, 1.0)
	plume(root + Vector2(0, 52), root - Vector2(4, 46), 15.9, 4.0, sun, pearl, 1.0)
	var head := root + Vector2(6, -91.0 - 10.0 * pitch)
	curve(root + Vector2(0, -28), root + Vector2(0, -64), head + Vector2(-34, 12), head, gold, 9.4)
	for i in 5:
		curve(head, head + Vector2(-15, -29), head + Vector2(-45, 4), head - Vector2(24 + i * 7, 44 - i * 10), gold, 1.75)
	dot_at(head, 10, gold)
	dot_at(head + Vector2(3, -2), 2.8, shade)
	plume(head + Vector2(6, -3), head + Vector2(26, 2), 3.8, -3, sun, pearl, 1.0)
	glow(root, 64, sun, 0.66)
	TaiChiGlowDrawing.draw_star(canvas, root, 4.8, alpha)
	pass


## Start at the waterline. The inner petals open last, keeping the calyx
## fixed while the spotlight moves upwards with the emerging seed.
func draw_lotus(u: float) -> void:
	var rose := Color("fc5568") if dark else Color("c9223a")
	var jade := Color("6bd9c6") if dark else Color("107878")
	var root := Vector2(0, 66.0 - 15.0 * u)
	var open := smoothstep(0.03, 0.7, u)
	glow(root - Vector2(0, 62), 167, rose, 0.46)
	for ring in 4:
		var points := PackedVector2Array()
		var size := 55.0 + ring * 29.0 + 28.0 * u
		for j in 91:
			var theta := j * TAU / 90.0
			points.append(root + Vector2(0, 19) + Vector2.from_angle(theta) * Vector2(size, size * 0.21))
		stroke(points, jade, 1.48, 0.86 - 0.13 * ring)
	for row in 3:
		var count := 7 - row * 2
		for j in count:
			var f := float(j) / (count - 1) * 2.0 - 1.0
			var angle := f * (0.31 + open * 1.08 + row * 0.087)
			var reach := 163.0 - row * 42.0 - 18.0 * absf(f)
			var tip := root + Vector2.UP.rotated(angle) * reach
			var edge := gold.lerp(pearl, 0.79 - row * 0.26)
			plume(root, tip, 33.0 - 6.0 * row, -f * (31.0 - 5.0 * row), rose, edge, 0.77)
			glow(tip, 28.0, rose, 0.41)
	for signum: float in [-1.0, 1.0]:
		plume(root, root + Vector2(signum * 124, -4.0 * open), 12, signum * 4, jade, gold, 0.91)
	var bud := root - Vector2(0, 31.0 + 63.0 * open + 131.0 * smoothstep(0.57, 1.0, u))
	glow(bud, 51.0, gold, 0.85)
	TaiChiGlowDrawing.draw_star(canvas, bud, 6.7, alpha)
	pass


## The last lotus turns face up. Seven changes of scene have carried us to
## this point. Now each of the eight petals unfolds to a compass bearing.
func draw_bloom(view: Control, time: float, split: float) -> void:
	if time <= -0.61 or time >= 2.1:
		return
	canvas = view
	dark = ThemeColor.is_dark_theme()
	pearl = TaiChiGlowDrawing.rice_paper()
	gold = TaiChiGlowDrawing.gold()
	alpha = smoothstep(-0.61, 0.11, time) * (1.0 - smoothstep(1.21, 2.04, time))
	var lift := smoothstep(-0.59, 0.85, time)
	var unfurl := smoothstep(0.36, 1.82, time)
	var spin := -1.49 * (1.0 - smoothstep(-0.63, 1.76, time))
	var side := minf(view.size.x, view.size.y)
	var plane := Vector2(1.0, 0.43 + 0.57 * smoothstep(-0.52, 0.72, time))
	canvas.draw_set_transform(view.size * 0.5, 0.0, plane * side / 1000.0)
	var rose := Color("fc716d") if dark else Color("d53046")
	var blue := Color("51cfe1") if dark else Color("176da1")
	var radius := lerpf(37.0, 168.0, lift)
	for i in 8:
		var axis := Vector2.from_angle(i * PI / 4.0 + spin)
		var next := axis.rotated(PI / 8.0)
		var root := axis * (18.0 + 143.0 * unfurl)
		var reach := lerpf(radius, lerpf(340.0, 275.0, split), unfurl)
		var end := axis * reach
		var fold := 1.0 - 0.66 * unfurl
		var tip := next * (radius + 29.0)
		var tint := rose.lerp(blue, unfurl)
		plume(next * (radius * 0.11 + 96.0 * unfurl), tip, radius * 0.21 * fold, 9.0 * fold, blue, gold, 0.38)
		plume(root, end, radius * 0.28 * fold, -21.0 * fold, tint, gold, 0.66)
		glow(end, 64.0, gold, 0.67)
		TaiChiGlowDrawing.draw_star(canvas, end, 4.3, alpha)
		var inner := Vector2.from_angle(i * PI / 4.0 - spin * 0.61)
		plume(inner * (12.0 + 78.0 * unfurl), inner * (radius * 0.68 + 81.0 * unfurl),
			radius * 0.157 * fold, 16.0 * fold, rose, pearl, 0.77)
	var seed := 1.0 - smoothstep(0.96, 1.61, time)
	glow(Vector2.ZERO, 127, gold, seed * 0.66)
	TaiChiGlowDrawing.draw_star(canvas, Vector2.ZERO, 13.0, alpha * seed)
	canvas.draw_set_transform(Vector2.ZERO)
	pass
