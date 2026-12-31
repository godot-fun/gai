extends RefCounted

## Build one indexed mesh. Every island carries a pivot and a launch seed
## on all of its triangles. Shared cuts have identical endpoints, opposite
## inner normals and independent angular momentum once the pressure hits.
const Fracture := preload("res://agent/views/visuals/abacus/Fracture.gd")
const FORMAT := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
const LAYERS := 32
const CHIPS := 2304

var vertices := PackedVector3Array()
var uv := PackedVector2Array()
var pieces := PackedVector4Array()
var borders := PackedVector4Array()
var groups: Array[PackedInt32Array] = []
var indices := PackedInt32Array()
var island := Vector4.ZERO


func vertex(position: Vector2, kind: float, across: float, edge: Vector4) -> void:
	vertices.append(Vector3(position.x, position.y, 0.0))
	uv.append(Vector2(kind, across))
	pieces.append(island)
	borders.append(edge)
	pass


func strip(a: Vector2, b: Vector2, left: Vector4, right: Vector4, kind: float) -> void:
	var base := vertices.size()
	vertex(a, kind, 0.0, left)
	# The fractional part marks the far end for the swept shutter pass.
	vertex(b, kind + 0.125, 0.0, right)
	vertex(b, kind + 0.125, 1.0, right)
	vertex(a, kind, 1.0, left)
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	pass


## An optical glint is centred on a vertex of its parent. Keep its
## launch data so it never separates from a spinning tip.
func highlight(tip: Vector2, edge: Vector4) -> void:
	var base := vertices.size()
	vertex(tip, 5.0, 0.0, edge)
	vertex(tip, 6.0, 0.0, edge)
	vertex(tip, 6.0, 1.0, edge)
	vertex(tip, 5.0, 1.0, edge)
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	pass


func pane(sheet: Fracture, face: PackedInt32Array, seed: float) -> void:
	var outline := sheet.polygon(face)
	var triangles := Fracture.triangulate(outline)
	if triangles.is_empty():
		return
	var center := Vector2.ZERO
	var area := 0.0
	var first := 1.0
	var corner := Vector2.ZERO
	var glint := Vector4.ZERO
	for i in range(0, triangles.size(), 3):
		var a := outline[triangles[i]]
		var b := outline[triangles[i + 1]]
		var c := outline[triangles[i + 2]]
		var measure := absf((b - a).cross(c - a)) * 0.5
		center += (a + b + c) * measure
		area += measure
	if area < 0.000000001:
		return
	center /= 3.0 * area
	island = Vector4(center.x, center.y, seed, sqrt(area))
	for step in face:
		var seam := sheet.seams[step >> 1]
		if absf(seam.power) > Fracture.REBOUND:
			first = minf(first, seam.start)
	var base := vertices.size()
	for p in outline:
		vertex(p, 0.0, 0.0, Vector4(0, 0, 0, first))
	for i in triangles:
		indices.append(base + i)
	# The moving wall has physical thickness. The narrow second strip
	# is a bevel on its incident face, carrying the crack propagation.
	for i in range(face.size()):
		var step := face[i]
		var seam := sheet.seams[step >> 1]
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var inward := (a - b).orthogonal().normalized()
		var reverse := bool(step & 1)
		var left := Vector4(inward.x, inward.y, seam.power, seam.finish if reverse else seam.start)
		var right := Vector4(inward.x, inward.y, seam.power, seam.start if reverse else seam.finish)
		strip(a, b, left, right, 1.0)
		strip(a, b, left, right, 2.0)
		if absf(seam.power) > absf(glint.z):
			corner = a
			glint = left
	highlight(corner, glint)
	pass


## Thin chips break off real cut edges. Barycentric coordinates let the
## shader light their three rims even when a chip is under one pixel wide.
func flake(sheet: Fracture, seed: float) -> void:
	var random := sheet.random
	var seam := sheet.seams[random.randi_range(4, sheet.seams.size() - 1)]
	var p := sheet.points[seam.a].lerp(sheet.points[seam.b], random.randf())
	var width := 0.0017 + 0.021 * pow(random.randf(), 3.1)
	var blade := Vector2.from_angle(random.randf() * TAU) * width
	var normal := blade.orthogonal() * random.randf_range(0.17, 0.78)
	var base := vertices.size()
	island = Vector4(p.x, p.y, seed, -width)
	var edge := Vector4(blade.x, blade.y, seam.power, seam.start)
	var tip := p + blade * random.randf_range(0.73, 1.62)
	vertex(tip, 3.0, 1.0, edge)
	vertex(p - blade * 0.73 - normal * 0.69, 4.0, 0.0, edge)
	vertex(p - blade * random.randf_range(-0.26, 1.22) + normal, 3.0, 0.0, edge)
	indices.append_array(PackedInt32Array([base, base + 1, base + 2]))
	highlight(tip, edge)
	pass


## Submit slow pieces first. Depth testing handles the final ordering
## within each group when the rotating glass crosses itself.
func build(field: Vector2, polarity: float) -> Array:
	var sheet := Fracture.new()
	sheet.cut(field, polarity)
	groups.resize(LAYERS)
	var count := sheet.pieces.size()
	for i in range(count + CHIPS):
		var seed := sheet.random.randf()
		indices = PackedInt32Array()
		if i < count:
			pane(sheet, sheet.pieces[i], seed)
		else:
			flake(sheet, seed)
		groups[mini(LAYERS - 1, int(seed * LAYERS))].append_array(indices)
	indices = PackedInt32Array()
	for group in groups:
		indices.append_array(group)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM0] = pieces.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_CUSTOM1] = borders.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
