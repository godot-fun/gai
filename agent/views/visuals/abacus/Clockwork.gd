extends Node3D

## A nine-station escapement. There is no accumulated angle or physics
## state: every joint can be recovered at any shutter time, on either turn.
const Motion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const Parts := preload("res://agent/views/visuals/abacus/ClockworkParts.gd")
const Part := Parts.Part
const METAL := preload("res://agent/views/visuals/abacus/Clockwork.gdshader")
const RELIEF := preload("res://agent/views/visuals/abacus/Relief.gdshader")
const PITCH := Motion.ANGLE
const RAIL := Parts.Carving.RAIL
const KNUCKLE_Y := -2.217
## All motion off the face waits for the lower dogs to clear the teeth.
const CLEARED := 0.0064
const COUNTS := [9, 9, 18, 18, 9, 9, 9, 9, 2, 1, 2, 2, 1, 1, 9, 9, 45, 9, 9, 9]

static var stock: Array[ArrayMesh] = []
var batches: Array[MultiMesh] = []
var finish := ShaderMaterial.new()
var relief := ShaderMaterial.new()
var motion: Motion
var pin := 0.0
var detent := 0.0
var seal := 0.0
var swivel := 0.0
var shutter := 0.0
var stroke := 0.0
var clearance := 0.0
var torque := 0.0
var lift := 0.0
var kick := 0.0
var thrust := 0.0
var iris_center := Vector3.ZERO
var launch_axis := Vector3.BACK
var leaves: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var cams: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var key := Transform3D.IDENTITY
var drive_points := PackedVector3Array()
var bolt_points := PackedVector3Array()
var caps_airborne := false
var cap_light := PackedVector3Array()
var cap_tail := PackedVector3Array()


## Worker creates only packed arrays. Keep the same mesh handles even if
## the first effect is replaced while the teeth are still being cut.
static func mill() -> void:
	for i in range(Part.COUNT):
		var mesh := ArrayMesh.new()
		mesh.resource_name = Part.keys()[i]
		stock.append(mesh)
	var data: Array = await ExecutorHelper.async_execute_pooled(func() -> Array: return Parts.new().arrays())
	for i in range(Part.COUNT):
		stock[i].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data[i])
	pass


func setup(drive: Motion, planes: Vector2) -> void:
	motion = drive
	name = "Clockwork"
	drive_points.resize(9)
	bolt_points.resize(9)
	cap_light.resize(9)
	cap_tail.resize(9)
	visible = false
	if stock.is_empty():
		mill()
	finish.shader = METAL
	for i in range(Part.COUNT):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = stock[i]
		batch.instance_count = COUNTS[i]
		batch.custom_aabb = AABB(Vector3(-13, -13, -7), Vector3(26, 26, 14))
		batches.append(batch)
		var body := MultiMeshInstance3D.new()
		body.name = stock[i].resource_name
		body.multimesh = batch
		body.material_override = finish
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(body)
	relief.shader = RELIEF
	relief.render_priority = -63
	relief.set_shader_parameter("clip_planes", planes)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var shade := MeshInstance3D.new()
	shade.mesh = quad
	shade.material_override = relief
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.custom_aabb = batches[0].custom_aabb
	add_child(shade)
	pass


func prime() -> void:
	visible = true
	finish.set_shader_parameter("cycle", Vector4(1.0, 1.0, 0.0, 0.0))
	place(Part.DRIVE, 0, Transform3D.IDENTITY, 1.0, 0.0, 0.0)
	pass


func ready_to_draw() -> bool:
	return stock.size() == Part.COUNT and stock[-1].get_surface_count() == 1


func place(part: int, slot: int, pose: Transform3D, show: float, heat: float, index: float) -> void:
	var batch := batches[part]
	batch.set_instance_transform(slot, pose)
	var opening := 0.0
	match part:
		Part.VENT: opening = -1.0
		Part.BARREL: opening = 1.0
		Part.BOLT: opening = 6.0
		Part.MORTISE, Part.PISTON: opening = 7.0
		Part.CRADLE, Part.DRIVE, Part.IDLER, Part.ARM, Part.CAP: opening = 2.0
		Part.LEFT, Part.RIGHT: opening = 3.0
		Part.STRUT: opening = 4.0
		Part.TRACK, Part.ROTOR, Part.IRIS: opening = 5.0
	batch.set_instance_custom_data(slot, Color(show, heat, (index + 4.5) / 9.0, opening))
	pass


static func move(t: float, start: float, finish_at: float) -> float:
	return Motion.ease_arc((t - start) / (finish_at - start))


## A spring-driven slide reaches its stop with finite velocity. Once
## seated, the body stays put and only the reflected impulse travels.
static func strike(t: float, start: float, end: float) -> float:
	var u := clampf((t - start) / (end - start), 0.0, 1.0)
	return u * u * (0.59 + 0.41 * u)


static func spin(angle: float) -> Basis:
	return Basis(Vector3.BACK, angle)


## Put a space at the pitch point opposite a tooth. In the arm's local
## frame the driven angle runs backwards in the exact ratio 20:12.
static func pinion_angle(driver: float, carrier: float) -> float:
	var ratio := float(Parts.DRIVER_TEETH) / Parts.PINION_TEETH
	return carrier + PI + PI / Parts.PINION_TEETH - ratio * (driver - carrier)


## The two far corners of neighbouring scales must stay on opposite
## sides of their common radial plane. Reserve clearance for both the
## front lip and the back of the hinge when the scale is on edge.
static func wing_angle(bend: Vector4, opened: float) -> float:
	if bend.w == 1.0:
		return acos(clampf(opened, 0.0, 1.0))
	var half_angle := PITCH * 0.5
	var excess := bend.y + RAIL - Parts.RIM
	var reach := (excess + Parts.OUTER * cos(half_angle)) * tan(0.5 * bend.x)
	var room := reach / (Parts.OUTER * sin(half_angle))
	var lip := 0.134 * (1.0 - move(bend.w, 0.69, 0.815))
	return acos(clampf(minf(opened, room - lip), 0.0, 1.0))


## Local Z spans the two pivots. A tangent from the spindle resolves
## the singular case where a jack points straight into the lens.
func join_ends(slot: int, a: Vector3, b: Vector3, show: float, heat: float, x: float) -> void:
	var rod := b - a
	if rod.length_squared() < 0.00001:
		place(Part.STRUT, slot, Transform3D.IDENTITY, 0.0, 0.0, x)
		return
	var z := rod.normalized()
	var u := z.cross(Vector3.UP if absf(z.y) < 0.92 else Vector3.RIGHT).normalized()
	var basis := Basis(u, z.cross(u), rod)
	place(Part.STRUT, slot, Transform3D(basis, a), show, heat, x)
	pass


func pose(assembly: float, toward_eye: Vector3 = Vector3.BACK) -> void:
	launch_axis = toward_eye
	var t := motion.light_time
	visible = motion.force > 0.0 and motion.fold > 0.022 and t < 2.94 and assembly > 0.02
	if not visible:
		pin = 0.0
		detent = 0.0
		seal = 0.0
		swivel = 0.0
		shutter = 0.0
		stroke = 0.0
		clearance = 0.0
		lift = 0.0
		kick = 0.0
		caps_airborne = false
		thrust = 0.0
		torque = 0.0
		return
	var engage := move(t, Motion.MATED, Motion.PINNED)
	pin = engage * (1.0 - move(t, 2.32, 2.52))
	# The sear runs on the wall clock even when the scenery almost stops.
	var beat := motion.shot_age
	var unlock := move(t, 2.13, 2.32)
	swivel = move(beat, Motion.INSERT, Motion.SWING) * (1.0 - move(t, 2.21, 2.32))
	seal = strike(beat, Motion.SWING, Motion.SEAL) * (1.0 - move(t, 2.13, 2.21))
	var snap := move(beat, Motion.SEAL, Motion.WIND_UP)
	detent = snap * (1.0 - unlock)
	var take_up := move(beat, Motion.SEAL + 0.132, Motion.TRIP)
	# Cock against the bridge while the last tooth passes. From the trip
	# onward one stroke drives every station, with finite speed at impact.
	var cock := move(beat, Motion.SEAL + 0.23, Motion.TRIP - 0.021)
	var free := move(t, Motion.STILL_END, CLEARED)
	var impact := strike(beat, Motion.TRIP, Motion.WIND_UP)
	stroke = impact * (1.0 - free)
	clearance = Parts.THROW * (1.0 - stroke) * (0.719 + 0.281 * cock)
	var shut := 0.714 * take_up + 0.286 * impact
	shutter = (0.18 * move(t, -0.174, Motion.MATED) + 0.82 * shut) * (1.0 - move(t, 0.009, 0.139))
	var align_race := move(beat, Motion.SEAL, Motion.TRIP)
	torque = motion.polarity * PITCH * (1.232 * move(t, -0.87, -0.156) + 0.768 * engage + align_race)
	var raised := move(t, -0.66, -0.365) * (1.0 - move(t, -0.317, -0.045))
	lift = 1.81 * raised + 0.42 * (1.0 - engage) + 0.18 * (1.0 - take_up)
	thrust = move(t, CLEARED, 0.016)
	kick = (1.86 * motion.surge + 0.43 * motion.dolly) * thrust
	relief.set_shader_parameter("strength", motion.force * move(t, -1.19, -0.847) * (1.0 - move(t, 2.57, 2.93)))
	finish.set_shader_parameter("strike_light", motion.light())
	finish.set_shader_parameter("cycle", Vector4(motion.force * assembly, motion.polarity, detent, motion.surge))
	finish.set_shader_parameter("axle", motion.center)
	finish.set_shader_parameter("rail_radius", motion.bend.y + RAIL)
	finish.set_shader_parameter("latch", Vector4(pin, seal, beat - Motion.SEAL, stroke))
	finish.set_shader_parameter("arrest_cue", motion.impact())
	for i in range(9):
		station(i, t)
	clasp(t)
	hub(t)
	pass


func station(i: int, t: float) -> void:
	var x := float(i - 4)
	var stagger := 0.057 * absf(x) + 0.011 * x * motion.polarity
	var power := t - stagger
	var tuck := move(t + 0.36 * stagger, 2.57, 2.936)
	var opening := move(power, -1.19, -0.68) * (1.0 - tuck)
	var reveal := move(power, -1.157, -0.951) * (1.0 - move(tuck, 0.51, 1.0))
	var drive := move(power, -1.104, -0.198)
	var index := move(t, -0.217 + 0.2 * stagger, Motion.MATED)
	var turn := motion.polarity * (TAU * (0.865 * drive + 0.085 * index + 0.05 * detent) - 1.97 * tuck)
	var frame := motion.spindle(x).translated_local(Vector3(0, -RAIL, 0))
	var lift_axis := Basis(Vector3.RIGHT, 1.43 * (1.0 - opening))
	var seat := Vector3(0, -0.231 * opening, lerpf(-0.714, 0.561, opening))
	seat.z += 0.225 * drive * (1.0 - index) + 0.296 * motion.surge
	var turret := frame * Transform3D(lift_axis, seat)
	drive_points[i] = turret * Vector3(0, 0, 0.259)
	var heat := 0.58 * sin(PI * opening) + 0.91 * sin(PI * index) + 0.31 * detent
	place(Part.CRADLE, i, turret, reveal, heat, x)
	place(Part.DRIVE, i, turret * Transform3D(spin(turn), Vector3.ZERO), reveal, heat, x)
	place(Part.CAP, i, turret.translated_local(Vector3.BACK * 0.176), reveal, heat, x)
	var swing := motion.polarity * (1.29 * (1.0 - opening) + 0.46 * sin(PI * drive) - 0.196 * (1.0 - index))
	for j in range(2):
		var a := swing + j * PI
		var arm := Transform3D(spin(a), Vector3.ZERO)
		var pivot := arm * Vector3(Parts.ARM, 0, 0)
		var idler := Transform3D(spin(pinion_angle(turn, a)), pivot)
		place(Part.ARM, i * 2 + j, turret * arm, reveal, heat, x)
		place(Part.IDLER, i * 2 + j, turret * idler, reveal, heat, x)
	# Lift the scales off the back of the rail, open them sideways and
	# pull the entire row home axially before closing the centre race.
	var extension := move(power, -1.031, -0.551) * (1.0 - tuck)
	var fan := 0.902 * move(power, -1.021, -0.497) + 0.098 * move(t, -0.232, Motion.MATED)
	var theta := wing_angle(motion.bend, fan * (1.0 - tuck))
	var travel := 0.86 * sin(PI * move(power, -0.958, -0.317)) * (1.0 - tuck)
	var hinge := sin(theta)
	travel += 1.32 * hinge * move(motion.fold, 0.69, 0.815) * (1.0 - tuck)
	var offset := Vector3(0.0, 0.63 * (1.0 - extension) - travel, -1.24 * (1.0 - extension))
	offset.z += 0.292 * extension - 0.381 * (1.0 - index) + 0.462 * motion.surge
	var rails := frame.translated_local(offset)
	var scale_show := reveal * move(extension, 0.004, 0.15)
	var reflection := 0.8 * sin(PI * extension) + 0.56 * sin(PI * index)
	for j in range(2):
		var side := -1.0 if j == 0 else 1.0
		var shift := Vector3(0.168 * hinge * side, 0.0, 0.0)
		var wing := rails * Transform3D(Basis(Vector3.UP, side * theta), shift)
		place(Part.LEFT if j == 0 else Part.RIGHT, i, wing, scale_show, reflection, x)
		for k in range(2):
			var f: float = Parts.TIES[k]
			var a := motion.spindle(x + side * f * 0.5) * Vector3(0, -RAIL, -0.075)
			var b := wing * Parts.socket(side, f)
			join_ends(4 * i + j * 2 + k, a, b, scale_show, reflection, x)
	var guide := rails.translated_local(Vector3(0, -0.69, 0.293))
	place(Part.GUIDE, i, guide, scale_show, heat, x)
	pass


func clasp(t: float) -> void:
	var reveal := move(t, -0.72, -0.528) * (1.0 - move(t, 2.62, 2.87))
	var close := move(t, -0.063, Motion.MATED)
	var heat := sin(PI * pin) * 0.51 + 0.49 * seal + 0.42 * sin(PI * seal)
	for j in range(2):
		var side := 1.0 if j == 0 else -1.0
		var angle := 0.036 * side * motion.polarity
		var open := move(t, -0.73 + angle, -0.344 + angle) * (1.0 - move(t, 2.51, 2.861))
		var pivot := motion.spindle(4.5 * side)
		var seat := Vector3(-side * (1.0 - open) * 0.46, KNUCKLE_Y, 0.734 - 1.167 * (1.0 - open))
		seat.z += 0.147 * (1.0 - close) + 0.36 * motion.surge
		var basis := spin(j * PI) * Basis(Vector3.UP, -1.39 * (1.0 - open))
		leaves[j] = pivot * Transform3D(basis, seat)
		var swing := 1.065 * (1.0 - swivel) + 0.28 * (1.0 - pin) + 0.36 * (1.0 - open)
		var follower := Transform3D(spin(swing * motion.polarity), Vector3(-Parts.CAM, 0, 0.361 + 0.081 * (1.0 - pin)))
		# Keep the wide tips inside their respective housings while turning.
		# Only the tongues telescope, leaving the gear centres stationary.
		var gear := leaves[j] * follower
		cams[j] = gear.translated_local(Vector3.LEFT * (0.148 * (1.0 - seal)))
		place(Part.BARREL, j, leaves[j], reveal, 0.58 * sin(PI * open) + 0.42 * heat, side * 4.5)
		place(Part.CAM, j, gear, reveal, heat, side * 4.5)
		place(Part.TONGUE, j, cams[j], reveal, heat, side * 4.5)
	key = leaves[0].translated_local(Vector3(0.0, 1.954 * (1.0 - pin), 0.0))
	place(Part.KEY, 0, key, reveal, heat, 4.5)
	pass


func hub(t: float) -> void:
	var rise := move(t, -0.728, -0.412)
	var retract := move(t, 2.37, 2.795)
	var show := move(rise, 0.012, 0.54) * (1.0 - retract)
	iris_center = motion.center + Vector3.BACK * (0.314 + lift + kick - 2.82 * (1.0 - rise) - 2.38 * retract)
	var track := Transform3D(Basis.IDENTITY, iris_center)
	var angle := torque + motion.polarity * (0.39 * kick - retract * 1.07)
	var rotor := Transform3D(spin(angle), iris_center + Vector3.BACK * (0.426 + 0.26 * lift + 0.39 * kick))
	var heat := sin(PI * rise) + 0.77 * detent
	place(Part.TRACK, 0, track, show, heat, 0.0)
	place(Part.ROTOR, 0, rotor, show, heat, 0.0)
	var uncurl := 1.0 - shutter
	var pivot := Basis(Vector3.BACK, -1.296 * uncurl) * Basis(Vector3.UP, -0.113 * uncurl)
	var flight := clampf((t - CLEARED - 0.0003) / 0.059, 0.0, 1.36)
	caps_airborne = flight > 0.0 and flight < 1.36
	for i in range(9):
		release_cap(i, rotor, flight, show, heat)
		var frame := spin(i * PITCH)
		var bearing := iris_center + frame * Vector3(0, -Parts.AXLE, 0.242)
		var blade := Transform3D(frame * pivot, bearing)
		place(Part.IRIS, i, blade, show, heat, i - 4)
		cartridge(i, t, heat)
		var root := motion.spindle(i - 4) * Vector3(0, RAIL, 0.03)
		var mount := iris_center + spin((i - 4) * PITCH) * Vector3(0, -1.74, -0.07)
		join_ends(36 + i, root, mount, show, heat, i - 4)
	pass


## A cartridge stays on its spindle until the dog has cleared the
## bronze race. Pressure then lifts the whole guide, with the ram still
## captured in it. Both pieces bank about the same point on the shoe.
func cartridge(i: int, t: float, heat: float) -> void:
	var x := i - 3.5
	var delay := 0.029 * absf(x)
	var aligned := move(t, -0.576 + delay, -0.234 + delay)
	# The hinge pin passes through the ninth well. Its bridge may
	# rise only after the pin has travelled through all six bearings.
	if i == 8:
		aligned *= move(motion.shot_age, Motion.INSERT, Motion.SWING)
	var feed := move(t, -0.136 + 0.45 * delay, Motion.PINNED)
	var pos := Vector3(0.0, Parts.HOME - lerpf(Parts.THROW, clearance, feed), 0.686 - 1.28 * (1.0 - aligned))
	pos.z += 0.18 * (1.0 - feed) + 0.52 * motion.surge * thrust
	var gate := motion.spindle(x)
	var flight := clampf((t - CLEARED - 0.0007) / 0.061, 0.0, 1.28)
	var shoulder := pos + Vector3(0.0, Parts.SHOULDER, 0.267)
	bolt_points[i] = gate * shoulder
	if flight > 0.0:
		var rise := flight * (0.37 + 0.63 * flight)
		var bank := move(flight, 0.03, 0.917)
		var flutter := sin(i * 4.781)
		var pivot := pos + Vector3(0.0, -0.416, 0.0)
		var angle := motion.polarity * (-0.56 + flutter * 0.224) * bank
		var roll := spin(angle) * Basis(Vector3.UP, motion.polarity * (0.87 + 0.27 * flutter) * bank)
		roll *= Basis(Vector3.RIGHT, bank * (0.324 + 0.59 * flutter))
		var slip := Vector3(0.302 * flutter, -0.55, 0.0) * bank
		gate = gate * Transform3D(roll, pivot - roll * pivot + slip)
		gate.origin += launch_axis * (rise * (12.913 + 1.283 * flutter))
		if flight == 1.28:
			aligned = 0.0
	var shoe := gate.translated_local(pos)
	var socket := gate.translated_local(Vector3(0.0, Parts.GUIDE_Y, pos.z - 0.303))
	var piston_y := Parts.GUIDE_Y + 0.433 - 0.315 * (Parts.HOME - pos.y)
	var piston := gate.translated_local(Vector3(0.0, piston_y, pos.z))
	place(Part.PISTON, i, piston, aligned, heat, x)
	place(Part.MORTISE, i, socket, aligned, heat, x)
	place(Part.BOLT, i, shoe, aligned, heat + sin(PI * stroke), x)
	pass


## The cap leaves its seat as a ring. Only once it clears the gear
## do the nine sectors separate, bank edge-on and pass the camera.
func release_cap(i: int, rotor: Transform3D, flight: float, show: float, heat: float) -> void:
	var current := cap_pose(i, rotor, flight)
	place(Part.VENT, i, current, show if flight < 1.36 else 0.0, heat, i - 4)
	# A second sample under the same camera produces a continuous
	# exposure on a seek, even when the last frame was before ignition.
	if caps_airborne:
		cap_light[i] = current * Parts.VENT_TIP
		cap_tail[i] = cap_pose(i, rotor, maxf(flight - 0.263, 0.0)) * Parts.VENT_TIP
	pass


func cap_pose(i: int, rotor: Transform3D, flight: float) -> Transform3D:
	var rise := flight * (0.27 + 0.73 * flight)
	var spread := move(flight, 0.23, 1.21)
	var flutter := sin(i * 2.96)
	var cant := (0.74 + flutter * 0.17) * spread * motion.polarity
	var twist := motion.polarity * (0.27 * lift + 0.37 * flight)
	var advance := 0.372 + 0.384 * lift
	var travel := Parts.AXLE + 0.203 * lift + 1.548 * spread
	var heading := rotor.basis * spin(i * PITCH + twist)
	var center := rotor.origin + heading * Vector3(0, -travel, advance)
	center += launch_axis * rise * (7.639 + flutter * 0.598)
	var roll := Basis(Vector3.UP, cant) * Basis(Vector3.RIGHT, -0.51 * spread)
	return Transform3D(heading * roll, center)
