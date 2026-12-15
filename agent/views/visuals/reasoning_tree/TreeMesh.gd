extends RefCounted

## One indexed surface per material. UV describes the cross-section or sprite quad,
## COLOR packs style/tint/seed/opacity, CUSTOM0 holds the continuous animation data.
var points := PackedVector2Array()
var uvs := PackedVector2Array()
var colors := PackedColorArray()
var parameters := PackedVector4Array()
var indices := PackedInt32Array()
var destinations := PackedVector4Array()


func push(point: Vector2, uv: Vector2, color: Color, data: Vector4) -> void:
	points.append(point)
	uvs.append(uv)
	colors.append(color)
	parameters.append(data)
	pass


func quad(index: int) -> void:
	indices.append(index)
	indices.append(index + 1)
	indices.append(index + 2)
	indices.append(index + 2)
	indices.append(index + 1)
	indices.append(index + 3)
	pass


func bake() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = parameters.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_INDEX] = indices
	var format := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not destinations.is_empty():
		assert(destinations.size() == points.size())
		arrays[Mesh.ARRAY_CUSTOM1] = destinations.to_byte_array().to_float32_array()
		format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return mesh
