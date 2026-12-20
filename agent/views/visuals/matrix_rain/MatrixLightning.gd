extends MultiMeshInstance2D

signal struck(slot: int)
signal cleared

## Keep the three latest tool, antler or cloud strikes and share them with the rain.
const BOLT_SHADER := preload("res://agent/views/visuals/matrix_rain/MatrixLightning.gdshader")
const LIFE := 0.96
const CAPACITY := 3
const THUNDER := 4
const CLOUD := 5
var impacts := PackedVector4Array()
var next := 0
var until := -1.0
var surface := ShaderMaterial.new()
var receivers: Array[ShaderMaterial] = []


func _init(quad: Mesh, rain: ShaderMaterial) -> void:
	name = "StormLightning"
	visible = false
	receivers.append(rain)
	surface.shader = BOLT_SHADER
	material = surface
	impacts.resize(CAPACITY)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.mesh = quad
	multimesh.instance_count = CAPACITY
	for index in CAPACITY:
		multimesh.set_instance_transform_2d(index, Transform2D.IDENTITY)
	multimesh.custom_aabb = AABB(Vector3(-4096, -4096, -1), Vector3(16384, 16384, 2))
	pass


func strike(at: Vector2, time: float, state: int) -> void:
	var slot := next
	impacts[slot] = Vector4(at.x, at.y, time, state)
	next = (next + 1) % CAPACITY
	until = time + LIFE
	visible = true
	publish_impacts()
	for layer in receivers:
		layer.set_shader_parameter("flashing", true)
	struck.emit(slot)
	pass


func publish_impacts() -> void:
	surface.set_shader_parameter("impacts", impacts)
	for layer in receivers:
		layer.set_shader_parameter("impacts", impacts)
	pass


func clear() -> void:
	visible = false
	impacts.fill(Vector4.ZERO)
	for layer in receivers:
		layer.set_shader_parameter("flashing", false)
	cleared.emit()
	pass


func advance(time: float, view: Vector2, tip: Vector2, horn_visible: bool) -> void:
	if not visible:
		return
	if time >= until:
		clear()
		return
	for index in CAPACITY:
		var bolt := impacts[index]
		if horn_visible and bolt.w == THUNDER and time - bolt.z < LIFE:
			impacts[index] = Vector4(tip.x, tip.y, bolt.z, bolt.w)
			publish_impacts()
			break
	var storm := Vector4(view.x, view.y, clampf(minf(view.x, view.y) * 0.31, 70.0, 420.0), time)
	surface.set_shader_parameter("storm", storm)
	for layer in receivers:
		layer.set_shader_parameter("storm", storm)
	pass
