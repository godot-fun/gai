extends RefCounted

## Parametric surfaces for the translucent bell, oral arms and fishing
## tentacles. Only the topology is shared. Their contractions travel
## down each ribbon at a different speed in the vertex shader.
var vertices := PackedVector3Array()
var uv := PackedVector2Array()
var indices := PackedInt32Array()


func jellyfish() -> ArrayMesh:
	grid(64, 16, Vector3.ZERO)
	for i in 5:
		grid(4, 48, Vector3(1.0, TAU * i / 5.0, fmod(i * 0.618, 1.0)))
	for i in 19:
		grid(1, 40, Vector3(2.0, TAU * i / 19.0, fmod(i * 0.618, 1.0)))
	grid(1, 1, Vector3(3.0, 0.0, 0.0))
	return mesh()


## Diamond sections, a dorsal fin and a forked tail. The lateral line
## remains a shared edge, so each fish can catch a flash of sunlight.
func herring() -> ArrayMesh:
	grid(4, 4, Vector3.ZERO)
	var profile := [Vector2(0.44, 0.005), Vector2(0.28, 0.125), Vector2(0.055, 0.16), Vector2(-0.15, 0.095), Vector2(-0.32, 0.032)]
	for i in vertices.size():
		var angle := uv[i].x * TAU
		var point: Vector2 = profile[roundi(uv[i].y * 4)]
		vertices[i] = Vector3(point.x, point.y * sin(angle), point.y * 0.45 * cos(angle))
	for side: float in [-1.0, 1.0]:
		triangle(Vector3(-0.27, 0.03 * side, 0.0), Vector3(-0.56, 0.168 * side, 0.0), Vector3(-0.39, 0.0, 0.0))
		triangle(Vector3(-0.27, 0.03 * side, 0.0), Vector3(-0.27, 0.0, 0.0), Vector3(-0.39, 0.0, 0.0))
	triangle(Vector3(0.09, 0.13, 0.0), Vector3(-0.085, 0.23, 0.0), Vector3(-0.16, 0.086, 0.0))
	return mesh()


func triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	for point: Vector3 in [a, b, c]:
		indices.append(vertices.size())
		vertices.append(point)
		uv.append(Vector2.ONE)
	pass


## Divide into broad fronds at the base and finer, upward-growing
## branches at the rim. A small out-of-plane bend catches the current.
func sea_fan() -> ArrayMesh:
	fork(Vector3.ZERO, 0.0, 0.22, 0, 1.0)
	return mesh()


func fork(root: Vector3, angle: float, reach: float, level: int, branch: float) -> void:
	var along := Vector3(sin(angle), cos(angle), 0.18 * sin(branch * 2.93))
	var side := Vector3(along.y, -along.x, 0.0)
	var tip := root + along * reach
	var width := 0.026 * pow(0.837, level)
	var start := vertices.size()
	for step in 4:
		var u := float(step) / 3.0
		var arc := 0.057 * reach * sin(u * PI) * sin(6.71 * branch + 3.18 * u)
		for edge: float in [-1.0, 1.0]:
			var polyp := 1.54 if level == 6 and step == 3 else 1.0 - 0.25 * u
			var across := arc + edge * width * polyp
			vertices.append(root.lerp(tip, u) + side * across + along * (u - 0.5) * width)
			uv.append(Vector2((level + u) / 7.0, edge))
		if step > 0:
			var at := start + step * 2
			indices.append_array(PackedInt32Array([at - 2, at - 1, at, at, at - 1, at + 1]))
	if level < 6:
		for turn: float in [-1.0, 1.0]:
			var spread := 0.42 + 0.14 * cos(branch * 4.1 + turn) + 0.35 / (1.0 + level)
			var next := 0.61 * angle + turn * spread
			fork(tip, next, reach * (0.92 + 0.095 * sin(branch + turn)), level + 1, 2.0 * branch + 0.5 + turn * 0.5)
	pass


func grid(columns: int, rows: int, channel: Vector3) -> void:
	for i in rows + 1:
		for j in columns + 1:
			var at := vertices.size()
			vertices.append(channel)
			uv.append(Vector2(float(j) / columns, float(i) / rows))
			if i > 0 and j > 0:
				indices.append(at - columns - 2)
				indices.append(at - 1)
				indices.append(at)
				indices.append(at)
				indices.append(at - columns - 1)
				indices.append(at - columns - 2)
	pass


func mesh() -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return result
