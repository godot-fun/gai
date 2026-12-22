extends Node3D

## A sliding square housing exposes a five-wheel transmission. A single crank
## pin on each brass wheel drives two opposing, independently guided pistons.
const Parts := preload("res://agent/views/visuals/black_rubiks_cube/GearParts.gd")
const DURATION := 8.0
const ENGAGED := 1.86
const RUN_TIME := DURATION - 2.0 * ENGAGED
const RAMP := 0.142
const SPAN := Parts.EXTENT - 1.0
const BANKS := [-1, 1]
const HINGES := Parts.STAY_BAYS * 3 + 2
const CRANK_HOME := 0.748
const IDLER_HOME := 0.569
const GUIDE_HOME := 0.523
const SEAT_HOME := 1.104
const PORT_HOME := 1.054
const TOOTH_CLEARANCE := 0.126
const FOLDED_REACH := 0.637
const REFLECTED := 2
const GLASS_Z := -0.4625
const PLATE_SEATED := 1.537
const MIRROR_SPAN := 5.44
const PLATE_OFFSET := Parts.PLATE_SPAN * 0.5 + 0.003

var stage := Node3D.new()
var backplate: MultiMesh
var silvering := ShaderMaterial.new()
var reflection: SubViewport
var reflected_eye: Camera3D
var reflectivity := 0.0
var ways: Array[MeshInstance3D] = []
var beds: Array[MeshInstance3D] = []
var heads: MultiMesh
var valves: MultiMesh
var ferrules: MultiMesh
var ports: MultiMesh
var shoes: MultiMesh
var saddles: MultiMesh
var tie_sleeves: MultiMesh
var tie_bars: Array[MultiMesh] = []
var slides: Array[MeshInstance3D] = []
var bushings: Array[MeshInstance3D] = []
var screws: Array[MeshInstance3D] = []
var end_plates := MultiMeshInstance3D.new()
var covers := MultiMeshInstance3D.new()
var vanes: MultiMesh
var shields: MultiMesh
var aprons: MultiMesh
var seals: MultiMesh
var corners: MultiMesh
var stays: MultiMesh
var hinges: MultiMesh
var stay_guides: MultiMesh
var tubes: MultiMesh
var collars: MultiMesh
var jaws: Array[MeshInstance3D] = []
var cranks: Array[MeshInstance3D] = []
var journals: Array[MultiMeshInstance3D] = []
var idlers: Array[MeshInstance3D] = []
var pump_arms: Array[MeshInstance3D] = []
var plungers: Array[MeshInstance3D] = []
var rods: Array[MeshInstance3D] = []
var toggles: Array[MeshInstance3D] = []
var knuckles: MultiMesh
var thimbles: MultiMesh
var pistons: Array[MeshInstance3D] = []
var springs: Array[MeshInstance3D] = []
var socket: MeshInstance3D
var bridge: MeshInstance3D
var scroll: MeshInstance3D
var sleeve: MeshInstance3D
var spindle: MeshInstance3D
var mount := Basis.IDENTITY
var spread := 0.0
var pitch := Vector2.ONE
var extension := 0.0
var shield_travel := Vector2.ZERO
var guard_opening := 0.0
var brace_center := Vector3.ZERO
var stay_step := Vector2.ZERO
var engaged := 0.0
var angle := 0.0
var speed_ratio := 0.0
var reaction := 0.0
var fold := 0.0
var guide_x := Parts.AXLE
var cylinder_seat := Parts.SEAT
var pump_face := Parts.PUMP_FACE
var index_return := 0.0
var packed_stroke := -1.0


func _init(parts: Parts = Parts.new()) -> void:
	name = "Gearbox"
	visible = false
	add_child(stage)
	silvering.shader = preload("res://agent/views/visuals/black_rubiks_cube/Backplate.gdshader")
	silvering.set_shader_parameter("span", MIRROR_SPAN)
	silvering.set_shader_parameter("quarter", PLATE_OFFSET)
	backplate = hardware(parts, &"Backplate", 4)
	shoes = hardware(parts, &"SlideEnd", 16)
	saddles = hardware(parts, &"Saddle", 8)
	tie_sleeves = hardware(parts, &"TieSleeve", 8)
	tie_bars.append(hardware(parts, &"TieBar", 8))
	tie_bars.append(hardware(parts, &"TieInner", 8))
	knuckles = hardware(parts, &"CrossPin", 4)
	thimbles = hardware(parts, &"Thimble", 4)
	heads = hardware(parts, &"Head", 4)
	valves = hardware(parts, &"Manifold", 2)
	ports = hardware(parts, &"ReturnElbow", 4)
	ferrules = hardware(parts, &"ManifoldTube", 4)
	bridge = parts.part(&"Bridge")
	stage.add_child(bridge)
	sleeve = parts.part(&"Sleeve")
	add_child(sleeve)
	socket = parts.part(&"Socket")
	stage.add_child(socket)
	scroll = parts.part(&"Scroll")
	socket.add_child(scroll)
	for i: int in 4:
		var jaw := parts.part(&"Jaw")
		jaw.rotation.z = i * PI * 0.5
		socket.add_child(jaw)
		jaws.append(jaw)
	for side: int in BANKS:
		for bed: StringName in [&"WheelBed", &"PumpBed"]:
			var carrier := parts.part(bed)
			beds.append(carrier)
			stage.add_child(carrier)
		var crank := parts.part(&"Crank")
		crank.position.x = side * Parts.AXLE
		cranks.append(crank)
		stage.add_child(crank)
		var bearing := parts.journal()
		journals.append(bearing)
		stage.add_child(bearing)
		var idler := parts.part(&"Idler")
		idler.position.y = side * Parts.AUX_AXIS
		idlers.append(idler)
		stage.add_child(idler)
		var arm := parts.part(&"PumpArm")
		pump_arms.append(arm)
		stage.add_child(arm)
		var plunger := parts.part(&"Plunger")
		if side < 0:
			plunger.rotation.z = PI
		plungers.append(plunger)
		stage.add_child(plunger)
		for guide: int in BANKS:
			var way := parts.part(&"WayLeft" if side * guide < 0 else &"WayRight")
			ways.append(way)
			stage.add_child(way)
			var rod := parts.part(&"Rod")
			var toggle := parts.part(&"Toggle")
			rods.append(rod)
			toggles.append(toggle)
			stage.add_child(rod)
			stage.add_child(toggle)
			var piston := parts.part(&"Piston")
			var spring := parts.part(&"Spring")
			if guide < 0:
				piston.rotation.z = PI
				spring.rotation.z = PI
			pistons.append(piston)
			springs.append(spring)
			stage.add_child(piston)
			stage.add_child(spring)
	for body: GeometryInstance3D in stage.find_children("*", "GeometryInstance3D", true, false):
		body.layers |= REFLECTED
	var sockets := MultiMesh.new()
	sockets.transform_format = MultiMesh.TRANSFORM_3D
	sockets.mesh = parts.mesh(&"EndPlate")
	sockets.instance_count = 16
	end_plates.multimesh = sockets
	end_plates.material_override = parts.material
	add_child(end_plates)
	var panels := MultiMesh.new()
	panels.transform_format = MultiMesh.TRANSFORM_3D
	panels.mesh = parts.mesh(&"InspectionCover")
	panels.instance_count = 8
	covers.multimesh = panels
	covers.material_override = parts.material
	add_child(covers)
	vanes = hardware(parts, &"Vane", panels.instance_count * Parts.VANES)
	shields = hardware(parts, &"Shield", 36)
	aprons = hardware(parts, &"Apron", 12)
	seals = hardware(parts, &"Seal", 4)
	corners = hardware(parts, &"SealCorner", 4)
	stays = hardware(parts, &"Stay", Parts.STAY_BAYS * 8)
	hinges = hardware(parts, &"StayPivot", HINGES * 4)
	stay_guides = hardware(parts, &"StayGuide", 8)
	tubes = hardware(parts, &"DrawTube", 16)
	collars = hardware(parts, &"Bayonet", 32)
	for i: int in 8:
		var slide := parts.part(&"Slide")
		slides.append(slide)
		add_child(slide)
		var screw := parts.part(&"LeadScrew")
		screws.append(screw)
		add_child(screw)
		for side: int in BANKS:
			var bushing := parts.part(&"Bushing")
			bushings.append(bushing)
			add_child(bushing)
	pass


func hardware(parts: Parts, id: StringName, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = parts.mesh(id)
	batch.instance_count = count
	var body := MultiMeshInstance3D.new()
	body.name = id
	body.multimesh = batch
	body.material_override = parts.material
	if id == &"Backplate":
		body.material_override = silvering
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif id in [&"Head", &"Manifold", &"Thimble", &"CrossPin", &"ReturnElbow", &"ManifoldTube"]:
		body.layers |= REFLECTED
	add_child(body)
	return batch


## A second eye sees only the back of the working train, in the same
## World3D. Never render the receiver or the main lens into its own map.
func mount_mirror(studio: SubViewport) -> void:
	reflection = SubViewport.new()
	reflection.name = "BackplateReflection"
	reflection.transparent_bg = true
	reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
	reflection.size = Vector2i(512, 512)
	reflection.positional_shadow_atlas_size = 0
	studio.add_child(reflection)
	reflected_eye = Camera3D.new()
	reflected_eye.cull_mask = REFLECTED
	reflection.add_child(reflected_eye)
	silvering.set_shader_parameter("train", reflection.get_texture())
	pass


## The off-axis frustum coincides with the plate. Its near plane excludes
## all stock behind the silvering, even if the inspection lens is oblique.
func reflect_train(frame: Transform3D, eye: Vector3, active: bool) -> void:
	if reflectivity <= 0.0 and reflection.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	var local := frame.affine_inverse() * eye
	var distance := local.z - GLASS_Z
	var open := active and reflectivity > 0.0 and distance > 0.1
	var mode := SubViewport.UPDATE_WHEN_PARENT_VISIBLE if open else SubViewport.UPDATE_DISABLED
	if reflection.render_target_update_mode != mode:
		reflection.render_target_update_mode = mode
	if not open:
		return
	local.z = GLASS_Z - distance
	reflected_eye.transform = frame * Transform3D(Basis(Vector3.UP, PI), local)
	var near := distance + 0.001
	var scale_at_near := near / distance
	reflected_eye.set_frustum(MIRROR_SPAN * scale_at_near, Vector2(local.x, -local.y) * scale_at_near, near, distance + 2.31)
	pass


## Integrate a smoothstep velocity ramp. Both acceleration and speed join
## continuously at the ends, and two revolutions return all wheels to index.
static func phase(time: float) -> float:
	var t := maxf(0.0, (minf(time, DURATION - time) - ENGAGED) / RUN_TIME)
	var u := t / RAMP
	var travel := RAMP * u * u * u * (1.0 - 0.5 * u) if u < 1.0 else t - RAMP * 0.5
	travel /= 1.0 - RAMP
	return (travel if time < 0.5 * DURATION else 1.0 - travel) * TAU * 2.0


## At the line of centres the two tooth phases must sum to half a pitch.
## The vertical 18-tooth wheel already presents a valley at a quarter turn.
static func driven_angle(input: float, teeth: int, line: float) -> float:
	var offset := fposmod((Parts.DRIVE + teeth) * line + (teeth - 1) * PI, TAU)
	return (offset - input * Parts.DRIVE) / teeth


## Outside the drive interval the two wheel pairs first pull clear by more
## than two addenda. They pass one another in different axial planes, then
## withdraw under the face. Both strokes use the same absolute coordinates.
func pack_train(stroke: float) -> void:
	var horizontal := stroke_fraction(0.288, 1.046, stroke)
	var vertical := stroke_fraction(0.407, 1.173, stroke)
	var slide := stroke_fraction(1.466, 1.674, stroke)
	var loose := TOOTH_CLEARANCE * (1.0 - slide)
	var x := lerpf(CRANK_HOME, Parts.AXLE + loose, horizontal)
	var y := lerpf(IDLER_HOME, Parts.AUX_AXIS + loose, vertical)
	var crank_z := -0.475 * (1.0 - stroke_fraction(1.043, 1.425, stroke))
	var pump_z := -1.169 * (1.0 - stroke_fraction(1.175, 1.456, stroke))
	socket.position.z = 0.341 * (1.0 - stroke_fraction(1.033, 1.422, stroke))
	bridge.position.z = socket.position.z
	index_return = 1.0 - stroke_fraction(1.348, 1.482, stroke)
	var unfolding := stroke_fraction(0.977, 1.604, stroke)
	fold = acos(FOLDED_REACH / Parts.ROD_LENGTH) * (1.0 - unfolding)
	guide_x = x - (CRANK_HOME - GUIDE_HOME) * (1.0 - unfolding)
	var length := Parts.ROD_LENGTH * cos(fold)
	var reach := (length - FOLDED_REACH) / (Parts.ROD_LENGTH - FOLDED_REACH)
	cylinder_seat = lerpf(SEAT_HOME, Parts.SEAT, reach)
	pump_face = lerpf(PORT_HOME, Parts.PUMP_FACE, vertical)
	var joint := stroke_fraction(1.636, 1.807, stroke)
	# Four stepped plates occupy a square of side 2.89 when nested.
	for i: int in 4:
		var axis := Basis(Vector3.BACK, i * PI * 0.5)
		var center := axis * Vector3(1, 1, 0)
		center.x *= lerpf(0.105, PLATE_OFFSET, horizontal)
		center.y *= lerpf(0.105, PLATE_OFFSET, vertical)
		center.z = lerpf(-1.448 + Parts.PLATE_STEP * i, GLASS_Z - 0.0285, stroke_fraction(1.198, PLATE_SEATED, stroke))
		backplate.set_instance_transform(i, Transform3D(axis, center))
	for i: int in 2:
		var side: int = BANKS[i]
		var orientation := Basis(Vector3.BACK, PI if side < 0 else 0.0)
		cranks[i].position = Vector3(side * x, 0, crank_z)
		idlers[i].position = Vector3(0, side * y, pump_z)
		beds[2 * i].transform = Transform3D(orientation, cranks[i].position)
		beds[2 * i + 1].transform = Transform3D(orientation * Basis(Vector3.BACK, PI * 0.5), idlers[i].position)
		var valve := Vector3(0, side * (pump_face - Parts.PUMP_FACE), pump_z)
		valves.set_instance_transform(i, Transform3D(orientation, valve))
		for j: int in 2:
			var slot := i * 2 + j
			var hand: int = BANKS[j]
			var way := Basis(Vector3.BACK, PI if hand < 0 else 0.0)
			var mid := lerpf(0.667, Parts.ROD_LENGTH, reach)
			ways[slot].transform = Transform3D(way, Vector3(side * guide_x, hand * mid, crank_z - 0.204 * (1.0 - unfolding)))
			heads.set_instance_transform(slot, Transform3D(way, Vector3(side * guide_x, hand * cylinder_seat, crank_z)))
			var port := Vector3(side * (guide_x - 0.445), hand * (cylinder_seat + 0.083), crank_z + 0.446)
			ports.set_instance_transform(slot, Transform3D(orientation, port))
			var plug := Vector3(side * (1.094 + joint * 0.052), hand * (pump_face + 0.233), pump_z + 0.446)
			ferrules.set_instance_transform(slot, Transform3D(orientation, plug))
	pass


## A two-link toggle shortens the distance from the journal to the wrist.
## Its knee is the outward intersection of two circles of equal radius.
## The two halves straighten before power is applied.
func pose_toggle(slot: int, pin: Vector3) -> void:
	var bank: int = BANKS[slot >> 1]
	var side: int = BANKS[slot % 2]
	var dx := guide_x * bank - pin.x
	var length := Parts.ROD_LENGTH * cos(fold)
	var dy := side * sqrt(maxf(0.0, length * length - dx * dx))
	var chord := Vector3(dx, dy, 0.0)
	var knee := pin + (chord + Vector3(dy, -dx, 0) * tan(fold) * bank * side) * 0.5
	var wrist := pin + chord
	var bottom := atan2(pin.x - knee.x, knee.y - pin.y)
	var top := atan2(knee.x - wrist.x, wrist.y - knee.y)
	rods[slot].transform = Transform3D(Basis(Vector3.BACK, bottom), pin)
	toggles[slot].transform = Transform3D(Basis(Vector3.BACK, top), knee)
	knuckles.set_instance_transform(slot, Transform3D(rods[slot].basis, knee))
	pistons[slot].position = wrist
	var base := wrist + Vector3.UP * (0.21 * side)
	springs[slot].position = base
	springs[slot].scale.y = cylinder_seat - absf(base.y)
	var length_out := clampf(cylinder_seat - absf(wrist.y) + 0.04, 0.772, Parts.PISTON_END)
	var sleeve_origin := wrist + Vector3.UP * (side * (length_out - Parts.RAM_SLEEVE))
	thimbles.set_instance_transform(slot, Transform3D(pistons[slot].basis, sleeve_origin))
	pass


func drive(input: float) -> void:
	angle = input
	socket.rotation.z = input
	for i: int in 2:
		var spin := driven_angle(input, Parts.CRANK, 0.0) + i * PI
		# Parking after one revolution leaves a 24-tooth crank half a
		# turn from its storage position. Re-index only once disengaged.
		if index_return > 0.0 and roundi(input / TAU) % 2 != 0:
			spin += PI * index_return
		cranks[i].rotation.z = spin
		var aux := driven_angle(input, Parts.IDLER, PI * 0.5) + i * PI
		idlers[i].rotation.z = aux
		var cam := idlers[i].transform * Vector3(Parts.CAM, 0.0, Parts.PIN_HEIGHT)
		position_link(pump_arms[i], plungers[i], cam, 0.0, BANKS[i], Parts.LINK)
		var dx := Parts.THROW * cos(spin)
		var dy := Parts.THROW * sin(spin)
		var x := cranks[i].position.x
		var pin := Vector3(x + dx, dy, cranks[i].position.z + Parts.PIN_HEIGHT)
		for j: int in 2:
			pose_toggle(i * 2 + j, pin)
		# No slip on either race. The inner race is fixed to the crank
		# and the outer follows the rod pointing up (no angle wrap).
		var big_end := rods[2 * i + 1].rotation.z
		journals[i].position = Vector3(pin.x, pin.y, cranks[i].position.z + Parts.JOURNAL_HEIGHT)
		journals[i].rotation.z = (spin * Parts.JOURNAL_INNER + big_end * Parts.JOURNAL_OUTER) / (2.0 * Parts.JOURNAL_PITCH)
	pass


static func position_link(rod: MeshInstance3D, head: MeshInstance3D, pin: Vector3, guide: float, side: int, length: float) -> void:
	var offset := pin.x - guide
	var reach := sqrt(length * length - offset * offset) * side
	rod.position = pin
	rod.rotation.z = atan2(offset, reach)
	head.position = Vector3(guide, pin.y + reach, pin.z)
	pass


## Tie bars stay attached to their two adjacent blocks throughout the stroke.
func extend_guides() -> void:
	extend_barrels()
	for i: int in 4:
		var wall := Basis(Vector3.BACK, i * PI * 0.5)
		var width := pitch[i % 2]
		var offset := width - 0.5 * Parts.CUBIE_SIZE
		var frame := wall * Basis(Vector3.UP, -PI * 0.5)
		var lift := Basis(Vector3.RIGHT, 1.092 * stroke_fraction(1.067, 1.68, width))
		for j: int in 2:
			var seat := Transform3D(frame, wall * Vector3(offset, 0.0, j * (1.0 + extension)))
			var index := i * 2 + j
			covers.multimesh.set_instance_transform(index, seat)
			for k: int in Parts.VANES:
				var pivot := Parts.VANE_AXIS + Vector3.UP * (k * Parts.VANE_PITCH)
				vanes.set_instance_transform(index * Parts.VANES + k, seat * Transform3D(lift, pivot))
	for i: int in slides.size():
		var axis := (i >> 1) % 2
		var reach := (pitch[axis] - 0.94) * 0.5
		var travel := Parts.SLIDE_TRAVEL * (pitch[axis] - 1.0) / SPAN
		var lead := Basis(Vector3.UP, -TAU * travel / Parts.SCREW_PITCH)
		var orientation := Basis(Vector3.BACK, float(i >> 1) * PI * 0.5)
		var middle := Vector3(pitch[axis] * (-0.5 if i % 2 == 0 else 0.5), pitch[1 - axis], 0.56 + extension)
		slides[i].transform = Transform3D(orientation, orientation * middle)
		var foot := Vector3(signf(middle.x) * maxf(0.714, absf(middle.x)), middle.y, 0.0)
		saddles.set_instance_transform(i, Transform3D(orientation, orientation * foot))
		var rear := Vector3(middle.x, middle.y, -1.0 - extension)
		tie_sleeves.set_instance_transform(i, Transform3D(orientation, orientation * rear))
		var shaft := orientation * Basis(Vector3.BACK, -PI * 0.5) * lead
		screws[i].transform = Transform3D(shaft, orientation * (middle + Vector3.BACK * 0.275))
		if axis == 0:
			var seat := Vector3(middle.x, middle.y, Parts.STAY_PLANE + extension)
			extend_stay((i >> 2) * 2 + i % 2, Transform3D(orientation, orientation * seat))
		for j: int in 2:
			var end := maxf(0.0, reach - Parts.SHOE_HALF) * (j * 2 - 1)
			var channel := middle + Vector3(end, 0, 0)
			shoes.set_instance_transform(2 * i + j, Transform3D(orientation, orientation * channel))
			tie_bars[j].set_instance_transform(i, Transform3D(orientation, orientation * (rear + Vector3.RIGHT * end)))
			var x := (0.239 + travel) * (j * 2 - 1)
			var basis_2d := orientation * Basis(Vector3.BACK, PI if j == 0 else 0.0)
			bushings[2 * i + j].transform = Transform3D(basis_2d, orientation * (middle + Vector3.RIGHT * x))
			# Recess the casting until the two facing covers have cleared.
			var seat := 0.5 * (pitch[axis] - Parts.CUBIE_SIZE)
			seat += 0.044 * (1.0 - smoothstep(0.02, 0.10, seat))
			var plate := middle + Vector3(seat * (j * 2 - 1), 0, 0.44)
			var inward := orientation * Basis(Vector3.BACK, PI * j) * Basis(Vector3.UP, PI * 0.5)
			end_plates.multimesh.set_instance_transform(i * 2 + j, Transform3D(inward, orientation * plate))
	pass


## The centre aprons share a plane with the first corner leaf. Each slides
## into its neighbour at full width until the complete stack is behind
## the shoulder. The opposite banks run the same path on the way home.
func extend_shields(stroke: float) -> void:
	const STOP := 1.586
	var draw := Vector2(stroke_fraction(0.974, STOP, stroke), stroke_fraction(0.92, 1.495, stroke))
	guard_opening = draw.x
	var span := (pitch - Vector2.ONE * (0.5 * Parts.CUBIE_SIZE + Parts.THROAT)).max(Vector2.ZERO)
	shield_travel = (span + Vector2.ONE * 0.061) * draw
	var show_leaves := stroke < STOP
	for batch: MultiMesh in [shields, aprons, seals, corners]:
		batch.visible_instance_count = -1 if show_leaves else 0
	if not show_leaves:
		return
	var leading := Vector2.ONE * (Parts.THROAT + 0.5 * Parts.SHIELD)
	for i: int in 3:
		var lead := leading + shield_travel.lerp(span, i / 3.0)
		for side: int in 4:
			var axis := Basis(Vector3.BACK, side * PI * 0.5)
			var z := Parts.FRONT_GUARD - i * Parts.SHIM
			var center := Vector3(lead[side % 2], 0, z)
			aprons.set_instance_transform(i * 4 + side, Transform3D(axis, axis * center))
			if i == 0:
				var p := Vector3(shield_travel[side % 2], 0, z)
				seals.set_instance_transform(side, Transform3D(axis, axis * p))
				var slide := Vector3(shield_travel.x * (1 if side == 0 or side == 3 else -1), 0, z)
				corners.set_instance_transform(side, Transform3D(axis, slide))
		for j: int in 3:
			var y := leading.y + j * span.y / 3.0
			var z := Parts.FRONT_GUARD - (i + j * 3) * Parts.SHIM
			for quarter: int in 4:
				var axis := Basis(Vector3.BACK, PI if quarter >= 2 else 0.0)
				var center := Vector3(lead.x, y if quarter % 2 == 0 else -y, z)
				shields.set_instance_transform((i + j * 3) * 4 + quarter, Transform3D(axis, axis * center))
	pass


## A short axial stroke precedes the cross slides. Opposing collars
## retract into their shoulders on the final approach to the hard stops.
func extend_barrels() -> void:
	var gap := 1.0 + extension - Parts.CUBIE_SIZE
	var reach := minf(Parts.COLLAR_DEPTH, gap * 0.48)
	var twist := 0.5 * PI * extension / Parts.TUBE_THROW
	var index := 0
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			if x == 0 and y == 0:
				continue
			for side: int in BANKS:
				var axis := Basis(Vector3.UP, PI) if side < 0 else Basis.IDENTITY
				var center := Vector3(pitch.x * x, pitch.y * y, 0.5 * (1.0 + extension) * side)
				tubes.set_instance_transform(index, Transform3D(axis, center))
				for j: int in 2:
					var basis_3d := axis * Basis(Vector3.UP, PI * j) * Basis(Vector3.BACK, twist)
					var origin := center - basis_3d.z * (0.5 * gap + Parts.COLLAR_DEPTH - reach)
					collars.set_instance_transform(index * 2 + j, Transform3D(basis_3d, origin))
				index += 1
	pass


## Three crossed pairs span one horizontal guide. The fixed upper pins
## carry the load. Below them, the distance constraint places the rollers
## on the vertical slots. The folded links park inside the end housings.
func extend_stay(bank: int, mount_frame: Transform3D) -> void:
	var span := pitch.x - Parts.CUBIE_SIZE - 2.0 * Parts.STAY_INSET
	# Round the stop where the two housings start to swallow the linkage.
	var blend := maxf(0.0, 0.21 - absf(span - 0.36))
	span = maxf(0.36, span) + blend * blend / 0.84
	var dx := span / Parts.STAY_BAYS
	var drop := sqrt(Parts.STAY_LENGTH * Parts.STAY_LENGTH - dx * dx)
	if bank == 1:
		stay_step = Vector2(dx, drop)
		brace_center = mount_frame * Vector3(0, Parts.STAY_TOP - drop * 0.5, 0)
	var slope := atan2(drop, dx)
	var h := bank * HINGES
	for j: int in range(Parts.STAY_BAYS + 1):
		var x := dx * j - 0.5 * span
		var top := Vector3(x, Parts.STAY_TOP, 0)
		var low := top - Vector3.UP * drop
		hinges.set_instance_transform(h + j * 3, mount_frame.translated_local(top))
		hinges.set_instance_transform(h + j * 3 + 1, mount_frame.translated_local(low))
		if j == 0 or j == Parts.STAY_BAYS:
			stay_guides.set_instance_transform(bank * 2 + int(j > 0), mount_frame.translated_local(Vector3.RIGHT * x))
		if j == Parts.STAY_BAYS:
			break
		var center := top + Vector3(dx, -drop, 0) * 0.5
		hinges.set_instance_transform(h + j * 3 + 2, mount_frame.translated_local(center))
		for k: int in 2:
			var hand := k * 2 - 1
			var pin := center + Vector3.BACK * Parts.STAY_OFFSET * hand
			var tilt := Basis(Vector3.BACK, slope * hand)
			stays.set_instance_transform(2 * (bank * Parts.STAY_BAYS + j) + k, mount_frame * Transform3D(tilt, pin))
	pass


## A quintic carriage stroke starts and ends at rest, with zero acceleration.
static func stroke_fraction(start: float, stop: float, seconds: float) -> float:
	var t := clampf((seconds - start) / (stop - start), 0.0, 1.0)
	return t * t * t * (10.0 + t * (6.0 * t - 15.0))


## Index the actual front centre piece after each scramble. It seats in the
## drive socket only after the outer carriages have cleared the gear teeth.
func sample(seconds: float, pieces: Array[MeshInstance3D], coordinates: Dictionary[int, Vector3i], braking_angle: float = -1.0) -> void:
	var stroke := minf(seconds, DURATION - seconds)
	# The cross slide clears the vertical guides first. Run the same path
	# backwards on closing, after the clutch has disengaged.
	var travel := Vector2(stroke_fraction(0.249, 1.155, stroke), stroke_fraction(0.393, 1.258, stroke))
	var last_pitch := pitch
	var last_extension := extension
	extension = Parts.TUBE_THROW * stroke_fraction(0.018, 0.565, stroke) - 0.142 * stroke_fraction(1.265, 1.715, stroke)
	pitch = Vector2.ONE + SPAN * travel
	spread = (travel.x + travel.y) * 0.5
	engaged = smoothstep(1.375, ENGAGED, stroke)
	var ramp := clampf((stroke - ENGAGED) / (RUN_TIME * RAMP), 0.0, 1.0)
	speed_ratio = smoothstep(0.0, 1.0, ramp)
	# Peak reaction torque is halfway through the acceleration ramp.
	reaction = signf(seconds - DURATION * 0.5) * 4.0 * ramp * (1.0 - ramp)
	visible = extension > 0.0001
	# A single virtual camera is valid only after all four panels have
	# reached the same plane. Let the reflection fade as the jaws release.
	var weight := smoothstep(PLATE_SEATED, ENGAGED, stroke)
	if reflectivity != weight:
		reflectivity = weight
		silvering.set_shader_parameter("exposed", reflectivity)
	if not visible:
		if spindle != null:
			spindle.basis = mount
			spindle = null
		angle = 0.0
	for piece: MeshInstance3D in pieces:
		var coord := coordinates[piece.get_instance_id()]
		var z := coord.z * (1.0 + extension) if coord.x != 0 or coord.y != 0 else float(coord.z)
		piece.position = Vector3(coord.x * pitch.x, coord.y * pitch.y, z)
		if coord == Vector3i.ZERO:
			piece.visible = not visible
		elif coord == Vector3i(0, 0, 1) and visible:
			if spindle == null:
				spindle = piece
				mount = spindle.basis
			piece.position.z += 0.13 * smoothstep(0.16, 0.63, stroke) - 0.62 * stroke_fraction(1.375, 1.79, stroke)
	if not visible:
		packed_stroke = -1.0
		return
	# The steel plates and carriages are stationary through both
	# revolutions. Do not resubmit the guide instances during cruise.
	if pitch != last_pitch or extension != last_extension:
		extend_guides()
	if packed_stroke != minf(stroke, ENGAGED):
		packed_stroke = minf(stroke, ENGAGED)
		pack_train(stroke)
		extend_shields(stroke)
	var release := 1.0 - stroke_fraction(1.66, 1.845, stroke)
	scroll.rotation.z = (release - 0.5) * Parts.SCROLL_ARC
	var displacement := Parts.follower_radius(-scroll.rotation.z) - Parts.FOLLOWER
	for jaw: MeshInstance3D in jaws:
		jaw.position = jaw.basis.x * displacement
	drive(braking_angle if braking_angle >= 0.0 else phase(seconds))
	spindle.basis = socket.basis * mount
	sleeve.transform = Transform3D(socket.basis, spindle.position)
	pass
