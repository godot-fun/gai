## A pass leaves a quiet interval, preserves the bubble RNG and cancels
## delayed arrivals on shutdown, even when the next session starts early.
func breeze_arrival_pause_and_restart_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 1
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	var wind := effect.breeze
	var state := effect.rng.state
	assert(wind.parachute.airborne() != wind.petal.airborne())
	var last := 0.0
	for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
		last = maxf(last, piece.lifetime - piece.age)
	assert(wind.next_pass >= last + 2.0 and wind.next_pass < last + 5.0)
	for i in ceili((last + 0.1) * 60.0):
		wind.advance(SoapBubbles.MAX_STEP, effect.current_aspect(), 0.5)
	for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
		assert(not piece.airborne())
	var first_pass := wind.next_pass
	for i in ceili((first_pass - wind.clock) * 60.0) + 1:
		wind.advance(SoapBubbles.MAX_STEP, effect.current_aspect(), 0.5)
	assert(wind.next_pass > first_pass)
	assert(wind.parachute.airborne() or wind.petal.airborne())
	assert(effect.rng.state == state and effect.bubbles.size() == SoapBubbles.START_BUBBLES)
	wind.start(27, 1.0)
	assert(not wind.companion.airborne() and wind.companion.lifetime == 0.0)
	var pending := wind.petal if wind.parachute.airborne() else wind.parachute
	await effect.on_agent_end(1, "Stop.")
	for i in 180:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		assert(not pending.airborne())
	assert(wind.fade == 0.0)
	effect.on_agent_start(2)
	assert(wind.fade == 1.0 and wind.clock == 0.0)
	effect.free()
	pass


func breeze_movement_and_resize_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1280, 720)
	effect.rng.seed = 1
	effect.on_agent_start(1)
	var wind := effect.breeze
	effect.bubbles.clear()
	effect.refill_wait = 8.0
	var fast := SoapBubbles.Breeze.new()
	fast.start(wind.rng.seed, effect.current_aspect())
	for i in 240:
		effect.step_bubbles(1.0 / 60.0)
		fast.advance(1.0 / 120.0, effect.current_aspect(), effect.turbulence)
		fast.advance(1.0 / 120.0, effect.current_aspect(), effect.turbulence)
	for index in wind.pieces.size():
		var piece := wind.pieces[index]
		var other := fast.pieces[index]
		assert(absf(piece.roll - other.roll) < 0.02)
		assert(absf(piece.rotation - other.rotation) < 0.02)
		assert(piece.center.distance_to(other.center) < 0.003)
	var before := wind.petal.center
	assert(wind.parachute.airborne() and wind.petal.airborne())
	effect.size.x *= 0.5
	effect.on_resized()
	assert(wind.petal.center.is_equal_approx(before * Vector2(0.5, 1.0)))
	effect.free()
	pass


func breeze_pointer_is_local_and_passive_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1200, 800)
	effect.on_agent_start(1)
	effect.bubbles.clear()
	effect.refill_wait = 5.0
	var tuft := effect.breeze.parachute
	var petal := effect.breeze.petal
	tuft.center = Vector2(0.5, 0.5)
	petal.center = Vector2(1.0, 0.5)
	tuft.age = 1.0
	petal.age = 1.0
	effect.observe_pointer(Vector2(401, 400), 0.02)
	effect.observe_pointer(Vector2(400, 400), 0.02)
	effect.observe_pointer(Vector2.INF, 0.02)
	effect.observe_pointer(Vector2(320, 400), 0.02)
	assert(tuft.push == Vector2.ZERO)
	effect.observe_pointer(Vector2(480, 400), 0.02)
	assert(tuft.push.x > 0.05 and absf(tuft.push.y) < 0.0001)
	assert(petal.push == Vector2.ZERO and effect.bubbles.is_empty())
	for i in 90:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(tuft.push.length() < 0.001)
	effect.free()
	pass


func breeze_only_samples_nearby_wakes_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	effect.bubbles.clear()
	var bubble := effect.add_bubble(Vector2(0.65, 0.25), 0.1, 0.1)
	bubble.depth = SoapBubbles.Depth.NEAR
	bubble.trail_head = Vector2(0.0, -0.12)
	bubble.trail_tail = bubble.trail_head
	var tuft := effect.breeze.parachute
	tuft.age = 1.0
	tuft.center = bubble.position + Vector2(0, 0.26)
	effect.advance_breeze(SoapBubbles.MAX_STEP, 1.5)
	assert(tuft.draft.y < -0.01 and tuft.draft.length() < SoapBubbles.MAX_DRAFT + 0.00001)
	assert(bubble.air_target == Vector3.ZERO and bubble.wake == Vector2.ZERO)
	bubble.depth = SoapBubbles.Depth.FAR
	effect.advance_breeze(SoapBubbles.MAX_STEP, 1.5)
	assert(tuft.draft == Vector2.ZERO)
	effect.free()
	pass


## One unstrained foreground film with a grazing petal. Fix the pose so
## that rolling edge-on removes the contact without moving either centre.
func passing_petal() -> SoapBubbles:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1600, 1000)
	effect.rng.seed = 58
	effect.on_agent_start(1)
	effect.refill_wait = 10.0
	effect.bubbles.clear()
	var bubble := effect.add_bubble(Vector2(0.75, 0.5), 0.1, 0.1)
	bubble.depth = SoapBubbles.Depth.NEAR
	bubble.noise_seed = 0.0
	for piece: SoapBubbles.Breeze.Drifter in effect.breeze.pieces:
		piece.age = piece.lifetime
	var petal := effect.breeze.petal
	petal.age = 2.0
	petal.center = bubble.position + Vector2(-0.121, -0.012)
	petal.velocity = Vector2(0.087, 0.16)
	petal.radius = 0.026
	petal.tint = 0.5
	petal.rotation = 0.0
	petal.roll = 0.0
	petal.pitch = 0.0
	return effect


func seed_diverts_on_either_flank_and_settles_test() -> void:
	for side in [-1.0, 1.0]:
		var effect := passing_petal()
		effect.breeze.petal.age = effect.breeze.petal.lifetime
		var bubble := effect.bubbles[0]
		var seed := effect.breeze.parachute
		seed.release(effect.breeze.rng, bubble.position + Vector2(-0.10, 0.095 * side), 0.0, 0.16)
		seed.age = 2.0
		seed.velocity = Vector2(0.16, 0.0)
		for i in 8:
			effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
			assert(seed.deflection.y * side > 0.0 and seed.deflection.length() <= 0.15501)
		assert(absf(seed.tilt.angle) > 0.005 and seed.push == Vector2.ZERO)
		assert(seed.canopy_bend.length() > 0.05 and not seed.swing.at_rest())
		assert(bubble.velocity == Vector2.ZERO and not bubble.waves_active)
		effect.bubbles.clear()
		var outward := seed.deflection
		effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
		assert(seed.deflection.dot(outward) > 0.0 and seed.deflection.length() < outward.length())
		for i in 120:
			effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
		assert(seed.deflection == Vector2.ZERO and seed.tilt.at_rest())
		assert(seed.canopy_bend == Vector2.ZERO and seed.carried_flow == Vector2.ZERO and seed.swing.at_rest())
		effect.free()
	pass


func breeze_respects_depth_and_film_lifecycle_test() -> void:
	for mode in ["straight", "receding", "middle", "far", "tool", "entering", "merging", "scheduled", "popped"]:
		var effect := passing_petal()
		var bubble := effect.bubbles[0]
		var seed := effect.breeze.parachute
		var petal := effect.breeze.petal
		seed.release(effect.breeze.rng, bubble.position + Vector2(-0.10, 0.095), 0.0, 0.16)
		seed.age = 2.0
		seed.velocity = Vector2(0.16, 0.0)
		match mode:
			"straight":
				seed.center.y = bubble.position.y
				petal.velocity = Vector2(0.16, 0.0)
			"receding":
				seed.velocity *= -1.0
				petal.velocity *= -1.0
			"middle": bubble.depth = SoapBubbles.Depth.MIDDLE
			"far": bubble.depth = SoapBubbles.Depth.FAR
			"tool": bubble.key = "busy"
			"entering": bubble.entering = true
			"merging": bubble.fusion = SoapBubbles.Fusion.new()
			"scheduled": bubble.pop_delay = 0.08
			"popped": effect.start_pop(bubble)
		effect.brush_petal(petal, SoapBubbles.MAX_STEP)
		# Isolate the film's air cushion from the nearby petal's own wake.
		petal.age = petal.lifetime
		effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
		assert(seed.deflection == Vector2.ZERO and petal.film_id == 0)
		assert(seed.pulses.is_empty() == (mode != "popped"))
		assert(not bubble.waves_active and not is_finite(petal.brushed_at))
		effect.free()
	pass


func puff_scene() -> SoapBubbles:
	var effect := passing_petal()
	var wind := effect.breeze
	var center := effect.bubbles[0].position
	wind.wind = 0.0
	for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
		piece.release(wind.rng, center + Vector2(0.12, 0.0), 0.0, 0.0)
		piece.age = 2.0
		piece.velocity = Vector2.ZERO
		piece.rotation = 0.0
		piece.roll = 0.0
		piece.pitch = 0.0
		piece.radius = 0.032 if piece.is_seed else 0.026
	wind.companion.center.x += 0.32
	return effect


func tear_pulse_follows_the_front_and_fades_test() -> void:
	var effect := puff_scene()
	var wind := effect.breeze
	var seed := wind.parachute
	var bubble := effect.bubbles[0]
	wind.petal.center.x = bubble.position.x - 0.12
	var state := effect.rng.state
	effect.start_pop(bubble, 0.0)
	effect.start_pop(bubble, 0.0)
	assert(effect.rng.state == state and wind.companion.pulses.is_empty())
	assert(seed.pulses.size() == 1 and wind.petal.pulses.size() == 1)
	var near := seed.pulses[0]
	var far := wind.petal.pulses[0]
	assert(near.x > 0.9 and far.x < -0.9 and near.z < 0.0 and far.z < near.z - 0.05)
	effect.step_bubbles(-near.z * 0.5)
	assert(seed.pulse_velocity == Vector2.ZERO and seed.tilt.at_rest())
	assert(seed.canopy_bend == Vector2.ZERO and seed.swing.at_rest())
	effect.step_bubbles(0.05)
	assert(seed.pulse_velocity.x > 0.03 and seed.tilt.angle > 0.0 and seed.push == Vector2.ZERO)
	assert(seed.canopy_bend.x > 0.0 and seed.swing.angle > 0.0)
	assert(wind.petal.pulse_velocity == Vector2.ZERO)
	effect.step_bubbles(0.15)
	assert(wind.petal.pulse_velocity.x < 0.0 and wind.petal.roll_kick != 0.0)
	for i in 135:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
		assert(piece.pulses.is_empty() and piece.pulse_velocity == Vector2.ZERO)
	effect.free()
	pass


func natural_tear_reaches_seed_after_film_removal_test() -> void:
	var effect := puff_scene()
	var wind := effect.breeze
	var seed := wind.parachute
	wind.petal.age = wind.petal.lifetime
	effect.bubbles[0].age = effect.bubbles[0].lifetime
	effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(effect.bubbles[0].pop > 0.0 and effect.last_pointer == Vector2.INF)
	assert(seed.pulses.size() == 1 and seed.pulses[0].z < 0.0)
	# The population cap can evict the film before the air reaches the canopy.
	effect.bubbles.clear()
	for i in 14:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(seed.pulses.is_empty() and seed.pulse_velocity.x > 0.01 and seed.push == Vector2.ZERO)
	effect.free()
	pass


func local_pulse_range_mass_and_time_step_test() -> void:
	var reference := 0.0
	for hz in [30, 60, 120, 165, 300]:
		var effect := puff_scene()
		var wind := effect.breeze
		var seed := wind.parachute
		var origin := seed.center
		wind.companion.center = origin + Vector2(0.07, 0.0)
		effect.start_pop(effect.bubbles[0], 0.0)
		assert(wind.companion.pulses[0].x < 0.7 * wind.petal.pulses[0].x)
		assert(wind.companion.pulses[0].z < wind.petal.pulses[0].z)
		for i in hz:
			for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
				piece.advance_pulses(1.0 / float(hz))
		var displacement := seed.center.x - origin.x
		assert(displacement > 0.016 and displacement < 0.018)
		assert(wind.petal.center.x > origin.x and wind.petal.center.x - origin.x < displacement * 0.65)
		if reference == 0.0:
			reference = displacement
		assert(absf(displacement - reference) < 0.0001)
		effect.free()
	pass


func pulse_rejects_nonlocal_or_hidden_ruptures_test() -> void:
	for mode in ["tool", "middle", "entering", "error", "end", "inside", "leaving", "delayed", "fading"]:
		var effect := puff_scene()
		var bubble := effect.bubbles[0]
		var seed := effect.breeze.parachute
		match mode:
			"tool": bubble.key = "working"
			"middle": bubble.depth = SoapBubbles.Depth.MIDDLE
			"entering": bubble.entering = true
			"error": bubble.error = 1.0
			"end": await effect.on_agent_end(1, "Stop.")
			"inside": seed.center = bubble.position
			"leaving":
				seed.center.x += 0.09
				seed.velocity.x = 0.40
			"delayed": seed.age = -0.1
			"fading": seed.age = seed.lifetime - 0.05
		effect.start_pop(bubble, PI)
		assert(seed.pulses.is_empty() and seed.pulse_velocity == Vector2.ZERO)
		effect.free()
	pass


func simultaneous_pulses_are_bounded_and_cancel_on_restart_test() -> void:
	var effect := puff_scene()
	var seed := effect.breeze.parachute
	var center := effect.bubbles[0].position
	for i in SoapBubbles.MAX_BUBBLES - 1:
		effect.add_bubble(center, 0.1, 0.1).depth = SoapBubbles.Depth.NEAR
	for bubble: SoapBubbles.Bubble in effect.bubbles:
		effect.start_pop(bubble, 0.0)
	assert(seed.pulses.size() == SoapBubbles.Breeze.MAX_PULSES)
	for i in 12:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		assert(seed.pulse_velocity.length() <= 0.107 and absf(seed.tilt.angle) <= 0.46)
	assert(seed.pulses.is_empty() and seed.pulse_velocity.x > 0.0)
	effect.on_agent_start(2)
	assert(seed.pulses.is_empty() and seed.pulse_velocity == Vector2.ZERO and seed.tilt.at_rest())
	assert(seed.canopy_bend == Vector2.ZERO and seed.carried_flow == Vector2.ZERO and seed.swing.at_rest())
	effect.free()
	pass


func opposed_pulses_and_stale_arrivals_test() -> void:
	for mode in ["opposed", "resize", "stop", "release"]:
		var effect := puff_scene()
		var wind := effect.breeze
		var seed := wind.parachute
		effect.start_pop(effect.bubbles[0], 0.0)
		assert(seed.pulses.size() == 1)
		match mode:
			"opposed":
				var other := effect.add_bubble(seed.center + Vector2(0.12, 0.0), 0.1, 0.1)
				other.depth = SoapBubbles.Depth.NEAR
				other.noise_seed = 0.0
				effect.start_pop(other, PI)
				assert(seed.pulses.size() == 2)
			"resize":
				effect.size.x *= 0.8
				effect.on_resized()
			"stop": await effect.on_agent_end(1, "Stop.")
			"release": seed.release(wind.rng, seed.center, 0.0, 0.0)
		var center := seed.center
		for i in 18:
			seed.advance_pulses(SoapBubbles.MAX_STEP)
			assert(seed.pulse_velocity.length() < 0.0001 and absf(seed.tilt.speed) < 0.001)
		assert(seed.pulses.is_empty() and seed.center.is_equal_approx(center))
		effect.free()
	pass


## A slow puncture releases a sliding petal without injecting a pointer
## gust. Nearby drifters must not change the hit or the launched drops.
func gentle_pointer_pop_releases_petal_and_stirs_seed_test() -> void:
	var effect := passing_petal()
	var control := passing_petal()
	var petal := effect.breeze.petal
	var seed := effect.breeze.parachute
	var bubble := effect.bubbles[0]
	var reference := control.bubbles[0]
	effect.brush_petal(petal, SoapBubbles.MAX_STEP)
	assert(petal.film_id == bubble.get_instance_id())
	seed.release(effect.breeze.rng, petal.center + Vector2(-0.03, 0.04), 0.0, 0.0)
	seed.age = 2.0
	control.breeze.petal.age = control.breeze.petal.lifetime
	for scene: SoapBubbles in [effect, control]:
		scene.observe_pointer(Vector2(649, 500), SoapBubbles.MAX_STEP)
		scene.observe_pointer(Vector2(651, 500), SoapBubbles.MAX_STEP)
	assert(bubble.pop == 0.0 and reference.pop == 0.0 and effect.last_pointer == control.last_pointer)
	assert(bubble.rupture.sites == reference.rupture.sites and bubble.rupture.flights == reference.rupture.flights)
	assert(petal.pulses.size() == 1 and seed.pulses.size() == 1)
	for i in 5:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		control.step_bubbles(SoapBubbles.MAX_STEP)
		assert(petal.film_id == 0 and petal.push == Vector2.ZERO and seed.push == Vector2.ZERO)
		assert(bubble.position == reference.position and bubble.velocity == reference.velocity)
	assert(petal.pulse_velocity.x < -0.01 and seed.pulse_velocity.x < -0.01)
	assert(effect.rng.state == control.rng.state)
	control.free()
	effect.free()
	pass


func petal_turn_and_projected_area_test() -> void:
	var effect := puff_scene()
	var wind := effect.breeze
	var petal := wind.petal
	var seed := wind.parachute
	var canopy := seed.visible_radius(effect.size)
	seed.center.x += 0.05
	seed.velocity = Vector2(0.0, -0.10)
	# Moving the seed alone must not manufacture a gust.
	assert(wind.petal_air(petal, effect.size, canopy) == Vector2.ZERO)
	seed.velocity = Vector2.ZERO
	petal.roll_rate = 2.0
	var turning := wind.petal_air(petal, effect.size, canopy)
	assert(turning.x > 0.005 and absf(turning.y) < 0.0001)
	petal.velocity = Vector2(0.13, 0.0)
	var face := wind.petal_air(petal, effect.size, canopy)
	petal.roll = PI * 0.5
	var edge := wind.petal_air(petal, effect.size, canopy)
	assert(face.x > turning.x and edge.x > 0.0 and edge.x < 0.20 * face.x)
	petal.roll = PI
	assert(wind.petal_air(petal, effect.size, canopy).is_equal_approx(face))
	seed.center.x += 0.25
	assert(wind.petal_air(petal, effect.size, canopy) == Vector2.ZERO)
	seed.center.x -= 0.25
	petal.age = -0.2
	assert(wind.petal_air(petal, effect.size, canopy) == Vector2.ZERO)
	effect.free()
	pass


func petal_air_is_one_way_bounded_and_temporary_test() -> void:
	var effect := puff_scene()
	var control := puff_scene()
	var wind := effect.breeze
	var seed := wind.parachute
	control.breeze.parachute.age = control.breeze.parachute.lifetime
	seed.center += Vector2(0.035, 0.035)
	for scene: SoapBubbles in [effect, control]:
		scene.bubbles.clear()
		for leaf: SoapBubbles.Breeze.Drifter in [scene.breeze.petal, scene.breeze.companion]:
			leaf.center = Vector2(0.87, 0.5)
			leaf.velocity = Vector2(0.10, 0.13)
			leaf.phase = 0.0
			leaf.spin = 1.0
	for i in 12:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		control.step_bubbles(SoapBubbles.MAX_STEP)
		assert(seed.deflection.length() <= 0.025 and seed.push == Vector2.ZERO)
		assert(wind.petal.center == control.breeze.petal.center and wind.petal.roll == control.breeze.petal.roll)
		assert(wind.companion.center == control.breeze.companion.center and wind.rng.state == control.breeze.rng.state)
	assert(seed.deflection.y > 0.008 and seed.tilt.angle > 0.01)
	assert(seed.canopy_bend.length() > 0.05 and not seed.swing.at_rest())
	wind.petal.age = wind.petal.lifetime
	wind.companion.age = wind.companion.lifetime
	for i in 120:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(seed.tilt.angle == 0.0 and seed.deflection == Vector2.ZERO and seed.pulse_velocity == Vector2.ZERO)
	control.free()
	effect.free()
	pass


## Probe behind the old forward puff. Air follows a moving face, with
## opposite lateral components on either side and a soft outer edge.
func petal_trail_follows_the_back_of_the_sheet_test() -> void:
	var effect := puff_scene()
	var wind := effect.breeze
	var seed := wind.parachute
	var petal := wind.petal
	var extent := seed.visible_radius(effect.size)
	petal.velocity = Vector2(0.0, 0.15)
	seed.center = petal.center + Vector2(0.022, -0.093)
	var right := wind.petal_air(petal, effect.size, extent)
	seed.center.x -= 0.044
	var left := wind.petal_air(petal, effect.size, extent)
	assert(right.x < 0.0 and right.y > 0.02 and left.is_equal_approx(Vector2(-right.x, right.y)))
	seed.center.x = petal.center.x
	var face := wind.petal_air(petal, effect.size, extent)
	assert(face.y > right.y and face.y <= 0.05201 and face.x == 0.0)
	petal.roll = PI * 0.5
	var edge := wind.petal_air(petal, effect.size, extent)
	assert(edge.y > 0.0 and edge.y < face.y * 0.2)
	petal.roll = 0.0
	seed.center = petal.center + Vector2(0.0, -0.13)
	assert(wind.petal_air(petal, effect.size, extent).y > 0.0)
	seed.center.y = petal.center.y - 0.158
	assert(wind.petal_air(petal, effect.size, extent).length() < 0.0001)
	seed.center = petal.center + Vector2(0.084, -0.093)
	assert(wind.petal_air(petal, effect.size, extent) == Vector2.ZERO)
	effect.free()
	pass


func petal_trail_requires_a_free_moving_face_test() -> void:
	var effect := puff_scene()
	var wind := effect.breeze
	var seed := wind.parachute
	seed.center -= Vector2(0.13, 0.0)
	var extent := seed.visible_radius(effect.size)
	for leaf: SoapBubbles.Breeze.Drifter in [wind.petal, wind.companion]:
		leaf.center = seed.center + Vector2(0.13, 0.0)
		leaf.velocity = Vector2(0.16, 0.0)
		assert(wind.petal_air(leaf, effect.size, extent).x > 0.0)
		leaf.film_id = effect.bubbles[0].get_instance_id()
		assert(wind.petal_air(leaf, effect.size, extent) == Vector2.ZERO)
		leaf.film_id = 0
		for speed: float in [-0.16, 0.0, 0.035]:
			leaf.velocity.x = speed
			assert(wind.petal_air(leaf, effect.size, extent).is_zero_approx())
		leaf.velocity.x = 0.16
		leaf.age = -0.2
		assert(wind.petal_air(leaf, effect.size, extent) == Vector2.ZERO)
		leaf.age = leaf.lifetime
		assert(wind.petal_air(leaf, effect.size, extent) == Vector2.ZERO)
	effect.free()
	pass


## The back of the petal passes through the seed's flight path. Without
## any additional input the two separate, leaving no lasting steering.
func passing_trail_carries_then_releases_the_seed_test() -> void:
	var effect := puff_scene()
	effect.bubbles.clear()
	var wind := effect.breeze
	var seed := wind.parachute
	var petal := wind.petal
	wind.companion.age = wind.companion.lifetime
	seed.center = Vector2(0.8, 0.3)
	petal.center = seed.center + Vector2(0.0, 0.09)
	petal.velocity = Vector2(0.0, 0.14)
	petal.spin = 1.0
	petal.phase = -3.36
	for i in 12:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(seed.deflection.y > 0.008 and seed.deflection.length() <= 0.025)
	assert(seed.canopy_bend.y > 0.06 and seed.push == Vector2.ZERO)
	for i in 138:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(petal.airborne() and petal.center.y - seed.center.y > 0.18)
	assert(seed.deflection == Vector2.ZERO and seed.canopy_bend == Vector2.ZERO)
	assert(seed.tilt.at_rest() and seed.swing.at_rest())
	effect.free()
	pass


func grazing_seed() -> SoapBubbles:
	var effect := puff_scene()
	var bubble := effect.bubbles[0]
	bubble.strain = Vector2(0.012, -0.018)
	var seed := effect.breeze.parachute
	seed.center = bubble.position + Vector2(-0.117, 0.056)
	seed.velocity = Vector2(0.065, 0.128)
	seed.radius = 0.040
	return effect


## A tilted canopy and a sheared film must agree at the same point. The
## support is visual only, and changing direction does not flip it in one tick.
func canopy_uses_current_ellipse_without_towing_the_seed_test() -> void:
	var effect := grazing_seed()
	var bubble := effect.bubbles[0]
	var seed := effect.breeze.parachute
	var contact := seed.canopy
	var center := seed.center
	seed.rotation = -0.23
	seed.tilt.angle = 0.09
	for i in 12:
		effect.support_canopy(SoapBubbles.MAX_STEP)
	assert(contact.film_id == bubble.get_instance_id() and contact.support.w > 0.5)
	var axes := contact.ellipse
	var origin := Vector2(contact.support.x, contact.support.y)
	var tip := Vector2(0.81, -0.73)
	var mapped := origin + Vector2(axes.x, axes.y) * tip.x + Vector2(axes.z, axes.w) * tip.y
	var offset := tip.rotated(seed.rotation + seed.tilt.angle) * seed.visible_radius(effect.size)
	assert(mapped.is_equal_approx(bubble.to_film_space(effect.bubble_time) * (center + offset - bubble.position)))
	assert(seed.center == center and seed.deflection == Vector2.ZERO and not bubble.waves_active)
	assert(contact.support.z > 0.5)
	seed.velocity *= -1.0
	effect.support_canopy(SoapBubbles.MAX_STEP)
	assert(contact.support.z > 0.0)
	for i in 8:
		effect.support_canopy(SoapBubbles.MAX_STEP)
	assert(contact.support.z < -0.5)
	effect.free()
	pass


func canopy_rejects_crossings_and_busy_films_test() -> void:
	for mode in ["central", "direct", "stationary", "far", "tool", "error", "seam",
			"entering", "merging", "popping", "finished"]:
		var effect := grazing_seed()
		var bubble := effect.bubbles[0]
		var seed := effect.breeze.parachute
		match mode:
			"central": seed.center = bubble.position
			"direct": seed.velocity = bubble.position - seed.center
			"stationary": seed.velocity = Vector2.ZERO
			"far": bubble.depth = SoapBubbles.Depth.FAR
			"tool": bubble.key = "busy"
			"error": bubble.error = 0.3
			"seam": bubble.interfaces[1] = SoapBubbles.ContactFilm.new()
			"entering": bubble.entering = true
			"merging": bubble.fusion = SoapBubbles.Fusion.new()
			"popping": bubble.pop_delay = 0.05
			"finished": effect.spawning = false
		effect.support_canopy(SoapBubbles.MAX_STEP)
		assert(seed.canopy.film_id == 0 and seed.canopy.support == Vector4.ZERO)
		effect.free()
	pass


func canopy_releases_before_switching_films_test() -> void:
	for hz: int in [30, 60, 120, 300]:
		var effect := grazing_seed()
		var seed := effect.breeze.parachute
		var film := effect.bubbles[0]
		var contact := seed.canopy
		var dt := 1.0 / hz
		for i in roundi(0.2 * hz):
			effect.support_canopy(dt)
		var before := contact.support
		var axes := contact.ellipse
		assert(before.w > 0.5)
		var next := effect.add_bubble(film.position, film.radius, film.radius)
		next.depth = SoapBubbles.Depth.NEAR
		effect.start_pop(film)
		for i in roundi(0.1 * hz):
			effect.support_canopy(dt)
			assert(contact.film_id == film.get_instance_id() and contact.ellipse == axes)
		assert(absf(contact.support.w / before.w - exp(-2.6)) < 0.00001)
		for i in roundi(0.3 * hz):
			effect.support_canopy(dt)
		assert(contact.film_id == next.get_instance_id() and contact.support.w > 0.5)
		effect.bubbles.clear()
		for i in roundi(0.4 * hz):
			effect.support_canopy(dt)
		assert(contact.film_id == 0 and contact.support == Vector4.ZERO and contact.ellipse == Vector4.ZERO)
		effect.free()
	pass


func canopy_drops_stale_geometry_between_passes_test() -> void:
	for mode in ["expired", "released", "resized", "restart"]:
		var effect := grazing_seed()
		var seed := effect.breeze.parachute
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		assert(seed.canopy.support.w > 0.0)
		match mode:
			"expired":
				seed.age = seed.lifetime - 0.001
				effect.step_bubbles(SoapBubbles.MAX_STEP)
			"released": seed.release(effect.breeze.rng, Vector2.ZERO, 0.5, 0.1)
			"resized":
				effect.size *= 2.0
				effect.on_resized()
			"restart": effect.on_agent_start(2)
		assert(seed.canopy.film_id == 0 and seed.canopy.support == Vector4.ZERO)
		effect.free()
	pass


## Mirror the change of wind in the seed's own axes, including after
## a turn. Tips lead the suspended weight, which swings through rest.
func canopy_flex_and_seed_lag_test() -> void:
	for side in [-1.0, 1.0]:
		var seed := SoapBubbles.Breeze.Drifter.new(true)
		seed.rotation = 0.71
		seed.tilt.angle = -0.17
		seed.deflection = Vector2.from_angle(seed.rotation + seed.tilt.angle) * (0.11 * side)
		seed.flex_canopy(SoapBubbles.MAX_STEP)
		assert(seed.canopy_bend.x * side > 0.3 and absf(seed.canopy_bend.y) < 0.00001)
		assert(seed.swing.angle * side > 0.0 and absf(seed.swing.angle) < 0.01)
		for i in 9:
			seed.flex_canopy(SoapBubbles.MAX_STEP)
		assert(seed.canopy_bend.x * side > 0.9 and seed.swing.angle * side > 0.10)
		seed.deflection = Vector2.ZERO
		seed.flex_canopy(SoapBubbles.MAX_STEP)
		assert(seed.swing.angle * side > 0.0 and seed.canopy_bend.x * side > 0.7)
		var returned := false
		for i in 135:
			seed.flex_canopy(SoapBubbles.MAX_STEP)
			returned = returned or seed.swing.angle * side < -0.01
			assert(absf(seed.swing.angle) <= 0.20 and seed.canopy_bend.length() <= 1.00001)
		assert(returned and seed.swing.at_rest())
		assert(seed.carried_flow == Vector2.ZERO and seed.canopy_bend == Vector2.ZERO)
		assert(seed.center == Vector2.ZERO and seed.rotation == 0.71 and seed.tilt.angle == -0.17)
	pass


func vertical_flow_bends_without_side_swing_test() -> void:
	var seed := SoapBubbles.Breeze.Drifter.new(true)
	seed.push = Vector2.RIGHT * 0.13
	seed.flex_canopy(SoapBubbles.MAX_STEP)
	assert(seed.canopy_bend == Vector2.ZERO and seed.swing.at_rest())
	seed.pulse_velocity = Vector2.DOWN * 0.10
	for i in 10:
		seed.flex_canopy(SoapBubbles.MAX_STEP)
	assert(seed.canopy_bend.y > 0.85 and seed.canopy_bend.x == 0.0 and seed.swing.at_rest())
	seed.pulse_velocity = Vector2.UP * 0.10
	for i in 10:
		seed.flex_canopy(SoapBubbles.MAX_STEP)
	assert(seed.canopy_bend.y < -0.8 and seed.swing.at_rest() and seed.push.x > 0.12)
	pass


## The same upward wake applies opposite torque on either side and
## none on its centreline. The sampled flow is not fed back to the film.
func wake_shear_banks_both_petals_test() -> void:
	var effect := puff_scene()
	var bubble := effect.bubbles[0]
	bubble.trail_head = Vector2(0.0, -0.08)
	bubble.trail_tail = bubble.trail_head
	var right := effect.breeze.petal
	var left := effect.breeze.companion
	left.center = bubble.position + Vector2(-0.054, 0.21)
	right.center = bubble.position + Vector2(0.054, 0.21)
	var seed := effect.breeze.parachute
	seed.center = right.center
	var base := right.spin
	left.spin = base
	left.phase = right.phase
	var state := effect.rng.state
	effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
	assert(left.wake_shear < -0.01 and is_equal_approx(left.wake_shear, -right.wake_shear))
	assert(left.swing.angle < 0.0 and is_equal_approx(left.swing.angle, -right.swing.angle))
	assert(left.roll < right.roll and left.rotation < right.rotation and left.roll_rate < right.roll_rate)
	assert(seed.wake_shear == 0.0 and bubble.air_target == Vector3.ZERO and effect.rng.state == state)
	assert(left.push == Vector2.ZERO and right.push == Vector2.ZERO and not bubble.waves_active)
	effect.free()
	pass


func wake_shear_ignores_ineligible_films_test() -> void:
	for mode in ["middle", "far", "small", "entering", "tool", "error", "merging", "pending", "popped",
			"calm", "front", "distant", "axis", "opposed", "sliding", "stopping"]:
		var effect := passing_petal()
		var bubble := effect.bubbles[0]
		var petal := effect.breeze.petal
		petal.center = Vector2(0.75, 0.625)
		bubble.position = petal.center - Vector2(0.0625, 0.21)
		bubble.trail_head = Vector2(0.0, -0.08)
		bubble.trail_tail = bubble.trail_head
		match mode:
			"middle": bubble.depth = SoapBubbles.Depth.MIDDLE
			"far": bubble.depth = SoapBubbles.Depth.FAR
			"small":
				bubble.radius = 0.015
				bubble.position = petal.center - Vector2(0.008, 0.054)
			"entering": bubble.entering = true
			"tool": bubble.key = "running"
			"error": bubble.error = 1.0
			"merging": bubble.fusion = SoapBubbles.Fusion.new()
			"pending": bubble.pop_delay = 0.08
			"popped": bubble.pop = 0.1
			"calm":
				bubble.trail_head = Vector2.ZERO
				bubble.trail_tail = Vector2.ZERO
			"front": bubble.position.y = petal.center.y + 0.21
			"distant": bubble.position.y = petal.center.y - 0.50
			"axis": bubble.position.x = petal.center.x
			"opposed":
				var other := effect.add_bubble(bubble.position + Vector2(0.125, 0.0), 0.1, 0.1)
				other.depth = SoapBubbles.Depth.NEAR
				other.trail_head = bubble.trail_head
				other.trail_tail = bubble.trail_tail
			"sliding": petal.film_id = bubble.get_instance_id()
			"stopping": effect.spawning = false
		effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
		assert(petal.swing.at_rest(), mode)
		if mode in ["axis", "opposed", "sliding"]:
			assert(petal.draft.y < 0.0)
		effect.free()
	pass


## The transient angle can carry a petal through edge-on without
## permanently changing its phase. Release a loaded petal onto a film.
func wake_assists_flip_and_restores_spin_test() -> void:
	for hz: int in [30, 60, 120, 165, 300]:
		var petal := SoapBubbles.Breeze.Drifter.new(false)
		petal.age = 2.0
		petal.lifetime = 12.0
		petal.roll = 0.5 * PI - 0.09
		petal.rotation = -0.34
		var initial := petal.roll
		petal.wake_shear = 0.18
		var dt := 1.0 / hz
		for i in int(hz * 0.4):
			petal.roll_rate = 0.0
			petal.bank_in_wake(dt)
			assert(absf(petal.swing.angle) <= 0.40 and absf(petal.roll_rate) < 2.0)
		assert(cos(initial) > 0.0 and cos(petal.roll) < 0.0 and petal.rotation > -0.26)
		var loaded := petal.swing.angle
		petal.film_id = 1
		petal.bank_in_wake(dt)
		assert(petal.swing.angle > 0.8 * loaded)
		for i in 2 * hz:
			petal.bank_in_wake(dt)
		assert(petal.swing.at_rest() and is_equal_approx(petal.roll, initial))
		assert(is_equal_approx(petal.rotation, -0.34) and petal.roll_kick == 0.0)
	pass


func petal_profile_and_single_ripple_test() -> void:
	var effect := passing_petal()
	var bubble := effect.bubbles[0]
	var petal := effect.breeze.petal
	var state := effect.rng.state
	petal.roll = PI / 2.0
	effect.brush_petal(petal, SoapBubbles.MAX_STEP)
	assert(petal.film_id == 0 and not bubble.waves_active)
	petal.roll = 0.0
	var original := petal.center
	petal.center.x += 0.008
	effect.brush_petal(petal, SoapBubbles.MAX_STEP)
	assert(petal.film_id == 0 and not bubble.waves_active)
	petal.center = original
	effect.brush_petal(petal, SoapBubbles.MAX_STEP)
	assert(petal.film_id == bubble.get_instance_id() and petal.tilt.speed != 0.0)
	var wave := bubble.wave_cos_speed
	assert(bubble.waves_active and wave.length() > 0.02 and wave.length() < 0.25)
	for i in 4:
		petal.age += SoapBubbles.MAX_STEP
		effect.brush_petal(petal, SoapBubbles.MAX_STEP)
	assert(bubble.wave_cos_speed == wave and bubble.strain_speed == Vector2.ZERO)
	assert(bubble.surfactant == Vector2.ZERO and bubble.graze_after == 0.0)
	assert(bubble.pop < 0.0 and bubble.travel_velocity() == Vector2.ZERO and effect.rng.state == state)
	bubble.relax(SoapBubbles.MAX_STEP)
	assert(bubble.wave_cos.length_squared() > 0.0)
	effect.free()
	pass


## Track an entire encounter. A change of supporting lobe must not launch
## the petal in a different direction at a different refresh rate.
func petal_slides_once_and_drifts_away_test() -> void:
	var reference := Vector2.ZERO
	for hz in [30, 60, 120, 165]:
		var effect := passing_petal()
		effect.breeze.wind = 0.0
		var petal := effect.breeze.petal
		petal.spin = 0.0
		petal.phase = 0.0
		var bubble := effect.bubbles[0]
		var dt := 1.0 / float(hz)
		var start := petal.center
		var duration := 0.0
		var first := -INF
		for i in hz:
			effect.step_bubbles(dt)
			if petal.film_id == 0:
				continue
			if not is_finite(first):
				first = petal.brushed_at
			assert(first == petal.brushed_at and bubble.pop < 0.0)
			var inverse := bubble.to_film_space(effect.bubble_time)
			var offset := petal.center - bubble.position
			var edge := petal.closest_edge(offset, petal.visible_radius(effect.size), inverse)
			var gap := ((inverse * (offset + edge)).length() - 1.0) * bubble.radius * effect.size.y
			assert(gap > -1.0 and gap < 1.2)
			duration += dt
		assert(duration > 0.10 and duration <= 0.32 and petal.film_id == 0)
		assert(petal.center.y > start.y + 0.08 and absf(petal.tilt.angle) < 0.005)
		if reference == Vector2.ZERO:
			reference = petal.center
		assert(reference.distance_to(petal.center) < 0.005)
		effect.free()
	pass


func petal_releases_on_pointer_pop_eviction_or_seam_test() -> void:
	for mode in ["pointer", "evict", "seam", "resize", "zoom", "stop"]:
		var effect := passing_petal()
		var bubble := effect.bubbles[0]
		var petal := effect.breeze.petal
		effect.brush_petal(petal, SoapBubbles.MAX_STEP)
		assert(petal.film_id == bubble.get_instance_id())
		match mode:
			"pointer":
				effect.observe_pointer(Vector2(620, 500), SoapBubbles.MAX_STEP)
				effect.observe_pointer(Vector2(670, 500), SoapBubbles.MAX_STEP)
				assert(bubble.pop == 0.0 and bubble.rupture != null)
			"evict":
				effect.bubbles.clear()
				effect.add_bubble(bubble.position, bubble.radius, bubble.radius).depth = SoapBubbles.Depth.NEAR
			"seam":
				bubble.interfaces[1] = SoapBubbles.ContactFilm.new()
			"resize":
				effect.size.x *= 0.8
				effect.on_resized()
			"zoom":
				effect.size *= 2.0
				effect.on_resized()
			"stop":
				await effect.on_agent_end(1, "Stop.")
		var center := petal.center
		effect.brush_petal(petal, SoapBubbles.MAX_STEP)
		assert(petal.film_id == 0 and petal.center == center)
		effect.on_agent_start(2)
		assert(not is_finite(petal.brushed_at) and petal.tilt.speed == 0.0 and petal.roll_kick == 0.0)
		effect.free()
	pass


func rising_cap() -> SoapBubbles:
	var effect := passing_petal()
	var bubble := effect.bubbles[0]
	bubble.velocity = Vector2(0.0, -0.098)
	var petal := effect.breeze.petal
	petal.center = bubble.position + Vector2(0.070, -0.116)
	petal.velocity = Vector2(0.055, 0.123)
	return effect


## Both petals approach a rising cap well before contact. Broadside
## petals should slow more than an edge-on petal without pushing the film.
func updraft_lifts_and_banks_free_petals_test() -> void:
	var effect := rising_cap()
	var wind := effect.breeze
	var bubble := effect.bubbles[0]
	var right := wind.petal
	var left := wind.companion
	left.release(wind.rng, right.center - Vector2(0.14, 0.0), 0.0, 0.0)
	left.radius = right.radius
	left.age = right.age
	left.velocity = Vector2(-right.velocity.x, right.velocity.y)
	left.rotation = 0.0
	left.pitch = 0.0
	left.roll = 0.0
	var state := effect.rng.state
	var start := right.center
	effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
	assert(right.updraft.y < -0.03 and right.updraft.x > 0.01)
	assert(left.updraft.is_equal_approx(Vector2(-right.updraft.x, right.updraft.y)))
	assert(left.tilt.angle < 0.0 and right.tilt.angle > 0.0)
	assert(right.center.y > start.y and right.film_id == 0 and right.push == Vector2.ZERO)
	assert(wind.parachute.updraft == Vector2.ZERO and effect.rng.state == state)
	assert(bubble.velocity == Vector2(0.0, -0.098) and not bubble.waves_active)
	var thin := rising_cap()
	thin.breeze.petal.roll = PI * 0.5
	thin.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
	assert(thin.breeze.petal.updraft.length() < 0.4 * right.updraft.length())
	assert(thin.breeze.petal.velocity.y > right.velocity.y)
	assert(thin.breeze.petal.center.y > right.center.y)
	thin.free()
	effect.free()
	pass


func updraft_ignores_crossings_and_busy_films_test() -> void:
	for mode in ["direct", "below", "distant", "leaving", "still", "sinking", "middle", "small", "hidden",
			"entering", "merging", "tool", "error", "seam", "scheduled", "pop", "sliding", "stopped"]:
		var effect := rising_cap()
		var bubble := effect.bubbles[0]
		var petal := effect.breeze.petal
		match mode:
			"direct":
				petal.center.x = bubble.position.x
				petal.velocity.x = 0.0
			"below": petal.center.y = bubble.position.y + 0.12
			"distant": petal.center.y -= 0.3
			"leaving": petal.velocity.y = -0.21
			"still": bubble.velocity = Vector2.ZERO
			"sinking": bubble.velocity.y *= -1.0
			"middle": bubble.depth = SoapBubbles.Depth.MIDDLE
			"small": effect.size *= 0.15
			"hidden": petal.age = 0.01
			"entering": bubble.entering = true
			"merging": bubble.fusion = SoapBubbles.Fusion.new()
			"tool": bubble.key = "run"
			"error": bubble.error = 0.5
			"seam": bubble.interfaces[1] = SoapBubbles.ContactFilm.new()
			"scheduled": bubble.pop_delay = 0.05
			"pop": bubble.pop = 0.1
			"sliding": petal.film_id = bubble.get_instance_id()
			"stopped": effect.spawning = false
		effect.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
		assert(petal.updraft == Vector2.ZERO and petal.tilt.at_rest(), mode)
		effect.free()
	pass


## Limit overlapping sources before integrating. On release the air goes
## away immediately, but the existing tilt and motion settle gradually.
func petal_updraft_limit_and_release_test() -> void:
	for hz: int in [60, 120, 240]:
		var effect := rising_cap()
		var bubble := effect.bubbles[0]
		var petal := effect.breeze.petal
		var dt := 1.0 / hz
		var other := effect.add_bubble(bubble.position, bubble.radius, bubble.radius)
		other.depth = SoapBubbles.Depth.NEAR
		other.velocity = bubble.velocity
		effect.advance_breeze(dt, 1.6)
		assert(is_equal_approx(petal.updraft.length(), SoapBubbles.MAX_UPDRAFT))
		for i in roundi(0.1 * hz):
			effect.advance_breeze(dt, 1.6)
			assert(petal.updraft.length() <= SoapBubbles.MAX_UPDRAFT + 0.00001)
		var angle := petal.tilt.angle
		assert(angle > 0.01)
		effect.bubbles.clear()
		effect.advance_breeze(dt, 1.6)
		assert(petal.updraft == Vector2.ZERO and petal.tilt.angle > angle * 0.7)
		for i in 2 * hz:
			effect.advance_breeze(dt, 1.6)
		assert(petal.tilt.at_rest() and petal.push == Vector2.ZERO)
		effect.free()
	pass


## Puncturing the cap must end the lift without changing droplet paths
## or replaying the stroke as the petal settles.
func pointer_pop_ends_updraft_without_changing_the_tear_test() -> void:
	var effect := rising_cap()
	var control := rising_cap()
	var petal := effect.breeze.petal
	control.breeze.petal.age = control.breeze.petal.lifetime
	for scene: SoapBubbles in [effect, control]:
		scene.advance_breeze(SoapBubbles.MAX_STEP, 1.6)
		scene.observe_pointer(Vector2(649, 500), SoapBubbles.MAX_STEP)
		scene.observe_pointer(Vector2(651, 500), SoapBubbles.MAX_STEP)
	var bubble := effect.bubbles[0]
	var reference := control.bubbles[0]
	assert(petal.updraft.y < 0.0 and bubble.pop == 0.0 and reference.pop == 0.0)
	assert(bubble.rupture.sites == reference.rupture.sites and bubble.rupture.flights == reference.rupture.flights)
	for i in 5:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		control.step_bubbles(SoapBubbles.MAX_STEP)
		assert(petal.updraft == Vector2.ZERO and effect.last_pointer == control.last_pointer)
		assert(bubble.position == reference.position and bubble.pop == reference.pop)
	assert(effect.rng.state == control.rng.state)
	control.free()
	effect.free()
	pass


## Fixed grazing pose in local canopy axes. The second petal begins out
## of reach, ready to check changes of ownership across the crown.
func grazing_pair() -> SoapBubbles:
	var effect := puff_scene()
	effect.bubbles.clear()
	var wind := effect.breeze
	wind.parachute.radius = 0.04
	for leaf: SoapBubbles.Breeze.Drifter in [wind.petal, wind.companion]:
		leaf.velocity = Vector2(0.0, 0.18)
		leaf.radius = 0.02
		leaf.tint = 0.5
	wind.petal.center = wind.parachute.center + Vector2(0.051, -0.0264)
	return effect


func petal_brush_recovers_without_towing_the_seed_test() -> void:
	var reference := Vector4.ZERO
	for hz: int in [30, 60, 120, 240]:
		var effect := grazing_pair()
		var wind := effect.breeze
		var seed := wind.parachute
		var brush := seed.brush
		var center := seed.center
		var velocity := seed.velocity
		var dt := 1.0 / hz
		for i in roundi(hz * 0.2):
			wind.brush_fibres(dt, effect.size, true)
		assert(brush.source == wind.petal and brush.state.x > 0.7 and brush.state.w > 0.12)
		if reference == Vector4.ZERO:
			reference = brush.state
		assert(reference.distance_to(brush.state) < 0.0001)
		wind.petal.center.x += 0.4
		var lowest := 0.0
		for i in hz:
			wind.brush_fibres(dt, effect.size, true)
			if i == 0:
				assert(brush.state.w > reference.w * 0.65)
			lowest = minf(lowest, brush.state.w)
		assert(lowest < -0.003 and lowest > -0.03)
		assert(brush.state == Vector4.ZERO and brush.source == null)
		assert(seed.center == center and seed.velocity == velocity and seed.push == Vector2.ZERO)
		assert(seed.swing.at_rest() and seed.tilt.at_rest() and seed.canopy_bend == Vector2.ZERO)
		effect.free()
	pass


func fibre_brush_respects_direction_and_projected_shape_test() -> void:
	var effect := grazing_pair()
	var wind := effect.breeze
	var seed := wind.parachute
	var leaf := wind.petal
	var span := seed.visible_radius(effect.size)
	var down := wind.grazing_edge(leaf, effect.size, span)
	leaf.roll = PI * 0.5
	var narrow := wind.grazing_edge(leaf, effect.size, span)
	assert(down.w > 0.1 and narrow.w < down.w * 0.45)
	leaf.roll = 0.0
	leaf.velocity *= -1.0
	var up := wind.grazing_edge(leaf, effect.size, span)
	assert(up.w < -0.1 and is_equal_approx(up.x, down.x))
	seed.rotation = 0.7
	leaf.center = seed.center + (leaf.center - seed.center).rotated(seed.rotation)
	leaf.rotation = seed.rotation
	leaf.velocity = leaf.velocity.rotated(seed.rotation)
	assert(wind.grazing_edge(leaf, effect.size, span).distance_to(up) < 0.001)
	effect.free()
	pass


## The projected x velocity of the chosen lobe changes sign when its
## roll reverses. Compare against the same contour a little later.
func rolling_petal_sweeps_the_touching_tips_test() -> void:
	var effect := grazing_pair()
	var wind := effect.breeze
	var leaf := wind.petal
	var span := wind.parachute.visible_radius(effect.size)
	var extent := leaf.visible_radius(effect.size)
	var offset := leaf.center - wind.parachute.center - wind.parachute.crown_center() * span
	var inverse := Transform2D.IDENTITY.scaled(Vector2.ONE / SoapBubbles.Breeze.CROWN_RADII)
	var edge := leaf.projected_edge(offset, extent, inverse)
	leaf.roll = 0.001
	var turned := leaf.projected_edge(offset, extent, inverse)
	assert(absf((turned.x - edge.x) / leaf.roll + edge.z) < 0.0001)
	leaf.roll = 0.0
	leaf.roll_rate = 3.0
	var forward := wind.grazing_edge(leaf, effect.size, span)
	leaf.roll_rate = -3.0
	var reverse := wind.grazing_edge(leaf, effect.size, span)
	assert(forward.z < reverse.z - 0.02 and forward.w > 0.1 and reverse.w > 0.1)
	effect.free()
	pass


func fibre_brush_ignores_crossings_and_loaded_tips_test() -> void:
	for mode in ["far", "central", "direct", "together", "expired", "fading", "sliding", "supported", "stopped"]:
		var effect := grazing_pair()
		var wind := effect.breeze
		var seed := wind.parachute
		var leaf := wind.petal
		match mode:
			"far": leaf.center.x += 0.2
			"central": leaf.center.x = seed.center.x + 0.01
			"direct": leaf.velocity = Vector2(-0.18, 0.0)
			"together": seed.velocity = leaf.velocity
			"expired": leaf.age = leaf.lifetime
			"fading": seed.age = 0.01
			"sliding": leaf.film_id = 1
			"supported": seed.canopy.support.w = 0.8
		wind.brush_fibres(SoapBubbles.MAX_STEP, effect.size, mode != "stopped")
		assert(seed.brush.source == null and seed.brush.state == Vector4.ZERO, mode)
		effect.free()
	pass


func fibre_brush_releases_before_switching_petals_test() -> void:
	var effect := grazing_pair()
	var wind := effect.breeze
	var seed := wind.parachute
	for i in 10:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(seed.brush.source == wind.petal and seed.brush.state.x > 0.0)
	wind.petal.age = wind.petal.lifetime
	wind.companion.center = seed.center + Vector2(-0.051, -0.0264)
	wind.companion.velocity = seed.travel_velocity() + Vector2(0.0, 0.17)
	wind.brush_fibres(SoapBubbles.MAX_STEP, effect.size, true)
	assert(seed.brush.state.x > 0.0)
	for i in 75:
		wind.brush_fibres(SoapBubbles.MAX_STEP, effect.size, true)
	assert(seed.brush.source == wind.companion and seed.brush.state.x < -0.6)
	effect.on_resized()
	assert(seed.brush.state == Vector4.ZERO and seed.brush.source == null)
	wind.brush_fibres(SoapBubbles.MAX_STEP, effect.size, true)
	assert(seed.brush.source == wind.companion)
	effect.on_agent_start(2)
	assert(seed.brush.state == Vector4.ZERO and seed.brush.source == null)
	effect.free()
	pass


## A quiet relaunch must not inherit a suspended weight, a previous
## petal's bank, or a delayed angular response after a fast stop.
func wake_and_swing_clear_between_passes_test() -> void:
	var effect := puff_scene()
	var wind := effect.breeze
	for mode in ["expire", "release", "stop", "restart"]:
		for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
			piece.release(wind.rng, Vector2(0.5, 0.5), 0.0, 0.1)
			piece.age = 1.0
			if piece.is_seed:
				piece.deflection = Vector2(0.08, 0.01)
				piece.flex_canopy(SoapBubbles.MAX_STEP)
			else:
				piece.wake_shear = -0.08
				piece.bank_in_wake(SoapBubbles.MAX_STEP)
			assert(not piece.swing.at_rest())
		match mode:
			"expire":
				for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
					piece.age = piece.lifetime - 0.001
				wind.advance(SoapBubbles.MAX_STEP, 1.6, 0.0)
			"release":
				for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
					piece.release(wind.rng, Vector2(0.5, 0.5), 0.3, 0.1)
			"stop":
				wind.stop()
				assert(wind.petal.wake_shear == 0.0 and not wind.petal.swing.at_rest())
				for i in 30:
					wind.advance(SoapBubbles.MAX_STEP, 1.6, 0.0)
			"restart": effect.on_agent_start(2)
		for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
			assert(piece.swing.at_rest() and piece.wake_shear == 0.0)
			assert(piece.canopy_bend == Vector2.ZERO and piece.carried_flow == Vector2.ZERO)
	effect.free()
	pass


## Change each half of the mesh independently. Hide it while clearing
## the response to catch stale uniforms on the next pass.
func canopy_and_seed_pivot_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(256, 200)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var page := ColorRect.new()
	page.size = stage.size
	page.color = Color.BLACK
	stage.add_child(page)
	var wind := SoapBubbles.Breeze.new()
	wind.mount(page)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	wind.start(17, 1.28)
	for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
		piece.age = piece.lifetime
	var seed := wind.parachute
	seed.age = 2.0
	seed.center = Vector2(0.64, 0.5)
	seed.radius = 0.23
	seed.rotation = 0.0
	seed.roll = 0.0
	wind.present(page.size, false)
	await RenderingServer.frame_post_draw
	var still := stage.get_texture().get_image()
	var transform := seed.sprite.transform
	for upper: bool in [true, false]:
		seed.canopy_bend = Vector2(0.9, 0.1) if upper else Vector2.ZERO
		seed.swing.angle = 0.0 if upper else -0.16
		wind.present(page.size, false)
		assert(seed.sprite.transform == transform and wind.layer.copy_mode == BackBufferCopy.COPY_MODE_RECT)
		await RenderingServer.frame_post_draw
		var frame := stage.get_texture().get_image()
		var tips := 0
		var hull := 0
		for y in range(30, 160):
			for x in range(70, 186):
				if absf(still.get_pixel(x, y).r - frame.get_pixel(x, y).r) > 0.02:
					if y < 84:
						tips += 1
					if y > 118:
						hull += 1
		assert(tips > 50 and hull == 0 if upper else hull > 25 and tips == 0)
	# Compare each local response separately. Hide the seed before clearing
	# it so a stale instance uniform would be visible on the next pass.
	seed.swing.reset()
	for rim in [true, false]:
		if rim:
			seed.canopy.settle(0.2, 1, Vector4(-1.35, 0.30, 0.6, 1.0), Vector4(0.62, 0.0, 0.0, 0.62))
		else:
			var leaf := wind.petal
			leaf.release(wind.rng, seed.center + Vector2(1.275, -0.66) * seed.radius, 0.0, 0.0)
			leaf.radius = 0.5 * seed.radius
			leaf.age = 2.0
			leaf.velocity = seed.travel_velocity() + Vector2(0.0, 0.18)
			leaf.rotation = 0.0
			leaf.roll = 0.0
			leaf.pitch = 0.0
			leaf.tint = 0.5
			for i in 10:
				wind.brush_fibres(SoapBubbles.MAX_STEP, page.size, true)
			assert(seed.brush.state.w > 0.1)
			leaf.age = leaf.lifetime # Compare just the fibres without the petal.
		wind.present(page.size, false)
		await RenderingServer.frame_post_draw
		var pressed := stage.get_texture().get_image()
		var changed := 0
		for y in range(30, 160):
			for x in range(70, 186):
				if absf(still.get_pixel(x, y).r - pressed.get_pixel(x, y).r) > 0.02:
					assert(x >= 126 and y < (115 if rim else 105))
					changed += 1
		assert(changed > 30 and seed.sprite.transform == transform)
		seed.age = seed.lifetime
		wind.present(page.size, false)
		assert(not wind.layer.visible)
		seed.clear_response()
		seed.age = 2.0
		wind.present(page.size, false)
		await RenderingServer.frame_post_draw
		assert(stage.get_texture().get_image().get_data() == still.get_data())
	stage.free()
	pass


## Verify both the shared film capture and the bounded fallback when the
## last bubble has popped. The stem and petal must not paint over a thin glyph.
func breeze_preserves_strokes_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 500)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var background := ColorRect.new()
	background.size = stage.size
	stage.add_child(background)
	var ink := ColorRect.new()
	ink.size = Vector2(100, 2)
	stage.add_child(ink)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var wind := effect.breeze
	wind.start(17, 1.0)
	for piece: SoapBubbles.Breeze.Drifter in wind.pieces:
		piece.age = piece.lifetime
	for piece: SoapBubbles.Breeze.Drifter in [wind.parachute, wind.petal]:
		piece.age = 1.0
		piece.roll = 0.0
		piece.rotation = 0.0
		piece.center = Vector2(0.8, 0.5)
		piece.radius = 0.04
		for light in [false, true]:
			# Offset and scale the second pass so local and screen coordinates differ.
			effect.scale = Vector2.ONE * (0.6 if light else 1.0)
			effect.position = Vector2(20, 10) if light else Vector2.ZERO
			var mid := Vector2i(260, 160) if light else Vector2i(400, 250)
			ink.position = Vector2(mid) - Vector2(50, 1)
			background.color = Color.WHITE if light else Color.BLACK
			ink.color = Color.BLACK if light else Color.WHITE
			ink.hide()
			effect.apply_shader_state()
			assert(wind.layer.copy_mode == BackBufferCopy.COPY_MODE_RECT)
			assert(wind.layer.rect.has_point(Vector2(mid)) and wind.layer.rect.size.x < 200.0)
			await RenderingServer.frame_post_draw
			var bare := stage.get_texture().get_image()
			var contrast := 0.0
			for x in range(mid.x - 5, mid.x + 6):
				contrast = maxf(contrast, absf(bare.get_pixel(x, mid.y).get_luminance() - background.color.r))
			assert(contrast > 0.08)
			for film in [false, true]:
				if film:
					effect.add_bubble(Vector2(0.15, 0.15), 0.07, 0.07)
				ink.show()
				effect.apply_shader_state()
				assert((wind.layer.copy_mode == BackBufferCopy.COPY_MODE_DISABLED) == film)
				await RenderingServer.frame_post_draw
				var image := stage.get_texture().get_image()
				for x in range(mid.x - 22, mid.x + 22):
					assert(absf(image.get_pixel(x, mid.y).get_luminance() - ink.color.r) < 0.01)
				effect.bubbles.clear()
		piece.age = piece.lifetime
	effect.apply_shader_state()
	assert(not wind.layer.visible and wind.layer.copy_mode == BackBufferCopy.COPY_MODE_DISABLED)
	stage.free()
	pass


## Place real glyphs across the active edge, sampling the background before
## the veil is visible. Check that there is still a visible effect in the gaps.
func brushing_petal_and_film_preserve_text_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(320, 160)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var page := ColorRect.new()
	page.size = stage.size
	stage.add_child(page)
	var label := Label.new()
	label.position = Vector2(5, 4)
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.body_medium)
	label.text = "花瓣轻擦泡膜  thin film   0.1 px\n".repeat(8)
	page.add_child(label)
	var effect := passing_petal()
	stage.add_child(effect)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(1600, 1000)
	effect.position = Vector2(-480, -410)
	effect.brush_petal(effect.breeze.petal, SoapBubbles.MAX_STEP)
	effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(effect.breeze.petal.film_id != 0)
	for light in [false, true]:
		page.color = Color("f9f9fc") if light else Color("151825")
		label.add_theme_color_override("font_color", Color("243049") if light else Color("ecf2fd"))
		effect.set_visual_visible(false, false)
		await RenderingServer.frame_post_draw
		var plain := stage.get_texture().get_image()
		effect.set_visual_visible(true, false)
		effect.film.set_shader_parameter("light_mode", light)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var painted := stage.get_texture().get_image()
		var strokes := 0
		var visible := 0
		for y in range(25, 135):
			for x in range(110, 220):
				var original := plain.get_pixel(x, y)
				var diff := painted.get_pixel(x, y) - original
				var error := maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b)))
				if absf(original.g - page.color.g) > 0.07:
					strokes += 1
					assert(error < 0.025)
				elif error > 0.04:
					visible += 1
		assert(strokes > 100 and visible > 100)
	stage.free()
	pass
