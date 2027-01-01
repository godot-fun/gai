extends RefCounted

## Normalized sections along a humpback. Each row describes a station,
## the two edges of the silhouette and the half-width perpendicular to it.
## The body runs from the upper lip to the peduncle along negative X.
const BODY := [
	Vector4(0.000, 0.026, 0.018, 0.001),
	Vector4(0.004, 0.035, 0.002, 0.020),
	Vector4(0.015, 0.044, -0.015, 0.038),
	Vector4(0.046, 0.056, -0.046, 0.055),
	Vector4(0.10, 0.063, -0.083, 0.068),
	Vector4(0.17, 0.076, -0.109, 0.079),
	Vector4(0.23, 0.102, -0.119, 0.090),
	Vector4(0.29, 0.110, -0.120, 0.098),
	Vector4(0.37, 0.108, -0.112, 0.099),
	Vector4(0.46, 0.099, -0.098, 0.088),
	Vector4(0.56, 0.084, -0.072, 0.072),
	Vector4(0.65, 0.069, -0.047, 0.054),
	Vector4(0.71, 0.059, -0.031, 0.041),
	Vector4(0.77, 0.043, -0.022, 0.030),
	Vector4(0.86, 0.030, -0.018, 0.018),
	Vector4(0.915, 0.022, -0.016, 0.016),
	Vector4(0.950, 0.012, -0.011, 0.023),
	Vector4(0.986, 0.001, -0.002, 0.002),
]
# Centerline, leading and trailing edges and half-thickness of one foil.
const FLIPPER := [
	Vector4(0.0, 0.290, 0.375, 0.006),
	Vector4(0.08, 0.285, 0.39, 0.021),
	Vector4(0.19, 0.292, 0.411, 0.020),
	Vector4(0.33, 0.314, 0.438, 0.016),
	Vector4(0.49, 0.343, 0.460, 0.011),
	Vector4(0.67, 0.388, 0.482, 0.008),
	Vector4(0.84, 0.437, 0.499, 0.005),
	Vector4(0.97, 0.495, 0.523, 0.003),
	Vector4(1.0, 0.525, 0.526, 0.0004),
]
const FLUKE := [
	Vector4(0.0, 0.910, 0.983, 0.011),
	Vector4(0.06, 0.909, 0.996, 0.012),
	Vector4(0.16, 0.906, 0.995, 0.014),
	Vector4(0.30, 0.906, 0.990, 0.013),
	Vector4(0.52, 0.914, 0.982, 0.010),
	Vector4(0.71, 0.933, 0.985, 0.007),
	Vector4(0.88, 0.963, 0.998, 0.004),
	Vector4(0.97, 0.996, 1.014, 0.002),
	Vector4(1.0, 1.024, 1.0245, 0.0003),
]
const DORSAL := [
	Vector4(0.0, 0.57, 0.773, 0.018),
	Vector4(0.31, 0.63, 0.713, 0.011),
	Vector4(0.59, 0.661, 0.70, 0.007),
	Vector4(0.85, 0.688, 0.708, 0.004),
	Vector4(1.0, 0.716, 0.717, 0.0002),
]
enum { SKIN, PECTORAL, TAIL, FIN }

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var region := PackedVector2Array()
var indices := PackedInt32Array()


func build() -> ArrayMesh:
	loft(BODY, SKIN, 1.0, 42)
	for side: float in [-1.0, 1.0]:
		loft(FLIPPER, PECTORAL, side, 18)
		loft(FLUKE, TAIL, side, 14)
	loft(DORSAL, FIN, 1.0, 12)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = region
	data[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return result


## Interpolate transverse rings, then differentiate the actual surface.
## Sharing the wrap edge avoids a seam down the flank in grazing light.
func loft(profile: Array, part: int, side: float, count: int) -> void:
	var start := vertices.size()
	var rows := (profile.size() - 1) * 5 + 1
	for row in rows:
		var i := mini(floori(row / 5.0), profile.size() - 2)
		var a: Vector4 = profile[i]
		var ring := a.cubic_interpolate(profile[i + 1], profile[maxi(0, i - 1)], profile[mini(i + 2, profile.size() - 1)], float(row - i * 5) / 5.0)
		for j in count:
			var angle := TAU * j / count
			vertices.append(point_on_ring(part, side, ring, angle))
			region.append(Vector2(part, ring.x))
	var orientation := -1.0 if part == FIN else side
	for row in rows:
		for j in count:
			var index := start + row * count + j
			var next := start + row * count + (j + 1) % count
			var previous := start + row * count + (j + count - 1) % count
			var around := vertices[next] - vertices[previous]
			var along := vertices[index + (count if row + 1 < rows else 0)] - vertices[index - (count if row > 0 else 0)]
			normals.append(around.cross(along).normalized() * orientation)
			if row > 0:
				indices.append(index - count)
				indices.append(next - count)
				indices.append(next)
				indices.append(next)
				indices.append(index)
				indices.append(index - count)
	if part == SKIN:
		# The head-on pass exposes the two open ends of the loft.
		for row: int in [0, rows - 1]:
			var first := start + row * count
			var pole := vertices.size()
			vertices.append((vertices[first] + vertices[first + (count >> 1)]) * 0.5)
			normals.append(Vector3.RIGHT if row == 0 else Vector3.LEFT)
			region.append(region[first])
			for j in count:
				indices.append(pole)
				indices.append(first + j)
				indices.append(first + (j + 1) % count)
	pass


func point_on_ring(part: int, side: float, ring: Vector4, angle: float) -> Vector3:
	var u := ring.x
	var across := cos(angle)
	var elevation := sin(angle)
	if part == SKIN:
		var y := lerpf(ring.z, ring.y, 0.5 + 0.5 * elevation)
		var breadth := ring.w * (1.0 - 0.09 * elevation)
		# The shelf of the lower jaw and a rolled upper lip.
		var lip := 0.025 - 0.050 * smoothstep(0.012, 0.275, u)
		breadth += 0.005 * exp(-absf(y - lip + 0.012) * 110.0) * (1.0 - smoothstep(0.21, 0.28, u))
		return Vector3(0.45 - u, y, across * breadth)
	var x := 0.45 - lerpf(ring.z, ring.y, 0.5 + 0.5 * across)
	var thickness := maxf(ring.w, 0.0002) * elevation
	if part == FIN:
		return Vector3(x, 0.060 + 0.053 * u - (0.45 - x - 0.64) * 0.17, thickness)
	if part == TAIL:
		return Vector3(x, 0.017 * u * u + thickness, side * 0.189 * u)
	var bumps := 0.004 * sin(u * 58.0) * sin(u * PI) * maxf(across, 0.0)
	return Vector3(x + bumps, -0.029 - u * 0.057 - u * u * 0.084 + thickness, side * (0.074 + 0.249 * u))
