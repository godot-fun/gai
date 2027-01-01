extends MultiMeshInstance3D

## The pod is instanced twice, once above water and once below it. A
## single normalized mesh supplies the adult and the following calf.
const Shape := preload("WhaleMesh.gd")
const SKIN := preload("Whale.gdshader")
const CROSSING := 12.8
const INTERVAL := 28.0

static var shape: ArrayMesh
var skin := ShaderMaterial.new()
var leader := Transform3D.IDENTITY


func _init() -> void:
	if shape == null:
		shape = Shape.new().build()
	name = "Starwhales"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.shader = SKIN
	material_override = skin
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = shape
	multimesh.instance_count = 4
	multimesh.custom_aabb = AABB(Vector3(-65.0, -35.0, -46.0), Vector3(130.0, 70.0, 46.0))
	pass


func swim(time: float, reverse: bool, aspect: float, focal: float) -> void:
	visible = time > 0.0 and time < CROSSING
	if not visible:
		return
	skin.set_shader_parameter("swim_time", time)
	var field := aspect / focal
	var direction := Basis.FLIP_X if reverse else Basis.IDENTITY
	for i in 2:
		var calf := i == 1
		var t := (time - (2.32 if calf else 0.72)) / 9.86
		var s := t * 2.0 - 1.0
		var u := s * (0.54 + 0.46 * s * s)
		var depth := (31.0 if calf else 26.0) - 3.4 * cos(PI * s * 0.80 + 0.31)
		var length := clampf(field * 0.462, 0.88, 1.16) * (0.333 if calf else 1.0)
		var x := u * (field * 0.57 + 0.83) - (0.051 if calf else 0.0)
		var height := 0.300 + 0.022 * cos(6.3 * t) + (0.136 - 0.046 * smoothstep(5.9, 8.0, time) if calf else 0.0)
		var position_3d := Vector3(x * depth, 1.64 + height * depth / focal, -depth)
		var bank := -0.063 + 0.128 * sin(5.35 * t + i)
		var pitch := -0.12 * sin(6.3 * t) + 0.045
		var yaw := clampf(-atan(x) * 0.68 - 0.22 + 0.095 * cos(t * TAU), -0.52, 0.47)
		var attitude := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, bank)
		var body := Transform3D(direction * attitude.scaled(Vector3.ONE * length * depth), direction * position_3d)
		if not calf:
			leader = body
		multimesh.set_instance_transform(i * 2, body)
		multimesh.set_instance_transform(i * 2 + 1, Transform3D(Basis.FLIP_Y, Vector3.ZERO) * body)
	pass
