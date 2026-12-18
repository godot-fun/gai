extends Node3D

## One static model per part. Only fan transforms and the material parameters
## move. The rotor and its matching duct use the same local coordinate frame.
const Kit := preload("ExpansionMesh.gd")
const Run := preload("ExpansionFlight.gd")
const Surface := preload("expansion.gdshader")

static var cooler_mesh: ArrayMesh
static var riser_mesh: ArrayMesh
static var rotor_mesh: ArrayMesh
static var dimm_mesh: ArrayMesh

var cooler: MeshInstance3D
var riser: MeshInstance3D
var fans: Array[MeshInstance3D] = []
var memory: Array[MeshInstance3D] = []
var surfaces: Array[ShaderMaterial] = []


func _init() -> void:
	if cooler_mesh == null:
		var kit := Kit.new()
		kit.graphics_card()
		cooler_mesh = kit.mesh()
		kit = Kit.new()
		kit.riser()
		riser_mesh = kit.mesh()
		kit = Kit.new()
		kit.rotor()
		rotor_mesh = kit.mesh()
		kit = Kit.new()
		kit.memory_module()
		dimm_mesh = kit.mesh()
	var card_material := create_material(-1)
	cooler = part(self, cooler_mesh, card_material)
	cooler.transform = Run.CARD
	riser = part(self, riser_mesh, card_material)
	for i in 3:
		var fan := part(cooler, rotor_mesh, card_material)
		fan.position = Vector3.RIGHT * ((i - 1) * Run.FAN_PITCH)
		fans.append(fan)
	for i in 4:
		memory.append(part(self, dimm_mesh, create_material(i)))
	pass


func create_material(slot: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Surface
	material.set_shader_parameter("slot", slot)
	surfaces.append(material)
	return material


func part(parent: Node3D, model: ArrayMesh, material: ShaderMaterial) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = model
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	parent.add_child(piece)
	return piece


func configure(run: Run) -> void:
	basis = run.axes
	for i in memory.size():
		memory[i].position = run.slot_origin(i)
	pass


## Project the two axes of the fan plate onto the lens. The composite
## samples a short part of the real rotation, shortening the exposure as
## the lens dives. Stop before the plane can intersect the camera.
func shutter(run: Run, camera: Camera3D, composite: ShaderMaterial) -> void:
	var angle := 0.0
	if run.time < Run.PASS:
		var view := camera.transform.affine_inverse() * cooler.global_transform
		var card := Basis(view.basis.x, view.basis.z, view.origin)
		composite.set_shader_parameter("fan_plane", card)
		composite.set_shader_parameter("to_fan", card.inverse())
		var exposure := 0.0068 * (1.0 - run.bullet) * (1.0 - smoothstep(1.05, Run.PASS, run.time))
		angle = Run.rotor_angle(run.time - exposure, 0) - Run.rotor_angle(run.time, 0)
	composite.set_shader_parameter("fan_shutter", angle)
	pass


func update(run: Run, tint: Color, current: Vector3, tracking: float, supply: float, ignition: float, radius: float = -1.0) -> void:
	for i in fans.size():
		fans[i].rotation.y = Run.rotor_angle(run.time, i)
	var fronts := Vector4.ZERO
	for i in memory.size():
		fronts[i] = run.light_front(i)
	for material in surfaces:
		material.set_shader_parameter("fronts", fronts)
		material.set_shader_parameter("clock", run.time)
		material.set_shader_parameter("signal_color", tint)
		material.set_shader_parameter("leader", current)
		material.set_shader_parameter("tracking", tracking)
		material.set_shader_parameter("supply", supply)
		material.set_shader_parameter("ignition", ignition)
		material.set_shader_parameter("surge", radius)
	pass
