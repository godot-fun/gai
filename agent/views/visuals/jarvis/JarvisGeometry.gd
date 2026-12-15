class_name JarvisGeometry
extends RefCounted

## A small set of immutable parameter grids. Shaders sweep them into closed
## tubes, vanes or bands. U follows a path, V goes around its cross section.
const BOUNDS := AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
static var grids: Dictionary[Vector2i, PlaneMesh] = {}
static var spheres: Dictionary[Vector2i, SphereMesh] = {}


## Only the UV grid is used. Build it in the engine and share it across
## instances, including both halves of every thin ribbon.
static func grid(length_steps: int, width_steps: int) -> PlaneMesh:
	var key := Vector2i(length_steps, width_steps)
	if not grids.has(key):
		var mesh := PlaneMesh.new()
		mesh.subdivide_width = length_steps - 1
		mesh.subdivide_depth = width_steps - 1
		grids[key] = mesh
	return grids[key]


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


static func batch(parent: Node3D, label: String, mesh: Mesh, material: ShaderMaterial, count: int) -> MultiMeshInstance3D:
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
	return instance
