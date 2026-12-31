extends Node3D

## A removable central boss. It starts at the scale of the whole sky and
## seats in the inner rail, then lifts clear before the rods straighten.
const Koi := preload("res://agent/views/visuals/abacus/Koi.gd")
const FISH := preload("res://agent/views/visuals/abacus/Koi.gdshader")
const POOL := preload("res://agent/views/visuals/abacus/Pool.gdshader")
static var sculpture: ArrayMesh

var glaze := ShaderMaterial.new()
var fish := ShaderMaterial.new()


func setup() -> void:
	name = "Pond"
	var plate := PlaneMesh.new()
	plate.orientation = PlaneMesh.FACE_Z
	var pool := MeshInstance3D.new()
	pool.mesh = plate
	glaze.shader = POOL
	pool.material_override = glaze
	pool.position.z = -0.245
	add_child(pool)
	if sculpture == null:
		prepare()
	var shoal := MultiMesh.new()
	shoal.mesh = sculpture
	shoal.transform_format = MultiMesh.TRANSFORM_3D
	shoal.instance_count = 2
	shoal.custom_aabb = AABB(Vector3(-1, -1, -0.5), Vector3(2, 2, 1))
	for i in range(2):
		shoal.set_instance_transform(i, Transform3D.IDENTITY)
	var pair := MultiMeshInstance3D.new()
	pair.multimesh = shoal
	fish.shader = FISH
	pair.material_override = fish
	add_child(pair)
	pass


static func prepare() -> void:
	sculpture = ArrayMesh.new()
	var data: Array = await ExecutorHelper.async_execute_pooled(func() -> Array: return Koi.new().arrays())
	sculpture.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	pass


func ripple(phase: float, flare: float) -> void:
	glaze.set_shader_parameter("phase", phase)
	glaze.set_shader_parameter("flare", flare)
	fish.set_shader_parameter("phase", phase)
	fish.set_shader_parameter("flare", flare)
	pass
