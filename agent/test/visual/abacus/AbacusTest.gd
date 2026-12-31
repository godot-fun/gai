extends RefCounted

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


## A carry during an active turn must preserve the current rotation.
func only_accepted_turns_reverse_the_dial_test() -> void:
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
		assert(motion.fold == 0.0)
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
## when the mechanism advances only 1.8 ms during the entire hold.
func speed_ramps_hold_contact_without_reversing_time_test() -> void:
	var motion := Abacus.Instrument.DialMotion.new()
	var prior := motion.READY
	for i in range(1, ceili((motion.RELEASE + 0.28) * 480.0)):
		var stamp := motion.shot_time(i / 480.0)
		var rate := (stamp - prior) * 480.0
		assert(rate > motion.STILL_RATE - 0.0001 and rate < 2.0)
		prior = stamp
	assert(motion.shot_time(motion.WIND_UP) == 0.0)
	assert(motion.STILL_RATE < 0.003 and motion.HOLD >= 0.7)
	for i in range(-9, roundi(motion.HOLD * 100) + 1):
		var stamp := motion.shot_time(motion.WIND_UP + i / 100.0)
		assert(absf(stamp - motion.STILL_RATE * i * 0.01) < 0.000001)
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


## The live effect accumulates frame deltas. Rehearsal steps the same
## events in quarters. Both clocks must register a single clean stop.
func exact_contact_and_ignition_survive_accumulated_steps_test() -> void:
	for fps: int in [20, 60, 120, 240]:
		var m := Abacus.Instrument.DialMotion.new()
		m.start()
		m.advance(5.0)
		m.summon()
		var strike := roundi(m.WIND_UP * fps)
		var ignite := roundi(m.IGNITION * fps)
		for i in range(1, ignite + 2):
			m.advance(1.0 / fps)
			if i < strike:
				assert(m.lock_age < 0.0 and m.contact < 0.0)
			elif i == strike:
				assert(m.lock_age == 0.0 and m.contact == 0.0 and m.shot_age == m.WIND_UP)
			elif i == ignite:
				assert(m.contact == m.STILL_END and m.shot_age == m.IGNITION)
				assert(m.impact() == Vector4(m.HOLD, 1.0, 0.0, 0.0))
			if i <= ignite:
				assert(m.burst == 0.0 and m.dolly == 0.0)
			else:
				assert(m.burst > 0.0 and m.dolly > 0.0)
	pass


## Check the keyboard cuts against the live clock. X freezes the first
## frame with only a pinpoint of light after the last inward streak.
func showcase_freezes_the_sear_stop_and_first_pinpoint_frame_test() -> void:
	const Showcase := preload("res://agent/test/visual/abacus/AbacusShowcase.gd")
	var m := Abacus.Instrument.DialMotion.new()
	m.start()
	m.advance(5.0)
	m.summon()
	var frame := Showcase.FIRST
	var previous := 0.0
	for key: int in [KEY_H, KEY_K, KEY_T, KEY_C, KEY_X, KEY_A, KEY_D]:
		var cut: int = Showcase.STILLS[key]
		assert(cut > frame)
		while frame < cut:
			previous = m.collapse
			for step in range(Showcase.SUBSTEPS):
				m.advance(Showcase.STEP / Showcase.SUBSTEPS)
			frame += 1
		match key:
			KEY_H: assert(m.age <= m.TRIP and m.age + Showcase.STEP > m.TRIP)
			KEY_K: assert(m.lock_age == 0.0 and m.axial == 1.0)
			KEY_T: assert(m.age >= m.DRAW_IN and m.collapse < 0.2)
			KEY_C: assert(m.collapse > 0.5 and m.collapse < 0.9)
			KEY_X: assert(previous < 1.0 and m.collapse == 1.0 and m.shot_age < m.IGNITION)
			KEY_A: assert(m.age > m.IGNITION and m.front == 0.0)
			KEY_D: assert(absf(m.age - m.TRANSIT) <= 0.5 * Showcase.STEP)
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


## Only the artwork moves. A tilt must never uncover a corner of the
## film or move the host's text and input layers.
func check_framing(effect: Abacus) -> void:
	var lens := effect.lens
	var bounds := effect.size
	var visible := Rect2(Vector2.ZERO, bounds).grow(0.01)
	assert(effect.get_transform().is_equal_approx(Transform2D.IDENTITY))
	assert(lens.get_transform().is_equal_approx(Transform2D.IDENTITY))
	assert(lens.stage.get_transform().is_equal_approx(lens.framing))
	assert(lens.film.gui_disable_input and lens.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	for corner: Vector2 in [Vector2.ZERO, Vector2(bounds.x, 0), Vector2(0, bounds.y), bounds]:
		assert(visible.has_point(lens.framing.affine_inverse() * corner))
		assert(visible.has_point(lens.horizon.get_transform().affine_inverse() * corner))
	pass


func live_tool_tracks_the_clasp_then_settles_on_the_register_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var lens := effect.lens
	var motion := effect.motion
	var rig := effect.instrument
	for bounds: Vector2 in [Vector2(1600, 900), Vector2(720, 1280), Vector2(906, 830), Vector2(1420, 540)]:
		effect.size = bounds
		effect.on_agent_start(1)
		effect.step_abacus(5.4)
		for side in range(2):
			var id := str(side)
			effect.on_tool_execution_start(1, id, "read", {} as Dictionary[String, Variant])
			advance_to_pose(effect, -0.32)
			effect.update_view(0.0)
			assert(lens.zoom > 1.47 and lens.pane.weight == 0.0)
			check_framing(effect)
			var visible := Rect2(Vector2.ZERO, bounds)
			for end: float in [-1.0, 1.0]:
				assert(visible.has_point(lens.framing * rig.clasp(end)))
			effect._process(1.0 / 60.0)
			assert(lens.glass.get_shader_parameter("shutter") > 0.0)
			advance_to_pose(effect, -0.014)
			effect.update_view(0.0)
			assert(lens.zoom > 5.0)
			assert(motion.compression > 0.99 and motion.surge == 0.0)
			assert(lens.glass.get_shader_parameter("shutter") == 0.0)
			effect.step_abacus(motion.WIND_UP - motion.age)
			effect.update_view(0.0)
			var stop_zoom := lens.zoom
			assert(stop_zoom > 2.31 and is_equal_approx(rig.machine.detent, 1.0))
			effect.step_abacus(motion.SETTLED - motion.age)
			effect.update_view(0.0)
			var minimum := lens.zoom
			assert(minimum < 1.37 and minimum < 0.5 * stop_zoom)
			effect.step_abacus(motion.CREST - motion.age)
			effect.update_view(0.0)
			assert(motion.fold == 1.0 and motion.surge > 0.99)
			assert(lens.zoom > minimum + 0.4 and lens.zoom > 1.70)
			check_framing(effect)
			effect.on_tool_execution_end(1, id, "read", AgentToolResult.ok("ok"))
			for t: float in [0.79, 1.25, 1.83, 2.41, 2.78]:
				advance_to_pose(effect, t)
				effect.update_view(0.0)
				check_framing(effect)
				var hub := lens.framing * rig.project(motion.center)
				assert(hub.distance_to(bounds * 0.5) < effect.unit * 0.85)
				assert(effect.register.visible and lens.zoom < 1.29)
				assert(lens.glass.get_shader_parameter("aperture") == 0.0)
				for spindle in rig.spindles:
					var tip := spindle * Vector3(0.0, -Abacus.Carving.RAIL, 0.27)
					assert(visible.has_point(lens.framing * rig.project(tip)))
			effect.step_abacus(motion.CYCLE + 0.05 - motion.age)
			effect.update_view(0.0)
			assert(lens.framing.is_equal_approx(Transform2D.IDENTITY))
	effect.free()
	pass


## The cracks live in screen space during the hold. Only a positive
## pressure time can open the second, moving plane of the glass.
func shattering_tracks_the_spherical_front_in_both_directions_test() -> void:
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
	for pattern in range(2):
		motion.summon()
		effect.step_abacus(pane.START)
		effect.update_view(0.0)
		assert(pane.weight == 0.0 and pane.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		for age: float in [pane.START + 0.04, motion.IGNITION, motion.CREST, motion.TRANSIT]:
			effect.step_abacus(age - motion.age)
			effect.update_view(0.0)
			assert(pane.weight > 0.99 and pane.pattern == pattern and pane.facets.mesh == pane.layout.plates[pattern])
			assert(pane.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
			var beat: Vector4 = pane.surface.get_shader_parameter("beat")
			var travel: float = pane.surface.get_shader_parameter("travel")
			assert(is_equal_approx(pane.surface.get_shader_parameter("fracture_age"), age - pane.START))
			if age < motion.IGNITION:
				var hub: Vector2 = pane.surface.get_shader_parameter("hub")
				assert(hub.length() < 0.00001)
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
		var still := Vector2.ZERO
		var before := rig.distance
		for i in range(45):
			effect.step_abacus(m.HOLD / 45.0)
			effect.update_view(0.0)
			assert(m.fold == 1.0 and m.compression > 0.99)
			assert(m.front == 0.0 and m.flash == 0.0 and m.jolt == 0.0 and effect.conjunction.shock == Vector4.ZERO)
			var veil: Vector4 = effect.lens.glass.get_shader_parameter("wavefront")
			assert(veil.x == 0.0 and veil.w == 0.0)
			var current := effect.lens.framing * rig.clasp(1.0)
			if i == 0:
				assert(latch.distance_to(current) > effect.unit * 0.21)
			if m.age >= m.SETTLED:
				if still == Vector2.ZERO:
					still = current
				assert(still.distance_to(current) < effect.unit * 0.021)
				assert(rig.axes.is_equal_approx(Basis.IDENTITY))
			assert(m.burst < 0.000001)
			check_framing(effect)
		assert(still != Vector2.ZERO and m.collapse == 1.0)
		var wave := 0.0
		for t: float in [m.CREST, m.IGNITION + 0.331, m.IGNITION + 0.42, m.TRANSIT, m.TRANSIT + 0.08]:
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
			if t == m.IGNITION + 0.331:
				assert(rig.distance < 0.62 * before and m.dolly > 0.99)
			if t == m.TRANSIT:
				assert(is_equal_approx(wave, 1.0))
		effect.step_abacus(m.CYCLE + 0.1 - m.age)
		effect.update_view(0.0)
		assert(m.dolly == 0.0 and m.front == 0.0 and m.jolt == 0.0)
		assert(is_equal_approx(rig.distance, before) and effect.lens.framing.is_equal_approx(Transform2D.IDENTITY))
	effect.free()
	pass


func interruption_holds_the_cue_and_clears_the_lens_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var m := effect.motion
	var cuts := [
		0.12, 0.72, 1.13, m.MATE - 0.09, m.MATE, m.INSERT, m.SWING, m.SEAL,
		m.TRIP, m.WIND_UP - 0.018, m.WIND_UP, m.WIND_UP + 0.028, m.WIND_UP + 0.125,
		m.DRAW_IN, m.SETTLED, m.IGNITION - 0.16, m.IGNITION - 0.033, m.IGNITION,
		m.IGNITION + 0.012, m.WAVE_START, m.CREST, m.TRANSIT, m.TRANSIT + 0.23, 6.4
	]
	for when: float in cuts:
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
					assert(effect.motion.dolly == 0.0 and effect.motion.front == 0.0 and effect.motion.burst == 0.0)
					assert(effect.conjunction.shock == Vector4.ZERO)
			assert(effect.lens.framing.is_equal_approx(Transform2D.IDENTITY))
			assert(effect.motion.shot_weight == 0.0 and not effect.conjunction.visible)
			assert(effect.lens.pane.weight == 0.0 and not effect.conjunction.threads.visible)
	effect.set_visual_visible(false, false)
	assert(effect.lens.film.size == Vector2i(2, 2) and effect.lens.last_time == -1.0)
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	effect.update_view(0.0)
	assert(effect.lens.film.size.x >= effect.size.x and effect.motion.shot_weight == 1.0)
	assert(effect.lens.glass.get_shader_parameter("shutter") == 0.0)
	effect.free()
	pass


func the_clasps_meet_as_the_eclipse_centres_on_the_screen_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var rig := effect.instrument
	var strike := effect.conjunction
	effect.set_value(99)
	effect.step_abacus(5.4)
	for side: int in [0, 1]:
		effect.motion.summon()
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
			var projected := effect.lens.framing * rig.project(effect.motion.center)
			assert(projected.distance_to(bounds * 0.5) < 0.001)
		advance_to_pose(effect, 0.62)
		effect.update_view(0.0)
		assert(effect.register.visible and effect.register.count == "99")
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
		assert(motion.impact().is_equal_approx(fine.impact()))
		assert(is_equal_approx(motion.release, fine.release))
		assert(is_equal_approx(motion.dolly, fine.dolly))
		assert(is_equal_approx(motion.front, fine.front))
		assert(is_equal_approx(motion.jolt, fine.jolt))
		assert(is_equal_approx(motion.rotation, fine.rotation))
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
	assert(effect.motion.fold == 0.0)
	effect.set_value(99)
	effect.set_value(100)
	assert(not effect.motion.opening and effect.motion.age == 0.0)
	var previous := effect.motion.READY
	for i in range(ceili((effect.motion.RELEASE + 0.5) * 60.0)):
		if i % 8 == 0:
			effect.motion.summon()
		effect.step_abacus(1.0 / 60.0)
		assert(effect.motion.contact > previous)
		assert(effect.motion.fold >= 0.0 and effect.motion.fold <= 1.0)
		if i == ceili(effect.motion.WIND_UP * 60.0):
			assert(effect.motion.fold == 1.0)
		previous = effect.motion.contact
	assert(previous >= effect.motion.FLAT)
	assert(effect.motion.fold == 0.0)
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
	for i in range(73):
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
		if i == ceili(effect.motion.TRANSIT * 60.0) + 32:
			assert(effect.register.count == "99,999,999")
			effect.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
		if i == ceili(effect.motion.TRANSIT * 60.0) + 38:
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
	assert(effect.lens.film.size == Vector2i(2, 2) and effect.instrument.stage.size == Vector2i(2, 2))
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


func a_cold_draw_restores_the_instrument_camera_and_geometry_layers_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var cached := Abacus.ShaderWarmup.completed
	var camera := effect.instrument.camera
	var mask := camera.cull_mask
	var primer := Abacus.ShaderWarmup.new([camera])
	primer.start -= 2 * Abacus.ShaderWarmup.PROBE_MSEC
	assert(not primer.advance(false))
	assert(primer.stagger and camera.cull_mask == primer.PREVIEW_LAYER)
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
	assert(camera.cull_mask == mask)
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
	assert(effect.lens.film.size == Vector2i(2, 2) and effect.instrument.stage.size == Vector2i(2, 2))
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
	var sculpture := Abacus.Instrument.Pond.sculpture
	initial.free()
	var replacement := mount_abacus()
	var deadline := Time.get_ticks_msec() + 5000
	while frame.get_surface_count() == 0 or sculpture.get_surface_count() == 0:
		assert(Time.get_ticks_msec() < deadline, "the background carving never published its geometry")
		await tree.process_frame
	assert(Abacus.Instrument.brass_frame == frame and Abacus.Instrument.Pond.sculpture == sculpture)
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
		assert(effect.lens.film.size.x >= bounds.x)
		assert(effect.lens.stage.find_children("*", "Camera3D", true, false) == [effect.instrument.camera])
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
	assert(effect.lens.film.size == Vector2i(2, 2))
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


func reasoning_preview_and_tool_seal_reset_with_the_session_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var args: Dictionary[String, Variant] = {}
	effect.step_abacus(1.8)
	effect.set_value(9)
	for i in range(2):
		effect.on_message_update(1, "reason about how to carry", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_abacus(0.12)
	effect.update_view(0.0)
	assert(effect.energy == 0.0 and effect.thinking > 0.1)
	assert(effect.value == 9 and effect.preview_value == 10)
	# One upper and four lower beads return home, one advances in the tens column.
	assert(effect.instrument.ghosts.visible_instance_count == 6)
	effect.on_tool_execution_start(1, "t", "read", args)
	for i in range(35):
		effect.step_abacus(1.0 / 60.0)
	effect.update_view(0.0)
	var strike: Vector2 = effect.seal.get_shader_parameter("strike")
	var target := effect.instrument.on_frame(Vector3(3.0, Abacus.Carving.BEAM, 0.35))
	assert((effect.size * 0.5 + strike * effect.unit).distance_to(target) < 0.001)
	assert(effect.seal.get_shader_parameter("held") > 0.99)
	effect.on_tool_execution_end(1, "t", "read", AgentToolResult.ok("done"))
	effect.update_view(0.0)
	assert(effect.instrument.ghosts.visible_instance_count == 0 and effect.value == 10)
	effect.on_agent_start(2)
	assert(effect.energy == 0.0 and effect.thinking == 0.0 and effect.held == 0.0)
	effect.on_message_update(2, "a fresh stream of content", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_abacus(0.1)
	assert(effect.energy > 0.1 and effect.thinking == 0.0)
	effect.free()
	pass
