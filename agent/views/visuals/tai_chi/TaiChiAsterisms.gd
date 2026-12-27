extends RefCounted

## Seven moving lights trace each of four celestial guardians. The stylized
## animals are a visual interlude above the four two-line figures, whose
## names and encoded order stay independent of the paintings.
const TINTS := [Color("ff9054"), Color("e1e6ff"), Color("58ecbc"), Color("72beff")]
const INKS := [Color("b32f10"), Color("484585"), Color("027056"), Color("133e85")]
const STARS := [
	[Vector2(-79, -33), Vector2(-42, -13), Vector2(-8, -29), Vector2(44, -23), Vector2(84, -42), Vector2(7, 13), Vector2(-32, 53)],
	[Vector2(-88, -36), Vector2(-50, -9), Vector2(-32, 29), Vector2(-8, -17), Vector2(36, -12), Vector2(62, -22), Vector2(89, 28)],
	[Vector2(-69, -23), Vector2(-31, -27), Vector2(-15, 23), Vector2(25, 25), Vector2(36, -17), Vector2(67, -11), Vector2(94, 22)],
	[Vector2(-73, 2), Vector2(-44, -26), Vector2(0, -31), Vector2(38, -17), Vector2(75, 4), Vector2(39, 34), Vector2(-34, 36)],
]
const CURVE_STEPS := 16
var contour := PackedVector2Array()
var light_profile := PackedColorArray()
var ink_profile := PackedColorArray()
var canvas: Control
var ink: Color
var light: Color
var shade: Color
var alpha := 0.0
var pen := 1.0


## The backdrop uses the same four positions and envelopes as the line art.
static func aspect_ratio(view: Vector2) -> float:
	return smoothstep(0.8, 1.55, view.x / view.y)


static func guardian_center(view: Vector2, index: int, time: float) -> Vector2:
	var u := time - 6.13 - index * 0.287
	var form := smoothstep(0.0, 0.92, u)
	var drift := sin(index * 14.36 + u * 2.12)
	var aspect := aspect_ratio(view)
	var scale := guardian_scale(view)
	var y := lerpf(0.119, 0.086, aspect)
	y -= 0.022 * (1.0 - smoothstep(180.0, 375.0, view.y)) * (1.0 - aspect)
	var pos := view * Vector2(0.5 + (index - 1.5) * lerpf(0.237, 0.19, aspect), y)
	pos.y += scale * (drift * 3.2 + 7.5 * (1.0 - form))
	return pos


static func guardian_scale(view: Vector2) -> float:
	return minf(view.x * 0.207, view.y * 0.253) / 208.0


static func depart(index: int, time: float) -> float:
	return smoothstep(9.44 + index * 0.53, 10.52 + index * 0.53, time)


static func aura(view: Vector2, time: float) -> PackedVector4Array:
	var centers := PackedVector4Array()
	var side := minf(view.x, view.y)
	for index in 4:
		var u := time - 6.13 - index * 0.287
		var glow := smoothstep(0.12, 0.76, u) * (1.0 - depart(index, time))
		var point := (guardian_center(view, index, time) - view * 0.5) / side
		centers.append(Vector4(point.x, point.y, guardian_scale(view) * 106.0 / side, glow))
	return centers


func draw(view: Control, flow: TaiChiEvolutionFlow) -> void:
	if flow.elapsed < 2.32 or flow.elapsed > 12.92:
		return
	canvas = view
	var day := not ThemeColor.is_dark_theme()
	shade = Color("fdf6e8") if day else Color("071325")
	if flow.elapsed < 6.74:
		draw_orbits(flow)
	if flow.elapsed < 6.12:
		return
	for i in 4:
		ink = INKS[i] if day else TINTS[i]
		light = ink.lerp(TaiChiGlowDrawing.rice_paper(), 0.61)
		draw_guardian(flow, i)
	pass


func draw_orbits(flow: TaiChiEvolutionFlow) -> void:
	var time := flow.elapsed
	var side := minf(canvas.size.x, canvas.size.y)
	var rise := smoothstep(2.45, 3.66, time)
	for index in 2:
		var origin := flow.sky_position(canvas.size, index)
		var settle := flow.descent(index)
		var radius := 0.083 * side * (0.18 + 0.82 * rise) * (1.0 - settle * 0.74)
		var tint := flow.Lineage.metal(index == 0)
		var direction := -1.0 if index == 0 else 1.0
		var reveal := rise * (1.0 - smoothstep(0.65, 1.0, settle))
		if reveal <= 0.0:
			continue
		for ring in 2:
			var phi := direction * (time * 0.54 + 0.41 + ring * 1.07)
			var points := PackedVector2Array()
			var colors := PackedColorArray()
			for sample in 97:
				var theta := TAU * sample / 96.0 + time * (1.3 + ring * 0.62)
				var offset := Vector2(cos(theta) * (1.93 + ring * 0.25), sin(theta) * (0.46 + 0.16 * sin(time * 2.0)))
				var point := origin + offset.rotated(phi) * radius
				var visible := smoothstep(0.94, 1.02, offset.length()) if offset.y < 0.0 else 1.0
				var opacity := visible * reveal
				points.append(point)
				colors.append(Color(tint, opacity * (0.43 + 0.29 * sin(theta))))
				if sample % 24 == 0 and sample < 96:
					TaiChiGlowDrawing.draw_star(canvas, point, maxf(0.83, side * 0.0027), opacity)
			canvas.draw_polyline_colors(points, colors, maxf(0.78, side * 0.0014), true)
	pass


func draw_guardian(flow: TaiChiEvolutionFlow, index: int) -> void:
	var view := canvas.size
	var time := flow.elapsed
	var u := time - 6.13 - index * 0.287
	var exit := depart(index, time)
	if u <= 0.0 or exit >= 1.0:
		return
	var form := smoothstep(0.0, 0.92, u)
	var scale := guardian_scale(view)
	pen = maxf(1.0, 0.57 / scale)
	var pos := guardian_center(view, index, time)
	var center := flow.node_position(view, 2, index)
	var source := flow.node_position(view, 1, index >> 1)
	alpha = smoothstep(0.28, 0.91, u) * (1.0 - smoothstep(0.0, 0.59, exit))
	var phase := u * 2.61 + index * 0.56
	if alpha > 0.0:
		# All feather, scale and shell outlines share these two tapers.
		contour.resize(CURVE_STEPS + 1)
		light_profile.resize(CURVE_STEPS + 1)
		ink_profile.resize(CURVE_STEPS + 1)
		for j in CURVE_STEPS + 1:
			var t := float(j) / CURVE_STEPS
			var weight := alpha * (0.93 - t * t * t * 0.54)
			light_profile[j] = Color(light, weight)
			ink_profile[j] = Color(ink, weight)
		canvas.draw_set_transform(pos, 0.0, Vector2.ONE * scale)
		TaiChiGlowDrawing.draw_halo(canvas, Vector2.ZERO, 110.0, Color(shade, alpha * 0.95))
		TaiChiGlowDrawing.draw_halo(canvas, Vector2.ZERO, 93.0, Color(ink, alpha * 0.41))
		match index:
			0:
				vermilion_bird(phase)
			1:
				white_tiger(phase)
			2:
				azure_dragon(phase)
			3:
				black_tortoise(phase)
		canvas.draw_set_transform(Vector2.ZERO)
		var wake := smoothstep(0.10, 0.66, flow.item_progress(flow.row_progress(2), index, 4))
		var connection := wake * (1.0 - exit)
		if connection > 0.0:
			var foot := center - Vector2.DOWN * (flow.name_offset(view) + flow.name_size(view) * 0.93)
			var origin := pos + Vector2.DOWN * (42.0 * scale)
			var control := Vector2(origin.x, foot.y).lerp(origin, 0.42)
			var line := PackedVector2Array()
			for j in 24:
				line.append(origin.bezier_interpolate(control, Vector2(foot.x, control.y), foot, j / 23.0 * wake))
			canvas.draw_polyline(line, Color(ink, connection * alpha * 0.52), 1.05, true)
			TaiChiGlowDrawing.draw_star(canvas, line[-1], maxf(0.79, scale * 2.44), connection * alpha)
	# A constellation rises out of a single seal and divides into two
	# showers. The streams finish on the correct pair of trigrams.
	var previous := Vector2.ZERO
	for j in 7:
		var anchor: Vector2 = STARS[index][j]
		var star := pos + (anchor + Vector2(1.5 * cos(j + phase), 3.7 * sin(j + phase))) * scale
		var point := source.lerp(star, form)
		var target := flow.node_position(view, 3, 2 * index + j % 2)
		var travel := smoothstep(j * 0.036, 0.78 + j * 0.036, exit)
		point = point.lerp(target, travel)
		var f := sin(PI * form) + sin(PI * travel)
		point.x += scale * f * 31.0 * sin(1.9 * j + index)
		var energy := smoothstep(0.022, 0.31, form) * (1.0 - smoothstep(0.61, 1.0, travel))
		if j > 0:
			canvas.draw_line(previous, point, Color(ink, energy * (1.0 - exit) * 0.41), maxf(0.83, scale * 0.88), true)
		var size := maxf(0.71, scale * (2.24 + 0.64 * sin(phase + j)))
		TaiChiGlowDrawing.draw_halo(canvas, point, size * 6.4, Color(ink, energy * 0.67))
		TaiChiGlowDrawing.draw_bead(canvas, point, size, Color(light, energy))
		previous = point
	pass


func line(points: Array, width: float = 1.6, strength: float = 1.0, color: Color = light) -> void:
	canvas.draw_polyline(PackedVector2Array(points), Color(color, strength * alpha), width * pen, true)
	pass


func curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, width: float = 1.46, color: Color = light) -> void:
	var colors := light_profile if color == light else ink_profile
	for j in CURVE_STEPS + 1:
		contour[j] = a.bezier_interpolate(b, c, d, float(j) / CURVE_STEPS)
	canvas.draw_polyline_colors(contour, colors, width * pen, true)
	pass


func pupil(point: Vector2, radius: float) -> void:
	TaiChiGlowDrawing.draw_halo(canvas, point, radius * 5.0, Color(ink, alpha))
	TaiChiGlowDrawing.draw_bead(canvas, point, radius, Color(light, alpha))
	pass


## Spread the primaries one by one from the wrist. The support spars move
## first, then the flight feathers and the three long tail streamers.
func vermilion_bird(phase: float) -> void:
	var beat := 9.4 * sin(phase * 1.28)
	for side: float in [-1.0, 1.0]:
		var root := Vector2(side * 5.0, -3.0)
		var wrist := Vector2(side * 38.0, -25.0 + beat * 0.46)
		var tip := Vector2(side * 93.0, -47.0 + beat - side * 4.0)
		curve(root, Vector2(side * 16.0, -12.0), Vector2(side * 28.0, wrist.y - 5.0), wrist, 2.64)
		curve(wrist, wrist + Vector2(side * 18.0, 2.0), tip + Vector2(-side * 16.0, 14.0), tip, 2.17)
		for j in 8:
			var k := j / 7.0
			var quill := wrist.lerp(root, k * 0.97) + Vector2.DOWN * 4.0
			var edge := tip + Vector2(-side * k * (43.0 + k * 25.0), k * (97.0 - 17.0 * k - beat))
			var arc := Vector2(side * 16.0, 10.0 + 7.0 * cos(k * 3.0))
			curve(quill, quill + arc * 1.54, edge - Vector2(side * 10.0, 1.0), edge, 1.97 - k * 0.9)
			curve(edge, edge - Vector2(side * 9.0, -11.0), quill + arc + Vector2.DOWN * 5.0, quill, 1.16, ink)
		curve(root, Vector2(19.0 * side, 4.0), Vector2(10.0 * side, 13.0), Vector2(0.0, 15.0), 1.88)
		curve(Vector2(0, -7), Vector2(21.0 * side, -14), wrist + Vector2(0, 18), wrist, 1.72, ink)
	for j in range(-2, 3):
		var move := sin(phase - j * 0.52) * 6.0
		var end := Vector2(j * 21.0 - 7.0 + move, 63.0 - absf(j) * 6.6)
		curve(Vector2(j * 3.0, 11), Vector2(j * 9.0 + move, 28), end + Vector2(-move, -4.0), end, 1.88)
		curve(end, end + Vector2(-4, 4), end + Vector2(9, -3), end + Vector2(3, -10), 1.43, ink)
	curve(Vector2(-4, 6), Vector2(-23, -6), Vector2(11, -14), Vector2(-8, -32), 2.51)
	curve(Vector2(4, 6), Vector2(-8, -4), Vector2(23, -17), Vector2(-5, -34), 1.83)
	line([Vector2(-2, -22), Vector2(-9, -26), Vector2(-23, -27), Vector2(-13, -31), Vector2(-8, -35), Vector2(0, -32)])
	for j in 3:
		curve(Vector2(-7, -32), Vector2(-4, -42), Vector2(10 + j * 4, -33), Vector2(13 + j * 6, -49 + j * 3), 1.65)
	pupil(Vector2(-8, -30), 1.95)
	pass


## A bounding tiger. Its rear feet tuck in as the leading paw reaches out.
func white_tiger(phase: float) -> void:
	var reach := sin(phase * 1.3)
	var hip := Vector2(-39.0, -13.0 - reach * 2.0)
	var shoulder := Vector2(31, -18)
	curve(hip, Vector2(-66, -4), Vector2(-56, -54), Vector2(-84, -42), 3.18)
	curve(Vector2(-84, -42), Vector2(-98, -36), Vector2(-81, -25), Vector2(-73, -36), 2.36)
	curve(hip, Vector2(-20, -30), Vector2(13, -6), shoulder, 2.86)
	curve(shoulder, Vector2(53, -36), Vector2(72, -36), Vector2(78, -18), 2.36)
	line([Vector2(73, -26), Vector2(78, -15), Vector2(89, -8), Vector2(81, -1), Vector2(65, -5),
		Vector2(82, 3), Vector2(73, 8), Vector2(58, 3), Vector2(42, 5)], 1.84)
	line([Vector2(52, -27), Vector2(48, -38), Vector2(58, -35), Vector2(64, -31)], 1.77)
	line([Vector2(70, -30), Vector2(77, -36), Vector2(76, -26)], 1.8)
	line([Vector2(58, -24), Vector2(68, -19), Vector2(58, -13), Vector2(65, -9)], 1.4, 0.87, ink)
	pupil(Vector2(71, -16), 2.38)
	curve(Vector2(77, -7), Vector2(69, -2), Vector2(59, -5), Vector2(56, -9), 1.24)
	curve(Vector2(-31, 1), Vector2(-8, -4), Vector2(8, 23), Vector2(34, 3), 2.27)
	for j in 7:
		var x := -34.0 + 10.0 * j
		var y := -16.0 + 1.6 * sin(x * 0.14)
		line([Vector2(x - 1.0, y), Vector2(x + 4.5, y + 6.3), Vector2(x + 2.0, y + 13.0 + 4.5 * sin(j * 1.6)), Vector2(x + 0.2, y + 7.5)], 1.45, 0.96, ink)
	for j in 2:
		var root := hip + Vector2(j * 19, j * 4)
		var back := Vector2(-78.0 + j * 39 + reach * (6.5 - j * 12.0), 28.0 + j * 9 - reach * 3.0)
		curve(root, root + Vector2(-19, 1), root + Vector2(-5, 23), back + Vector2(2, -7), 2.36)
		curve(root + Vector2(11, 5), root + Vector2(21, 23), back + Vector2(28, -9), back + Vector2(8, -2), 1.91)
		line([back + Vector2(2, -7), back + Vector2(-2, 0), back + Vector2(-1, 4), back + Vector2(13, 4), back + Vector2(11, 0), back + Vector2(8, -2)])
		var front := Vector2(83.0 - j * 36 + reach * (6.5 - j * 12.0), 23.0 + j * 17 - reach * 3.0)
		var joint := shoulder + Vector2(8 - j * 15, 9 + j * 3)
		curve(joint, joint + Vector2(-5, 25), front - Vector2(13, 15), front, 2.23)
		curve(joint - Vector2(8, 1), joint + Vector2(-15, 27), front - Vector2(25, 8), front - Vector2(8, 0), 1.62)
		line([front, front + Vector2(5, 1), front + Vector2(7, 6), front + Vector2(-6, 6), front + Vector2(-8, 0)], 1.97)
		for k in 3:
			var p := joint.lerp(front, 0.53 + k * 0.12)
			line([p + Vector2(-8, 4), p + Vector2(-3, -1)], 1.6, 0.88, ink)
	pass


## A variable-width spine keeps the belly, the dorsal spines and both
## articulated legs attached to the same traveling wave.
func dragon_spine(u: float, phase: float) -> Vector2:
	return Vector2(-49.0 + u * 142.0, -26.0 * cos(9.55 * u - 0.11 + 0.36 * sin(phase - u * 5.3)))


func azure_dragon(phase: float) -> void:
	var belly := PackedVector2Array()
	var back := PackedVector2Array()
	var mane := PackedVector2Array()
	for j in 73:
		var u := j / 72.0
		var pos := dragon_spine(u, phase)
		var dir := pos.direction_to(dragon_spine(u + 0.001, phase))
		# Blend toward vertical through the tight turns, where the radius
		# of curvature is smaller than the height of a dorsal spine.
		var across := dir.orthogonal().lerp(Vector2.UP * 1.42, 0.61)
		var normal := across * (1.0 - u * u) * 7.2
		back.append(pos + normal)
		belly.append(pos - normal)
		if j % 3 == 0:
			mane.append(pos + normal * 1.05)
			mane.append(pos + normal * 1.91 + Vector2(7.4, 3.5 * dir.y))
			line([pos + normal * 0.76, pos - dir * 3.8, pos - normal * 0.82], 1.2, 0.84, ink)
		if j == 15 or j == 49:
			var flip := -1.0 if j == 15 else 1.0
			var elbow := pos + Vector2(flip * 10.0, 19.0 + 3.0 * cos(phase))
			var claw := elbow + Vector2(-16.0 * flip, 8.0)
			line([pos, elbow, claw], 2.78)
			for k in 3:
				line([claw, claw + Vector2((k - 1) * 7, 6), claw + Vector2((k - 1) * 9 - 2, 11)], 1.54)
	canvas.draw_polyline(back, Color(light, alpha), 2.05 * pen, true)
	canvas.draw_polyline(belly, Color(light, alpha), 1.72 * pen, true)
	canvas.draw_polyline(mane, Color(ink, alpha), 1.3 * pen, true)
	var head := dragon_spine(0.0, phase)
	line([head + Vector2(1, -7), Vector2(-61, -38), Vector2(-70, -31), Vector2(-79, -24), Vector2(-88, -26),
		Vector2(-92, -18), Vector2(-86, -12), Vector2(-66, -17), Vector2(-84, -7), Vector2(-72, -4), head + Vector2(2, 7)], 2.13)
	for j in 2:
		var horn := Vector2(-67 + j * 10, -32)
		line([horn, horn + Vector2(4, -13 + j * 4), horn + Vector2(15, -14), horn + Vector2(22, -24 + j * 7)], 2.13)
		line([horn + Vector2(6, -13 + j * 4), horn + Vector2(15, -22)], 1.34)
	for j in 4:
		curve(Vector2(-62, -26), Vector2(-36, -31 + j * 11), Vector2(-60, -12), Vector2(-29, -19 + j * 12), 1.73, ink)
	curve(Vector2(-87, -17), Vector2(-102, 12), Vector2(-59, 43), Vector2(-46, 13 + sin(phase) * 12.0), 1.65)
	curve(Vector2(-80, -16), Vector2(-73, 5), Vector2(-102, 16), Vector2(-83, 35 + cos(phase) * 8.0), 1.27)
	pupil(Vector2(-69, -25), 2.37)
	pass


## The serpent winds behind the shell, crosses its rim and raises its
## head. The segments of the carapace follow the curve of the dome.
func black_tortoise(phase: float) -> void:
	var neck := Vector2(43.0 + 6.0 * sin(phase), -42.0 + 3.0 * cos(phase))
	var face := neck + Vector2(-23, 5)
	curve(neck, neck + Vector2(32, -5), Vector2(76, -3), Vector2(36, 8), 2.87)
	curve(neck, neck + Vector2(21, 2), Vector2(60, -7), Vector2(33, 1), 1.68)
	line([neck, face + Vector2(9, -8), face, face + Vector2(11, 3), neck + Vector2(0, 6)], 1.78)
	pupil(face + Vector2(10, -3), 1.72)
	curve(Vector2(-57, 7), Vector2(-39, -46), Vector2(30, -42), Vector2(52, 7), 2.75)
	curve(Vector2(-57, 7), Vector2(-22, 20), Vector2(29, 17), Vector2(52, 7), 2.13)
	curve(Vector2(-57, 7), Vector2(-22, 36), Vector2(29, 34), Vector2(52, 7), 1.73)
	for j in range(-2, 3):
		var pos := Vector2(-3 + j * 17, -11 + j * j * 3)
		var angle := j * 0.29
		var path := PackedVector2Array()
		for k in 7:
			var theta := TAU * k / 6.0
			var p := Vector2(9.8 * sin(theta), 11.0 * cos(theta)).rotated(angle)
			path.append(pos + p)
		canvas.draw_polyline(path, Color(light, alpha * 0.92), 1.38 * pen, true)
		line([path[0], Vector2(path[0].x * 1.19, 13 - j * j)], 1.56, 0.82, ink)
		line([path[3], Vector2(path[3].x * 0.86, -30 + j * j * 4)], 1.66, 0.93, ink)
	for side: float in [-1.0, 1.0]:
		var leg := Vector2(side * 29.0, 21.0)
		var toe := leg + Vector2(side * (9.0 + 3.6 * sin(phase * side)), 17.0)
		curve(leg, leg + Vector2(0, 13), toe, toe + Vector2(17.0 * side, 2.0), 1.94)
		curve(leg + Vector2(side * 14.0, -6.0), toe, toe + Vector2(side * 13.0, -9.0), toe + Vector2(side * 17.0, 2.0), 2.46)
		for k in 3:
			line([toe + Vector2(side * (6.0 + k * 4), -4), toe + Vector2(side * (9.0 + k * 4), 2)], 1.38)
	curve(Vector2(-45, 9), Vector2(-75, 28), Vector2(-61, -5), Vector2(-84, 7), 2.24)
	curve(Vector2(-84, 7), Vector2(-85, -11), Vector2(-64, -12), Vector2(-53, 2), 2.13)
	line([Vector2(-85, 7), Vector2(-77, 5), Vector2(-72, 9)])
	pupil(Vector2(-76, -1), 2.33)
	curve(Vector2(71, -21), Vector2(94, 20), Vector2(36, 11), Vector2(22, 4), 2.29, ink)
	curve(Vector2(22, 4), Vector2(-25, -16), Vector2(2, 56), Vector2(68, 32), 2.23)
	curve(Vector2(22, 10), Vector2(-10, -1), Vector2(13, 46), Vector2(68, 32), 1.19, ink)
	pass
