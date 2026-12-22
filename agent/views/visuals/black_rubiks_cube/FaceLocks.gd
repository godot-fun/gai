extends Node3D

## The centre of each face carries four keepers. Each edge cubie carries
## two independent sliding bolts, one for each of its exposed faces. The
## two sets are mounted separately so a scramble can change their pairing.
const Cut := preload("res://agent/views/visuals/black_rubiks_cube/Machining.gd")
const TRAVEL := 0.128
const COUNT := 24
const RELEASE_TIME := 0.222
const SEAT_TIME := 0.14
const SHOULDER := -0.410
const STOP := -0.240
const PIN_HEIGHT := 0.044
const WIRE := 0.0031
const WINDS := 5.5
const SPRING_AXIS := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)

class Mount:
	var cubie: MeshInstance3D
	var seat: Transform3D

	func _init(body: MeshInstance3D, anchor: Transform3D) -> void:
		cubie = body
		seat = anchor
		pass

	func pose(cube: Node3D) -> Transform3D:
		var carrier := cubie.get_parent() as Node3D
		var block := cubie.transform
		if carrier != cube:
			block = carrier.transform * block
		return block * seat

static var keeper_mesh: ArrayMesh
static var guide_mesh: ArrayMesh
static var bolt_mesh: ArrayMesh
static var spring_mesh: ArrayMesh

var centers: Array[Mount] = []
var edges: Array[Mount] = []
var keepers: MultiMesh
var guides: MultiMesh
var bolts: MultiMesh
var springs: MultiMesh
var stroke := 0.0
var was_moving := true


func _init(metal: ShaderMaterial) -> void:
	name = "FaceLocks"
	if keeper_mesh == null:
		keeper_mesh = cut_keeper()
		guide_mesh = cut_guide()
		bolt_mesh = cut_bolt()
		var tool := Cut.new()
		tool.helix(0.0135, WINDS, WIRE, Color(Cut.NICKEL, 0.75), 8, 20)
		# The guide pin telescopes into the fixed bush, remaining entirely
		# between the bolt shoulder and the spring seat at both end stops.
		tool.frame = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		tool.ring(Vector3(0, 0, 0.5), 0.006, 0.001, 1.0, Cut.BRONZE, 12, 0.001)
		spring_mesh = tool.mesh(null)
	keepers = batch("Keepers", keeper_mesh, metal)
	guides = batch("Guides", guide_mesh, metal)
	bolts = batch("Bolts", bolt_mesh, metal)
	springs = batch("ReturnSprings", spring_mesh, metal)
	pass


func batch(label: String, mesh: ArrayMesh, metal: ShaderMaterial) -> MultiMesh:
	var parts := MultiMesh.new()
	parts.transform_format = MultiMesh.TRANSFORM_3D
	parts.mesh = mesh
	parts.instance_count = COUNT
	var body := MultiMeshInstance3D.new()
	body.name = label
	body.multimesh = parts
	body.material_override = metal
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	return parts


func mount(body: MeshInstance3D, plate: MeshInstance3D, coordinate: Vector3i) -> void:
	if coordinate.length_squared() == 1:
		for i: int in 4:
			var axis := Basis(Vector3.BACK, i * PI * 0.5)
			centers.append(Mount.new(body, plate.transform * Transform3D(axis, Vector3.ZERO)))
	elif coordinate.length_squared() == 2:
		var normal := plate.basis.z
		var slide := Vector3(coordinate) - normal
		var mount_basis := Basis(slide, normal.cross(slide), normal)
		edges.append(Mount.new(body, Transform3D(mount_basis, plate.position)))
	pass


## Complete the withdrawal during the dwell. A bolt is fully clear of
## the seam before either carrier moves. Stagger adjacent pairs slightly.
func follow(effect: BlackRubiksCube) -> void:
	var moving := effect.turn_active or effect.assembly_time < effect.ASSEMBLY_DURATION
	var dwell := effect.turn_cooldown
	var release := 1.0 - clampf(dwell / RELEASE_TIME, 0.0, 1.0)
	var seat := 0.0
	if effect.turn_index > 0:
		seat = 1.0 - clampf((effect.TURN_PAUSE - dwell) / SEAT_TIME, 0.0, 1.0)
	if effect.inspecting_lock():
		# Hold the bolt in the guide while the camera approaches, then
		# expose both ends of the stroke before the next carrier departs.
		var t := 1.0 - dwell / effect.TURN_PAUSE
		seat = clampf((0.407 - t) / 0.20, 0.0, 1.0)
		release = clampf((t - 0.556) / 0.19, 0.0, 1.0)
	var previous := stroke
	stroke = 1.0 if moving else maxf(release, seat)
	if not moving and not was_moving and stroke == previous and effect.turn_index > 0:
		return
	was_moving = moving
	for i: int in COUNT:
		var seat_pose := centers[i].pose(effect.cube)
		var guide_pose := edges[i].pose(effect.cube)
		var delay := 0.18 * (i % 2)
		var travel := TRAVEL * smoothstep(delay, delay + 0.82, stroke)
		keepers.set_instance_transform(i, seat_pose)
		guides.set_instance_transform(i, guide_pose)
		bolts.set_instance_transform(i, guide_pose.translated_local(Vector3.RIGHT * travel))
		var pin := Vector3(SHOULDER + travel, 0.0, PIN_HEIGHT)
		var spring := SPRING_AXIS * Basis.from_scale(Vector3(1.0, STOP - pin.x, 1.0))
		springs.set_instance_transform(i, guide_pose * Transform3D(spring, pin))
	pass


static func cut_keeper() -> ArrayMesh:
	var tool := Cut.new()
	tool.block(Vector3(0.415, 0, 0.019), Vector3(0.102, 0.179, 0.012), Cut.IRON, 0.023)
	tool.block(Vector3(0.389, 0, 0.032), Vector3(0.042, 0.159, 0.026), Cut.GUNMETAL, 0.012)
	tool.block(Vector3(0.421, 0, 0.044), Vector3(0.073, 0.128, 0.010), Cut.STEEL, 0.019)
	tool.block(Vector3(0.426, 0, 0.049), Vector3(0.041, 0.091, 0.004), Cut.IRON, 0.008)
	tool.block(Vector3(0.427, 0, 0.051), Vector3(0.009, 0.064, 0.003), Cut.BRASS, 0.002)
	for side: int in [-1, 1]:
		tool.block(Vector3(0.435, side * 0.06, 0.032), Vector3(0.054, 0.032, 0.022), Cut.GUNMETAL, 0.008)
		tool.screw(Vector3(0.386, side * 0.059, 0.046), 0.012)
	return tool.mesh(null)


static func cut_guide() -> ArrayMesh:
	var tool := Cut.new()
	tool.block(Vector3(-0.335, 0, 0.020), Vector3(0.266, 0.158, 0.009), Cut.IRON, 0.029)
	tool.block(Vector3(-0.337, 0, 0.024), Vector3(0.252, 0.093, 0.005), Cut.RECESS, 0.014)
	for side: int in [-1, 1]:
		tool.block(Vector3(-0.334, side * 0.055, 0.031), Vector3(0.255, 0.026, 0.021), Cut.STEEL, 0.008)
		tool.block(Vector3(-0.329, side * 0.049, 0.043), Vector3(0.18, 0.014, 0.006), Cut.NICKEL, 0.004)
		tool.block(Vector3(-0.329, side * 0.062, 0.042), Vector3(0.161, 0.005, 0.003), Cut.BRONZE, 0.002)
	tool.block(Vector3(STOP + 0.015, 0, PIN_HEIGHT), Vector3(0.030, 0.129, 0.039), Cut.GUNMETAL, 0.012)
	tool.block(Vector3(-0.445, 0, 0.047), Vector3(0.035, 0.128, 0.012), Cut.GUNMETAL, 0.009)
	for side: int in [-1, 1]:
		tool.screw(Vector3(-0.225, side * 0.044, 0.064), 0.010)
		tool.screw(Vector3(-0.445, side * 0.044, 0.054), 0.010)
	tool.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(STOP, 0, PIN_HEIGHT))
	tool.ring(Vector3.ZERO, 0.019, 0.006, 0.005, Cut.BRASS, 16, 0.001)
	return tool.mesh(null)


static func cut_bolt() -> ArrayMesh:
	var tool := Cut.new()
	tool.block(Vector3(-0.497, 0, 0.032), Vector3(0.161, 0.079, 0.010), Cut.BRASS, 0.012)
	tool.block(Vector3(-0.496, 0, 0.037), Vector3(0.129, 0.045, 0.003), Cut.BRONZE, 0.008)
	for i: int in 4:
		tool.block(Vector3(-0.532 + i * 0.024, 0, 0.039), Vector3(0.009, 0.054, 0.002), Cut.NICKEL, 0.003)
	tool.block(Vector3(SHOULDER - 0.007, 0, PIN_HEIGHT), Vector3(0.014, 0.078, 0.031), Cut.BRASS, 0.006)
	tool.block(Vector3(SHOULDER - 0.007, 0, 0.060), Vector3(0.006, 0.041, 0.003), Cut.BRONZE, 0.002)
	return tool.mesh(null)
