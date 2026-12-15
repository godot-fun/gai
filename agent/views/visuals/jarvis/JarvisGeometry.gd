class_name JarvisGeometry
extends RefCounted

## A small set of immutable parameter grids. Shaders sweep them into closed
## tubes, vanes or bands. U follows a path, V goes around its cross section.
const BOUNDS := AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
static var grids: Dictionary[Vector2i, ArrayMesh] = {}
static var spheres: Dictionary[Vector2i, SphereMesh] = {}


static func grid(length_steps: int, width_steps: int) -> ArrayMesh:
	var key := Vector2i(length_steps, width_steps)
	if grids.has(key):
		return grids[key]
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var row := width_steps + 1
	points.resize((length_steps + 1) * row)
	uv.resize(points.size())
	indices.resize(length_steps * width_steps * 6)
	for i in length_steps + 1:
		for j in row:
			var st := Vector2(float(i) / length_steps, float(j) / width_steps)
			var a := i * row + j
			uv[a] = st
			points[a] = Vector3(st.x, st.y, 0.0)
			if i < length_steps and j < width_steps:
				var q := (i * width_steps + j) * 6
				indices[q] = a
				indices[q + 1] = a + 1
				indices[q + 2] = a + row
				indices[q + 3] = a + row
				indices[q + 4] = a + 1
				indices[q + 5] = a + row + 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = BOUNDS
	grids[key] = mesh
	return mesh


static func sphere(segments: int, rings: int) -> SphereMesh:
	var key := Vector2i(segments, rings)
	if spheres.has(key):
		return spheres[key]
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = segments
	mesh.rings = rings
	spheres[key] = mesh
	return mesh


static func surface(parent: Node3D, label: String, mesh: Mesh, material: ShaderMaterial) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func batch(parent: Node3D, label: String, mesh: Mesh, material: ShaderMaterial, count: int) -> MultiMesh:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_custom_data = true
	data.mesh = mesh
	data.instance_count = count
	data.custom_aabb = BOUNDS
	for i in count:
		data.set_instance_transform(i, Transform3D.IDENTITY)
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = data
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return data
