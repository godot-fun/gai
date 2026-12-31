extends RefCounted

const Fracture := preload("res://agent/views/visuals/abacus/Fracture.gd")


func new_abacus() -> Abacus:
	var effect := Abacus.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	return effect


## Asserted from source for the same reason as [GoBoard]: the factory script is not loaded here.
func visual_type_is_registered_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/Visuals.gd")
	assert(source.contains("\tABACUS,"))
	assert(source.contains("Type.ABACUS:"))
	assert(source.contains("return Abacus.new()"))
	pass


func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		assert(text.contains("\"visual_abacus\""), "missing visual_abacus in %s" % locale_path)
		assert(text.contains("\"abacus_preview\""), "missing abacus_preview in %s" % locale_path)
	pass


func digits_are_units_first_test() -> void:
	var digits := Abacus.digits_of(1234, 6)
	assert(digits.size() == 6)
	assert(digits[0] == 4)
	assert(digits[1] == 3)
	assert(digits[2] == 2)
	assert(digits[3] == 1)
	assert(digits[4] == 0)
	assert(digits[5] == 0)
	pass


func bead_targets_split_upper_and_lower_decks_test() -> void:
	assert(Abacus.bead_targets(0) == Vector2i(0, 0))
	assert(Abacus.bead_targets(4) == Vector2i(0, 4))
	assert(Abacus.bead_targets(5) == Vector2i(1, 0))
	assert(Abacus.bead_targets(7) == Vector2i(1, 2))
	assert(Abacus.bead_targets(9) == Vector2i(1, 4))
	assert(Abacus.rod_value(1, 2) == 7)
	pass


func carry_lands_on_the_next_rod_test() -> void:
	assert(Abacus.carry_rod(8) == 0)
	assert(Abacus.carry_rod(9) == 1)
	assert(Abacus.carry_rod(99) == 2)
	assert(Abacus.carry_rod(108) == 0)
	pass


func value_commits_beads_and_carries_test() -> void:
	var effect := new_abacus()
	effect.set_value(9)
	assert(effect.rods[0].target_upper == 1)
	assert(effect.rods[0].target_lower == 4)
	effect.set_value(10)
	assert(effect.rods[0].target_upper == 0)
	assert(effect.rods[0].target_lower == 0)
	assert(effect.rods[1].target_upper == 0)
	assert(effect.rods[1].target_lower == 1)
	effect.free()
	pass


## Neither surprise carries during the chase nor discarded requests
## consume the answering dragon's turn.
func only_accepted_turns_exchange_the_lead_dragon_test() -> void:
	var motion := Abacus.Instrument.DialMotion.new()
	motion.start()
	motion.summon()
	assert(motion.opening and motion.force == 0.0)
	motion.advance(4.5)
	for hand: float in [1.0, -1.0, 1.0]:
		motion.summon()
		assert(motion.polarity == hand and motion.age == 0.0)
		motion.advance(0.9)
		assert(motion.charge > 0.0 and motion.flash == 0.0)
		motion.summon()
		assert(motion.polarity == hand and motion.age == 0.9)
		motion.advance(9.0)
		assert(motion.fold == 0.0 and motion.chase == 0.0)
	motion.start()
	assert(motion.light().x == 0.0 and motion.light().y == 0.0 and motion.polarity == 1.0)
	pass


## Locate a physical pose in the non-uniform presentation clock. Geometry
## assertions remain in the original coordinate system of the sculpture.
func advance_to_pose(effect: Abacus, contact: float) -> void:
	var low := effect.motion.age
	var high := effect.motion.RELEASE
	assert(contact >= effect.motion.contact and contact <= effect.motion.FLAT)
	for i in range(32):
		var t := 0.5 * (low + high)
		if effect.motion.shot_time(t) < contact:
			low = t
		else:
			high = t
	effect.step_abacus(high - effect.motion.age)
	assert(absf(effect.motion.contact - contact) < 0.00001)
	pass


## The cue interpolator must stay strictly forward through a skip, even
## when the clasp advances just 2.52 ms in 420 ms of screen time.
func speed_ramps_hold_contact_without_reversing_time_test() -> void:
	var motion := Abacus.Instrument.DialMotion.new()
	var prior := motion.READY
	for i in range(1, ceili((motion.RELEASE + 0.28) * 480.0)):
		var stamp := motion.shot_time(i / 480.0)
		var rate := (stamp - prior) * 480.0
		assert(rate > motion.STILL_RATE - 0.0001 and rate < 2.0)
		prior = stamp
	assert(motion.shot_time(motion.WIND_UP) == 0.0)
	for i in range(-9, 34):
		var stamp := motion.shot_time(motion.WIND_UP + i / 100.0)
		assert(absf(stamp - 0.00006 * i) < 0.000001)
	assert(is_equal_approx(motion.shot_time(motion.CREST), 0.036))
	assert(is_equal_approx(motion.shot_time(motion.RELEASE), motion.FLAT))
	for key: Vector3 in motion.TIMING:
		var u := float(key.x)
		var h := 0.0005
		var right := (motion.shot_time(u + h) - motion.shot_time(u)) / h
		assert(absf(right - key.z) < 0.009)
		if u > 0.0:
			var left := (motion.shot_time(u) - motion.shot_time(u - h)) / h
			assert(absf(left - right) < 0.012)
	pass


## The spring contacts and value change are real events, even when the
## sculpture is playing at less than one tenth speed.
func real_bead_stops_land_during_the_optical_hold_test() -> void:
	var effect := new_abacus()
	var motion := effect.motion
	effect.step_abacus(5.4)
	effect.on_tool_execution_start(1, "scan", "read", {} as Dictionary[String, Variant])
	effect.step_abacus(motion.WIND_UP)
	var wall := effect.event_time
	var phase := effect.clock
	effect.on_tool_execution_end(1, "scan", "read", AgentToolResult.ok("ok"))
	assert(effect.value == 1 and effect.active_rod == -1)
	for i in range(36):
		effect.step_abacus(1.0 / 120.0)
	assert(is_equal_approx(effect.event_time - wall, 0.30))
	assert(absf(effect.clock - phase - 0.30 * motion.STILL_RATE) < 0.000001)
	assert(is_equal_approx(effect.clock - phase, motion.contact))
	assert(effect.rods[0].lower_pos == 1.0 and not effect.clacks.is_empty())
	assert(motion.surge == 0.0 and motion.flash == 0.0 and motion.compression > 0.99)
	effect.step_abacus(motion.CREST - motion.age)
	assert(motion.surge > 0.98 and motion.flash > 0.94)
	effect.free()
	pass


## The UI is an unmoving sibling of the film. Both sensor projections
## must land at the same sample the shader uses for the visible eye.
func check_framing(effect: Abacus, subject: int) -> void:
	var lens := effect.lens
	var crew := effect.guardians
	var bounds := effect.size
	var visible := Rect2(Vector2.ZERO, bounds).grow(0.01)
	assert(effect.get_transform().is_equal_approx(Transform2D.IDENTITY))
	assert(lens.get_transform().is_equal_approx(Transform2D.IDENTITY))
	assert(lens.stage.get_transform().is_equal_approx(lens.framing))
	assert(lens.film.gui_disable_input and lens.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	for corner: Vector2 in [Vector2.ZERO, Vector2(bounds.x, 0), Vector2(0, bounds.y), bounds]:
		assert(visible.has_point(lens.framing.affine_inverse() * corner))
		assert(visible.has_point(lens.horizon.get_transform().affine_inverse() * corner))
	var actor := crew.pair[subject]
	var eye := bounds * 0.5 + actor.eye * effect.unit
	var lip := bounds * 0.5 + actor.lip * effect.unit
	assert(visible.has_point(lens.framing * eye) and visible.has_point(lens.framing * lip))
	assert(crew.camera.position == crew.depth_camera.position and crew.depth_camera.size == crew.camera.size)
	var gate: Vector3 = crew.aura.get_shader_parameter("gate")
	assert(gate == lens.glass.get_shader_parameter("gate") and gate == crew.near_aura.get_shader_parameter("gate"))
	if DisplayServer.get_name() != "headless":
		var center := Vector2(0.5, 0.5)
		var sample := center + ((eye - crew.position) / crew.size - center - Vector2(gate.x, gate.y)) * gate.z
		var projected := crew.camera.unproject_position(Vector3(actor.eye.x, -actor.eye.y, 0))
		assert(projected.distance_to(sample * Vector2(crew.stage.size)) < 0.04)
	pass


func live_tool_frames_both_faces_then_accelerates_into_the_seal_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var lens := effect.lens
	var crew := effect.guardians
	var motion := effect.motion
	for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(906, 830), Vector2(1420, 540)]:
		effect.size = bounds
		effect.on_agent_start(1)
		effect.step_abacus(5.4)
		for side in range(2):
			var id := str(side)
			effect.on_tool_execution_start(1, id, "read", {} as Dictionary[String, Variant])
			for i in range(44):
				effect._process(1.0 / 60.0)
			assert(lens.zoom > 2.18 and lens.approach > 0.93)
			assert(crew.pair[side].flight.pounce > 0.99)
			assert(crew.pair[side].frames.get_pixel(0, 1).b > 0.90)
			assert(crew.camera.size * effect.unit < crew.size.y * 0.61)
			assert(lens.glass.get_shader_parameter("shutter") > 0.0)
			check_framing(effect, side)
			advance_to_pose(effect, -0.468)
			effect.update_view(0.0)
			assert(lens.duet > 0.99)
			for index in range(2):
				assert(crew.pair[index].flight.pounce > 0.97)
				assert(crew.pair[index].frames.get_pixel(0, 1).b > 0.89)
				check_framing(effect, index)
			advance_to_pose(effect, -0.014)
			effect.update_view(0.0)
			var minimum := lens.zoom
			assert(motion.compression > 0.99 and motion.surge == 0.0)
			assert(lens.glass.get_shader_parameter("shutter") == 0.0)
			effect.step_abacus(motion.CREST - motion.age)
			effect.update_view(0.0)
			assert(motion.fold == 1.0 and motion.surge > 0.99)
			assert(lens.zoom > minimum + 0.4 and lens.zoom > 1.70)
			check_framing(effect, 0)
			check_framing(effect, 1)
			effect.on_tool_execution_end(1, id, "read", AgentToolResult.ok("ok"))
			advance_to_pose(effect, 0.97)
			effect.update_view(0.0)
			assert(lens.pursuit > 0.99 and lens.zoom > 1.77)
			check_framing(effect, side)
			advance_to_pose(effect, 2.41)
			effect.update_view(0.0)
			assert(lens.answer > 0.99 and lens.zoom > 1.39)
			check_framing(effect, 1 - side)
			effect.step_abacus(motion.CYCLE + 0.05 - motion.age)
			effect.update_view(0.0)
			assert(lens.framing.is_equal_approx(Transform2D.IDENTITY))
			assert(crew.camera.position.is_equal_approx(Vector3(0, 0, 12)))
	effect.free()
	pass


## Re-project the 3D hooks through the camera bank. The end of each cut
## lives in film coordinates and must remain under the nail on a resize.
func all_four_talons_meet_their_cuts_on_either_lead_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(5.4)
	for lead in range(2):
		effect.motion.summon()
		for t: float in [-0.798, -0.77, -0.69, -0.622, -0.478, -0.455, -0.383]:
			advance_to_pose(effect, t)
			var actor := effect.guardians.pair[lead if t < -0.55 else 1 - lead]
			var paw := actor.paw
			for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(891, 810), Vector2(1024, 768)]:
				effect.size = bounds
				effect.update_view(0.0)
				var rake: Vector3 = actor.skin.get_shader_parameter("rake")
				var palm: Transform3D = actor.skin.get_shader_parameter("palm")
				var grooves: PackedVector4Array = effect.lens.glass.get_shader_parameter("grooves")
				var scrape: Vector4 = effect.lens.glass.get_shader_parameter("scrape")
				assert(rake.x > 0.999 and rake.z > 0.5 and scrape.x > 0.05 and scrape.z == actor.hand)
				assert(palm.is_equal_approx(paw.palm) and paw.elbow.is_finite())
				assert(effect.guardians.depth_map.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
				var occlusion: float = effect.guardians.aura.get_shader_parameter("strike")
				assert(occlusion > 0.9)
				assert(paw.hooks.size() == 4 and grooves.size() == 12)
				for i in range(4):
					var p := palm * paw.finger(paw.hooks[i], i, rake.y)
					var nail := effect.lens.framing * (bounds * 0.5 + Vector2(p.x, -p.y) * effect.unit)
					var cut := grooves[3 * i + 2]
					var pixel := bounds * 0.5 + Vector2(cut.z, cut.w) * minf(bounds.x, bounds.y)
					assert(nail.distance_to(pixel) < 0.01 and p.z < effect.guardians.camera.position.z - 0.2)
					assert(Rect2(Vector2.ZERO, bounds).grow(-10.0).has_point(nail))
		effect.step_abacus(effect.motion.CYCLE + 0.1 - effect.motion.age)
		effect.update_view(0.0)
		var resting: Vector4 = effect.lens.glass.get_shader_parameter("scrape")
		assert(resting.x == 0.0)
	effect.free()
	pass


## Follow the tips through the actual wrist, dragon pass and camera.
## Contact times differ slightly between fingers. Sampling at the end
## of a swipe would miss a seam seeded at a moving tip.
func the_eight_cracks_start_at_the_first_projected_contacts_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(5.4)
	for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(880, 800)]:
		effect.size = bounds
		for lead in range(2):
			effect.motion.summon()
			var sheet := Fracture.new()
			sheet.cut(bounds, effect.guardians.turn, effect.motion.polarity)
			assert(sheet.holes.size() == 2 * Fracture.HOOKS)
			for reply in range(2):
				var actor := effect.guardians.pair[lead ^ reply]
				var paw := actor.paw
				for finger: int in [1, 2, 0, 3]:
					var hole := Fracture.HOOKS * reply + finger
					var point := sheet.holes[hole]
					advance_to_pose(effect, point.z)
					effect.update_view(0.0)
					var blade := paw.finger(paw.hooks[finger], finger, paw.curl(paw.phase))
					var tip := paw.palm * blade
					var pixel := effect.lens.framing * (bounds * 0.5 + Vector2(tip.x, -tip.y) * effect.unit)
					var target := bounds * 0.5 + Vector2(point.x, point.y) * minf(bounds.x, bounds.y)
					assert(paw.contact > 0.85 and absf(paw.phase - paw.touch(finger)) < 0.00001)
					assert(pixel.distance_to(target) < 0.01)
					var rays := 0
					for edge in sheet.seams:
						if edge.a == 4 + hole:
							assert(is_equal_approx(edge.start, point.z) and edge.finish >= edge.start)
							assert(signf(edge.power) == actor.hand)
							rays += 1
					assert(rays >= 5)
			effect.step_abacus(effect.motion.CYCLE - effect.motion.age + 0.05)
	effect.free()
	pass


## The cracks live in screen space during the hold. Only a positive
## pressure time can open the second, moving plane of the glass.
func shattering_tracks_the_spherical_front_on_both_leads_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := mount_abacus()
	var pane := effect.lens.pane
	var limit := Time.get_ticks_msec() + 9000
	while not pane.cut_ready() and Time.get_ticks_msec() < limit:
		await tree.process_frame
	assert(pane.cut_ready() and pane.layout.plates.size() == 2)
	var motion := effect.motion
	effect.step_abacus(5.4)
	effect.update_view(0.0)
	assert(pane.weight == 0.0)
	for lead in range(2):
		motion.summon()
		for age: float in [0.81, motion.WIND_UP, motion.IGNITION, motion.CREST, motion.TRANSIT]:
			effect.step_abacus(age - motion.age)
			effect.update_view(0.0)
			assert(pane.weight > 0.99 and pane.lead == lead and pane.facets.mesh == pane.layout.plates[lead])
			assert(pane.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
			var beat: Vector4 = pane.surface.get_shader_parameter("beat")
			var travel: float = pane.surface.get_shader_parameter("travel")
			assert(is_equal_approx(beat.x, motion.cue) and beat.z == motion.polarity)
			assert(is_equal_approx(maxf(0.0, beat.y) / travel, motion.front))
			assert(is_equal_approx(beat.y, effect.lens.glass.get_shader_parameter("flight")))
			for layer: SubViewport in [pane.foreground, pane.velocity]:
				assert((layer.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE) == (age > motion.WAVE_START))
		effect.step_abacus(motion.CYCLE - motion.age + 0.05)
		effect.update_view(0.0)
		assert(pane.weight == 0.0 and pane.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.set_visual_visible(false, false)
	for layer: SubViewport in [pane, pane.foreground, pane.velocity]:
		assert(layer.size == Vector2i(2, 2) and layer.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func both_dragons_face_the_lens_before_the_two_close_passes_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(5.4)
	for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(880, 800)]:
		effect.size = bounds
		for lead in range(2):
			effect.motion.summon()
			for pose: float in [0.458, 0.8, 2.29]:
				advance_to_pose(effect, pose)
				effect.update_view(0.0)
				for i in range(2):
					var actor := effect.guardians.pair[lead ^ i]
					if pose > 0.5 and i != int(pose > 2.0):
						continue
					assert(actor.flight.facing > 0.99 and actor.frames.get_pixel(0, 1).b > 0.86)
					var eye := effect.lens.framing * (bounds * 0.5 + actor.eye * effect.unit)
					assert(Rect2(Vector2.ZERO, bounds).grow(-20).has_point(eye))
					var nose := effect.lens.framing * (bounds * 0.5 + actor.snout * effect.unit)
					var span := minf(bounds.x, bounds.y)
					assert(actor.magnification * effect.lens.zoom * effect.unit / span > 0.091)
					assert(Rect2(Vector2.ZERO, bounds).has_point(nose))
			effect.step_abacus(effect.motion.CYCLE - effect.motion.age + 0.05)
	effect.free()
	pass


## Before ignition there must be no light wall. The pressure sphere then
## sweeps the visible sensor as the dial starts to recede.
func the_wave_crosses_the_lens_after_an_unbroken_hold_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(5.4)
	var m := effect.motion
	for bounds: Vector2 in [Vector2(1560, 900), Vector2(720, 1280), Vector2(1080, 1010)]:
		effect.size = bounds
		m.summon()
		effect.step_abacus(m.WIND_UP)
		effect.update_view(0.0)
		var rig := effect.instrument
		var sensor := rig.stage.size
		var latch := effect.lens.framing * rig.clasp(1.0)
		var before := rig.distance
		for i in range(11):
			effect.step_abacus(m.HOLD / 11.0)
			effect.update_view(0.0)
			assert(m.fold == 1.0 and m.compression > 0.99)
			assert(m.front == 0.0 and m.flash == 0.0 and m.jolt == 0.0 and effect.conjunction.shock == Vector4.ZERO)
			var veil: Vector4 = effect.lens.glass.get_shader_parameter("wavefront")
			assert(veil.x == 0.0 and veil.w == 0.0)
			assert(latch.distance_to(effect.lens.framing * rig.clasp(1.0)) < effect.unit * 0.021)
		var wave := 0.0
		for t: float in [m.CREST, 3.061, 3.15, m.TRANSIT, m.TRANSIT + 0.08]:
			effect.step_abacus(t - m.age)
			effect.update_view(0.0)
			var front: Vector4 = effect.lens.glass.get_shader_parameter("wavefront")
			var uv: Vector2 = effect.lens.glass.get_shader_parameter("center")
			var projected := effect.lens.framing * rig.project(m.center)
			assert((uv * bounds).distance_to(projected) < 0.01)
			assert(is_equal_approx(front.x, m.front) and front.x > wave and front.z == m.polarity)
			assert(rig.stage.size == sensor and effect.get_transform().is_equal_approx(Transform2D.IDENTITY))
			wave = front.x
			if t == m.CREST:
				assert(wave > 0.29 and wave < 0.42 and m.flash > 0.94)
			if t == 3.061:
				assert(rig.distance < 0.62 * before and m.dolly > 0.99)
			if t == m.TRANSIT:
				assert(is_equal_approx(wave, 1.0))
		effect.step_abacus(m.CYCLE + 0.1 - m.age)
		effect.update_view(0.0)
		assert(m.dolly == 0.0 and m.front == 0.0 and m.jolt == 0.0)
		assert(is_equal_approx(rig.distance, before) and effect.lens.framing.is_equal_approx(Transform2D.IDENTITY))
	effect.free()
	pass


func the_camera_rides_the_near_scales_of_each_dragon_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(5.4)
	var lens := effect.lens
	var pair := effect.guardians
	assert(effect.register.get_index() < pair.foreground.get_index())
	for lead in range(2):
		effect.motion.summon()
		for t: float in [1.18, 1.26, 1.34, 2.625, 2.67, 2.72]:
			advance_to_pose(effect, t)
			var rider := pair.pair[lead if t < 2.0 else 1 - lead]
			for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(946, 860)]:
				effect.size = bounds
				effect.update_view(0.0)
				var spine := rider.paw.joint(rider.frames, lens.station)
				var target := lens.framing * (bounds * 0.5 + Vector2(spine.origin.x, -spine.origin.y) * effect.unit)
				var scale_on_glass := lens.zoom * effect.unit / minf(bounds.x, bounds.y)
				var light: Vector3 = rider.skin.get_shader_parameter("grazing")
				var slope: Vector3 = lens.glass.get_shader_parameter("glide")
				assert(lens.skim > 0.99 and scale_on_glass > (0.30 if t < 2.0 else 0.24))
				assert(is_equal_approx(light.x, lens.station) and light.z > 0.99 and light.y > spine.origin.z)
				assert(slope.z > 0.99 and Vector2(slope.x, slope.y).length() > 0.99)
				assert(target.distance_to(bounds * 0.5) < 0.12 * maxf(bounds.x, bounds.y))
				assert(pair.camera.size * effect.unit < pair.size.y * 0.58)
				assert(pair.camera.position == pair.depth_camera.position)
				assert(lens.stage.get_transform().is_equal_approx(lens.framing))
		effect.step_abacus(effect.motion.CYCLE - effect.motion.age + 0.05)
	effect.free()
	pass


func interruption_does_not_start_a_later_lunge_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	for when: float in [0.12, 0.72, 1.13, 2.39, 2.58, 2.73, 2.75, 4.68, 5.03, 6.4]:
		for stop: bool in [false, true]:
			effect.on_agent_start(1)
			effect.step_abacus(5.26)
			effect.on_tool_execution_start(1, "cut", "read", {} as Dictionary[String, Variant])
			effect.step_abacus(when)
			effect.update_view(0.0)
			var frozen := effect.motion.cue
			var stopped_at := effect.motion.shot_age
			if stop:
				effect.on_agent_end(1, "")
			else:
				effect.on_tool_execution_end(1, "cut", "read", AgentToolResult.error("rollback"))
			for i in range(18):
				effect._process(1.0 / 30.0)
				assert(effect.motion.cue == frozen)
				assert(effect.motion.shot_age == stopped_at)
				if when <= effect.motion.IGNITION:
					assert(effect.motion.surge == 0.0 and effect.motion.flash == 0.0)
					assert(effect.motion.dolly == 0.0 and effect.motion.front == 0.0)
					assert(effect.conjunction.shock == Vector4.ZERO)
			assert(effect.lens.framing.is_equal_approx(Transform2D.IDENTITY))
			assert(effect.motion.shot_weight == 0.0 and not effect.conjunction.visible)
			assert(effect.lens.pane.weight == 0.0)
			for dragon in effect.guardians.pair:
				assert(dragon.flight.facing == 0.0)
				assert(dragon.flight.pounce == 0.0 and dragon.flight.dive == 0.0)
	effect.set_visual_visible(false, false)
	assert(effect.lens.film.size == Vector2i(2, 2) and effect.lens.last_time == -1.0)
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	effect.update_view(0.0)
	assert(effect.lens.film.size.x >= effect.size.x and effect.motion.shot_weight == 1.0)
	assert(effect.lens.glass.get_shader_parameter("shutter") == 0.0)
	effect.free()
	pass


func the_seam_and_both_pearls_meet_on_the_same_beat_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var rig := effect.instrument
	var strike := effect.conjunction
	var pair := effect.guardians.pair
	effect.set_value(99)
	effect.step_abacus(5.4)
	for side: int in [0, 1]:
		effect.motion.summon()
		advance_to_pose(effect, -0.48)
		effect.update_view(0.0)
		assert(pair[side].crossing > pair[1 - side].crossing)
		assert(pair[side].flight.lead == 0.0 and pair[1 - side].flight.lead > 0.0)
		advance_to_pose(effect, -0.25)
		effect.update_view(0.0)
		assert(effect.motion.fold > 0.81 and effect.motion.fold < 0.83)
		assert(rig.clasp(-1.0).distance_to(rig.clasp(1.0)) > effect.unit)
		effect.step_abacus(effect.motion.WIND_UP - effect.motion.age)
		for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(930, 860)]:
			effect.size = bounds
			rig.aim = Vector2.ONE if side == 0 else -Vector2.ONE
			effect.update_view(0.0)
			assert(strike.visible and strike.front.visible and not effect.register.visible)
			assert(effect.motion.fold == 1.0 and effect.motion.flash == 0.0 and effect.motion.compression > 0.99)
			assert(rig.clasp(-1.0).distance_to(rig.clasp(1.0)) < 0.001)
			assert(Vector2(strike.tips.x, strike.tips.y).distance_to(Vector2(strike.tips.z, strike.tips.w)) < 0.0001)
			for dragon in pair:
				var pearl := 0.5 * bounds + effect.unit * dragon.light_position
				assert(pearl.distance_to(rig.project(effect.motion.center)) < 0.001)
				assert(dragon.crossing == 1.0 and dragon.flight.roar == 1.0)
		advance_to_pose(effect, 0.62)
		effect.update_view(0.0)
		assert(effect.register.visible and effect.register.count == "99")
		assert(pair[0].light_position == pair[0].source and pair[1].light_position == pair[1].source)
		effect.step_abacus(7.5)
		effect.update_view(0.0)
		assert(not strike.visible and not strike.front.visible)
	effect.free()
	pass


func stopping_or_rolling_back_just_before_the_latch_cancels_the_impact_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	for failed: bool in [false, true]:
		effect.on_agent_start(1)
		effect.set_value(99)
		effect.step_abacus(5.0)
		effect.on_tool_execution_start(1, "read", "scan", {} as Dictionary[String, Variant])
		effect.step_abacus(effect.motion.WIND_UP - 0.062)
		effect.update_view(0.0)
		assert(effect.conjunction.visible and effect.motion.charge > 0.9)
		if failed:
			effect.on_tool_execution_end(1, "read", "scan", AgentToolResult.error("rollback"))
		else:
			effect.on_agent_end(1, "")
		for i in range(21):
			effect.step_abacus(1.0 / 60.0)
			effect.update_view(0.0)
			assert(effect.motion.flash == 0.0 and effect.motion.recoil == 0.0)
		assert(effect.motion.contact > 0.0 and effect.motion.force == 0.0)
		assert(not effect.conjunction.visible and not effect.conjunction.front.visible)
		assert(effect.value == (99 if failed else 0))
	effect.on_agent_start(2)
	assert(effect.motion.opening and not effect.motion.muted and not effect.conjunction.front.visible)
	effect.free()
	pass


func the_contact_impulse_is_independent_of_render_steps_test() -> void:
	var motion := Abacus.Instrument.DialMotion.new()
	motion.start()
	motion.advance(5.0)
	motion.summon()
	var fine := Abacus.Instrument.DialMotion.new()
	fine.start()
	fine.advance(5.0)
	fine.summon()
	for ticks: int in [248, 69, 21, 39, 142, 57, 65, 44, 23, 32, 41, 136, 342, 277]:
		motion.advance(ticks / 240.0)
		for i in range(ticks):
			fine.advance(1.0 / 240.0)
		assert(motion.bend.is_equal_approx(fine.bend))
		assert(motion.light().is_equal_approx(fine.light()))
		assert(is_equal_approx(motion.release, fine.release))
		assert(is_equal_approx(motion.dolly, fine.dolly))
		assert(is_equal_approx(motion.front, fine.front))
		assert(is_equal_approx(motion.jolt, fine.jolt))
		assert(is_equal_approx(motion.azimuth, fine.azimuth))
	pass


## A near end-on tangent can reverse the crest even if the skeleton
## looks correct in still frames. Cover the entrance and both reversals.
func neither_dragon_flips_its_crest_during_the_strike_or_chase_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var crew := effect.guardians
	for bounds: Vector2 in [Vector2(1280, 720), Vector2(670, 640), Vector2(540, 960)]:
		effect.size = bounds
		effect.on_agent_start(1)
		effect.step_abacus(5.4)
		for hand: float in [1.0, -1.0, 1.0]:
			var departure := effect.motion.polarity
			effect.motion.summon()
			assert(effect.motion.departure == departure)
			assert(effect.motion.polarity == hand)
			var last: Array[Image] = [Image.new(), Image.new()]
			for frame in range(ceili(effect.motion.RELEASE * 60.0)):
				effect.step_abacus(1.0 / 60.0)
				crew.frame(effect.clock, Vector2.ZERO, 0.0, 0.0, 0.0, false, Vector2.ZERO)
				for side in range(crew.pair.size()):
					var dragon := crew.pair[side]
					assert(dragon.lengths[-1] >= Abacus.Guardians.Dragon.LENGTH)
					for i in range(Abacus.Guardians.BONES):
						var direction := dragon.frames.get_pixel(i, 1)
						var crest := dragon.frames.get_pixel(i, 2)
						var axis := Vector3(direction.r, direction.g, direction.b)
						var up := Vector3(crest.r, crest.g, crest.b)
						assert(axis.is_normalized() and up.is_normalized() and absf(axis.dot(up)) < 0.00001)
						if frame > 0:
							var prior := last[side].get_pixel(i, 2)
							assert(up.dot(Vector3(prior.r, prior.g, prior.b)) > 0.45)
					last[side] = dragon.frames.duplicate()
			for dragon in crew.pair:
				assert(dragon.flight.stance == hand)
			effect.step_abacus(4.2)
	effect.free()
	pass


func the_crown_stows_before_opening_and_restart_clears_the_shock_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var crown := effect.instrument.crown
	assert(not crown.visible and crown.multimesh.instance_count == 3 * Abacus.RODS)
	for i in range(2):
		effect.on_agent_start(1)
		effect.step_abacus(5.0)
		effect.motion.summon()
		effect.step_abacus(effect.motion.WIND_UP)
		effect.update_view(0.0)
		assert(not crown.visible and effect.conjunction.shock == Vector4.ZERO)
		advance_to_pose(effect, 0.28)
		effect.update_view(0.0)
		assert(crown.visible and effect.conjunction.shock.w == 1.0)
		if i == 0:
			effect.step_abacus(effect.motion.LOCK - effect.motion.age)
			effect.update_view(0.0)
			assert(effect.motion.fold == 1.0 and not crown.visible)
		effect.on_agent_start(2)
		assert(not crown.visible and effect.conjunction.shock == Vector4.ZERO)
		assert(not effect.conjunction.front.visible)
	effect.free()
	pass


func the_depth_camera_follows_the_crossing_and_releases_on_hide_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var crew := effect.guardians
	effect.step_abacus(5.0)
	effect.motion.summon()
	advance_to_pose(effect, 0.95)
	effect.update_view(0.0)
	assert(crew.pair[0].flight.dive > 0.9 and crew.pair[1].flight.dive < -0.9)
	assert(crew.foreground.visible and crew.depth_map.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	assert(crew.depth_map.find_world_3d() == crew.stage.find_world_3d())
	effect.size = Vector2(740, 1280)
	effect.update_view(0.0)
	assert(crew.depth_map.size * 2 == crew.stage.size and crew.depth_camera.size == crew.camera.size)
	advance_to_pose(effect, 2.43)
	effect.update_view(0.0)
	assert(crew.pair[1].flight.dive > 0.9 and crew.pair[0].flight.dive < -0.9)
	effect.set_visual_visible(false, false)
	assert(crew.depth_map.size == Vector2i(2, 2) and crew.depth_map.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


## The inner two-bead deck and the outer rail move by the same
## angle, so a turn cannot change the value or compress a stack.
func each_spindle_keeps_its_pitch_as_the_frame_turns_test() -> void:
	var motion := Abacus.Instrument.DialMotion.new()
	for step in range(201):
		motion.bend = motion.curvature(step / 200.0)
		for column in range(Abacus.RODS):
			var x := float(4 - column)
			var frame := motion.spindle(x)
			assert(frame.basis.is_conformal() and is_equal_approx(frame.basis.determinant(), 1.0))
			var upper := motion.point(Vector3(x, Abacus.Carving.INNER, 0))
			var lower := motion.point(Vector3(x, -Abacus.Carving.INNER, 0))
			assert(is_equal_approx(upper.distance_to(lower), 2.0 * Abacus.Carving.INNER))
			if column < 8:
				var neighbor := motion.point(Vector3(x - 1.0, Abacus.Carving.INNER, 0))
				assert(upper.distance_to(neighbor) > 0.87)
	# After locking the two ends, the bead decks form concentric rings.
	for x in range(-4, 5):
		var socket := motion.spindle(float(x))
		assert(is_equal_approx(socket.origin.length(), motion.RADIUS))
		assert(is_equal_approx(socket.origin.normalized().dot(socket.basis.y), -1.0))
	assert(motion.point(Vector3(-4.5, 2.94, 0)).distance_to(motion.point(Vector3(4.5, 2.94, 0))) < 0.00001)
	pass


func the_orrery_completes_one_turn_without_restarting_on_a_burst_test() -> void:
	var effect := new_abacus()
	effect.step_abacus(4.5)
	assert(effect.motion.fold == 0.0 and effect.motion.chase == 0.0)
	effect.set_value(99)
	effect.set_value(100)
	assert(not effect.motion.opening and effect.motion.age == 0.0)
	var previous := 0.0
	for i in range(ceili((effect.motion.RELEASE + 0.5) * 60.0)):
		if i % 8 == 0:
			effect.motion.summon()
		effect.step_abacus(1.0 / 60.0)
		assert(effect.motion.azimuth >= previous and effect.motion.azimuth <= TAU)
		assert(effect.motion.fold >= 0.0 and effect.motion.fold <= 1.0)
		if i == ceili(effect.motion.WIND_UP * 60.0):
			assert(effect.motion.fold == 1.0 and effect.motion.chase == 1.0)
		previous = effect.motion.azimuth
	assert(is_equal_approx(previous, TAU))
	assert(effect.motion.fold == 0.0 and effect.motion.chase == 0.0)
	assert(effect.value == 100)
	effect.free()
	pass


func a_long_tool_can_outlast_the_opening_without_losing_its_turn_test() -> void:
	var effect := new_abacus()
	effect.on_tool_execution_start(1, "long", "inspect", {} as Dictionary[String, Variant])
	for i in range(ceili((effect.motion.INTRO + 1.45 + effect.motion.WIND_UP + 0.25) * 60.0)):
		effect.step_abacus(1.0 / 60.0)
	assert(effect.active_rod == 0 and effect.motion.fold == 1.0 and not effect.motion.opening)
	effect.on_tool_execution_end(1, "long", "inspect", AgentToolResult.ok("ok"))
	assert(effect.value == 1)
	effect.free()
	pass


func an_uncommitted_turn_does_not_move_the_actual_beads_test() -> void:
	var effect := new_abacus()
	effect.step_abacus(4.8)
	for i in range(16):
		effect.on_message_update(1, "a sustained series of reasoning events", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_abacus(effect.motion.WIND_UP + 0.24)
	assert(effect.motion.fold == 1.0 and not effect.motion.opening)
	assert(effect.preview_value >= 10 and effect.value == 0)
	for rod in effect.rods:
		assert(rod.upper_pos == 0.0 and rod.lower_pos == 0.0)
	effect.free()
	pass


func preview_and_rollback_follow_a_turning_rod_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var rig := effect.instrument
	var args: Dictionary[String, Variant] = {}
	effect.step_abacus(5.0)
	effect.set_value(9)
	effect.on_tool_execution_start(1, "check", "verify", args)
	for i in range(2):
		effect.on_message_update(1, "enough reasoning to show another digit", OpenAiClient.STREAM_KIND_REASONING)
	for i in range(63):
		effect.step_abacus(1.0 / 60.0)
		effect.update_view(0.0)
		assert(rig.ghosts.visible_instance_count == 6)
		if DisplayServer.get_name() != "headless":
			var stop := rig.spindles[0] * Vector3(0.0, rig.bead_y(0, 0.0), 0.021)
			assert(rig.ghosts.get_instance_transform(0).origin.is_equal_approx(stop))
	effect.set_value(15)
	effect.step_abacus(0.06)
	effect.on_tool_execution_end(1, "check", "verify", AgentToolResult.error("rollback"))
	assert(effect.value == 9 and effect.motion.fold > 0.6)
	for i in range(162):
		effect.step_abacus(1.0 / 60.0)
		effect.update_view(0.0)
	assert(rig.ghosts.visible_instance_count == 0 and effect.register.visible)
	assert(effect.register.count == "9" and effect.register.pending.is_empty())
	assert(effect.rods[0].upper_pos == 1.0 and effect.rods[0].lower_pos == 4.0)
	assert(rig.pond.visible and rig.petals.visible)
	effect.free()
	pass


func folding_lens_has_no_jump_at_the_widest_silhouette_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(4.6)
	effect.set_value(99_999_999)
	effect.on_tool_execution_start(1, "a", "read", {} as Dictionary[String, Variant])
	var rig := effect.instrument
	var prev := Vector2.ZERO
	var speed := Vector2.ZERO
	for i in range(ceili(effect.motion.RELEASE * 60.0) + 3):
		rig.aim = Vector2(-0.91, 0.87)
		effect.step_abacus(1.0 / 60.0)
		effect.update_view(0.0)
		var corner := rig.on_frame(Vector3(4, Abacus.Carving.BEAM, 0.25))
		var next_speed := (corner - prev) / effect.unit
		if i > 1:
			assert((next_speed - speed).length() < 0.065, "camera acceleration discontinuity")
		prev = corner
		speed = next_speed
		if DisplayServer.get_name() != "headless" and i % 15 == 0:
			var projected := rig.camera.unproject_position(rig.spindles[3].origin)
			var pixel := rig.position + projected * (rig.size.x / rig.stage.size.x)
			assert(pixel.distance_to(rig.on_frame(Vector3(1, 0, 0))) < 0.02)
		if i == 246:
			assert(effect.register.count == "99,999,999")
			effect.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
		if i == 252:
			assert(effect.register.count == "100,000,000")
	assert(not effect.register.visible and not rig.petals.visible and not rig.pond.visible)
	assert(effect.value == 100_000_000)
	effect.free()
	pass


func ending_during_a_turn_releases_the_stage_and_restarts_cleanly_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(4.8)
	effect.on_tool_execution_start(1, "scan", "read", {} as Dictionary[String, Variant])
	effect.step_abacus(0.61)
	effect.update_view(0.0)
	assert(effect.motion.fold > 0.0 and effect.motion.fold < 1.0)
	effect.on_agent_end(1, "Stop.")
	for i in range(116):
		effect.step_abacus(1.0 / 60.0)
		effect.update_view(0.0)
	assert(effect.instrument.pond.visible and not effect.instrument.ribbons.visible)
	assert(not effect.register.visible and effect.tools.is_empty())
	effect.set_visual_visible(false, false)
	assert(effect.guardians.stage.size == Vector2i(2, 2) and effect.instrument.stage.size == Vector2i(2, 2))
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	effect.update_view(0.0)
	assert(effect.motion.fold == 1.0 and effect.motion.opening)
	assert(effect.value == 0 and effect.end_age == 0.0)
	assert(effect.valley.ascent == 0.0 and effect.instrument.flights.count(1.0) == 63)
	effect.free()
	pass


func fireworks_follow_the_carry_and_cancel_on_rollback_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var valley := effect.valley
	effect.step_abacus(4.5)
	effect.set_value(9)
	effect.set_value(10)
	effect.update_view(0.0)
	assert(not valley.shells.visible)
	effect.set_value(99)
	effect.set_value(100)
	effect.update_view(0.0)
	assert(valley.shells.visible)
	assert(valley.shells.multimesh.visible_instance_count == 2 * valley.INSTANCES_PER_SHELL)
	var started := valley.launch_time
	effect.step_abacus(0.81)
	effect.set_value(999)
	effect.set_value(1000)
	assert(valley.launch_time == started)
	effect.step_abacus(valley.SHOW_DURATION)
	effect.update_view(0.0)
	assert(not valley.shells.visible)
	effect.set_value(99_999_999)
	effect.on_tool_execution_start(1, "check", "read", {} as Dictionary[String, Variant])
	effect.set_value(100_000_000)
	effect.update_view(0.0)
	assert(valley.shells.visible)
	assert(valley.shells.multimesh.visible_instance_count == 8 * valley.INSTANCES_PER_SHELL)
	effect.on_tool_execution_end(1, "check", "read", AgentToolResult.error("rollback"))
	effect.update_view(0.0)
	assert(not valley.shells.visible and effect.value == 99_999_999)
	effect.on_agent_start(2)
	assert(not valley.shells.visible and valley.ascent == 0.0)
	effect.free()
	pass


func the_sun_and_moon_travel_from_the_koi_to_the_guardians_and_back_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var rig := effect.instrument
	var pair := effect.guardians.pair
	for bounds: Vector2 in [Vector2(1920, 1080), Vector2(720, 1280), Vector2(840, 840)]:
		effect.size = bounds
		effect.on_agent_start(1)
		for dragon in pair:
			var point := rig.project(rig.pond.mouth(0.0, dragon.hand))
			assert(point.distance_to(bounds * 0.5 + effect.unit * dragon.light_position) < 0.001)
		for frame in range(120):
			effect.step_abacus(1.0 / 120.0)
			effect.update_view(0.0)
			for dragon in pair:
				assert(dragon.light_position.is_finite())
				assert(Rect2(Vector2.ZERO, bounds).has_point(bounds * 0.5 + effect.unit * dragon.light_position))
				if frame == 54:
					assert(dragon.trail.visible and dragon.light_position.distance_to(dragon.mouth) > 0.1)
				if frame > 104:
					assert(not dragon.trail.visible and dragon.light_position == dragon.source)
		effect.step_abacus(3.4)
		effect.on_agent_end(1, "")
		effect.step_abacus(1.20)
		effect.update_view(0.0)
		assert(pair[0].trail.visible and pair[1].trail.visible)
		effect.step_abacus(0.57)
		effect.update_view(0.0)
		for dragon in pair:
			assert(not dragon.trail.visible and dragon.light_position.is_equal_approx(dragon.mouth))
	effect.free()
	pass


func a_cold_draw_restores_every_camera_and_geometry_layer_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var cached := Abacus.ShaderWarmup.completed
	var first := effect.instrument.camera
	var second := effect.guardians.camera
	var masks := Vector2i(first.cull_mask, second.cull_mask)
	var primer := Abacus.ShaderWarmup.new([first, second])
	primer.start -= 2 * Abacus.ShaderWarmup.PROBE_MSEC
	assert(not primer.advance(false))
	assert(primer.stagger and first.cull_mask == primer.PREVIEW_LAYER)
	assert(not primer.advance(true))
	var seen: Array[GeometryInstance3D] = []
	for i in range(20):
		if primer.advance(true):
			break
		assert(primer.current.layers == primer.PREVIEW_LAYER)
		seen.append(primer.current)
	assert(Abacus.ShaderWarmup.completed and seen.size() >= 8)
	primer.restore()
	for mesh in seen:
		assert(mesh.layers == 1)
	assert(masks == Vector2i(first.cull_mask, second.cull_mask))
	Abacus.ShaderWarmup.completed = cached
	effect.free()
	pass


func interrupting_preparation_keeps_real_events_and_releases_the_driver_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var cached := Abacus.ShaderWarmup.completed
	Abacus.ShaderWarmup.completed = false
	var camera := effect.instrument.camera
	var mask := camera.cull_mask
	effect.set_visual_visible(true, true)
	effect.set_value(99)
	effect.on_tool_execution_start(1, "read", "read_file", {} as Dictionary[String, Variant])
	if DisplayServer.get_name() != "headless":
		assert(effect.warmup != null and not effect.fade_tween.is_running())
		effect.on_warm_frame()
		assert(effect.instrument.ghosts.visible_instance_count == 1)
	effect.set_visual_visible(true, false)
	assert(effect.warmup == null and camera.cull_mask == mask)
	assert(not RenderingServer.frame_post_draw.is_connected(effect.on_warm_frame))
	assert(not effect.valley.shells.visible and effect.instrument.ghosts.visible_instance_count == 0)
	effect.on_tool_execution_end(1, "read", "read_file", AgentToolResult.ok("ok"))
	assert(effect.value == 100 and effect.tools.is_empty())
	effect.on_agent_start(2)
	effect.set_visual_visible(true, true)
	effect.on_agent_end(2, "Stop.")
	assert(effect.warmup == null and camera.cull_mask == mask)
	effect.set_visual_visible(false, false)
	assert(not RenderingServer.frame_post_draw.is_connected(effect.on_warm_frame))
	assert(effect.guardians.stage.size == Vector2i(2, 2) and effect.instrument.stage.size == Vector2i(2, 2))
	Abacus.ShaderWarmup.completed = cached
	effect.free()
	pass


func content_stream_counts_units_test() -> void:
	var effect := new_abacus()
	for _index in range(6):
		effect.on_message_update(1, "streamed answer chunk of a reasonable length", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.value > 0)
	var digits := Abacus.digits_of(effect.value, effect.rods.size())
	for index in range(effect.rods.size()):
		var targets := Abacus.bead_targets(digits[index])
		assert(effect.rods[index].target_upper == targets.x)
		assert(effect.rods[index].target_lower == targets.y)
	effect.free()
	pass


func reasoning_previews_without_committing_test() -> void:
	var effect := new_abacus()
	effect.set_value(3)
	for _index in range(2):
		effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.value == 3)
	assert(effect.preview_value > effect.value)
	effect.on_turn_start(1)
	assert(effect.value == effect.preview_value)
	effect.free()
	pass


func tool_failure_restores_the_snapshot_test() -> void:
	var effect := new_abacus()
	effect.set_value(5)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.active_rod == Abacus.carry_rod(6))
	effect.set_value(12)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.value == 5)
	assert(effect.active_rod == -1)
	var shook := false
	for rod: Abacus.Rod in effect.rods:
		if rod.shake > 0.0:
			shook = true
	assert(shook)
	effect.free()
	pass


func tool_success_commits_the_preview_test() -> void:
	var effect := new_abacus()
	effect.set_value(3)
	for _index in range(3):
		effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	var preview := effect.preview_value
	assert(preview > 3)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(effect.value >= preview)
	assert(effect.preview_value == effect.value)
	effect.free()
	pass


func ending_clears_the_frame_to_zero_test() -> void:
	var effect := new_abacus()
	effect.set_value(42)
	effect.on_agent_end(1, "")
	assert(effect.clearing)
	assert(effect.value == 0)
	assert(effect.rods[0].target_lower == 0)
	assert(effect.rods[1].target_lower == 0)
	effect.free()
	pass


func beads_settle_on_their_targets_test() -> void:
	var effect := new_abacus()
	effect.set_value(8)
	for _index in range(120):
		effect.step_abacus(1.0 / 60.0)
	assert(effect.rods[0].upper_pos == 1.0)
	assert(effect.rods[0].lower_pos == 3.0)
	effect.free()
	pass


func switching_effects_during_the_first_carve_reuses_both_meshes_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var initial := mount_abacus()
	var frame := Abacus.Instrument.brass_frame
	var sculpture := Abacus.Guardians.sculpture
	initial.free()
	var replacement := mount_abacus()
	var deadline := Time.get_ticks_msec() + 5000
	while frame.get_surface_count() == 0 or sculpture.get_surface_count() == 0:
		assert(Time.get_ticks_msec() < deadline, "the background carving never published its geometry")
		await tree.process_frame
	assert(Abacus.Instrument.brass_frame == frame and Abacus.Guardians.sculpture == sculpture)
	assert(frame.get_surface_count() == 1 and sculpture.get_surface_count() == 1)
	assert(replacement.instrument.beads.mesh == replacement.instrument.ghosts.mesh)
	replacement.free()
	pass


func a_chain_of_carries_starts_one_ring_and_failure_cancels_it_test() -> void:
	var effect := new_abacus()
	effect.set_value(99)
	effect.set_value(100)
	assert(effect.chime_rod == 2 and effect.chime == Vector2(0, 1))
	effect.step_abacus(0.073)
	var age := effect.chime.x
	effect.set_value(109)
	effect.set_value(110)
	assert(effect.chime.x == age and effect.chime.y == 1.0)
	effect.on_tool_execution_start(1, "t", "read", {} as Dictionary[String, Variant])
	effect.set_value(113)
	effect.on_tool_execution_end(1, "t", "read", AgentToolResult.error("rolled back"))
	assert(effect.chime.y == 0.0 and effect.resonance == 0.0)
	assert(effect.fault_rod == 0 and effect.value == 110)
	assert(effect.carries.is_empty() and effect.clacks.is_empty())
	effect.free()
	pass


func abacus_survives_a_full_event_sequence_in_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := Abacus.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	for _index in range(3):
		effect.on_message_update(1, "streamed answer chunk of a reasonable length", OpenAiClient.STREAM_KIND_CONTENT)
		await scene_tree.process_frame
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
	effect.on_message_complete(1, null)
	effect.on_turn_end(1)
	for _frame in range(3):
		await scene_tree.process_frame
	effect.queue_free()
	await scene_tree.process_frame
	pass


func reversing_mid_slide_never_crosses_a_neighbor_test() -> void:
	var effect := new_abacus()
	for step in range(150):
		effect.set_value([4, 5, 8, 2, 0, 9, 1, 7, 3][step % 9])
		effect.step_abacus(1.0 / float(20 + (step * 17) % 120))
		var slides := effect.rods[0].slides
		for row in range(Abacus.Instrument.ROWS):
			assert(slides[row] >= 0.0 and slides[row] <= 1.0)
			if row == 0 or row == Abacus.UPPER_BEADS:
				continue
			var near := Abacus.Instrument.bead_y(row - 1, slides[row - 1])
			var far := Abacus.Instrument.bead_y(row, slides[row])
			var spacing := (far - near) if row < Abacus.UPPER_BEADS else (near - far)
			assert(spacing >= Abacus.Carving.PITCH - 0.00001, "bead crossed its neighbor")
	effect.free()
	pass


func carry_waits_for_the_previous_rod_and_expires_test() -> void:
	var effect := new_abacus()
	effect.set_value(99)
	for _frame in range(20):
		effect.step_abacus(1.0 / 30.0)
	effect.set_value(100)
	assert(effect.carries.size() == 2)
	effect.step_abacus(0.04)
	assert(effect.rods[0].lower_pos < 4.0)
	assert(effect.rods[1].lower_pos == 4.0)
	assert(effect.rods[2].lower_pos == 0.0)
	for _frame in range(60):
		effect.step_abacus(1.0 / 60.0)
	assert(effect.rods[2].lower_pos == 1.0)
	assert(effect.carries.is_empty() and effect.clacks.is_empty())
	effect.set_value(0)
	assert(effect.carries.is_empty())
	effect.free()
	pass


func stream_burst_bounds_the_count_and_transients_test() -> void:
	var effect := new_abacus()
	for index in range(240):
		effect.set_value(index * 10 + 9)
		effect.set_value(index * 10 + 10)
		effect.step_abacus(0.001)
	assert(effect.carries.size() <= Abacus.RODS)
	assert(effect.clacks.size() <= Abacus.MAX_CLACKS)
	effect.set_value(Abacus.CAPACITY + 1)
	effect.on_message_update(1, "the count cannot overflow the nine rods", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.value == Abacus.CAPACITY)
	for rod: Abacus.Rod in effect.rods:
		assert(Abacus.rod_value(rod.target_upper, rod.target_lower) == 9)
	effect.free()
	pass


func same_tool_id_in_two_sessions_keeps_its_own_highlight_test() -> void:
	var effect := new_abacus()
	var args: Dictionary[String, Variant] = {}
	effect.set_value(9)
	effect.on_tool_execution_start(1, "call", "read", args)
	assert(effect.active_rod == 1)
	effect.set_value(99)
	effect.on_tool_execution_start(2, "call", "read", args)
	assert(effect.active_rod == 2 and effect.tools.size() == 2)
	effect.on_session_detached(2)
	assert(effect.active_rod == 1)
	effect.on_tool_execution_end(2, "call", "read", AgentToolResult.ok("late"))
	assert(effect.value == 99 and effect.active_rod == 1)
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.ok("done"))
	assert(effect.value == 100 and effect.active_rod == -1)
	effect.free()
	pass


func clearing_rejects_late_events_and_restart_resets_flight_test() -> void:
	var effect := new_abacus()
	effect.set_value(99)
	effect.on_tool_execution_start(1, "pending", "read", {} as Dictionary[String, Variant])
	effect.on_agent_end(1, "Stop.")
	effect.on_tool_execution_end(1, "pending", "read", AgentToolResult.ok("late"))
	effect.on_message_update(1, "late content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.value == 0 and effect.tools.is_empty() and effect.carries.is_empty())
	assert(effect.rods[0].shake == 0.0)
	effect.step_abacus(0.12)
	effect.on_agent_start(2)
	assert(not effect.clearing and effect.clock == 0.0 and effect.end_age == 0.0)
	assert(effect.active_rod == -1 and effect.preview_value == 0)
	effect.free()
	pass


func stage_tracks_the_view_without_resetting_the_count_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1440, 900)
	tree.root.add_child(viewport)
	var effect := Abacus.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_value(27)
	for _frame in range(100):
		effect.step_abacus(1.0 / 60.0)
	for bounds: Vector2i in [Vector2i(390, 844), Vector2i(1280, 720), Vector2i(3840, 2160)]:
		viewport.size = bounds
		await tree.process_frame
		effect.update_view(0.0)
		assert(effect.value == 27 and effect.rods[0].lower_pos == 2.0)
		var sensor := effect.instrument.stage.size
		assert(sensor.x == sensor.y and sensor.x % 128 == 0 and sensor.x <= 3712)
		if bounds.x == 3840:
			assert(sensor.x >= 3584)
		assert(effect.guardians.stage.size[effect.guardians.stage.size.max_axis_index()] <= 3584)
		assert(effect.guardians.pair.size() == 2)
		assert(not effect.instrument.ribbons.visible)
		assert(effect.instrument.beads.instance_count == 63)
		assert(effect.instrument.flights.count(0.0) == 63)
		for node: Node in effect.find_children("*", "Control", true, false):
			assert(node.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		for x: float in [-4.96, 4.96]:
			for y: float in [-3.2, 3.2]:
				var point := effect.instrument.project(Vector3(x, y, 0.32))
				assert(Rect2(Vector2.ZERO, Vector2(bounds)).has_point(point))
	effect.set_visual_visible(false, false)
	assert(effect.instrument.stage.size == Vector2i(2, 2))
	assert(effect.guardians.stage.size == Vector2i(2, 2))
	viewport.free()
	pass


func ending_during_assembly_reverses_the_orbits_smoothly_test() -> void:
	var effect := new_abacus()
	for _frame in range(9):
		effect.step_abacus(1.0 / 60.0)
	effect.on_agent_end(1, "")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var previous := effect.instrument.heads.duplicate()
	for _frame in range(108):
		effect.step_abacus(1.0 / 60.0)
		effect.update_view(0.0)
		for index in range(previous.size()):
			var next := effect.instrument.heads[index]
			assert(previous[index].distance_to(next) < effect.unit * 0.85, "flight jumped on reversal")
			previous[index] = next
	assert(effect.instrument.flights.count(1.0) == 63)
	assert(effect.instrument.assembly == 0.0)
	effect.free()
	pass


func mount_abacus() -> Abacus:
	var effect := new_abacus()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	return effect


func tilted_orbits_keep_their_radii_and_leave_no_stale_trails_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var rig := effect.instrument
	rig.aim = Vector2(-0.83, 1.0)
	effect.step_abacus(0.15)
	effect.update_view(0.0)
	assert(rig.ribbons.visible)
	for i in range(rig.beads.instance_count):
		var radius := 2.94 if i % Abacus.Instrument.ROWS < 2 else 3.97
		assert(is_equal_approx(rig.heads[i].distance_to(effect.size * 0.5) / effect.unit, radius))
		var start := rig.paths.get_pixel(0, i)
		assert(rig.project(Vector3(start.r, start.g, start.b)).is_equal_approx(rig.heads[i]))
	effect.step_abacus(1.48)
	effect.update_view(0.0)
	assert(not rig.ribbons.visible)
	assert(rig.paths.get_pixel(0, 0).a == 0.0)
	effect.free()
	pass


func the_contact_map_follows_actual_positions_when_reversing_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(1.8)
	effect.set_value(9784)
	for i in range(20):
		if i == 3:
			effect.set_value(11)
		effect.step_abacus(0.022)
		effect.update_view(0.0)
		for column in range(Abacus.RODS):
			var rod := effect.rods[column]
			for row in range(Abacus.Instrument.ROWS):
				var sampled := effect.instrument.layout.get_pixel(row, column)
				assert(is_equal_approx(sampled.r, Abacus.Instrument.bead_y(row, rod.slides[row])))
				assert(is_equal_approx(sampled.g, rod.slides[row]) and sampled.a == 1.0)
	effect.free()
	pass


func distinct_breaths_preview_commit_and_reset_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var sun := effect.guardians.pair[0]
	var moon := effect.guardians.pair[1]
	var args: Dictionary[String, Variant] = {}
	effect.step_abacus(1.8)
	effect.set_value(9)
	for i in range(2):
		effect.on_message_update(1, "reason about how to carry", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_abacus(0.12)
	effect.update_view(0.0)
	assert(sun.focus == 0.0 and moon.focus > 0.1)
	assert(effect.value == 9 and effect.preview_value == 10)
	# One upper and four lower beads return home, one advances in the tens column.
	assert(effect.instrument.ghosts.visible_instance_count == 6)
	effect.on_tool_execution_start(1, "t", "read", args)
	for i in range(35):
		effect.step_abacus(1.0 / 60.0)
	assert(sun.focus > 0.7 and moon.focus > 0.7)
	assert(absf(effect.guardians.beam_x - 3.0) < 0.01)
	effect.on_tool_execution_end(1, "t", "read", AgentToolResult.ok("done"))
	effect.update_view(0.0)
	assert(effect.instrument.ghosts.visible_instance_count == 0 and effect.value == 10)
	effect.on_agent_start(2)
	assert(sun.focus == 0.0 and moon.focus == 0.0 and effect.guardians.tension == 0.0)
	effect.on_message_update(2, "a fresh stream of content", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_abacus(0.1)
	assert(sun.focus > 0.1 and moon.focus == 0.0)
	effect.free()
	pass


func guardian_frames_stay_orthonormal_and_clear_of_the_instrument_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(2.4)
	for ratio: float in [0.48, 0.95, 1.08, 1.16, 1.25, 1.6, 2.4]:
		effect.size = Vector2(ratio * 640, 640)
		for direction: float in [-1.0, 1.0]:
			effect.instrument.aim = Vector2(direction, -direction)
			effect.step_abacus(0.38)
			effect.update_view(0.0)
			var border := PackedVector2Array()
			for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				border.append(effect.instrument.project(Vector3(corner.x * 4.96, corner.y * 3.20, 0.33)))
			for dragon: Abacus.Guardians.Guardian in effect.guardians.pair:
				var source := effect.size * 0.5 + dragon.source * effect.unit
				assert(Rect2(Vector2.ZERO, effect.size).has_point(source))
				assert(not Geometry2D.is_point_in_polygon(source, border))
				for i in range(Abacus.Guardians.BONES):
					var along := dragon.frames.get_pixel(i, 1)
					var normal := dragon.frames.get_pixel(i, 2)
					var axis := Vector3(along.r, along.g, along.b)
					var up := Vector3(normal.r, normal.g, normal.b)
					assert(axis.is_normalized() and up.is_normalized())
					assert(absf(axis.dot(up)) < 0.00001)
	effect.free()
	pass
