extends RefCounted

## Bind pose of a longfin carp, viewed from above. X is the station along
## the spine. The vertex shader transports the fins, barbels and eyes with
## the body, with increasing lateral freedom towards each trailing edge.
enum Part { SKIN, FIN, SOCKET, IRIS, PUPIL, REFLEX, BARBEL, LIP }

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var coords := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()


func arrays() -> Array:
	body()
	for side: float in [-1.0, 1.0]:
		# Paired pectorals and smaller pelvic fins.
		fin(side, 0.157, 0.143, 0.236, 0.176, -0.034)
		fin(side, 0.358, 0.078, 0.169, 0.121, -0.038)
		caudal(side)
		eye(side)
		barbel(side)
		oval(Vector3(0.014, 0.032 * side, -0.004), Vector3(0.021, 0.047, 0.026), Part.LIP)
	dorsal()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = coords
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	return data


func vertex(p: Vector3, normal: Vector3, uv: Vector2, part: Part, flutter: float = 0.0) -> void:
	vertices.append(p)
	normals.append(normal.normalized())
	coords.append(uv)
	colors.append(Color(float(part) / 255.0, flutter, 0.0))
	pass


func stitch(first: int, count: int) -> void:
	for i in range(count):
		var a := first + i
		var b := a + count + 1
		indices.append(a)
		indices.append(b)
		indices.append(a + 1)
		indices.append(a + 1)
		indices.append(b)
		indices.append(b + 1)
	pass


static func girth(t: float) -> float:
	var nose := sqrt(maxf(0.0, 1.0 - pow(1.0 - minf(1.0, t * 4.2), 2.0)))
	var jaw := 0.69 + 0.31 * smoothstep(0.0, 0.33, t)
	return jaw * nose * (0.035 + 0.173 * (1.0 - smoothstep(0.25, 0.935, t))) + 0.001


func body() -> void:
	const STEPS := 78
	const SIDES := 40
	for i in range(STEPS + 1):
		var t := float(i) / STEPS
		var w := girth(t)
		var slope := (girth(minf(1.0, t + 0.006)) - girth(maxf(0.0, t - 0.006))) / 0.014
		var first := vertices.size()
		for j in range(SIDES + 1):
			var v := float(j) / SIDES
			var n := Vector2.from_angle(TAU * v)
			var p := Vector3(0.683 * t, w * n.x, 0.77 * w * n.y)
			vertex(p, Vector3(-slope, n.x, n.y / 0.77), Vector2(t, v), Part.SKIN)
		if i > 0:
			stitch(first - SIDES - 1, SIDES)
	pass


func oval(center: Vector3, radii: Vector3, part: Part) -> void:
	const STEPS := 10
	const SIDES := 16
	for i in range(STEPS + 1):
		var a := PI * (float(i) / STEPS - 0.5)
		var first := vertices.size()
		for j in range(SIDES + 1):
			var b := TAU * float(j) / SIDES
			var n := Vector3(sin(a), cos(a) * sin(b), cos(a) * cos(b))
			vertex(center + radii * n, n / radii, Vector2(float(i) / STEPS, float(j) / SIDES), part)
		if i > 0:
			stitch(first - SIDES - 1, SIDES)
	pass


func eye(side: float) -> void:
	var socket := Vector3(0.087, side * 0.112, 0.062)
	oval(socket, Vector3(0.025, 0.036, 0.031), Part.SOCKET)
	oval(socket + Vector3(-0.002, side * 0.008, 0.013), Vector3(0.018, 0.026, 0.024), Part.IRIS)
	oval(socket + Vector3(-0.005, side * 0.011, 0.021), Vector3(0.013, 0.019, 0.018), Part.PUPIL)
	oval(socket + Vector3(-0.009, side * 0.018, 0.036), Vector3(0.004, 0.006, 0.006), Part.REFLEX)
	pass


func barbel(side: float) -> void:
	for i in range(26):
		var t := float(i) / 25.0
		var x := 0.03 - 0.049 * sin(PI * t) + 0.124 * t * t
		var y := 0.047 + 0.209 * t + 0.017 * sin(4.3 * t)
		for edge: float in [-1.0, 1.0]:
			vertex(Vector3(x + edge * 0.006 * (1.0 - 0.91 * t), y * side, 0.018 + t * 0.04),
					Vector3.BACK, Vector2(t, edge), Part.BARBEL, 0.35 * t * t)
		if i > 0:
			stitch(vertices.size() - 4, 1)
	pass


func fin(side: float, x: float, root: float, span: float, reach: float, depth: float) -> void:
	const STEPS := 24
	const RAYS := 18
	for i in range(STEPS + 1):
		var t := float(i) / STEPS
		var first := vertices.size()
		for j in range(RAYS + 1):
			var v := float(j) / RAYS
			var rim := (0.033 * sin(v * 18.0) + 0.016 * sin(v * 43.0)) * t * t
			var length := t * (1.0 - 0.53 * v + 0.16 * sin(PI * v))
			var along := x + span * (1.16 * length + v * (0.28 + 0.48 * t) + rim)
			var width := root + reach * (1.18 * sin(length * 2.03) - 0.83 * t * v + rim)
			width *= 0.48 + 0.52 * smoothstep(0.0, 0.42, t)
			var lift := depth + 0.048 * sin(PI * t) + 0.014 * t * cos(PI * v * 8.0)
			vertex(Vector3(along, side * width, lift), Vector3(-0.3 * cos(PI * t), side * 0.39 * sin(PI * v * 8.0), 1),
					Vector2(t, v), Part.FIN, 0.62 * t)
		if i > 0:
			stitch(first - RAYS - 1, RAYS)
	pass


func caudal(side: float) -> void:
	const STEPS := 40
	const RAYS := 28
	for i in range(STEPS + 1):
		var t := float(i) / STEPS
		var first := vertices.size()
		for j in range(RAYS + 1):
			var v := float(j) / RAYS
			var tip := 0.182 + 0.184 * smoothstep(0.0, 1.0, v) + 0.012 * sin(v * 17.0) + 0.006 * sin(v * 36.0)
			var x := 0.612 + t * tip
			var y := v * (0.026 + 0.162 * sin(2.87 * t) + 0.033 * t)
			var lift := t * (0.043 * sin(v * 6.3) + 0.019 * sin(v * 27.2))
			vertex(Vector3(x, side * y, lift), Vector3(-0.23 * cos(t * 4.1), side * 0.56 * cos(v * 27.2), 1),
					Vector2(t, v), Part.FIN, t)
		if i > 0:
			stitch(first - RAYS - 1, RAYS)
	pass


func dorsal() -> void:
	const STEPS := 42
	for i in range(STEPS + 1):
		var t := float(i) / STEPS
		var first := vertices.size()
		for j in range(6):
			var v := float(j) / 5.0
			var x := 0.217 + 0.362 * t + 0.087 * v
			var ridge := sin(PI * t) * (0.075 + 0.011 * cos(t * 25.0))
			var z := 0.77 * girth(x / 0.683) + 0.083 * v - 0.032
			vertex(Vector3(x, v * ridge, z), Vector3(0, v - 0.7, 0.54), Vector2(v, t), Part.FIN, 0.28 * v)
		if i > 0:
			stitch(first - 6, 5)
	pass
