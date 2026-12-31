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
		for sample in range(-24, 119):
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
			effect.step_abacus(2.54 + i / 32.0 - m.age)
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
		assert(rig.stage.size == sensor and rig.size.is_equal_approx(rig.FIELD * effect.unit))
		effect.step_abacus(Motion.CREST - m.age)
		effect.update_view(0.0)
		assert(rig.stage.size == sensor and rig.machine.launch_axis == rig.axes.z)
		assert(rig.machine.kick > 2.0 and effect.lens.pane.weight > 0.99)
	effect.free()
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
