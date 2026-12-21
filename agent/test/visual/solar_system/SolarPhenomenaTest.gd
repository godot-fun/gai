extends RefCounted

const Director := SolarSystem.SolarDirector
const Route := Director.Route
const Event := Route.Event
const Preview := preload("res://agent/test/visual/solar_system/SolarFlightPreview.gd")
const PREVIEW := preload("res://agent/test/visual/solar_system/SolarFlightPreview.tscn")


func event_deal_is_seeded_and_changes_between_laps_test() -> void:
	var director := Director.new()
	assert(director.route.events == 0)
	director.cruise(-1, 115)
	director.advance(director.remaining, false, false)
	var masks := {}
	var hits := [0, 0, 0, 0, 0, 0]
	for i in 256:
		var plan := director.route
		var replay := Route.new()
		replay.compose(plan.key)
		assert(plan.events == replay.events)
		var count := 0
		for event: Event in [Event.ECLIPSE, Event.ALIGNMENT, Event.FLARE, Event.STORM, Event.AURORA]:
			if plan.has_event(event):
				count += 1
				hits[event] += 1
		assert(count >= 2 and count <= 5)
		masks[plan.events] = true
		if plan.has_event(Event.ECLIPSE):
			assert(plan.order.back() != Director.EARTH)
			assert(plan.views[Director.EARTH].satellite == 0 and plan.views[Director.EARTH].periapsis > 1.0)
		var next := director.following_route()
		assert(next.events != plan.events)
		director.route = next
	assert(masks.size() > 17)
	for i in range(1, hits.size()):
		assert(hits[i] > 48 and hits[i] < 210)
	pass


func visit(effect: SolarSystem, id: int, event: Event, seed_value: int) -> void:
	var director := effect.director
	director.cruise(id, seed_value)
	director.pending.feature(event)
	var expected := Director.Shot.ECLIPSE if event == Event.ECLIPSE else Director.Shot.SKIM
	for i in 740:
		effect.step_system(1.0 / 15.0)
		if director.shot == expected and director.subject == id and director.route.key == seed_value:
			return
	assert(false, "The scheduled observation was not reached")
	pass


func forward_to(effect: SolarSystem, t: float) -> void:
	var director := effect.director
	var remaining := (t - director.phase) * director.duration
	while remaining > 0.00001:
		var delta := minf(remaining, 1.0 / 30.0)
		effect.step_system(delta)
		remaining -= delta
	pass


func all_eight_planets_clear_the_frame_edges_at_conjunction_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	var aspects := [0.41, 0.5625, 0.83, 1.0, 1.27, 1.78, 2.4, 3.52]
	for i in aspects.size():
		effect.camera_aspect = aspects[i]
		effect.portrait_blend = 1.0 - smoothstep(0.76, 1.62, effect.camera_aspect)
		visit(effect, Director.MERCURY, Event.ALIGNMENT, i * 123 + 4)
		for t: float in [0.45, 0.515, 0.57]:
			forward_to(effect, t)
			assert(is_zero_approx(effect.director.portrait()))
			var camera := effect.camera
			var lens := tan(deg_to_rad(camera.fov) * 0.5)
			var previous := Vector3.ZERO
			var radius := 0.0
			for j in effect.planets.size():
				var planet := effect.planets[j]
				var offset := effect.planet_position(planet) - camera.position
				var ray := camera.basis.transposed() * offset.normalized()
				var disc := asin(planet.radius / offset.length()) * (2.4 if j == Director.SATURN else 1.0)
				assert(absf(ray.x) + disc < -ray.z * lens * effect.camera_aspect)
				assert(absf(ray.y) + disc < -ray.z * lens)
				if j > 0:
					assert(ray.angle_to(previous) > disc + radius)
				previous = ray
				radius = disc
		# A shrinking atlas must not pull Mercury through the observation point.
		effect.director.request_wide(Director.END_RETURN)
		for j in 81:
			var before := effect.camera.quaternion
			effect.step_system(1.0 / 60.0)
			assert(before.angle_to(effect.camera.quaternion) < 0.13)
			assert(effect.camera.position.distance_to(effect.planet_position(effect.planets[0])) > effect.planets[0].radius)
		assert(effect.director.shot == Director.Shot.WIDE)
	effect.free()
	pass


## Test contact with the real meshes, not just a timer or an exposure value.
func totality_crosses_two_contacts_before_the_moon_pass_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	for seed_value: int in [4, 94, 225, 1785]:
		visit(effect, Director.EARTH, Event.ECLIPSE, seed_value)
		var director := effect.director
		var covered := false
		var changes := 0
		var totality := 0.0
		for i in 1320:
			var previous := effect.camera.transform
			effect.step_system(1.0 / 60.0)
			var eye := effect.camera.position
			assert(eye.distance_to(previous.origin) < 0.065)
			assert(previous.basis.get_rotation_quaternion().angle_to(effect.camera.quaternion) < 0.059)
			var encounter := effect.flight.encounter
			var moon := encounter.moon - eye
			var earth := encounter.host - eye
			assert(moon.length() > encounter.moon_radius + effect.camera.near)
			assert(earth.length() > encounter.radius + effect.camera.near)
			if director.shot == Director.Shot.MOON:
				break
			if director.shot != Director.Shot.ECLIPSE or director.phase < 0.38:
				continue
			var sun_angle := asin(SolarSystem.SUN_RADIUS / eye.length())
			assert(earth.angle_to(-eye) > asin(encounter.radius / earth.length()) + sun_angle)
			var hidden := moon.angle_to(-eye) + sun_angle < asin(encounter.moon_radius / moon.length())
			if hidden != covered:
				changes += 1
				covered = hidden
			if hidden:
				totality += 1.0 / 60.0
		assert(changes == 2 and not covered and totality > 1.5)
		assert(director.shot == Director.Shot.MOON)
	effect.free()
	pass


func a_seeded_circuit_visits_every_phenomenon_without_a_reset_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	effect.director.cruise(-1, 115)
	var seen := {}
	var director := effect.director
	for i in 6500:
		var previous := effect.camera.transform
		effect.step_system(0.05)
		assert(effect.camera.transform.is_finite())
		if i > 0:
			assert(previous.basis.get_rotation_quaternion().angle_to(effect.camera.quaternion) < 0.14)
		if director.shot == Director.Shot.WIDE and not seen.is_empty():
			break
		if director.shot == Director.Shot.ECLIPSE:
			seen[Event.ECLIPSE] = true
		if director.shot != Director.Shot.SKIM or director.phase < 0.38 or director.phase > 0.62:
			continue
		var event := director.route.event_for(director.subject)
		if event == Event.NONE:
			continue
		seen[event] = true
		if event == Event.STORM:
			var normal := effect.flight.observation.spin * SolarSystem.Observation.RED_SPOT.normalized()
			var center := effect.flight.centers[Director.JUPITER]
			var aim := center + normal * effect.flight.radii[Director.JUPITER]
			assert(normal.dot(effect.camera.position - aim) > 0.0)
			assert(-effect.camera.basis.z.dot(effect.camera.position.direction_to(aim)) > 0.97)
		elif event == Event.AURORA:
			var earth := effect.flight.centers[Director.EARTH]
			assert(earth.dot(effect.camera.position - earth) > 0.0)
	assert(seen.size() == 5 and director.shot == Director.Shot.WIDE)
	assert(not effect.activity.curtains.visible and not effect.activity.arcade.visible)
	assert(not effect.activity.storm_active)
	effect.free()
	pass


func paused_preview_selects_and_clears_each_observation_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var preview := PREVIEW.instantiate() as Preview
	tree.root.add_child.call_deferred(preview)
	await tree.process_frame
	var effect := preview.effect
	var input := InputEventKey.new()
	input.pressed = true
	for key: Key in [KEY_SPACE, KEY_F, KEY_A, KEY_J, KEY_E, KEY_L]:
		input.keycode = key
		preview._unhandled_key_input(input)
		assert(not effect.is_processing())
		if key == KEY_SPACE:
			continue
		var event: Event = Preview.SKY_KEYS[key]
		assert(effect.activity.curtains.visible == (event == Event.AURORA))
		assert(effect.activity.arcade.visible == (event == Event.FLARE))
		assert(effect.activity.storm_active == (event == Event.STORM))
		if event == Event.ECLIPSE:
			assert(effect.director.shot == Director.Shot.ECLIPSE and effect.eclipse_exposure > 0.99)
		else:
			assert(effect.director.observing(event) and is_zero_approx(effect.eclipse_exposure))
		assert(effect.camera.transform.is_finite())
	preview.queue_free()
	await tree.process_frame
	pass
