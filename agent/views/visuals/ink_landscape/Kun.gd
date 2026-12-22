extends "Detail.gd"

## The spine, gill cover, streaming fins and sweep of the tail are separate.
## Project curved cross sections onto the scroll. The back emerges first.
const BONES := 68
const RIB := 15
var centerline := PackedVector3Array()
var points := PackedVector2Array()
var colours := PackedColorArray()
var faces := PackedInt32Array()
var shadows := PackedFloat32Array()
var span := 0.0
var lift := 0.0
var wave := 0.0
var center := Vector2.ZERO
var ink: Color
var jade: Color
var milk: Color
var ochre: Color


func _init() -> void:
	scenes.assign([InkPage.ISLE])
	pass


func follow(sheet: InkPage, opacity: float) -> void:
	var t := sheet.time_of_day()
	var visible_in_cloud := smoothstep(4.2, 9.23, t) * (1.0 - smoothstep(24.7, 30.4, t))
	super.follow(sheet, visible_in_cloud * opacity if sheet.vision == InkPage.Vision.KUN else 0.0)
	pass


func prepare() -> void:
	centerline.resize(BONES)
	points.resize(BONES * RIB)
	colours.resize(BONES * RIB)
	shadows.resize(BONES)
	for i in range(BONES - 1):
		for j in range(RIB - 1):
			var k := i * RIB + j
			faces.append_array(PackedInt32Array([k, k + 1, k + RIB, k + 1, k + RIB + 1, k + RIB]))
	pass


static func girth(u: float) -> float:
	var head := sqrt(maxf(0.0, 1.0 - pow(1.0 - minf(u * 3.9, 1.0), 2.0)))
	var tail := 1.0 - 0.878 * smoothstep(0.29, 0.987, u)
	return 0.143 * head * tail


func _draw() -> void:
	if faces.is_empty():
		prepare()
	var t := page.time_of_day()
	var travel := (t - 4.2) / 26.2
	lift = sin(travel * PI)
	wave = time * 0.81
	span = minf(0.495 * extent.x, 0.94 * extent.y) * (0.77 + 0.23 * lift)
	center = Vector2(1.039 - 1.037 * travel, 0.794 - 0.289 * lift + 0.051 * cos(travel * 4.61)) * extent
	ink = Color("142337") if night else Color("294354")
	jade = Color("438385") if night else Color("457d7d")
	milk = Color("b2d4d7") if night else Color("f1f2df")
	ochre = Color("ffd990") if night else Color("ceb06b")
	build_skin()
	streamers(1.0)
	flukes()
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), faces, points, colours)
	decorate()
	streamers(-1.0)
	# Shed the last droplets off the crest, with different falling arcs.
	for i in range(33):
		var cycle := fposmod(i * 0.6183 + 0.32 * time, 1.0)
		var idx := 17 + (13 * i) % 43
		var pos := on_body(idx, 0) + span * Vector2(0.094 * cycle, -0.31 * cycle * (1.0 - cycle) * (0.61 + 0.46 * sin(i * 2.74)))
		var silver := milk.lerp(ochre, 0.49 + 0.46 * sin(i * 1.46))
		silver.a = sin(PI * cycle) * shadows[idx] * 0.74
		draw_dot(pos, (1.65 + 1.04 * sin(i * 0.684)) * unit, silver)
	pass


func project(p: Vector3) -> Vector2:
	var factor := span / (1.0 - p.z * 0.46)
	return center + Vector2(p.x, p.y) * factor


func build_skin() -> void:
	var bank := sin(wave * 0.31)
	for i in range(BONES):
		var u := float(i) / float(BONES - 1)
		var bend := wave - u * 6.1
		var lateral := 0.021 * sin(bend) + 0.136 * u * u * sin(bend + 0.46)
		var pitch := sin(wave * 0.64 - 2.3 * u) * 0.052 + 0.16 * (u - 0.42) * cos(wave * 0.32)
		var up := pitch + 0.061 * u * u * sin(bend + 1.36) + 0.096 * pow(u, 3.0)
		centerline[i] = Vector3(u - 0.44, up, lateral)
		# Patches of cloud follow the scroll rather than the animal.
		var p := project(centerline[i]) / extent
		var fog := 0.096 * sin(9.7 * p.x + 0.16 * time) + 0.046 * cos(21.9 * p.x - 0.31 * time)
		shadows[i] = 0.923 - 0.78 * smoothstep(0.319 + fog, 0.636 + fog, p.y)
	for i in range(BONES):
		var u := float(i) / float(BONES - 1)
		var r := girth(u)
		var tangent := (centerline[mini(i + 1, BONES - 1)] - centerline[maxi(i - 1, 0)]).normalized()
		var down := Vector3.BACK.cross(tangent).normalized()
		var near_side := tangent.cross(down)
		for j in range(RIB):
			var v := float(j) / float(RIB - 1)
			var angle := PI * (v - 0.5)
			var vertex := centerline[i] + r * (sin(angle) * down + 0.77 * cos(angle) * near_side)
			var flank := v + bank * 0.064 + 0.033 * sin(u * 12.0)
			var pigment := ink.lerp(jade, smoothstep(0.08, 0.43, flank))
			pigment = pigment.lerp(milk, smoothstep(0.411, 0.723, flank))
			pigment = pigment.lightened(0.048 * sin(0.41 * i + 1.37 * j))
			var weight := (0.48 + 0.46 * sin(PI * v)) * (1.0 - 0.71 * smoothstep(0.72, 1.0, v))
			points[i * RIB + j] = project(vertex)
			colours[i * RIB + j] = Color(pigment, shadows[i] * weight)
	pass


func on_body(i: int, j: int) -> Vector2:
	return points[i * RIB + j]


func decorate() -> void:
	# Fine contour and long pressure lines turn around the cheek.
	for i in range(0, BONES - 4, 4):
		stroke(on_body(i, 0), on_body(i + 2, 0), on_body(i + 4, 0), span * 0.0043, Color(milk, shadows[i] * 0.86))
		stroke(on_body(i, 11), on_body(i + 2, 11), on_body(i + 4, 11), span * 0.0029, Color(ink, shadows[i] * 0.39))
	for j in range(6):
		var u := 9 + 2 * j
		stroke(on_body(u, 10), on_body(17 + j, 13), on_body(26 + j, 11), 1.6 * unit, Color(jade, 0.46 * shadows[u]))
	for j in range(3):
		stroke(on_body(14 + j, 3), on_body(23 + j, 6), on_body(14 + j, 10), (5.1 - j) * unit, Color(ink, 0.48 * shadows[16]))
	for i in range(18, BONES - 3, 2):
		for j in range(2, 8):
			var idx := i + (j % 2)
			var offset := sin(i * 3.72 + j * 2.196)
			var scale_at := (0.63 + 0.25 * offset) * shadows[i]
			var glint := smoothstep(0.6, 1.0, sin(wave * 1.21 - i * 0.39 - 0.86 * j))
			var hue := milk.lerp(ochre, 0.83 * glint)
			stroke(on_body(idx, j - 1), on_body(idx + 2, j), on_body(idx, j + 1), (1.03 + 1.51 * glint) * unit, Color(hue, scale_at * (0.42 + 0.22 * glint)))
			if j == 3 and i % 4 == 0:
				draw_dot(on_body(idx, j), unit * 1.7, Color(ochre, scale_at * glint))
	for i in range(31):
		var start := on_body(24 + i, 0)
		var h := span * sin(i * 0.102) * (0.058 + 0.0069 * sin(i * 2.1))
		var fin := start + Vector2(h * 0.74, -h)
		stroke(start, fin + Vector2(0.56 * h, 0.87 * h), fin + Vector2(0.5 * h * sin(wave - i * 0.06), 0), 9.4 * unit, Color(jade, 0.37 * shadows[i + 24]))
	var eye := on_body(8, 7)
	var sheen := 0.16 + 0.84 * shadows[8]
	draw_dot(eye, span * 0.012, Color(ink, sheen))
	draw_dot(eye, span * 0.0083, Color(ochre, 0.94 * sheen))
	draw_dot(eye, span * 0.0054, Color(ink, sheen))
	draw_dot(eye - Vector2.ONE * unit, span * 0.0026, Color(milk, sheen))
	stroke(on_body(0, 6), on_body(4, 9), on_body(12, 9), 2.73 * unit, Color(ink, sheen))
	for i in range(6):
		var jaw := on_body(3 + i, 10)
		var end := on_body(24 + i, 13) + Vector2(0.019 * i, 0.09 + 0.046 * sin(wave * 0.73 + i * 0.4)) * span
		stroke(jaw, jaw + Vector2(-0.063, 0.17 + 0.008 * i) * span, end, (1.19 + 0.6 * i) * unit, Color(ochre if i % 3 == 0 else jade, 0.69 * sheen))
	pass


func streamers(side: float) -> void:
	var root := centerline[22] + Vector3(0, 0.067, -0.083 * side)
	for i in range(41):
		var u := float(i) / 40.0
		var beat := wave * 0.63 - 1.33 * u
		var width := sin(u * PI) * 0.041
		var tip := root + Vector3(0.182 + 0.093 * u, 0.114 + 0.096 * sin(beat) - width, side * (0.21 + 0.11 * cos(beat)))
		var joint := root + Vector3(0.037, 0.139 + 0.039 * sin(beat), 0.1 * side)
		var start := root + Vector3(0.047 * u, 0.013 * u, -0.043 * side)
		var tint := ink.lerp(jade, u).lerp(milk, 0.2 + u * 0.39)
		if i % 7 == 0:
			tint = ochre
		stroke(project(start), project(joint), project(tip), (6.6 + 1.72 * sin(i * 2.87)) * unit, Color(tint, 0.33 * shadows[22]))
	pass


func flukes() -> void:
	var root := centerline[BONES - 1]
	var curl := sin(wave - 6.4)
	for side: float in [-1.0, 1.0]:
		for i in range(37):
			var v := float(i) / 36.0
			var edge := v * 0.198 + 0.03 * sin(v * PI)
			var tip := root + Vector3(0.134 + 0.059 * cos(v * 5.1) + 0.069 * v, edge * side - 0.073 * curl, 0.251 * curl + 0.069 * side * v)
			var handle := root + Vector3(0.091, side * edge * 0.29 + 0.037 * curl, 0.085 * curl)
			var hue := ink.lerp(jade, v).lerp(milk, 0.28 * sin(i * 1.96))
			if i % 5 == 0:
				hue = ochre
			stroke(project(root), project(handle), project(tip), (7.7 + 1.74 * sin(i * 4.2)) * unit, Color(hue, 0.59 * shadows[BONES - 1]))
	pass
