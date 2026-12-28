extends RefCounted

## Rest pose in bird space. X points forward, Y spans the wings and Z points
## out of the back. Build once and share the geometry across all close passes.
## UV follows each feather. UV2 carries part and serial to MurmurationSwift.
enum Part { BODY, WING, REMEX, COVERT, TAIL, BILL, EYE, UNDER, CONTOUR }

## Stations along the body: X, transverse radius, vertical radius, height.
const BODY := [
	Vector4(-0.39, 0.001, 0.002, 0.023), Vector4(-0.322, 0.035, 0.026, 0.024),
	Vector4(-0.237, 0.052, 0.048, 0.014), Vector4(-0.105, 0.086, 0.083, 0.002),
	Vector4(0.021, 0.103, 0.103, -0.004), Vector4(0.097, 0.097, 0.102, -0.002),
	Vector4(0.154, 0.084, 0.085, 0.012), Vector4(0.202, 0.080, 0.078, 0.037),
	Vector4(0.246, 0.078, 0.075, 0.045), Vector4(0.286, 0.060, 0.055, 0.046),
	Vector4(0.315, 0.037, 0.031, 0.040), Vector4(0.329, 0.003, 0.003, 0.038),
]
const BILL := [
	Vector4(0.28, 0.032, 0.025, 0.028), Vector4(0.309, 0.042, 0.025, 0.032),
	Vector4(0.347, 0.028, 0.019, 0.033), Vector4(0.381, 0.012, 0.009, 0.029),
	Vector4(0.407, 0.001, 0.001, 0.021),
]
## Distinct lengths keep the outer hand swept while the inner fan closes.
const PRIMARIES := [
	Vector2(-0.478, 1.062), Vector2(-0.537, 1.025), Vector2(-0.550, 0.973),
	Vector2(-0.526, 0.918), Vector2(-0.476, 0.859), Vector2(-0.418, 0.800),
	Vector2(-0.362, 0.741), Vector2(-0.308, 0.683), Vector2(-0.257, 0.629),
	Vector2(-0.213, 0.576), Vector2(-0.179, 0.525),
]
## Relative surface area of each patch. The broad primaries carry more
## starlings than the small coverts, independent of mesh tessellation.
const AREA := [440, 123, 76, 6, 36, 28, 4, 4, 0]
const MAP_WIDTH := 256

static var shared: ArrayMesh
static var companion: ArrayMesh
static var rest_map: ImageTexture
static var grid_map: ImageTexture

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var shafts := PackedVector4Array()
var coords := PackedVector2Array()
var parts := PackedVector2Array()
var indices := PackedInt32Array()
var reduced := PackedInt32Array()
var grids := PackedVector4Array()
var surface_vertex_count := 0


## Only touch private geometry arrays here. The caller can run this step
## alongside shader setup before publishing meshes and textures on the main thread.
func carve() -> void:
	loft(BODY, Part.BODY, 36)
	loft(BILL, Part.BILL, 22)
	for side: float in [-1.0, 1.0]:
		eye(side)
		wing(side)
		for i in 5:
			var a := (i + 0.5) / 5.0
			var tip := Vector2(-0.435 - 0.286 * pow(a, 2.7), a * 0.202)
			feather(Part.TAIL, i, side, Vector2(-0.182, 0.019 * a), Vector2(-0.374, a * 0.067), tip, 0.036, 0.004 * a)
	surface_vertex_count = vertices.size()
	contours()
	pass


func build() -> ArrayMesh:
	if shared != null:
		return shared
	if vertices.is_empty():
		carve()
	bake_surface()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TANGENT] = shafts.to_byte_array().to_float32_array()
	data[Mesh.ARRAY_TEX_UV] = coords
	data[Mesh.ARRAY_TEX_UV2] = parts
	data[Mesh.ARRAY_INDEX] = indices
	shared = ArrayMesh.new()
	shared.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	shared.custom_aabb = AABB(Vector3.ONE * -1.3, Vector3.ONE * 2.6)
	data[Mesh.ARRAY_INDEX] = reduced
	companion = ArrayMesh.new()
	companion.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	companion.custom_aabb = shared.custom_aabb
	return shared


## Each parametric grid doubles as a landing surface in the duet. Two small
## shared textures let the GPU place the whole flock without a mesh readback.
func bake_surface() -> void:
	# The contour feathers are shading detail, outside the duet surface.
	var height := ceili(float(surface_vertex_count) / MAP_WIDTH)
	var map := vertices.slice(0, surface_vertex_count)
	map.resize(height * MAP_WIDTH)
	var xyz := Image.create_from_data(MAP_WIDTH, height, false, Image.FORMAT_RGBF, map.to_byte_array())
	var table := Image.create_from_data(grids.size(), 1, false, Image.FORMAT_RGBAF, grids.to_byte_array())
	rest_map = ImageTexture.create_from_image(xyz)
	grid_map = ImageTexture.create_from_image(table)
	pass


func point(vertex: Vector3, normal: Vector3, uv: Vector2, part: Part, serial: int = 0, shaft: Vector3 = Vector3.RIGHT) -> void:
	vertices.append(vertex)
	normals.append(normal)
	shafts.append(Vector4(shaft.x, shaft.y, shaft.z, 1.0))
	coords.append(uv)
	parts.append(Vector2(part, serial))
	pass


func join_grid(start: int, rows: int, columns: int) -> void:
	var section := parts[start]
	var area: int = AREA[int(section.x)]
	if int(section.x) == Part.REMEX and section.y >= PRIMARIES.size():
		area = 26
	if int(section.x) == Part.COVERT and section.y >= 44:
		area = 0
	var grid := Vector4(start, rows, columns, section.x * 64.0 + section.y)
	for i in area:
		grids.append(grid)
	var stride := columns + 1
	reduce_grid(section, start, rows, columns)
	for i in rows:
		for j in columns:
			var a := start + i * stride + j
			indices.append_array(PackedInt32Array([a, a + 1, a + stride, a + stride, a + 1, a + stride + 1]))
	pass


## Index a subset of the same vertices for the middle distance. Keep every
## primary and the shape of the bill, trading away fine barbs and short down.
func reduce_grid(section: Vector2, start: int, rows: int, columns: int) -> void:
	var part := int(section.x)
	if part == Part.CONTOUR or (part == Part.COVERT and section.y >= 22):
		return
	var length := 4
	var width := 2
	match part:
		Part.BODY:
			length = 12
			width = 12
		Part.WING:
			length = 12
			width = 6
		Part.BILL, Part.EYE:
			width = 8
		Part.REMEX:
			length = 7 if section.y < 11 else 4
	var stride := columns + 1
	for i in length:
		var a := start + roundi(float(i * rows) / length) * stride
		var b := start + roundi(float((i + 1) * rows) / length) * stride
		for j in width:
			var left := roundi(float(j * columns) / width)
			var right := roundi(float((j + 1) * columns) / width)
			reduced.append_array(PackedInt32Array([a + left, a + right, b + left, b + left, a + right, b + right]))
	pass


func loft(stations: Array, part: Part, segments: int) -> void:
	var start := vertices.size()
	var steps := (stations.size() - 1) * 4
	for i in range(steps + 1):
		var index := mini(floori(i * 0.25), stations.size() - 2)
		var a: Vector4 = stations[maxi(0, index - 1)]
		var b: Vector4 = stations[index]
		var c: Vector4 = stations[index + 1]
		var d: Vector4 = stations[mini(index + 2, stations.size() - 1)]
		var u := i * 0.25 - index
		var s := b.cubic_interpolate(c, a, d, u)
		var slope := b.cubic_interpolate(c, a, d, u + 0.01) - b.cubic_interpolate(c, a, d, u - 0.01)
		for j in range(segments + 1):
			var v := float(j) / segments
			var y := sin(TAU * v)
			var z := cos(TAU * v)
			var along := Vector3(slope.x, slope.y * y, slope.w + slope.z * z)
			var across := Vector3(0.0, s.y * z, -s.z * y)
			point(Vector3(s.x, s.y * y, s.w + s.z * z), along.cross(across).normalized(), Vector2(float(i) / steps, v), part)
	join_grid(start, steps, segments)
	pass


## Staggered contour feathers lift off the mantle. A small overlap at the
## base catches a shadow, and the tips follow the round breast as it turns.
func contours() -> void:
	const COUNT := 21
	for row in 12:
		for j in COUNT:
			var start := vertices.size()
			var serial := row * COUNT + j
			var splay := sin(3.71 * serial)
			var root := 2.41 + 0.437 * row + 0.063 * splay
			var phi := TAU * (j + 0.5 * (row % 2) + 0.083 * splay) / COUNT
			for i in 7:
				var t := i / 6.0
				var at := root - t * (0.879 - 0.014 * row + 0.097 * splay)
				var k := floori(at)
				var a: Vector4 = BODY[k - 1]
				var b: Vector4 = BODY[k]
				var c: Vector4 = BODY[k + 1]
				var d: Vector4 = BODY[k + 2]
				var station := b.cubic_interpolate(c, a, d, at - k)
				var slope := b.cubic_interpolate(c, a, d, at - k + 0.012) - station
				var taper := pow(maxf(0.0, sin(PI * (0.113 + 0.887 * t))), 0.32)
				for v in 5:
					var side := v * 0.5 - 1.0
					var angle := phi + 0.224 * side * taper + 0.033 * t * splay
					var y := sin(angle)
					var z := cos(angle)
					var h := -0.003 + 0.0064 * t + 0.0036 * (1.0 - side * side) * taper
					var p := Vector3(station.x, (station.y + h) * y, station.w + (station.z + h) * z)
					var normal := Vector3(-(slope.y * y * y + slope.z * z * z + slope.w * z) / slope.x, y, z)
					normal += Vector3(-0.13, z * 0.27 * side, -y * 0.27 * side)
					point(p, normal.normalized(), Vector2(t, side), Part.CONTOUR, serial)
			join_grid(start, 6, 4)
	pass


func eye(side: float) -> void:
	var start := vertices.size()
	var origin := Vector3(0.263, side * 0.070, 0.058)
	for i in 13:
		var latitude := PI * (i / 12.0 - 0.5)
		for j in 25:
			var phi := TAU * j / 24.0
			var n := Vector3(cos(phi) * cos(latitude), sin(phi) * cos(latitude), sin(latitude))
			var offset := n * Vector3(0.020, 0.012, 0.019)
			offset.y -= side * offset.x * 0.31
			point(origin + offset, n, Vector2(n.x, n.z), Part.EYE)
	join_grid(start, 12, 24)
	pass


## A cambered leading edge, then a hand of long primaries, shorter secondaries
## attached to the arm, and smaller overlapping coverts above the quills.
func wing(side: float) -> void:
	var start := vertices.size()
	for i in 30:
		var u := i / 29.0
		var sweep := smoothstep(0.61, 1.0, u)
		var y := 0.046 + 0.664 * u
		var lead := 0.137 + sin(PI * u * 0.82) * 0.068 - 0.171 * sweep
		var half_chord := (0.128 - 0.059 * u) * (1.0 - smoothstep(0.77, 1.0, u))
		var z := 0.027 + 0.011 * u
		for j in 21:
			var phi := j * TAU / 20.0
			var x := lead - half_chord * (1.0 - cos(phi))
			var h := z + (0.035 - u * 0.031) * sin(phi)
			var normal := Vector3(cos(phi) * 0.22, 0.0, sin(phi)).normalized()
			point(Vector3(x, y * side, h), normal, Vector2(u, j / 20.0), Part.WING)
	join_grid(start, 29, 20)
	for i in PRIMARIES.size():
		var a := float(i) / (PRIMARIES.size() - 1)
		var root := Vector2(0.17 - 0.152 * a, 0.447 - 0.058 * a)
		var control := Vector2(0.081 - 0.24 * a, 0.84 - 0.32 * a)
		feather(Part.REMEX, i, side, root, control, PRIMARIES[i], 0.047 + 0.016 * a, 0.013 * (1.0 - a))
	for i in 12:
		var a := (i + 1.0) / 12.0
		var root := Vector2(0.103, 0.45 - 0.385 * a)
		var tip := Vector2(-0.155 - 0.104 * sin(PI * a * 0.82) + 0.006 * sin(i * 1.71), 0.529 - 0.448 * a)
		tip.y += 0.026 * sin(a * TAU)
		feather(Part.REMEX, i + 11, side, root, root.lerp(tip, 0.5) + Vector2(0, 0.046), tip, 0.043, a * 0.008)
	coverts(side)
	pass


## The arm and hand have different feather tracts. Break up the transitions
## with staggered layers, shorter lesser coverts and a small alula at the wrist.
func coverts(side: float) -> void:
	for row in 3:
		for i in 22:
			var scatter := sin(2.61 * i + row * 1.87 + 0.21 * side)
			var a := clampf((i + 0.38 * (row % 2) + 0.086 * scatter) / 21.0, 0.0, 1.0)
			var root := Vector2(0.121 + 0.061 * sin(a * PI * 0.83), 0.068 + 0.44 * a)
			var tip := Vector2(-0.127 + 0.114 * a - 0.13 * pow(a, 5.6), 0.085 + 0.685 * a)
			tip.x -= 0.036 * sin(PI * smoothstep(0.0, 0.71, a)) + 0.009 * scatter
			tip.y += 0.041 * sin(a * PI) - 0.013 * sin(a * TAU)
			if row == 1:
				tip = tip.lerp(root, 0.38 + 0.081 * sin(a * 9.2) + 0.041 * scatter)
			var bend := root.lerp(tip, 0.5) + Vector2(0.046 * a, 0.048 - 0.023 * a)
			if row == 2:
				feather(Part.UNDER, i, side, root, bend, tip, 0.035, -0.046 + a * 0.016)
			else:
				var height := 0.033 + row * 0.013 - 0.011 * a + 0.0017 * scatter
				feather(Part.COVERT, i + row * 22, side, root, bend, tip, 0.033 + 0.003 * scatter, height)
	for i in 17:
		var a := i / 16.0
		var splay := sin(2.15 * i)
		var root := Vector2(0.122 + 0.079 * sin(a * 1.63), 0.067 + 0.352 * a)
		var tip := root + Vector2(-0.127 + 0.037 * a + 0.014 * splay, 0.021 + 0.098 * a)
		var bend := root.lerp(tip, 0.5) + Vector2(0.013 * a, 0.018)
		feather(Part.COVERT, i + 44, side, root, bend, tip, 0.027, 0.055 - 0.012 * a)
	for i in 3:
		var root := Vector2(0.190 - 0.011 * i, 0.396 - 0.013 * i)
		var tip := Vector2(0.069 - 0.008 * i, 0.638 - 0.046 * i)
		feather(Part.COVERT, i + 61, side, root, Vector2(0.185 - 0.018 * i, 0.532), tip, 0.021, 0.041 - 0.002 * i)
	pass


func feather(part: Part, serial: int, side: float, base: Vector2, control: Vector2, tip: Vector2, width: float, layer: float) -> void:
	var start := vertices.size()
	var covert := part == Part.COVERT or part == Part.UNDER
	var steps := 10 if covert else 18
	var rounded := covert or (part == Part.REMEX and serial >= 11)
	var grain := sin(4.72 * serial + 0.19 * side)
	for i in range(steps + 1):
		var t := 1.0 - pow(1.0 - float(i) / steps, 1.43 if rounded else 1.18)
		var shaft := base.lerp(control, t).lerp(control.lerp(tip, t), t)
		var derivative := 2.0 * (control.lerp(tip, t) - base.lerp(control, t))
		var direction := derivative.normalized()
		var across := Vector2(-direction.y, direction.x)
		var taper := pow(maxf(sin(PI * (0.17 + t * 0.83)), 0.0), 0.33 if rounded else 0.57)
		var z := 0.019 + 0.033 * sin(shaft.y * PI) - 0.030 * shaft.y + layer - 0.022 * t * t
		var rise := derivative.y * (0.033 * PI * cos(shaft.y * PI) - 0.030) - 0.044 * t
		if part == Part.TAIL:
			z = 0.022 + 0.052 * t * t + layer
			rise = 0.104 * t
		var tangent := Vector3(derivative.x, derivative.y * side, rise).normalized()
		var sign_z := -1.0 if part == Part.UNDER else 1.0
		var twist := (0.12 + 0.09 * grain) * t
		for j in 7:
			var v := (j - 3.0) / 3.0
			var xy := shaft + across * v * width * taper * (1.0 + (0.20 + 0.08 * grain) * v)
			var dome := sign_z * (0.0046 * (1.0 - v * v) + twist * width * v) * taper
			var slope := sign_z * (v * 0.0092 / width - twist)
			var n := Vector3(across.x * slope, across.y * side * slope, 1.0).slide(tangent).normalized()
			point(Vector3(xy.x, xy.y * side, z + dome), n, Vector2(t, v), part, serial, tangent)
	join_grid(start, steps, 6)
	pass
