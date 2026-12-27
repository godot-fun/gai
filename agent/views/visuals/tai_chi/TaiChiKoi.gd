extends RefCounted

## Two fish swim the same path half a turn apart. Their pond closes into the
## interval between the disc and its first ring as the eight trigrams settle.
const JOINTS := 24
const RAYS := 9


static func draw_pair(canvas: Control, time: float, gather: float, opacity: float) -> void:
	if opacity <= 0.0:
		return
	var side := minf(canvas.size.x, canvas.size.y)
	var center := canvas.size * Vector2(0.5, lerpf(0.805, 0.5, gather))
	var orbit := Vector2(minf(canvas.size.x * 0.29, side * 0.48), side * 0.088).lerp(Vector2.ONE * side * 0.184, gather)
	var length := side * lerpf(0.16, 0.079, gather)
	var gold := TaiChiGlowDrawing.gold()
	var pearl := TaiChiGlowDrawing.rice_paper()
	for index in 2:
		var angle := time * 0.48 + gather * 0.8 + PI * index
		var head := center + Vector2.from_angle(angle) * orbit
		var heading := (Vector2.from_angle(angle + PI * 0.5) * orbit).angle()
		var phase := time * 4.6 + index * 1.33
		var tint := pearl if index == 0 else gold
		var accent := Color("dd6041") if index == 0 else ThemeColor.accent_theme_color()
		draw_wake(canvas, center, orbit, angle, length, time, Color(tint, opacity))
		draw_fish(canvas, head, heading, length, phase, tint, accent, opacity)
	pass


static func draw_wake(canvas: Control, center: Vector2, orbit: Vector2, angle: float, length: float, time: float, tint: Color) -> void:
	for lane: float in [-1.0, 1.0]:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for step in 40:
			var u := float(step) / 39.0
			var bearing := angle - u * 1.58
			var offset := lane * length * (0.045 + u * 0.15 + 0.044 * sin(11.0 * u - time * 2.4))
			var pos := center + Vector2.from_angle(bearing) * (orbit + Vector2.ONE * offset)
			var strength := u * (1.0 - u) * tint.a
			points.append(pos)
			colors.append(Color(tint, strength * 0.85))
			if step % 5 == 1:
				canvas.draw_circle(pos, maxf(0.65, length * 0.011), Color(tint, strength * 1.9), true, -1.0, true)
		canvas.draw_polyline_colors(points, colors, 1.0, true)
	pass


## Integrating the spine at equal intervals preserves body length throughout
## a tail stroke. The wave travels from the gills towards the caudal fin.
static func draw_fish(canvas: Control, head: Vector2, heading: float, length: float, phase: float, tint: Color, accent: Color, alpha: float) -> void:
	var spine := PackedVector2Array()
	var edges := PackedVector2Array()
	var pos := head
	var axis := Vector2.from_angle(heading)
	for joint in JOINTS + 1:
		var u := float(joint) / JOINTS
		axis = Vector2.from_angle(heading - u * 0.49 + sin(phase - u * 5.1) * (0.043 + 0.5 * u * u))
		var breadth := 0.019 + 0.132 * sqrt(maxf(0.0, sin(PI * u))) * pow(1.0 - u, 1.25)
		spine.append(pos)
		edges.append(axis.orthogonal() * length * breadth)
		pos -= axis * (length / JOINTS)
	for signum: float in [-1.0, 1.0]:
		var fin_axis := (spine[9] - spine[7]).normalized()
		draw_fin(canvas, spine[8] + edges[8] * signum * 0.72, fin_axis, length * 0.31, -signum, phase, Color(tint, alpha), false)
		draw_fin(canvas, spine[-1], -axis, length * 0.49, signum, phase - 4.0, Color(tint, alpha), true)
	var hull := PackedVector2Array()
	var shades := PackedColorArray()
	for i in (JOINTS + 1) * 2:
		var j := i if i <= JOINTS else 2 * JOINTS + 1 - i
		var side := 1.0 if i <= JOINTS else -1.0
		hull.append(spine[j] + edges[j] * side)
		var dye := tint.lerp(accent, 0.15 + 0.12 * side + 0.12 * sin(j * 0.6))
		shades.append(Color(dye, alpha * (0.92 - 0.017 * j)))
	canvas.draw_polygon(hull, shades)
	canvas.draw_polyline(hull, Color(tint, alpha * 0.86), 1.0, true)
	for side: float in [-1.0, 1.0]:
		var eye := spine[3] + edges[3] * side * 0.78
		canvas.draw_circle(eye, length * 0.019, Color(tint, alpha), true, -1.0, true)
		canvas.draw_circle(eye, length * 0.013, Color(Color("12262e"), alpha), true, -1.0, true)
	canvas.draw_circle(spine[4], length * 0.047, Color(accent, alpha * 0.96), true, -1.0, true)
	for j in [8, 13, 18]:
		var mark: Vector2 = spine[j] + edges[j] * sin(j * 1.7) * 0.26
		canvas.draw_circle(mark, edges[j].length() * 0.59, Color(accent, alpha * 0.56), true, -1.0, true)
	for j in range(7, JOINTS - 2, 2):
		for lane in 3:
			var u := (lane - 1) * 0.56
			var middle := spine[j] + edges[j] * u
			var curve := PackedVector2Array()
			for step in 6:
				var theta := PI * step / 5.0
				curve.append(middle + edges[j] * (cos(theta) * 0.28) + (spine[j + 1] - spine[j]) * sin(theta))
			canvas.draw_polyline(curve, Color(tint, alpha * 0.45), 0.75, true)
	canvas.draw_polyline(spine.slice(7), Color(tint, alpha * 0.6), 1.1, true)
	pass


static func draw_fin(canvas: Control, base: Vector2, axis: Vector2, length: float, side: float, phase: float, tint: Color, tail: bool) -> void:
	var normal := axis.orthogonal() * side
	var sway := axis.orthogonal() * sin(phase - 1.3) * 0.24
	var flare := 0.08 + 0.12 * cos(phase)
	for ray in RAYS:
		var u := float(ray) / (RAYS - 1)
		var reach := (0.47 + 0.53 * u) if tail else (0.84 + sin(PI * u) * 0.16)
		var bend := normal * (flare + 0.39 * u)
		var tip := axis * reach + bend + sway
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for sample in 9:
			var t := float(sample) / 8.0
			points.append(base + length * Vector2.ZERO.bezier_interpolate(axis * 0.28, tip * 0.7 + bend * 0.4, tip, t))
			colors.append(Color(tint, tint.a * (0.88 - 0.59 * t) * (1.0 if ray % 3 == 0 else 0.56)))
		canvas.draw_polyline_colors(points, colors, 1.0, true)
	pass
