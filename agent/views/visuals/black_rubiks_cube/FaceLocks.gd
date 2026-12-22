extends Node3D

## The centre of each face carries four keepers. Each edge cubie carries
## two independent sliding bolts, one for each of its exposed faces. The
## two sets are mounted separately so a scramble can change their pairing.
const Cut := preload("res://agent/views/visuals/black_rubiks_cube/Machining.gd")
const TRAVEL := 0.128
const COUNT := 24
const RELEASE_TIME := 0.169
const SEAT_TIME := 0.149
const DETAIL_SEAT := 0.407
const DETAIL_RELEASE := 0.556
const SHOULDER := -0.410
const STOP := -0.240
const PIN_HEIGHT := 0.044
const WIRE := 0.0031
const WINDS := 5.5
const SPRING_AXIS := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
const KEY_X := 0.443
const KEY_RADIUS := 0.010
const KEY_LIFT := 0.019
const KEY_CLEAR := 0.261
const PINION_TEETH := 16
const RACK_PITCH := TRAVEL / 8.0
const MODULE := RACK_PITCH / PI
const PITCH_RADIUS := MODULE * PINION_TEETH * 0.5
const PITCH_LINE := 0.096
const AXLE := Vector3(-0.319, PITCH_LINE + PITCH_RADIUS, 0.055)

class Mount:
	var cubie: MeshInstance3D
	var seat: Transform3D
	var bank: int

	func _init(body: MeshInstance3D, anchor: Transform3D, slide_bank: int = 0) -> void:
		cubie = body
		seat = anchor
		bank = slide_bank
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
static var pinion_mesh: ArrayMesh
static var key_mesh: ArrayMesh

var centers: Array[Mount] = []
var edges: Array[Mount] = []
var keepers: MultiMesh
var guides: MultiMesh
var bolts: MultiMesh
var springs: MultiMesh
var pinions: MultiMesh
var keys: MultiMesh
var withdrawal := Vector2.ZERO
var release_key := 0.0
var key_turn := 0.0
var stroke := 0.0
var seating := 0.0


func _init(metal: ShaderMaterial) -> void:
	name = "FaceLocks"
	if keeper_mesh == null:
		keeper_mesh = cut_keeper()
		guide_mesh = cut_guide()
		bolt_mesh = cut_bolt()
		pinion_mesh = cut_pinion()
		key_mesh = cut_key()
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
	pinions = batch("Pinions", pinion_mesh, metal)
	keys = batch("BayonetKeys", key_mesh, metal)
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
		var bank := roundi(absf(plate.basis.y.dot(slide)))
		edges.append(Mount.new(body, Transform3D(mount_basis, plate.position), bank))
	pass


## The compressed spring drives the rack into the stop. Leave enough
## dwell for one small rebound to die away before the cross-pin drops.
static func rack_travel(t: float, bank: int, closing: bool) -> float:
	var rest := KEY_CLEAR + (0.106 if bank == 0 else 0.184)
	var end := 0.902 if bank == 0 else 0.989
	var distance := TRAVEL * smoothstep(rest, end, t)
	if closing and t < rest and t > KEY_CLEAR:
		var u := (rest - t) / (rest - KEY_CLEAR)
		var pulse := sin(PI * u)
		distance += 0.0054 * pulse * pulse * (1.0 - 0.42 * u)
	return distance


## Finish at the far edge of the fully locked interval. A stop during
## withdrawal crosses that interval in reverse, so the key never reopens
## and the travelling reflection clears the hub in either direction.
static func park_dwell(effect: BlackRubiksCube) -> float:
	var entry := effect.TURN_PAUSE - SEAT_TIME
	var exit := RELEASE_TIME
	if effect.turn_index % effect.TURN_SEQUENCE == effect.LOCK_TURN:
		entry = effect.TURN_PAUSE - DETAIL_SEAT * effect.TURN_PAUSE
		exit = effect.TURN_PAUSE - DETAIL_RELEASE * effect.TURN_PAUSE
	var moving := effect.turn_active or effect.assembly_time < effect.ASSEMBLY_DURATION
	return entry if not moving and effect.turn_cooldown < exit else exit


## Complete the withdrawal during the dwell. A bolt is fully clear of
## the seam before either carrier moves. Stagger adjacent pairs slightly.
func follow(effect: BlackRubiksCube) -> void:
	var moving := effect.turn_active or effect.assembly_time < effect.ASSEMBLY_DURATION
	var dwell := effect.turn_cooldown
	var release := 1.0 - clampf(dwell / RELEASE_TIME, 0.0, 1.0)
	var seat := 0.0
	var elapsed := effect.TURN_PAUSE - dwell
	var start := SEAT_TIME
	var stop := effect.TURN_PAUSE - RELEASE_TIME
	if effect.turn_index > 0:
		seat = 1.0 - clampf(elapsed / SEAT_TIME, 0.0, 1.0)
	if effect.inspecting_lock():
		# Hold the bolt in the guide while the camera approaches, then
		# expose both ends of the stroke before the next carrier departs.
		start = DETAIL_SEAT * effect.TURN_PAUSE
		stop = DETAIL_RELEASE * effect.TURN_PAUSE
		seat = clampf((start - elapsed) / (0.20 * effect.TURN_PAUSE), 0.0, 1.0)
		release = clampf((elapsed - stop) / (0.19 * effect.TURN_PAUSE), 0.0, 1.0)
	stroke = 1.0 if moving else maxf(release, seat)
	# The two halves of the studio reflection meet during this dwell.
	seating = 0.0
	if effect.turn_index > 0 and not moving:
		seating = clampf((elapsed - start) / (stop - start), 0.0, 1.0)
	# The key goes through a cross-hole in the tongue. Withdraw it before
	# either rack is allowed to travel, in either direction of playback.
	# The first part of the quarter-turn takes up the bayonet slot.
	# On closing, the pin bottoms before the handle finishes turning.
	key_turn = smoothstep(0.012, 0.203, stroke)
	release_key = smoothstep(0.092, KEY_CLEAR, stroke)
	withdrawal.x = rack_travel(stroke, 0, seat > 0.0)
	withdrawal.y = rack_travel(stroke, 1, seat > 0.0)
	var key := Transform3D(Basis(Vector3.BACK, -PI * 0.5 * key_turn), Vector3(KEY_X, 0.0, KEY_LIFT * release_key))
	# Pack hidden mounts at the end, still in their correct poses. Switching
	# to a manual lens can reveal them immediately, even on a paused frame.
	var trim := effect.optics.automatic and effect.is_visible_in_tree()
	var view := effect.camera.transform.affine_inverse() * effect.cube.transform
	var eye := view.affine_inverse().origin
	var limit := tan(deg_to_rad(effect.camera.fov * 0.5)) / effect.optics.zoom
	var offset := effect.optics.aim / effect.camera.near
	var visible_centers := 0
	var visible_edges := 0
	for i: int in COUNT:
		var seat_pose := centers[i].pose(effect.cube)
		var guide_pose := edges[i].pose(effect.cube)
		var travel := withdrawal[edges[i].bank]
		var seat_id := visible_centers
		if trim and hidden(seat_pose, view, eye, limit, offset, true, 0.0):
			seat_id = COUNT - 1 - i + visible_centers
		else:
			visible_centers += 1
		var edge_id := visible_edges
		if trim and hidden(guide_pose, view, eye, limit, offset, false, travel):
			edge_id = COUNT - 1 - i + visible_edges
		else:
			visible_edges += 1
		keepers.set_instance_transform(seat_id, seat_pose)
		keys.set_instance_transform(seat_id, seat_pose * key)
		guides.set_instance_transform(edge_id, guide_pose)
		bolts.set_instance_transform(edge_id, guide_pose.translated_local(Vector3.RIGHT * travel))
		pinions.set_instance_transform(edge_id, guide_pose * Transform3D(Basis(Vector3.BACK, travel / PITCH_RADIUS), AXLE))
		var pin := Vector3(SHOULDER + travel, 0.0, PIN_HEIGHT)
		var spring := SPRING_AXIS * Basis.from_scale(Vector3(1.0, STOP - pin.x, 1.0))
		springs.set_instance_transform(edge_id, guide_pose * Transform3D(spring, pin))
	keepers.visible_instance_count = visible_centers
	keys.visible_instance_count = visible_centers
	guides.visible_instance_count = visible_edges
	bolts.visible_instance_count = visible_edges
	pinions.visible_instance_count = visible_edges
	springs.visible_instance_count = visible_edges
	pass


## The square film gate can be off axis. Bound the full sweep, then test
## whether every ray to the mount crosses the solid core of its own cubie.
## At 0.065 behind the face the core spans ±0.48 by ±0.415.
static func hidden(pose: Transform3D, view: Transform3D, eye: Vector3, slope: float, offset: Vector2, hub: bool, travel: float) -> bool:
	var center := Vector3(0.419, 0, 0.055) if hub else Vector3(-0.368, 0.061, 0.042)
	var p := view * (pose * center)
	var uv := (Vector2(p.x, p.y) + offset * p.z).abs()
	# Include the inclination of the most oblique gate plane. The cube
	# only shrinks on deployment, so its rest radius is conservative.
	if maxf(uv.x, uv.y) > -p.z * slope + (0.163 if hub else 0.358):
		return true
	var local := pose.inverse() * eye
	if local.z >= -0.065:
		return false
	var x_min := 0.36 if hub else minf(-0.477, -0.584 + travel)
	var x_max := 0.479 if hub else -0.16
	var y_max := 0.094 if hub else 0.202
	var height := 0.098 if hub else 0.075
	var weight := (height + 0.065) / (height - local.z)
	return x_min > -0.48 and lerpf(x_min, local.x, weight) > -0.48 and lerpf(x_max, local.x, weight) < 0.48 and lerpf(y_max, absf(local.y), weight) < 0.415


static func cut_keeper() -> ArrayMesh:
	var tool := Cut.new()
	tool.block(Vector3(0.418, 0, 0.019), Vector3(0.114, 0.187, 0.012), Cut.IRON, 0.023)
	tool.block(Vector3(0.389, 0, 0.032), Vector3(0.044, 0.159, 0.026), Cut.GUNMETAL, 0.012)
	tool.block(Vector3(0.395, 0, 0.048), Vector3(0.049, 0.154, 0.011), Cut.STEEL, 0.010)
	tool.block(Vector3(0.386, 0, 0.054), Vector3(0.010, 0.083, 0.004), Cut.BRONZE, 0.004)
	for side: int in [-1, 1]:
		tool.block(Vector3(0.438, side * 0.062, 0.036), Vector3(0.062, 0.034, 0.033), Cut.GUNMETAL, 0.009)
		tool.block(Vector3(0.433, side * 0.048, 0.050), Vector3(0.054, 0.012, 0.010), Cut.BRASS, 0.004)
		tool.screw(Vector3(0.389, side * 0.059, 0.054), 0.012)
	tool.ring(Vector3(KEY_X, 0, 0.048), 0.033, 0.012, 0.012, Cut.GUNMETAL, 32, 0.003)
	tool.ring(Vector3(KEY_X, 0, 0.054), 0.031, 0.023, 0.004, Cut.NICKEL, 32, 0.001)
	tool.ring(Vector3(KEY_X, 0, 0.055), 0.022, 0.012, 0.004, Cut.BRONZE, 24, 0.001)
	# A fixed index lines up with the gold inlay only when seated.
	tool.block(Vector3(KEY_X, 0.055, 0.055), Vector3(0.008, 0.023, 0.004), Cut.NICKEL, 0.002)
	return tool.mesh(null)


static func cut_key() -> ArrayMesh:
	var tool := Cut.new()
	tool.ring(Vector3(0, 0, 0.043), KEY_RADIUS, 0.002, 0.036, Cut.STEEL, 20, 0.0015)
	tool.ring(Vector3(0, 0, 0.062), 0.025, 0.008, 0.009, Cut.BRASS, 24, 0.002)
	tool.block(Vector3(0, 0, 0.067), Vector3(0.032, 0.072, 0.011), Cut.STEEL, 0.01)
	tool.block(Vector3(0, 0, 0.073), Vector3(0.026, 0.067, 0.004), Cut.GUNMETAL, 0.009)
	tool.block(Vector3(0, 0.017, 0.074), Vector3(0.009, 0.026, 0.003), Cut.BRASS, 0.003)
	tool.screw(Vector3(0, -0.008, 0.075), 0.0105)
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
	# The rack runs on a straight saddle. Leave the flanks of the
	# pinion uncovered so the engagement stays visible in silhouette.
	tool.block(Vector3(-0.319, 0.083, 0.019), Vector3(0.315, 0.063, 0.010), Cut.GUNMETAL, 0.016)
	tool.block(Vector3(-0.319, 0.086, 0.031), Vector3(0.309, 0.045, 0.022), Cut.IRON, 0.012)
	tool.block(Vector3(-0.319, 0.079, 0.043), Vector3(0.304, 0.015, 0.007), Cut.STEEL, 0.006)
	tool.ring(AXLE - Vector3.BACK * 0.033, 0.065, 0.011, 0.016, Cut.GUNMETAL, 40, 0.005)
	tool.ring(AXLE - Vector3.BACK * 0.019, 0.056, 0.007, 0.015, Cut.RECESS, 40, 0.003)
	tool.ring(AXLE - Vector3.BACK * 0.008, 0.010, 0.002, 0.041, Cut.STEEL, 20, 0.001)
	for i: int in 13:
		var angle := i * PI / 12.0
		var mark := Vector3(cos(angle), sin(angle), 0.0) * 0.056
		var major := i % 3 == 0
		tool.block(AXLE + mark - Vector3.BACK * 0.018, Vector3(0.011 if major else 0.006, 0.003, 0.006), Cut.BRASS if major else Cut.STEEL, 0.001, angle)
	tool.frame = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(STOP, 0, PIN_HEIGHT))
	tool.ring(Vector3.ZERO, 0.019, 0.006, 0.005, Cut.BRASS, 16, 0.001)
	return tool.mesh(null)


static func cut_bolt() -> ArrayMesh:
	var tool := Cut.new()
	# Leave a real opening for the shear pin in the end of the tongue.
	tool.block(Vector3(-0.480, 0, 0.032), Vector3(0.126, 0.079, 0.010), Cut.BRASS, 0.004)
	tool.block(Vector3(-0.577, 0, 0.032), Vector3(0.012, 0.072, 0.010), Cut.BRASS, 0.004)
	for side: int in [-1, 1]:
		tool.block(Vector3(KEY_X - 1.0, side * 0.026, 0.032), Vector3(0.029, 0.024, 0.010), Cut.BRASS, 0.004)
	tool.block(Vector3(-0.482, 0, 0.037), Vector3(0.120, 0.045, 0.003), Cut.BRONZE, 0.006)
	for i: int in 4:
		tool.block(Vector3(-0.532 + i * 0.024, 0, 0.039), Vector3(0.009, 0.054, 0.002), Cut.NICKEL, 0.003)
	tool.block(Vector3(SHOULDER - 0.007, 0, PIN_HEIGHT), Vector3(0.014, 0.078, 0.031), Cut.BRASS, 0.006)
	tool.block(Vector3(SHOULDER - 0.007, 0, 0.060), Vector3(0.006, 0.041, 0.003), Cut.BRONZE, 0.002)
	tool.block(Vector3(SHOULDER - 0.007, 0.055, AXLE.z), Vector3(0.013, 0.053, 0.012), Cut.BRASS, 0.004)
	cut_rack(tool)
	return tool.mesh(null)


## Twenty-degree straight rack. Eight pitches of travel drive the
## sixteen-tooth pinion through exactly half a revolution.
static func cut_rack(tool: Cut) -> void:
	var root := PITCH_LINE - MODULE * 1.25
	var tip := PITCH_LINE + MODULE
	var half := RACK_PITCH * 0.25 - 0.00028
	var foot := half + (PITCH_LINE - root) * tan(deg_to_rad(20.0))
	var head := half - MODULE * tan(deg_to_rad(20.0))
	var center := AXLE.x - TRAVEL * 0.5
	tool.block(Vector3(center, root - 0.009, AXLE.z), Vector3(0.182, 0.018, 0.014), Cut.BRASS, 0.004)
	tool.block(Vector3(center, root - 0.011, 0.062), Vector3(0.156, 0.005, 0.003), Cut.BRONZE, 0.002)
	for i: int in range(-9, 1):
		var x := AXLE.x + (i + 0.5) * RACK_PITCH
		var path := PackedVector2Array([Vector2(x - foot, root), Vector2(x + foot, root), Vector2(x + head, tip), Vector2(x - head, tip)])
		var shoulder := PackedVector2Array()
		for corner: int in 4:
			shoulder.append(Cut.inset_at(path, corner, 0.0008))
		tool.band(Vector3.ZERO, path, 0.049, path, 0.061, Cut.STEEL)
		tool.band(Vector3.ZERO, path, 0.061, shoulder, 0.062, Cut.NICKEL)
		tool.close_strip(shoulder, 0.062, true, Cut.STEEL)
		tool.close_strip(path, 0.049, false, Cut.IRON)
	pass


static func cut_pinion() -> ArrayMesh:
	var tool := Cut.new()
	tool.rim(Vector3.ZERO, Cut.gear_outline(PINION_TEETH, MODULE), 0.011, 0.016, 0.00065, Cut.BRASS)
	tool.ring(Vector3(0, 0, 0.008), 0.031, 0.012, 0.006, Cut.GUNMETAL, 32, 0.002)
	for i: int in 5:
		var a := i * TAU / 5.0
		var center := Vector3(cos(a), sin(a), 0.0) * 0.023
		tool.ring(center + Vector3.BACK * 0.011, 0.006, 0.004, 0.002, Cut.STEEL, 12, 0.0005)
		tool.ring(center + Vector3.BACK * 0.011, 0.004, 0.0005, 0.001, Cut.RECESS, 12, 0.0003)
	tool.block(Vector3(0.024, 0, 0.014), Vector3(0.033, 0.007, 0.004), Cut.NICKEL, 0.003)
	tool.block(Vector3(0.035, 0, 0.016), Vector3(0.010, 0.004, 0.002), Cut.PAINT, 0.001)
	tool.screw(Vector3(0, 0, 0.014), 0.014)
	return tool.mesh(null)
