extends Node2D

## Cache both banks across windows. A detached effect never owns a
## background task, and resizing only changes two canvas transforms.
const Palace := preload("res://agent/views/visuals/abacus/Palace.gd")
const VALLEY := preload("res://agent/views/visuals/abacus/Valley.gdshader")
const LANTERNS := preload("res://agent/views/visuals/abacus/Lanterns.gdshader")
const FIREWORKS := preload("res://agent/views/visuals/abacus/Fireworks.gdshader")
const SHELLS := 8
const INSTANCES_PER_SHELL := 512
const SHOW_DURATION := 3.4
static var banks: Array[ArrayMesh] = []
var shells := MultiMeshInstance2D.new()
var sparks := ShaderMaterial.new()
var launch_time := -SHOW_DURATION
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
	shells.name = "Fireworks"
	setup_batch(shells, sparks, FIREWORKS, SHELLS * INSTANCES_PER_SHELL)
	clear()
	var lanterns := MultiMeshInstance2D.new()
	lanterns.name = "Lanterns"
	setup_batch(lanterns, sky_lights, LANTERNS, 114)
	pass


func setup_batch(layer: MultiMeshInstance2D, paint_layer: ShaderMaterial, shader: Shader, amount: int) -> void:
	var batch := MultiMesh.new()
	batch.mesh = QuadMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.instance_count = amount
	batch.custom_aabb = AABB(Vector3(-8, -8, -4), Vector3(32768, 32768, 8))
	for i in range(amount):
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
	layer.multimesh = batch
	paint_layer.shader = shader
	layer.material = paint_layer
	add_child(layer)
	pass


## A salvo answers the carry from one bank to the other, one shell per
## digit. Repeated messages cannot restart a shell while it is in flight.
func celebrate(phase: float, columns: int) -> void:
	if phase < launch_time + SHOW_DURATION or columns < 2:
		return
	launch_time = phase
	shells.multimesh.visible_instance_count = mini(SHELLS, columns) * INSTANCES_PER_SHELL
	pass


func cancel_salvo() -> void:
	launch_time = -SHOW_DURATION
	shells.visible = false
	pass


func clear() -> void:
	cancel_salvo()
	ascent = 0.0
	last_phase = 0.0
	pass


func align(bounds: Vector2, unit: float, phase: float, event_time: float, cursor: Vector2, closing: float, flare: float, light: bool) -> void:
	var reach := minf(1.0, bounds.x / (unit * 15.8))
	var morning := smoothstep(0.0, 1.38, phase)
	var age := event_time - launch_time
	shells.visible = age >= 0.0 and age < SHOW_DURATION and unit > 16.0
	if shells.visible:
		sparks.set_shader_parameter("age", age)
		sparks.set_shader_parameter("unit", unit)
		sparks.set_shader_parameter("field", bounds / unit)
		sparks.set_shader_parameter("gaze", cursor)
		sparks.set_shader_parameter("daylight", light)
		var wave := smoothstep(0.36, 0.61, age) * (1.0 - smoothstep(1.12, 2.23, age))
		flare = maxf(flare, 0.82 * wave)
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
