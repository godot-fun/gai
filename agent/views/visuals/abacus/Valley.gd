extends Node2D

## Cache both banks across windows. A detached effect never owns a
## background task, and resizing only changes two canvas transforms.
const Palace := preload("res://agent/views/visuals/abacus/Palace.gd")
const VALLEY := preload("res://agent/views/visuals/abacus/Valley.gdshader")

const LANTERNS := preload("res://agent/views/visuals/abacus/Lanterns.gdshader")
static var banks: Array[ArrayMesh] = []
var sky_lights := ShaderMaterial.new()
var ascent := 0.0
var last_phase := 0.0
var paint := ShaderMaterial.new()


static func prepare() -> void:
	banks.append(ArrayMesh.new())
	banks.append(ArrayMesh.new())
	var data: Array = await ExecutorHelper.async_execute_pooled(func() -> Array:
		return [Palace.new().build(false), Palace.new().build(true)]
	)
	for i in range(banks.size()):
		banks[i].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data[i])
	pass


func setup() -> void:
	name = "Valley"
	paint.shader = VALLEY
	if banks.is_empty():
		prepare()
	for mesh in banks:
		var bank := MeshInstance2D.new()
		bank.mesh = mesh
		bank.material = paint
		add_child(bank)
	var flights := MultiMesh.new()
	flights.mesh = QuadMesh.new()
	flights.transform_format = MultiMesh.TRANSFORM_2D
	flights.instance_count = 114
	flights.custom_aabb = AABB(Vector3(-8, -8, -4), Vector3(32768, 32768, 8))
	for i in range(flights.instance_count):
		flights.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var lanterns := MultiMeshInstance2D.new()
	lanterns.multimesh = flights
	sky_lights.shader = LANTERNS
	lanterns.material = sky_lights
	add_child(lanterns)
	pass


func align(bounds: Vector2, unit: float, phase: float, cursor: Vector2, closing: float, flare: float, light: bool) -> void:
	var reach := minf(1.0, bounds.x / (unit * 15.8))
	var morning := smoothstep(0.0, 1.38, phase)
	if phase < last_phase:
		last_phase = 0.0
		ascent = 0.0
	ascent += (phase - last_phase) * (1.0 + flare * 1.08)
	last_phase = phase
	sky_lights.set_shader_parameter("phase", phase)
	sky_lights.set_shader_parameter("unit", unit)
	sky_lights.set_shader_parameter("field", bounds / unit)
	sky_lights.set_shader_parameter("gaze", cursor)
	sky_lights.set_shader_parameter("daylight", light)
	sky_lights.set_shader_parameter("celebration", flare)
	sky_lights.set_shader_parameter("ascent", ascent)
	paint.set_shader_parameter("phase", phase)
	paint.set_shader_parameter("daylight", light)
	paint.set_shader_parameter("flourish", flare)
	for i in range(2):
		var bank := get_child(i) as MeshInstance2D
		var side := 1.0 if i == 0 else -1.0
		bank.position = Vector2(float(i) * bounds.x, bounds.y + unit * (0.26 * (1.0 - morning) + 0.075))
		bank.position += cursor * unit * Vector2(0.18, 0.063)
		bank.scale = Vector2(side, -1.0) * unit * reach
	modulate.a = morning * (1.0 - closing) * smoothstep(16.0, 52.0, unit)
	pass
