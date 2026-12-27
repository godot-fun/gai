extends RefCounted

## Two fish swim the same path half a turn apart. Their pond closes into the
## interval between the disc and its first ring as the eight trigrams settle.
const JOINTS := 24
const RAYS := 8
const FIN_STEPS := 6
const RIB := 9
const SADDLES := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.45, 0.84, 0.58, 0.23, 0.0,
	0.0, 0.45, 0.79, 0.68, 0.22, 0.0, 0.0, 0.67, 0.85, 0.38, 0.0, 0.0, 0.0]
static var faces := strip_faces(JOINTS + 1, RIB)
static var fin_faces := strip_faces(RAYS, FIN_STEPS + 1)


## Shared by the articulated fish and the rings they send over the lake.
## Near an end of the ellipse they rise slightly to clear the lower bank.
static func pond(view: Vector2, time: float, gather: float) -> Vector4:
	var side := minf(view.x, view.y)
	var lift := side * 0.025 * pow(absf(cos(bearing(time, gather))), 6.0)
	var y := lerpf(view.y * 0.794 - lift, view.y * 0.5, gather)
	var orbit := Vector2(minf(view.x * 0.29, side * 0.48), side * 0.088).lerp(Vector2.ONE * side * 0.184, gather)
	return Vector4(view.x * 0.5, y, orbit.x, orbit.y)


static func bearing(time: float, gather: float) -> float:
	return time * 0.48 + gather * 0.8


static func swim(view: Vector2, time: float, gather: float) -> Vector4:
	var pool := pond(view, time, gather)
	var offset := Vector2.from_angle(bearing(time, gather)) * Vector2(pool.z, pool.w)
	return Vector4(pool.x + offset.x, pool.y + offset.y, pool.x - offset.x, pool.y - offset.y)


static func draw_pair(canvas: Control, time: float, gather: float, opacity: float) -> void:
	if opacity <= 0.0:
		return
	var side := minf(canvas.size.x, canvas.size.y)
	var pool := pond(canvas.size, time, gather)
	var center := Vector2(pool.x, pool.y)
	var orbit := Vector2(pool.z, pool.w)
	var length := side * lerpf(0.155, 0.079, gather)
	var gold := TaiChiGlowDrawing.gold()
	var pearl := TaiChiGlowDrawing.rice_paper()
	for index in 2:
		var angle := bearing(time, gather) + PI * index
		var head := center + Vector2.from_angle(angle) * orbit
		var tangent := Vector2.from_angle(angle + PI * 0.5) * orbit
		# Ellipse curvature times body length gives a bend in radians.
		var curvature := orbit.x * orbit.y / pow(tangent.length(), 3.0)
		var bend := lerpf(minf(1.98, 0.36 + 0.75 * length * curvature), 0.49, gather)
		var phase := time * 4.6 + index * 1.33
		var tint := pearl if index == 0 else gold
		var accent := Color("dd6041") if index == 0 else ThemeColor.accent_theme_color()
		draw_wake(canvas, center, orbit, angle, length, time, Color(tint, opacity))
		var shade := Color("030e22") if ThemeColor.is_dark_theme() else Color("fffbe7")
		TaiChiGlowDrawing.draw_halo(canvas, head - tangent.normalized() * length * 0.42, length * 0.77, Color(shade, opacity * 0.74))
		draw_fish(canvas, head, tangent.angle(), length, phase, tint, accent, opacity, bend)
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
				TaiChiGlowDrawing.draw_bead(canvas, pos, maxf(0.65, length * 0.011), Color(tint, strength * 1.9))
		canvas.draw_polyline_colors(points, colors, 1.0, true)
	pass


## Integrating the spine at equal intervals preserves body length throughout
## a tail stroke. The wave travels from the gills towards the caudal fin.
static func draw_fish(canvas: Control, head: Vector2, heading: float, length: float, phase: float, tint: Color, accent: Color, alpha: float, bend: float = 0.49) -> void:
	var spine := PackedVector2Array()
	var edges := PackedVector2Array()
	var pos := head
	var axis := Vector2.from_angle(heading)
	for joint in JOINTS + 1:
		var u := float(joint) / JOINTS
		axis = Vector2.from_angle(heading - u * bend + sin(phase - u * 5.1) * (0.043 + 0.5 * u * u))
		var breadth := 0.019 + 0.132 * sqrt(maxf(0.0, sin(PI * u))) * pow(1.0 - u, 1.25)
		spine.append(pos)
		edges.append(axis.orthogonal() * length * breadth)
		pos -= axis * (length / JOINTS)
	for signum: float in [-1.0, 1.0]:
		var fin_axis := (spine[9] - spine[7]).normalized()
		draw_fin(canvas, spine[8] + edges[8] * signum * 0.72, fin_axis, length * 0.31, -signum, phase, Color(tint, alpha), false)
		draw_fin(canvas, spine[-1].lerp(spine[-2], 0.74), -axis, length * 0.52, signum, phase - 4.0, Color(tint, alpha), true)
	draw_skin(canvas, spine, edges, tint, accent, alpha, phase)
	var rim := spine.duplicate()
	var shine := Color(tint.lerp(Color("fff3c9"), 0.59), alpha)
	for side: float in [-1.0, 1.0]:
		for j in JOINTS + 1:
			rim[j] = spine[j] + edges[j] * side
		canvas.draw_polyline(rim, Color(tint, alpha * 0.91), 1.0, true)
	if length >= 54.0:
		draw_scales(canvas, spine, edges, length, phase, shine)
	draw_head(canvas, spine, edges, length, phase, accent, shine)
	pass


## Reuse a rectangular strip of triangles. Each cross section has a dark
## edge and a narrow, rolling highlight. Pigment stays on its own joint
## as the two fish turn around the ends of the pool.
static func strip_faces(rows: int, columns: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for j in rows - 1:
		for k in columns - 1:
			var a := j * columns + k
			var b := a + columns
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	return indices


static func draw_skin(canvas: Control, spine: PackedVector2Array, edges: PackedVector2Array,
		tint: Color, accent: Color, alpha: float, phase: float) -> void:
	var surface := PackedVector2Array()
	var dyes := PackedColorArray()
	surface.resize((JOINTS + 1) * RIB)
	dyes.resize(surface.size())
	var shadow := tint.lerp(Color("022538"), 0.68)
	var luster := tint.lerp(Color("fffde6"), 0.78)
	for j in JOINTS + 1:
		var gleam := 0.17 * sin(j * 0.34 - phase * 0.84) - 0.32
		var shift := 0.29 * sin(j * 0.84 - 0.67)
		var band: float = SADDLES[j]
		for k in RIB:
			var v := 2.0 * k / (RIB - 1) - 1.0
			var mark := smoothstep(-0.045, 0.17, band - absf(v - shift)) if band > 0.0 else 0.0
			var color := tint.lerp(accent, mark * 0.94)
			color = color.lerp(shadow, v * v * (0.51 + 0.39 * v))
			color = color.lerp(luster, 0.48 * (1.0 - smoothstep(0.0, 0.4, absf(v - gleam))))
			surface[j * RIB + k] = spine[j] + edges[j] * v
			dyes[j * RIB + k] = Color(color, alpha * (0.98 - 0.32 * smoothstep(11.0, 24.0, j)))
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), faces, surface, dyes)
	pass


## Scalloped scales catch the light a row at a time. The arcs follow the
## changing width of the spine and stop before the fork of the tail.
static func draw_scales(canvas: Control, spine: PackedVector2Array, edges: PackedVector2Array,
		length: float, phase: float, shine: Color) -> void:
	for j in range(7, JOINTS - 2, 2):
		var reach := (spine[j + 1] - spine[j]) * 0.81
		var arc := PackedVector2Array()
		var lanes := 3 if j % 4 == 3 else 4
		var width := 0.82 / lanes
		arc.append(spine[j] - edges[j] * 0.82)
		for lane in lanes:
			var middle := spine[j] + edges[j] * ((lane * 2 + 1 - lanes) * width)
			var lateral := edges[j] * width
			arc.append(middle - lateral * 0.77 + reach * 0.71)
			arc.append(middle + reach)
			arc.append(middle + lateral * 0.77 + reach * 0.71)
			arc.append(middle + lateral)
		var strength := 0.32 + 0.24 * sin(phase * 1.14 - j * 0.68)
		canvas.draw_polyline(arc, Color(shine, shine.a * strength), maxf(0.6, length * 0.0046), true)
	pass


## The gill covers, eyes and two short barbels turn with the head.
static func draw_head(canvas: Control, spine: PackedVector2Array, edges: PackedVector2Array,
		length: float, phase: float, accent: Color, shine: Color) -> void:
	var alpha := shine.a
	var dark := Color(Color("081a29"), alpha)
	var forward := (spine[0] - spine[1]).normalized() * length
	canvas.draw_circle(spine[4], length * 0.041, Color(accent, alpha), true, -1.0, true)
	for side: float in [-1.0, 1.0]:
		var eye := spine[3] + edges[3] * side * 0.76
		TaiChiGlowDrawing.draw_bead(canvas, eye, length * 0.018, shine)
		TaiChiGlowDrawing.draw_bead(canvas, eye, length * 0.013, dark)
		if length < 78.0:
			continue
		TaiChiGlowDrawing.draw_bead(canvas, eye + forward * 0.004, length * 0.005, shine)
		var axis := edges[5] * side
		var jaw := spine[5]
		var gill := PackedVector2Array([jaw + axis * 0.99, jaw - forward * 0.036 + axis * 0.89,
			jaw - forward * 0.061 + axis * 0.56, jaw - forward * 0.066 + axis * 0.16])
		canvas.draw_polyline(gill, Color(shine, alpha * 0.77), 0.81, true)
		var tip := spine[0] + edges[0] * side
		var whisker := PackedVector2Array()
		var end := tip - forward * 0.074 + axis * (0.93 + 0.15 * sin(phase))
		for j in 9:
			whisker.append(tip.bezier_interpolate(tip + forward * 0.013 + axis * 0.31, tip + axis * 0.73, end, j / 8.0))
		canvas.draw_polyline(whisker, Color(shine, alpha * 0.73), 0.72, true)
	pass


## Build the web directly between adjacent rays. Its silhouette can fold
## over itself on a tail beat, so it cannot be triangulated as a polygon.
static func draw_fin(canvas: Control, base: Vector2, axis: Vector2, length: float, side: float, phase: float, tint: Color, tail: bool) -> void:
	var normal := axis.orthogonal() * side
	var sway := axis.orthogonal() * sin(phase - 1.3) * 0.24
	var flare := 0.081 + 0.08 * cos(phase)
	var bright := PackedColorArray()
	var shadow := PackedColorArray()
	for j in FIN_STEPS + 1:
		var alpha := tint.a * (0.9 - 0.67 * float(j) / FIN_STEPS)
		bright.append(Color(tint, alpha))
		shadow.append(Color(tint, alpha * 0.54))
	var handle := axis * 0.28
	var membrane := PackedVector2Array()
	var colors := PackedColorArray()
	for ray in RAYS:
		var u := float(ray) / (RAYS - 1)
		var reach := (0.47 + 0.53 * u) if tail else (0.84 + sin(PI * u) * 0.16)
		var bend := normal * (flare + 0.39 * u)
		var tip := axis * reach + bend + sway
		var elbow := tip * 0.7 + bend * 0.4
		var points := PackedVector2Array()
		for sample in FIN_STEPS + 1:
			points.append(base + length * Vector2.ZERO.bezier_interpolate(handle, elbow, tip, float(sample) / FIN_STEPS))
		membrane.append_array(points)
		colors.append_array(shadow)
		canvas.draw_polyline_colors(points, bright if ray % 3 == 0 else shadow, 1.0, true)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), fin_faces, membrane, colors)
	pass
