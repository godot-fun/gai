extends RefCounted

const Director := SolarSystem.SolarDirector
const Flight := SolarSystem.SolarFlight
const Encounter := SolarSystem.SolarEncounter
const Route := Director.Route
const Preview := preload("res://agent/test/visual/solar_system/SolarFlightPreview.gd")
const PREVIEW_SCENE := preload("res://agent/test/visual/solar_system/SolarFlightPreview.tscn")


func new_laps_cover_every_world_and_rotate_the_moons_test() -> void:
	var director := Director.new()
	director.cruise(-1, 3)
	director.advance(director.remaining, false, false)
	var openers := {}
	var routes := {}
	var visited := 0
	for lap in 384:
		var route := director.route
		openers[route.order.front()] = true
		routes[str(route.order)] = true
		assert(route.order.size() == Director.SUBJECTS.size())
		for id: int in Director.SUBJECTS:
			assert(route.order.count(id) == 1)
		var mars := route.order.find(Director.MARS)
		assert(mars < route.order.size() - 1 and route.order[mars + 1] in Route.OUTER)
		assert(route.comet_host in Route.CHASE_HOSTS and route.comet_host != route.order.back())
		assert(route.views[route.order.back()].periapsis == 0.0)
		var jovian := route.views[Director.JUPITER].satellite
		assert(jovian >= 0 or route.views[Director.EARTH].satellite == 0)
		if jovian >= 0:
			assert(jovian < 4 and (visited & (1 << jovian)) == 0)
			visited |= 1 << jovian
			if visited == 15:
				visited = 0
		var next := director.following_route()
		assert(next.order.front() not in [route.order.front(), route.order.back()])
		assert(next.repeated_legs(route.order) <= 1)
		assert(next.comet_host != route.comet_host and next.chase != route.chase)
		assert(next.views[Director.JUPITER].satellite != jovian)
		assert(next.views[Director.EARTH].satellite == 0 or route.views[Director.EARTH].satellite == 0)
		assert(next.views[Director.SATURN].timing != route.views[Director.SATURN].timing)
		director.route = next
	assert(openers.size() == 9 and routes.size() > 370)
	pass


func sequence(step: float) -> Array[Vector3i]:
	var director := Director.new()
	director.cruise(-1, 86)
	var result: Array[Vector3i] = []
	var laps := 0
	for frame in ceili(650.0 / step):
		var shot := director.shot
		director.advance(step, false, false)
		if director.shot == shot:
			continue
		result.append(Vector3i(director.shot, director.subject, director.destination))
		if director.shot == Director.Shot.WIDE:
			laps += 1
			if laps == 2:
				break
	assert(laps == 2)
	return result


func same_seed_keeps_its_itinerary_at_different_frame_rates_test() -> void:
	var film := sequence(1.0 / 24.0)
	assert(sequence(1.0 / 144.0) == film)
	assert(sequence(0.17) == film)
	pass


## Check both invariants of a two-body flyby at unequal time steps. A speed
## ramp on a spline can look plausible without conserving either quantity.
func hyperbolic_energy_and_angular_momentum_test() -> void:
	for radius: float in [0.26, 0.39, 0.73]:
		var mu := 0.94 * radius * radius * radius
		var periapsis := radius * 1.18
		var eccentricity := 2.13
		var closest := Encounter.hyperbola(0.0, periapsis, eccentricity, mu)
		assert(is_equal_approx(closest.x, periapsis) and is_zero_approx(closest.y))
		var energy := 0.5 * mu * (eccentricity - 1.0) / periapsis
		var momentum := sqrt(mu * periapsis * (1.0 + eccentricity))
		for seconds: float in [-5.72, -2.3, -0.21, 0.0, 0.36, 1.1, 2.28, 3.7]:
			var state := Encounter.hyperbola(seconds, periapsis, eccentricity, mu)
			var point := Vector2(state.x, state.y)
			var velocity := Vector2(state.z, state.w)
			assert(is_equal_approx(point.cross(velocity), momentum))
			assert(is_equal_approx(0.5 * velocity.length_squared() - mu / point.length(), energy))
			if seconds != 0.0:
				assert(point.length() > periapsis and velocity.length() < closest.w)
	pass


func gravity_assist_exits_on_the_fast_side_towards_the_next_world_test() -> void:
	var encounter := Encounter.new()
	encounter.host = Vector3(7.0, 0.0, 0.0)
	var motion := encounter.orbit_normal.cross(encounter.host).normalized()
	for i in 64:
		var route := Route.new()
		route.compose(i, Director.NEPTUNE)
		var style := route.views[Director.NEPTUNE]
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64.0)
		encounter.destination = encounter.host + direction * 15.0
		var orbit := encounter.gravity_frame(style)
		var c := 1.0 / style.eccentricity
		var s := sqrt(1.0 - c * c)
		var entry := orbit * Vector3(c, s, 0.0)
		var exit := orbit * Vector3(-c, s, 0.0)
		assert((motion + exit).length() > (motion + entry).length())
		assert(exit.slide(Vector3.UP).normalized().dot(direction) > 0.9999)
		var camera := encounter.assist(style, Director.ASSIST_SECONDS - Encounter.PERIAPSIS_TIME).transform()
		assert(-camera.basis.z.dot(camera.origin.direction_to(encounter.destination)) > 0.97)
	pass


## Exercise the real mesh locations at every join, including both moon
## sequences, the moving comet, and the coast from a hyperbolic flyby.
func seeded_camera_flies_a_complete_lap_without_a_cut_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	var director := effect.director
	director.cruise(-1, 3)
	var visits: Array[int] = []
	var low_moons: Array[int] = []
	var closest := INF
	var assists := 0
	var camera := effect.camera
	for i in 6400:
		var previous := camera.transform
		var last := director.shot
		effect.step_system(0.05)
		assert(camera.transform.is_finite())
		if i > 0:
			assert(previous.origin.distance_to(camera.position) < 1.6)
			assert(previous.basis.get_rotation_quaternion().angle_to(camera.quaternion) < 0.14)
		if director.shot == Director.Shot.WIDE:
			if not visits.is_empty():
				break
			continue
		if last != director.shot and director.shot == Director.Shot.TRACK:
			visits.append(director.subject)
		if last != director.shot and director.shot == Director.Shot.ASSIST:
			assists += 1
		for id in effect.flight.centers.size():
			assert(camera.position.distance_to(effect.flight.centers[id]) > effect.flight.radii[id] + camera.near)
		if director.shot == Director.Shot.COMET:
			var delta := effect.comet.position - camera.position
			assert(effect.comet.visible and effect.comet.nucleus.visible)
			assert(-camera.basis.z.dot(delta.normalized()) > 0.85)
			closest = minf(closest, delta.length())
		elif director.shot == Director.Shot.MOON:
			var encounter := effect.flight.encounter
			var height := camera.position.distance_to(encounter.moon) - encounter.moon_radius
			assert(height > camera.near)
			if height < 0.16 * encounter.moon_radius and director.subject not in low_moons:
				low_moons.append(director.subject)
	assert(director.shot == Director.Shot.WIDE and visits == director.route.order)
	assert(low_moons == [Director.EARTH, Director.JUPITER] and assists >= 2)
	assert(closest > 0.45 and closest < 0.61)
	effect.free()
	pass


func new_route_during_an_encounter_pulls_away_before_switching_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	var director := effect.director
	for stage: Director.Shot in [Director.Shot.INTERCEPT, Director.Shot.COMET, Director.Shot.RENDEZVOUS,
			Director.Shot.MOON, Director.Shot.ASSIST, Director.Shot.TRANSFER]:
		var first := Director.SUN if stage in [Director.Shot.INTERCEPT, Director.Shot.COMET] else Director.JUPITER
		director.cruise(first, 451)
		for i in 600:
			effect.step_system(0.12)
			if director.shot == stage and director.phase >= 0.68:
				break
		assert(director.shot == stage)
		var pose := effect.camera.transform
		var plan := director.route
		director.cruise(Director.SATURN, 124)
		effect.step_system(0.0)
		assert(effect.camera.transform.is_equal_approx(pose))
		assert(director.take == stage and director.shot == Director.Shot.RETURN)
		for i in 79:
			var before := effect.camera.quaternion
			effect.step_system(1.0 / 60.0)
			assert(director.route == plan and effect.camera.quaternion.angle_to(before) < 0.12)
			for j in effect.planets.size():
				var planet := effect.planets[j]
				assert(effect.camera.position.distance_to(effect.planet_position(planet)) > planet.radius + effect.camera.near)
		assert(director.shot == Director.Shot.WIDE)
		effect.step_system(director.remaining + 0.01)
		assert(director.route.key == 124 and director.subject == Director.SATURN)
	effect.free()
	pass


## The pose and the local ice field must agree even when the direction of
## travel reverses. The belt can incline, but both plane crossings must survive.
func changing_flight_paths_keep_their_debris_corridors_test() -> void:
	var flight := Flight.new()
	flight.set_body(Director.SATURN, Vector3(8.2, 0.3, 2.0), Vector3(-0.45, 0.89, 0.0).normalized(), 0.56, Vector2(2.4, 0.0))
	var directions := {}
	for key in 48:
		var director := Director.new()
		director.cruise(Director.MARS, key)
		director.advance(director.remaining, false, false)
		director.advance(director.duration, false, false)
		flight.route = director.route
		flight.aspect = 0.61 if key % 2 == 0 else 1.78
		flight.portrait = 1.0 if key % 2 == 0 else 0.0
		directions[director.route.views[Director.SATURN].side] = true
		var eye := flight.rings(Flight.RING_CROSSING).transform().origin
		var local := flight.ring_frame().affine_inverse() * eye
		assert(local.distance_to(Vector3.BACK * Flight.GAP) < 0.0001)
		flight.set_belt(director, 0.09 * key, 14.6)
		assert((flight.belt_frame * Flight.belt_position(-1.0)).y > 0.0)
		assert((flight.belt_frame * Flight.belt_position(0.0)).y < 0.0)
		assert((flight.belt_frame * Flight.belt_position(1.0)).y > 0.0)
	assert(directions.size() == 2)
	pass


func short_runs_do_not_get_stuck_on_the_same_opener_test() -> void:
	var cursor := SolarSystem.tour_cursor
	var previous := SolarSystem.previous_route
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.set_process(false)
	effect.director.cruise(Director.SUN, 10)
	effect.step_system(3.8)
	assert(effect.director.shot == Director.Shot.APPROACH)
	effect.on_agent_end(1, "")
	var next := SolarSystem.new()
	next.on_agent_start(2)
	SolarSystem.tour_cursor = cursor
	SolarSystem.previous_route = previous
	assert(next.director.pending.order.front() != Director.SUN)
	assert(next.director.pending.repeated_legs(effect.director.route.order) <= 1)
	next.free()
	effect.queue_free()
	await tree.process_frame
	pass


func preview_shortcuts_use_the_live_encounters_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var preview := PREVIEW_SCENE.instantiate() as Preview
	preview.route_seed = 94
	tree.root.add_child.call_deferred(preview)
	await tree.process_frame
	var director := preview.effect.director
	assert(director.pending.key == 94)
	var input := InputEventKey.new()
	input.pressed = true
	input.keycode = KEY_SPACE
	preview._unhandled_key_input(input)
	assert(not preview.effect.is_processing() and not preview.effect.starfield_background.is_processing())
	var moon := 0
	for key: Key in [KEY_C, KEY_M, KEY_M, KEY_M, KEY_M, KEY_M, KEY_G, KEY_B, KEY_R, KEY_N]:
		input.keycode = key
		preview._unhandled_key_input(input)
		match key:
			KEY_C:
				assert(director.shot == Director.Shot.COMET)
			KEY_M:
				assert(director.shot == Director.Shot.MOON)
				assert(director.subject == (Director.EARTH if moon == 0 else Director.JUPITER))
				assert(director.route.views[director.subject].satellite == maxi(0, moon - 1))
				moon += 1
			KEY_G:
				assert(director.shot == Director.Shot.ASSIST)
			KEY_B:
				assert(director.shot == Director.Shot.BELT)
			KEY_R:
				assert(director.shot == Director.Shot.RINGS)
			KEY_N:
				assert(director.shot == Director.Shot.APPROACH)
	input.keycode = KEY_SPACE
	preview._unhandled_key_input(input)
	assert(preview.effect.is_processing() and preview.effect.starfield_background.is_processing())
	preview.queue_free()
	await tree.process_frame
	pass
