extends RefCounted

const Clockwork := preload("res://agent/views/visuals/abacus/Clockwork.gd")
const Parts := Clockwork.Parts
const Part := Parts.Part
const Motion := Clockwork.Motion
const EPSILON := 0.00001


## Test the actual triangles, including the back of each bore and the
## side walls of the small teeth. A reversed face vanishes at grazing angles.
func the_milled_parts_have_outward_faces_test() -> void:
	var pieces := Parts.new().arrays()
	assert(pieces.size() == Part.COUNT and Clockwork.COUNTS.size() == Part.COUNT)
	for arrays: Array in pieces:
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		assert(verts.size() == normals.size() and verts.size() == finishes.size())
		assert(not triangles.is_empty() and triangles.size() % 3 == 0)
		for i in range(0, triangles.size(), 3):
			var a := triangles[i]
			var b := triangles[i + 1]
			var c := triangles[i + 2]
			var n := (verts[c] - verts[a]).cross(verts[b] - verts[a])
			assert(n.length() > 0.0000001 and n.dot(normals[a]) > 0.0)
	pass


## Sweep an entire tooth pitch with a moving carrier. This checks both
## phase and clearance, using the same involutes that go into the mesh.
func planets_mesh_on_both_arms_without_cutting_a_tooth_test() -> void:
	var driver := Parts.tooth_profile(Parts.DRIVER_TEETH, Parts.DRIVER)
	var planet := Parts.tooth_profile(Parts.PINION_TEETH, Parts.PINION)
	for side: float in [-1.0, 1.0]:
		for i in range(121):
			var sweep := side * TAU * i / 120.0
			var carrier := 1.02 + 0.65 * sin(sweep) + (PI if side < 0 else 0.0)
			var turn := carrier + sweep / Parts.DRIVER_TEETH
			var angle := Clockwork.pinion_angle(turn, carrier)
			assert(absf((angle - carrier - PI) * Parts.PINION_TEETH + sweep - PI) < EPSILON)
			var a := Transform2D(turn, Vector2.ZERO) * driver
			var b := Transform2D(angle, Vector2.from_angle(carrier) * Parts.ARM) * planet
			assert(Geometry2D.intersect_polygons(a, b).is_empty())
	pass


func new_machine() -> Clockwork:
	var drive := Motion.new()
	drive.start()
	var machine := Clockwork.new()
	machine.setup(drive, Vector2(5, 32))
	return machine


func pose(machine: Clockwork, seconds: float) -> void:
	machine.motion.advance(seconds - machine.motion.age)
	machine.pose(1.0)
	pass


func hinge_precedes_the_pin_and_the_cam_cannot_bypass_the_pin_test() -> void:
	var machine := new_machine()
	var m := machine.motion
	var tip := Vector3(Parts.CAM, 0.0, 0.135)
	for hand: float in [1.0, -1.0]:
		pose(machine, m.CYCLE + 0.1)
		assert(not machine.visible)
		m.summon()
		pose(machine, Motion.MATE - 0.08)
		assert(machine.visible and machine.pin == 0.0 and m.polarity == hand)
		assert(machine.leaves[0].origin.distance_to(machine.leaves[1].origin) > 0.01)
		pose(machine, Motion.MATE)
		var reference := machine.leaves[0].affine_inverse()
		for i in range(6):
			var d := 2 * (i % 3) - 2.5
			var axis := reference * (machine.leaves[i / 3] * Vector3(0, d * Parts.KNUCKLE, 0))
			var sign_y := 1.0 if i < 3 else -1.0
			assert(axis.distance_to(Vector3(0, sign_y * d * Parts.KNUCKLE, 0)) < EPSILON)
		var previous := 0.0
		for i in range(1, 137):
			pose(machine, Motion.MATE + i / 240.0)
			assert(machine.pin >= previous and machine.pin <= 1.0)
			previous = machine.pin
			var key := reference * machine.key.origin
			assert(absf(key.x) + absf(key.z) < EPSILON and key.y >= -EPSILON)
			assert(machine.swivel == 0.0 or machine.pin > 1.0 - EPSILON)
			assert(machine.seal == 0.0 or machine.swivel == 1.0)
			for edge: float in [-0.36, 0.36]:
				var p := reference * (machine.cams[0] * (tip + Vector3.UP * edge))
				assert(p.x <= EPSILON)
			if m.age >= Motion.SEAL:
				assert((machine.cams[0] * tip).distance_to(machine.cams[1] * tip) < EPSILON)
				assert(machine.shutter < 1.0)
		pose(machine, Motion.WIND_UP)
		assert(machine.seal == 1.0 and machine.shutter == 1.0 and machine.detent == 1.0)
		assert(absf(machine.torque - hand * Motion.ANGLE * 3.0) < EPSILON)
		var at_stop := machine.bolt_points.duplicate()
		pose(machine, Motion.IGNITION)
		assert(machine.bolt_points == at_stop and machine.shutter == 1.0 and machine.kick == 0.0)
		pose(machine, Motion.CREST)
		assert(machine.kick > 2.0 and machine.shutter < 1.0 and machine.detent == 1.0)
		pose(machine, Motion.LOCK)
		assert(not machine.visible and machine.seal == 0.0 and machine.pin == 0.0)
	machine.free()
	pass


## The dummy renderer does not retain MultiMesh instance buffers. Check
## the actual uploaded transforms in the renderer-backed test run.
func the_scales_and_iris_share_every_edge_at_the_stop_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var machine := new_machine()
	var m := machine.motion
	var dies := Parts.new()
	for hand in range(2):
		pose(machine, m.CYCLE + 0.1)
		m.summon()
		for seconds: float in [Motion.MATE, Motion.WIND_UP, Motion.IGNITION]:
			pose(machine, seconds)
			for i in range(9):
				var j := (i + 1) % 9
				var a := machine.batches[Part.RIGHT].get_instance_transform(i)
				var b := machine.batches[Part.LEFT].get_instance_transform(j)
				var u := Vector2.UP.rotated(0.5 * Motion.ANGLE)
				for radius: float in [8.37, 8.804, 9.16, Parts.OUTER]:
					var v := Vector3(u.x * radius, Parts.RIM + u.y * radius, 0.142)
					assert((a * v).distance_to(b * Vector3(-v.x, v.y, v.z)) < EPSILON)
				if seconds == Motion.MATE:
					continue
				var leaf := machine.batches[Part.IRIS].get_instance_transform(i)
				var next := machine.batches[Part.IRIS].get_instance_transform(j)
				for k in range(33):
					var right := dies.blade_point(k / 32.0, 1.0)
					var left := dies.blade_point(k / 32.0, -1.0)
					var p := leaf * Vector3(right.x, right.y, 0.0)
					assert(p.distance_to(next * Vector3(left.x, left.y, 0.0)) < EPSILON)
	machine.free()
	pass


func all_nine_dogs_clear_the_rotor_before_it_spins_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var machine := new_machine()
	var m := machine.motion
	var teeth := Parts.tooth_profile(Parts.ROTOR_TEETH, Parts.RACE)
	for hand in range(2):
		pose(machine, m.CYCLE + 0.1)
		m.summon()
		for sample in range(-60, ceili(Motion.HOLD * 240.0) + 37):
			pose(machine, Motion.WIND_UP + sample / 240.0)
			var rotor := machine.batches[Part.ROTOR].get_instance_transform(0)
			for i in range(9):
				var shoe := rotor.affine_inverse() * machine.batches[Part.BOLT].get_instance_transform(i)
				var center := shoe * Vector3(0, 0.976, -0.009)
				if absf(center.z + 0.063) > 0.126:
					continue
				var dog := PackedVector2Array()
				for v: Vector2 in Parts.DOG:
					var p := shoe * Vector3(v.x, v.y, -0.009)
					dog.append(Vector2(p.x, p.y))
				assert(Geometry2D.intersect_polygons(teeth, dog).is_empty())
				if sample == 0:
					var tip := (dog[2] + dog[3]) * 0.5
					assert(tip.length() < Parts.RACE)
					assert(absf(cos(tip.angle() * Parts.ROTOR_TEETH) + 1.0) < EPSILON)
	machine.free()
	pass


## Screen-space sparks, the steel dogs and the two jaws share one
## landing time. Sample inside a frame as well as on its boundaries.
func nine_hammers_accelerate_to_one_stop_and_stay_seated_test() -> void:
	var machine := new_machine()
	var m := machine.motion
	for hand: float in [1.0, -1.0]:
		pose(machine, Motion.CYCLE + 0.1)
		m.summon()
		pose(machine, Motion.TRIP)
		assert(m.polarity == hand and machine.stroke == 0.0)
		assert(is_equal_approx(machine.clearance, Parts.THROW))
		var reference := machine.torque
		var last := machine.clearance
		var velocity := 0.0
		for i in range(1, 97):
			pose(machine, lerpf(Motion.TRIP, Motion.WIND_UP, i / 96.0))
			var step := last - machine.clearance
			assert(step > velocity and machine.torque == reference)
			velocity = step
			last = machine.clearance
			assert(m.burst == 0.0 and m.collapse == 0.0 and m.axial == 1.0)
			for j in range(9):
				var frame := m.spindle(j - 3.5)
				var point := frame.affine_inverse() * machine.bolt_points[j]
				var gap := m.RADIUS - point.y - Parts.MOUTH
				assert(absf(gap - machine.clearance) < EPSILON)
				assert(absf(point.x) < EPSILON)
				assert(i == 96 or gap > EPSILON)
		assert(machine.clearance == 0.0 and machine.stroke == 1.0)
		assert(velocity * 96.0 > 2.36 * Parts.THROW)
		var parked := machine.bolt_points.duplicate()
		var previous := 0.0
		for i in range(1, 181):
			pose(machine, Motion.WIND_UP + Motion.HOLD * i / 180.0)
			assert(machine.bolt_points == parked and machine.torque == reference)
			assert(machine.shutter == 1.0 and machine.stroke == 1.0)
			assert(m.collapse >= previous and m.collapse <= 1.0)
			assert(m.front == 0.0 and m.flash == 0.0 and m.burst == 0.0)
			previous = m.collapse
		assert(previous == 1.0)
		pose(machine, Motion.IGNITION + 1.0 / 30.0)
		assert(m.burst > 0.98 and m.front == 0.0 and machine.kick == 0.0)
		pose(machine, Motion.IGNITION + 0.087)
		assert(machine.stroke == 0.0 and machine.kick > 0.0)
	machine.free()
	pass


## The large shoulder and the narrow dog run on separate decks. Test
## both shoulders in the coordinates of the actual moving rotor. The
## working gap on each side must survive a change of handedness.
func slides_fit_their_milled_banks_and_clear_the_hinge_pin_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var machine := new_machine()
	var m := machine.motion
	var outline := Parts.shoulder_profile()
	var left := Parts.bank_profile(-1.0)
	var right := Parts.bank_profile(1.0)
	for hand: float in [1.0, -1.0]:
		pose(machine, Motion.CYCLE + 0.1)
		m.summon()
		for j in range(31):
			pose(machine, lerpf(Motion.MATE, Motion.INSERT, j / 30.0))
			assert(machine.batches[Part.MORTISE].get_instance_custom_data(8).r == 0.0)
		for j in range(61):
			pose(machine, lerpf(Motion.TRIP, Motion.WIND_UP, j / 60.0))
			var rotor := machine.batches[Part.ROTOR].get_instance_transform(0)
			var pin := m.spindle(4.5).affine_inverse() * machine.key
			var limit := (pin * Vector3(0.0, 1.227, 0.123)).y
			for i in range(9):
				var seat := rotor * Transform3D(Clockwork.spin((i - 3.5 - 3.0 * hand) * Motion.ANGLE), Vector3.ZERO)
				var inverse := seat.affine_inverse()
				var shoe := inverse * machine.batches[Part.BOLT].get_instance_transform(i)
				var carriage := inverse * machine.batches[Part.PISTON].get_instance_transform(i)
				assert(shoe.basis.is_equal_approx(Basis.IDENTITY))
				assert(carriage.origin.y + 0.678 > shoe.origin.y - 1.1885)
				assert(carriage.origin.y - 0.576 + m.RADIUS > limit)
				assert(shoe.origin.y - 1.1885 + m.RADIUS > limit)
				var face := PackedVector2Array()
				for v in outline:
					var a := shoe * Vector3(v.x, v.y, 0.186)
					face.append(Vector2(a.x, a.y))
				assert(Geometry2D.intersect_polygons(left, face).is_empty())
				assert(Geometry2D.intersect_polygons(right, face).is_empty())
				if j == 60:
					assert(absf(face[2].y + Parts.LAND) < EPSILON)
					assert(absf(face[1].y + Parts.MOUTH) < EPSILON)
					assert(absf(right[0].x - face[1].x - Parts.PLAY) < EPSILON)
					assert(absf(right[-1].x - face[2].x - Parts.PLAY) < EPSILON)
	machine.free()
	pass


## Verify the artwork as framed, not just the camera in isolation. The
## cropped gate must retain the correct projection and never reallocate
## between the gear survey, pin insertion, shutter and pressure front.
func the_lens_keeps_the_steel_pin_and_both_cam_pivots_on_screen_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := Abacus.new()
	effect.size = Vector2(1600, 900)
	effect.on_agent_start(1)
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var rig := effect.instrument
	var m := effect.motion
	for bounds: Vector2 in [Vector2(720, 1280), Vector2(950, 880), Vector2(1600, 900), Vector2(2210, 900)]:
		effect.size = bounds
		var deadline := Time.get_ticks_msec() + 10000
		while not effect.models_ready() and Time.get_ticks_msec() < deadline:
			await tree.process_frame
		assert(effect.models_ready())
		effect.step_abacus(Motion.CYCLE + 0.1)
		m.summon()
		var sensor := rig.stage.size
		var window := Rect2(Vector2.ZERO, bounds).grow(-0.03 * minf(bounds.x, bounds.y))
		for i in range(30):
			effect.step_abacus(Motion.MATE - 0.32 + i / 32.0 - m.age)
			effect.update_view(0.0)
			assert(rig.stage.size == sensor)
			if i == 16:
				assert(rig.size.x < 0.56 * effect.unit * rig.FIELD.x)
			for frame in rig.machine.cams:
				var point := rig.project(frame.origin)
				assert(window.has_point(effect.lens.framing * point))
				if DisplayServer.get_name() != "headless":
					var projected := rig.camera.unproject_position(frame.origin)
					var pixel := rig.position + projected * (rig.size.x / sensor.x)
					assert(point.distance_to(pixel) < 0.02)
			if m.age >= Motion.MATE:
				var tip := rig.machine.key * Vector3(0, -1.043, 0)
				assert(window.has_point(effect.lens.framing * rig.project(tip)))
		effect.step_abacus(Motion.WIND_UP - m.age)
		effect.update_view(0.0)
		assert(rig.axes.is_equal_approx(Basis.IDENTITY))
		assert(effect.lens.stage.rotation == 0.0)
		assert(rig.stage.size == sensor and rig.size.x <= (rig.FIELD.x * effect.unit) + EPSILON)
		effect.step_abacus(Motion.SETTLED - m.age)
		effect.update_view(0.0)
		assert(rig.size.is_equal_approx(rig.FIELD * effect.unit))
		effect.step_abacus(Motion.CREST - m.age)
		effect.update_view(0.0)
		assert(rig.stage.size == sensor and rig.machine.launch_axis == rig.axes.z)
		assert(rig.machine.kick > 2.0 and effect.lens.pane.weight > 0.99)
	effect.free()
	pass


## Sweep the phase between a user event and the next refresh. A
## 24 Hz presentation must still show the recoil, never a pre-echo.
func the_hammer_survives_a_contact_between_frames_test() -> void:
	assert(Abacus.CinematicLens.hammer(-0.016) == Vector3.ZERO)
	assert(Abacus.CinematicLens.hammer(0.0) == Vector3.ZERO)
	for fps: int in [20, 24, 30, 60, 90, 144]:
		for phase in range(64):
			var maximum := 0.0
			var time := phase / (64.0 * fps)
			while time < 0.18:
				var impulse := Abacus.CinematicLens.hammer(time)
				maximum = maxf(maximum, Vector2(impulse.x, impulse.y).length())
				time += 1.0 / fps
			assert(maximum > (0.022 if fps < 24 else 0.03) and maximum < 0.07)
	assert(Abacus.CinematicLens.hammer(0.18) == Vector3.ZERO)
	pass


func all_nine_heads_fit_the_frame_and_the_intake_tracks_their_positions_test() -> void:
	var effect := Abacus.new()
	effect.size = Vector2(1600, 900)
	effect.on_agent_start(1)
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var rig := effect.instrument
	var m := effect.motion
	var glass := effect.lens.glass
	for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(900, 900), Vector2(2120, 900)]:
		effect.size = bounds
		effect.step_abacus(Motion.CYCLE + 0.1)
		m.summon()
		var short := minf(bounds.x, bounds.y)
		var visible := Rect2(Vector2.ZERO, bounds).grow(-0.05 * short)
		var initial := PackedVector2Array()
		for i in range(37):
			effect.step_abacus(lerpf(Motion.TRIP, Motion.WIND_UP, i / 36.0) - m.age)
			effect.update_view(0.0)
			for j in range(9):
				var tip := rig.project(rig.machine.bolt_points[j])
				var screen := effect.lens.framing * tip
				assert(visible.has_point(screen))
				if i == 0:
					initial.append(screen)
				elif i == 36:
					assert(screen.distance_to(initial[j]) > 0.138 * short)
					var radius: float = glass.get_shader_parameter("contact_radius")
					assert(absf(radius - screen.distance_to(bounds * 0.5) / short) < EPSILON)
		var fx := effect.conjunction
		assert(not fx.threads.visible and effect.lens.pane.weight == 0.0)
		effect.step_abacus(Motion.WIND_UP + 0.512 - m.age)
		effect.update_view(0.0)
		assert(fx.threads.visible and m.collapse > 0.25 and m.collapse < 0.64)
		assert(effect.lens.pane.weight == 0.0 and effect.lens.stage.rotation == 0.0)
		var feeds: PackedVector4Array = fx.intake.get_shader_parameter("joints")
		assert(feeds.size() == 9 and fx.intake.get_shader_parameter("arrest_cue") == m.impact())
		for j in range(9):
			var tap := feeds[j]
			var hub := rig.project(m.center)
			assert((hub + Vector2(tap.x, tap.y) * effect.unit).distance_to(rig.project(rig.machine.drive_points[j])) < 0.001)
			assert((hub + Vector2(tap.z, tap.w) * effect.unit).distance_to(rig.project(rig.machine.bolt_points[j])) < 0.001)
		effect.step_abacus(Motion.IGNITION - m.age)
		effect.update_view(0.0)
		assert(not fx.threads.visible and m.collapse == 1.0 and m.burst == 0.0)
		assert(glass.get_shader_parameter("contact_radius") == 0.0)
		assert(not rig.machine.caps_airborne)
		effect.step_abacus(Motion.CREST - m.age)
		effect.update_view(0.0)
		assert(rig.machine.caps_airborne)
		var wakes: PackedVector4Array = fx.spray.get_shader_parameter("wakes")
		assert(wakes.size() == 9)
		for j in range(9):
			var trace := wakes[j]
			var head := Vector2(trace.z, trace.w)
			var tail := Vector2(trace.x, trace.y)
			assert(trace.is_finite() and head.length() > tail.length() + 0.18)
			if DisplayServer.get_name() != "headless":
				var pose_on_cap := rig.machine.batches[Part.VENT].get_instance_transform(j)
				var jewel := rig.project(pose_on_cap * Parts.VENT_TIP)
				assert((rig.project(m.center) + head * effect.unit).distance_to(jewel) < 0.001)
		effect.step_abacus(Motion.TRANSIT - m.age)
		effect.update_view(0.0)
		assert(not rig.machine.caps_airborne)
	effect.free()
	pass


## The ram cannot spin loose while the pin is seated. After the throw
## back, guide, piston and bolt must pass the eye as one rigid cartridge.
func cartridge_clears_the_race_before_it_flies_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var machine := new_machine()
	var m := machine.motion
	for side in range(2):
		pose(machine, Motion.CYCLE + 0.1)
		m.summon()
		var frame := machine.batches[Part.MORTISE]
		var blade := machine.batches[Part.BOLT]
		var rod := machine.batches[Part.PISTON]
		pose(machine, Motion.IGNITION)
		var seated := frame.get_instance_transform(0)
		for i in range(1, 14):
			pose(machine, Motion.IGNITION + i / 240.0)
			if machine.stroke > 0.0:
				assert(frame.get_instance_transform(0).is_equal_approx(seated))
				assert(machine.kick == 0.0)
		pose(machine, Motion.IGNITION + 0.067)
		assert(machine.stroke == 0.0)
		var shell := frame.get_instance_transform(0).affine_inverse()
		var key := shell * blade.get_instance_transform(0)
		var piston := shell * rod.get_instance_transform(0)
		for i in range(18, 91):
			pose(machine, Motion.IGNITION + i / 240.0)
			for j in range(9):
				var mount := frame.get_instance_transform(j)
				var relative := mount.affine_inverse()
				assert((relative * blade.get_instance_transform(j)).is_equal_approx(key))
				assert((relative * rod.get_instance_transform(j)).is_equal_approx(piston))
				if i == 53:
					assert(mount.origin.z > seated.origin.z + 3.0)
					assert(frame.get_instance_custom_data(j).r == 1.0)
		pose(machine, Motion.TRANSIT)
		for j in range(9):
			for batch: MultiMesh in [frame, blade, rod]:
				assert(batch.get_instance_custom_data(j).r == 0.0)
	machine.free()
	pass


func the_pressure_cap_leaves_only_after_the_final_stop_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var machine := new_machine()
	var m := machine.motion
	pose(machine, Motion.INTRO + 2.0)
	m.summon()
	var cap := machine.batches[Part.VENT]
	var seat := PackedVector3Array()
	for time: float in [Motion.WIND_UP, Motion.IGNITION, Motion.CREST, Motion.TRANSIT]:
		pose(machine, time)
		for i in range(9):
			var part := cap.get_instance_transform(i)
			var show := cap.get_instance_custom_data(i).r
			if time == Motion.WIND_UP:
				seat.append(part.origin)
				assert(show == 1.0)
				var v := Vector2.UP.rotated(0.5 * Motion.ANGLE) * 1.903
				var a := part * Vector3(v.x, v.y + Parts.AXLE, 0)
				var b := cap.get_instance_transform((i + 1) % 9) * Vector3(-v.x, v.y + Parts.AXLE, 0)
				assert(a.distance_to(b) < EPSILON)
			elif time == Motion.IGNITION:
				assert(part.origin == seat[i])
			elif time == Motion.CREST:
				assert(show == 1.0 and part.origin.z > seat[i].z + 3.5)
			else:
				assert(show == 0.0)
	machine.free()
	pass
