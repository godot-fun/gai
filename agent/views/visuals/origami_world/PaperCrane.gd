extends RefCounted

## One sheet, four corners. The top right becomes the beak, the opposite
## corner the tail. Every fold shares both endpoints with its neighbour.
const FOLD_TIME := 5.2
const GLIDE_TIME := 5.92
const HOLD := 0.36
const OPEN_RATE := 0.8
const DURATION := FOLD_TIME * (1.0 + OPEN_RATE) + GLIDE_TIME + 2.0 * HOLD
const FOCAL := 3.75
const ROOT := 0.29289322 # 1 - 1 / sqrt(2), measured along each valley.
const NECK_ROOTS := [8, 4, 1, 5]
const BEAK := 9
const FAR_WING := 10
const TAIL := 11
const NEAR_WING := 12
const CORNERS := [Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1)]

## 0 is the peak, 1-4 the shoulders and 5-8 the tucked midpoints. After the
## four tips come the two wing ridges, four pleats and four crown vertices.
## Each face stores three indices and a finish (body, neck, wing, lining, bill).
const FACES := [
	Vector4(0, 1, 13, 0), Vector4(0, 13, 2, 0), Vector4(0, 2, 3, 0),
	Vector4(0, 3, 14, 0), Vector4(0, 14, 4, 0), Vector4(0, 4, 1, 0),
	Vector4(1, 10, 13, 2), Vector4(13, 10, 2, 2),
	Vector4(1, 5, 15, 3), Vector4(1, 15, 10, 3), Vector4(2, 10, 16, 3), Vector4(2, 16, 6, 3),
	Vector4(3, 12, 14, 2), Vector4(14, 12, 4, 2),
	Vector4(3, 7, 17, 3), Vector4(3, 17, 12, 3), Vector4(4, 12, 18, 3), Vector4(4, 18, 8, 3),
	Vector4(6, 11, 2, 3), Vector4(2, 11, 3, 1), Vector4(3, 11, 7, 3),
	Vector4(8, 19, 4, 1), Vector4(4, 19, 20, 1), Vector4(4, 20, 1, 1),
	Vector4(1, 20, 21, 1), Vector4(1, 21, 22, 1), Vector4(1, 22, 5, 1),
	Vector4(19, 9, 20, 4), Vector4(20, 9, 21, 4), Vector4(21, 9, 22, 4),
]

var uv := PackedVector2Array()
var points := PackedVector3Array()
var projected := PackedVector3Array()
var screen_bounds := Vector4.ZERO
var boxes := PackedVector4Array()
var edges := PackedVector4Array()
var normals := PackedVector3Array()
var neighbours := PackedInt32Array()
var folds := PackedVector3Array()
var faces := PackedVector4Array(FACES)
var formed := 0.0
var airborne := 0.0
var progress := 0.0
var aspect := 1.0
var stroke := 0.0


func _init() -> void:
	uv.resize(23)
	points.resize(uv.size())
	projected.resize(uv.size())
	boxes.resize(FACES.size())
	edges.resize(3 * FACES.size())
	normals.resize(FACES.size())
	folds.resize(FACES.size())
	neighbours.resize(edges.size())
	neighbours.fill(-1)
	var shared: Dictionary[Vector2i, int] = {}
	for i in faces.size():
		for j in 3:
			var a := int(faces[i][(j + 1) % 3])
			var b := int(faces[i][(j + 2) % 3])
			var key := Vector2i(mini(a, b), maxi(a, b))
			if shared.has(key):
				var other := shared[key]
				neighbours[3 * i + j] = floori(other / 3.0)
				neighbours[other] = i
			shared[key] = 3 * i + j
	uv[0] = Vector2(0.5, 0.5)
	for i in 4:
		var corner: Vector2 = CORNERS[i]
		var diagonal: Vector2 = corner + CORNERS[(i + 1) % 4]
		uv[1 + i] = diamond_uv(diagonal * ROOT)
		uv[5 + i] = diamond_uv(diagonal * 0.5)
		uv[9 + i] = diamond_uv(corner)
	for i in 4:
		uv[15 + i] = uv[5 + i].lerp(uv[FAR_WING if i < 2 else NEAR_WING], 0.28)
		uv[19 + i] = uv[NECK_ROOTS[i]].lerp(uv[BEAK], 0.71)
	uv[13] = uv[1].lerp(uv[2], 0.38)
	uv[14] = uv[4].lerp(uv[3], 0.38)
	pass


static func diamond_uv(p: Vector2) -> Vector2:
	return 0.5 * Vector2(1.0 + p.x + p.y, 1.0 - p.x + p.y)


static func folding_time(time: float) -> float:
	return clampf(minf(time, (DURATION - time) / OPEN_RATE), 0.0, FOLD_TIME)


static func flight_time(time: float) -> float:
	return clampf((time - FOLD_TIME - HOLD) / GLIDE_TIME, 0.0, 1.0)


func configure(ratio: float, depth: float, flight: float) -> void:
	aspect = ratio
	progress = flight
	formed = smoothstep(1.32, 2.46, depth)
	airborne = smoothstep(0.0, 0.16, flight) * smoothstep(0.0, 0.20, 1.0 - flight)
	var beat := TAU * (4.0 * flight + 0.081 * sin(TAU * flight * 2.0))
	stroke = airborne * sin(beat) * (1.0 - 0.70 * smoothstep(0.2, 0.95, -cos(TAU * flight)))
	fold_body(depth)
	fold_wings(depth, beat)
	fold_neck(depth, beat)
	frame_sheet(depth, beat)
	prepare_faces()
	pass


## Fold the square base symmetrically, sinking each midpoint between two
## corners as the centre rises. Its distances from the centre and both
## tips stay equal to sqrt(1/2).
func fold_body(depth: float) -> void:
	var gather := 0.52 * smoothstep(0.28, 1.45, depth)
	var open := smoothstep(4.48, 5.03, depth)
	var c := cos(gather)
	var s := sin(gather)
	var span := (0.5 * c - s * s / sqrt(2.0)) / (1.0 + s * s)
	var drop := s * (1.0 + c / sqrt(2.0)) / (1.0 + s * s)
	points[0] = Vector3(0, -0.3, 0)
	for i in 4:
		var tip: Vector2 = CORNERS[i]
		var side: Vector2 = tip + CORNERS[(i + 1) % 4]
		var valley := Vector3(side.x * span, drop, side.y * span)
		points[1 + i] = (points[0] + valley * (2.0 * ROOT)).lerp(Vector3(side.x * 0.255, 0, side.y * 0.128), formed)
		var pocket := Vector3(side.x * 0.202 * open, 0.174, 0.0)
		points[5 + i] = (points[0] + valley).lerp(pocket, formed)
		points[9 + i] = points[0] + Vector3(c * tip.x, s, c * tip.y)
	var lift := smoothstep(2.26, 3.23, depth)
	var angle := lerpf(0.89, -0.67 + 0.045 * stroke, lift)
	var base := Vector3(-0.255, 0, 0)
	points[TAIL] = base + (points[TAIL] - base).slerp(Vector3(-cos(angle), sin(angle), 0) * 0.97, formed)
	pass


## The two ridges hinge along opposite sides of the central pyramid.
## Keep the tucked layers attached to the underside through the downstroke.
func fold_wings(depth: float, beat: float) -> void:
	for i in 2:
		var side := float(2 * i - 1)
		var tip := FAR_WING if i == 0 else NEAR_WING
		var base := Vector3(0, 0, side * 0.128)
		var spread := smoothstep(3.82 + i * 0.17, 5.01 + i * 0.19, depth)
		var angle := lerpf(-1.405, -0.14 - 0.65 * stroke, spread)
		var axis := Vector3(0, sin(angle), side * cos(angle))
		var down := Vector3(0, cos(angle), -side * sin(angle))
		var wing := axis * 1.035 - Vector3.RIGHT * 0.13
		var flex := 0.047 * cos(beat) * airborne
		points[tip] = base + (points[tip] - base).slerp(wing, formed)
		var ridge := points[1].lerp(points[2], 0.38) if i == 0 else points[4].lerp(points[3], 0.38)
		points[13 + i] = ridge - down * ((0.057 + flex * 0.52) * formed)
		for j in 2:
			var edge := i * 2 + j
			var sign_x := 1.0 if edge == 0 or edge == 3 else -1.0
			var tuck := base + wing * 0.28 + down * (0.096 - flex) + Vector3.RIGHT * (sign_x * (0.193 + 0.057 * spread))
			points[15 + edge] = points[5 + edge].lerp(points[tip], 0.28).lerp(tuck, formed)
	pass


## Reverse the last part of the raised neck around the crown, so the
## upper-right corner of the window turns into a down-pointing beak.
func fold_neck(depth: float, beat: float) -> void:
	var lift := smoothstep(2.67, 3.65, depth)
	var bend := smoothstep(3.47, 4.12, depth)
	var angle := lerpf(0.97, -1.038 + 0.055 * airborne * cos(beat - 0.5), lift)
	var base := Vector3(0.255, 0, 0)
	var neck := Vector3(cos(angle), sin(angle), 0.0) * 0.84
	var head := lerpf(angle, 0.86 + 0.08 * stroke, bend)
	var bill := Vector3(cos(head), sin(head), 0.0) * 0.306
	points[BEAK] = base + (points[BEAK] - base).slerp(neck + bill, formed)
	var throat := Vector3(-sin(angle), cos(angle), 0.0) * 0.065
	throat = throat.lerp(Vector3(0.045, 0.142, 0), bend)
	for i in 4:
		var root: int = NECK_ROOTS[i]
		var outer := i == 0 or i == 3
		var offset := Vector3(0, 0, 1 if i < 2 else -1) * (0.014 if outer else 0.035)
		var joint := base + neck + offset + (throat if outer else Vector3.ZERO)
		points[19 + i] = points[root].lerp(points[BEAK], 0.71).lerp(joint, formed)
	pass


## A hard switch between the tallest point and the widest one jolts the
## camera. This rounded maximum always encloses both, even near a tie.
static func upper_bound(a: float, b: float, band: float) -> float:
	var overlap := maxf(0.0, band - absf(a - b))
	return maxf(a, b) + 0.25 * overlap * overlap / maxf(band, 0.00001)


## Start face on, bank the square into a diamond, then orbit the shoulders.
## Track the breast in flight to isolate the camera from the wing beats.
func frame_sheet(depth: float, beat: float) -> void:
	var extent := Vector2(aspect, 1)
	var rise := smoothstep(0.0, 1.12, depth)
	var bank := smoothstep(1.05, 2.55, depth)
	var phase := TAU * progress
	var pitch := 0.28 * rise - 0.795 * bank + airborne * (0.14 * sin(phase) - 0.065 * cos(beat))
	var yaw := -0.31 * rise + 0.785 * bank + airborne * (0.23 * cos(phase) + 0.14 * sin(phase))
	var roll := 0.024 * bank + airborne * (-0.12 * cos(phase) + 0.063 * stroke)
	var view := Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, yaw)
	view *= Basis(Vector3.RIGHT, (PI * 0.5) * bank)
	var diamond := Basis(Vector3.BACK, -PI * 0.25 * (1.0 - rise)) * Basis(Vector3.RIGHT, -PI * 0.5)
	var stretch := (extent / sqrt(2.0)).lerp(Vector2.ONE, rise)
	var origin := Vector3(0, -0.30 * (1.0 - bank), 0)
	var hi := Vector2.ZERO
	var lo := Vector2.ZERO
	var pad := (0.24 + 0.22 * smoothstep(0.9, 1.6, depth)) * rise
	for i in points.size():
		var v := diamond * (points[i] - origin)
		v.x *= stretch.x
		v.y *= stretch.y
		var p := view * v
		points[i] = p
		var inv := FOCAL / (FOCAL - p.z)
		var xy := Vector2(p.x, p.y) * inv
		projected[i] = Vector3(xy.x, xy.y, inv)
		hi.x = upper_bound(hi.x, xy.x, pad)
		hi.y = upper_bound(hi.y, xy.y, pad)
		lo.x = -upper_bound(-lo.x, -xy.x, pad)
		lo.y = -upper_bound(-lo.y, -xy.y, pad)
	var bounds := Rect2(lo, hi - lo)
	var lift := smoothstep(0.0, 0.6, depth)
	var size := bounds.size / extent
	var fit := (1.0 - lift * 0.115) / upper_bound(size.x, size.y, pad)
	var scale := -upper_bound(-1.0, -fit, 0.11 * rise)
	var tracked := smoothstep(4.0, FOLD_TIME, depth)
	var distance := 0.57 - 0.25 * sin(phase - 0.32) * airborne
	var zoom := minf(0.465 * aspect, 0.538) * distance / 0.57
	scale = lerpf(scale, -upper_bound(-zoom, -1.045 * fit, 0.185), tracked)
	var target := Vector2(0.005 * aspect, 0.091) * tracked
	target += airborne * Vector2(-0.291 * aspect * sin(phase + 0.14), -0.124 - 0.146 * sin(phase) + 0.023 * cos(beat))
	var centre := bounds.get_center() * scale
	var aim := target + centre * tracked
	var slack := ((extent * (1.0 - 0.048 * lift) - bounds.size * scale) * 0.5).max(Vector2.ZERO)
	var beyond := (aim.abs() - slack * 0.55).max(Vector2.ZERO)
	var ease := beyond * beyond / (slack * 0.45 + beyond).max(Vector2(0.00001, 0.00001))
	var offset := aim - aim.sign() * ease - centre
	lo = lo * scale + offset
	hi = hi * scale + offset
	screen_bounds = Vector4(lo.x, lo.y, hi.x, hi.y)
	for i in projected.size():
		var p := projected[i]
		projected[i] = Vector3(p.x * scale + offset.x, p.y * scale + offset.y, p.z)
	pass


## Each signed edge equation gives the pixel distance to a crease. Multiplying
## by its reciprocal altitude and inverse depth gives a perspective weight.
static func edge_plane(a: Vector3, b: Vector3, apex: Vector3) -> Vector4:
	var n := Vector2(a.y - b.y, b.x - a.x).normalized()
	var bias := -n.dot(Vector2(a.x, a.y))
	var altitude := n.dot(Vector2(apex.x, apex.y)) + bias
	if absf(altitude) < 0.000001:
		return Vector4(0, 0, -10, 0)
	return Vector4(n.x, n.y, bias, apex.z / altitude) * signf(altitude)


func prepare_faces() -> void:
	for i in faces.size():
		var face := faces[i]
		var a := projected[int(face.x)]
		var b := projected[int(face.y)]
		var c := projected[int(face.z)]
		var lo := a.min(b).min(c)
		var hi := a.max(b).max(c)
		boxes[i] = Vector4(lo.x, lo.y, hi.x, hi.y)
		edges[3 * i] = edge_plane(b, c, a)
		edges[3 * i + 1] = edge_plane(c, a, b)
		edges[3 * i + 2] = edge_plane(a, b, c)
		var vertex := points[int(face.x)]
		normals[i] = (points[int(face.y)] - vertex).cross(points[int(face.z)] - vertex).normalized()
	# Only light edges with an actual bend. Compare the two original normals
	# before orienting the visible side of each face toward the camera.
	for i in faces.size():
		var strength := Vector3.ONE
		for j in 3:
			var other := neighbours[3 * i + j]
			if other >= 0:
				var cosine := normals[i].dot(normals[other])
				strength[j] = smoothstep(0.001, 0.26, 1.0 - cosine)
		folds[i] = strength
	for i in faces.size():
		if normals[i].dot(Vector3.BACK * FOCAL - points[int(faces[i].x)]) < 0.0:
			normals[i] = -normals[i]
	pass


func bind_sheet(material: ShaderMaterial) -> void:
	material.set_shader_parameter("faces", faces)
	material.set_shader_parameter("print_uv", uv)
	pass


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("aspect", aspect)
	material.set_shader_parameter("formed", formed)
	material.set_shader_parameter("airborne", airborne)
	material.set_shader_parameter("progress", progress)
	material.set_shader_parameter("folds", folds)
	material.set_shader_parameter("screen_bounds", screen_bounds)
	material.set_shader_parameter("boxes", boxes)
	material.set_shader_parameter("edges", edges)
	material.set_shader_parameter("projected", projected)
	material.set_shader_parameter("normals", normals)
	pass
