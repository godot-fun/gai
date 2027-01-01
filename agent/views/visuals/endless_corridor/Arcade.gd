extends RefCounted

## One repeat of the gallery, in metres. The same indexed mesh is instanced
## along the walk and mirrored below the waterline.
const SPAN := 4.8
const WIDTH := 3.8
const SPRING := 3.64
const POOL := 2.56
const LAMP := Vector2(2.74, 2.8)

# UV.x identifies the finish in Masonry.gdshader. Each profile point
# supplies the radius, axial position and finish up to the next point.
enum { STONE, BRASS, INLAY, RECESS, SHAFT, ARCH, PAVING, GLASS, CHAIN }

const RIB := [
	Vector3(-0.41, 0.32, STONE), Vector3(-0.41, 0.24, BRASS),
	Vector3(-0.39, 0.22, INLAY), Vector3(-0.39, 0.18, BRASS),
	Vector3(-0.41, 0.16, RECESS), Vector3(-0.41, -0.16, BRASS),
	Vector3(-0.39, -0.18, INLAY), Vector3(-0.39, -0.22, BRASS),
	Vector3(-0.41, -0.24, STONE), Vector3(-0.41, -0.32, BRASS),
	Vector3(-0.37, -0.37, STONE), Vector3(0.36, -0.37, BRASS),
	Vector3(0.40, -0.32, STONE), Vector3(0.40, 0.32, BRASS),
	Vector3(0.36, 0.37, STONE), Vector3(0.32, 0.37, RECESS),
	Vector3(0.27, 0.32, ARCH), Vector3(-0.21, 0.32, BRASS),
	Vector3(-0.25, 0.37, STONE), Vector3(-0.34, 0.37, BRASS),
	Vector3(-0.37, 0.37, BRASS), Vector3(-0.41, 0.32, STONE),
]
const PIER := [
	Vector3(0.61, 0.32, STONE), Vector3(0.61, 0.55, BRASS),
	Vector3(0.55, 0.61, STONE), Vector3(0.50, 0.61, STONE),
	Vector3(0.50, 0.78, BRASS), Vector3(0.46, 0.82, RECESS),
	Vector3(0.46, 0.91, BRASS), Vector3(0.42, 0.96, SHAFT),
	Vector3(0.38, 3.08, BRASS), Vector3(0.44, 3.12, RECESS),
	Vector3(0.44, 3.22, BRASS), Vector3(0.47, 3.24, STONE),
	Vector3(0.59, 3.43, BRASS), Vector3(0.59, 3.47, STONE),
	Vector3(0.53, 3.51, STONE),
]
const LANTERN := [
	Vector3(0.0, -0.53, BRASS), Vector3(0.042, -0.41, BRASS),
	Vector3(0.012, -0.35, CHAIN), Vector3(0.012, -0.30, BRASS),
	Vector3(0.049, -0.265, BRASS), Vector3(0.042, -0.24, RECESS),
	Vector3(0.134, -0.18, BRASS), Vector3(0.144, -0.143, BRASS),
	Vector3(0.127, -0.128, GLASS), Vector3(0.127, 0.128, BRASS),
	Vector3(0.144, 0.143, BRASS), Vector3(0.144, 0.16, RECESS),
	Vector3(0.182, 0.17, BRASS), Vector3(0.186, 0.186, BRASS),
	Vector3(0.081, 0.225, BRASS), Vector3(0.042, 0.29, BRASS),
	Vector3(0.012, 0.32, CHAIN), Vector3(0.012, 0.43, BRASS),
	Vector3(0.038, 0.48, BRASS), Vector3(0.01, 0.54, CHAIN),
	Vector3(0.01, 2.97, CHAIN),
]

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var finish := PackedVector2Array()
var indices := PackedInt32Array()


func build() -> ArrayMesh:
	var lathe := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP)
	sweep(Transform3D(Basis.IDENTITY, Vector3.UP * SPRING), RIB, WIDTH, 80)
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * WIDTH, 0.0, 0.0)
		sweep(Transform3D(lathe, foot), PIER, 0.0, 32)
		box(foot + Vector3.UP * (SPRING - 0.08), Vector3(0.61, 0.08, 0.61), STONE)
		box(foot + Vector3.UP * (SPRING - 0.01), Vector3(0.63, 0.026, 0.63), BRASS)
		var bay := foot + Vector3(0.0, SPRING, -SPAN * 0.5)
		sweep(Transform3D(Basis(Vector3.UP, -side * PI * 0.5), bay), RIB, SPAN * 0.5, 40)
		sweep(Transform3D(lathe, Vector3(side * LAMP.x, LAMP.y, 0.0)), LANTERN, 0.0, 8)
		steps(side)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = finish
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


## Sweep a section through a half-circle for the arches or a full
## revolution for the columns. Duplicate normals at each moulding.
func sweep(frame: Transform3D, profile: Array, radius: float, segments: int) -> void:
	var angle := PI if radius > 0.0 else TAU
	for edge in profile.size() - 1:
		var a: Vector3 = profile[edge]
		var b: Vector3 = profile[edge + 1]
		var normal := Vector2(b.y - a.y, a.x - b.x).normalized()
		for index in segments + 1:
			var t := angle * index / segments
			var axis := Vector3(cos(t), sin(t), 0.0)
			var n := frame.basis * (axis * normal.x + Vector3.BACK * normal.y)
			var start := vertices.size()
			vertices.append(frame * (axis * (radius + a.x) + Vector3.BACK * a.y))
			vertices.append(frame * (axis * (radius + b.x) + Vector3.BACK * b.y))
			normals.append(n)
			normals.append(n)
			finish.append(Vector2(a.z, t))
			finish.append(Vector2(a.z, t))
			if index > 0:
				quad(start - 2, start - 1, start + 1, start)
	pass


func steps(side: float) -> void:
	for i in 3:
		var width := 0.24 if i < 2 else 2.6
		var height := 0.12 * (1 + i)
		var inner := POOL + 0.24 * i
		var x := side * (inner + width * 0.5)
		box(Vector3(x, height - 0.062, 0.0), Vector3(width * 0.5, 0.062, SPAN * 0.5), PAVING)
		box(Vector3(side * (inner + 0.012), height - 0.028, 0.0), Vector3(0.018, 0.014, SPAN * 0.5), BRASS)
	pass


func box(center: Vector3, extent: Vector3, material: int) -> void:
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for axis in 3:
		var u: Vector3 = axes[(axis + 1) % 3] * extent
		var v: Vector3 = axes[(axis + 2) % 3] * extent
		for side: float in [-1.0, 1.0]:
			var n: Vector3 = axes[axis] * side
			var origin := center + extent * n
			var start := vertices.size()
			for point: Vector3 in [origin - u - v, origin + u - v, origin + u + v, origin - u + v]:
				vertices.append(point)
				normals.append(n)
				finish.append(Vector2(material, 0.0))
			quad(start, start + 1, start + 2, start + 3)
	pass


func quad(a: int, b: int, c: int, d: int) -> void:
	indices.append(a)
	indices.append(b)
	indices.append(c)
	indices.append(a)
	indices.append(c)
	indices.append(d)
	pass
