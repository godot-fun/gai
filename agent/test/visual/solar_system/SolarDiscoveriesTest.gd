extends RefCounted

const D := SolarSystem.SolarDirector
const Route := D.Route
const Event := Route.Event
const Preview := preload("res://agent/test/visual/solar_system/SolarFlightPreview.gd")
const PREVIEW := preload("res://agent/test/visual/solar_system/SolarFlightPreview.tscn")


func scheduled(id: int, event: Event, seed_value: int) -> SolarSystem:
	var scene := SolarSystem.new()
	scene.on_agent_start(1)
	scene.director.cruise(id, seed_value)
	scene.director.pending.feature(event)
	scene.camera_aspect = 1.78
	scene.portrait_blend = 0.0
	for i in 560:
		scene.step_system(0.05)
		if scene.director.observing(event):
			return scene
	assert(false, "Missed observation")
	return scene


func seek(scene: SolarSystem, phase: float) -> void:
	var d := scene.director
	var time := (phase - d.phase) * d.duration
	while time > 0.00001:
		var step := minf(time, 1.0 / 30.0)
		scene.step_system(step)
		time -= step
	pass


func encounter_selection_preserves_replays_and_covers_each_world_test() -> void:
	var visits := {}
	var combinations := {}
	for key in 400:
		var first := Route.new()
		var replay := Route.new()
		first.compose(key)
		replay.compose(key)
		assert(first.events == replay.events and first.order == replay.order)
		var mask := 0
		var count := 0
		for id: int in Route.ENCOUNTERS:
			var event: Event = Route.ENCOUNTERS[id]
			if not first.has_event(event):
				continue
			assert(first.event_for(id) == event)
			mask |= 1 << event
			visits[id] = int(visits.get(id, 0)) + 1
			count += 1
		assert(count <= 3)
		combinations[mask] = true
	assert(visits.size() == 5 and combinations.size() >= 22)
	for id: int in visits:
		assert(visits[id] >= 80 and visits[id] < 230)
	for key: int in [115, 225, 1399]:
		var previous := Route.new()
		previous.compose(key)
		assert(previous.events == 62)
	pass


func successive_laps_cover_the_catalogue_and_remember_only_played_scenes_test() -> void:
	var d := D.new()
	d.cruise(-1, 27)
	d.advance(d.remaining, false, false)
	var all := (1 << Event.size()) - 2
	var cycles := 0
	for i in 384:
		var played := d.route.seen_events | d.route.events
		d.route.seen_events = played
		var next := d.following_route()
		if played == all:
			assert(next.seen_events == 0)
			cycles += 1
		else:
			assert(next.seen_events == played)
			assert(next.events & ~played)
		d.route = next
	assert(cycles > 50)
	var scene := scheduled(D.MARS, Event.METEORS, 94)
	seek(scene, 0.32)
	var plan := scene.director.route
	assert(plan.seen_events == 0)
	seek(scene, 0.59)
	assert(plan.seen_events == 1 << Event.METEORS)
	scene.director.cruise()
	assert(scene.director.pending.seen_events == 1 << Event.METEORS)
	scene.free()
	pass


## The tour can be interrupted between preselecting the next opener and
## showing the final encounter. The next lap must inherit only actual views.
func last_world_only_counts_after_its_camera_cue_test() -> void:
	for interrupt: bool in [true, false]:
		var d := D.new()
		d.cruise(-1, 215083)
		d.pending.feature(Event.FLARE)
		d.advance(d.remaining, false, false)
		while not d.last_world:
			d.advance(d.duration - d.elapsed, false, false)
		assert(d.subject == D.SUN and d.shot == D.Shot.TRACK)
		assert(not (d.route.seen_events & (1 << Event.FLARE)))
		assert(d.pending.seen_events == d.route.seen_events)
		d.advance(d.duration, false, false)
		d.advance(d.duration * 0.43, false, false)
		if interrupt:
			d.advance(0.01, true, false)
			assert(d.shot == D.Shot.RETURN)
		else:
			d.advance(d.duration * 0.14, false, false)
		assert(bool(d.pending.seen_events & (1 << Event.FLARE)) != interrupt)
		assert(d.pending.order.front() == D.SUBJECTS[d.next_subject])
	pass


## Compare with the whole inclined orbit, not just today's planet positions.
## A node near Venus used to push a low-flying camera through the cloud deck.
func comet_clears_both_inner_orbits_at_cruise_scale_test() -> void:
	var d := D.new()
	d.weight = 1.0
	for i in 2048:
		var point := SolarSystem.SolarComet.orbital_position(SolarSystem.SolarComet.PERIOD * i / 2048.0)
		for id: int in [D.MERCURY, D.VENUS]:
			var spec := SolarSystem.PLANET_SPECS[id]
			var normal := Vector3.UP.rotated(Vector3.RIGHT, float(spec.inclination))
			var radius := float(spec.orbit) * d.orbit_scale()
			var gap := Vector2(point.slide(normal).length() - radius, point.dot(normal))
			assert(gap.length() > float(spec.radius) + SolarSystem.SolarComet.CORE_RADIUS * 3.40)
	pass


func ice_flight_crosses_the_south_pole_and_leaves_for_the_next_world_test() -> void:
	var scene := scheduled(D.SATURN, Event.PLUMES, 94)
	var planet := scene.planets[D.SATURN]
	var moon := planet.satellites[0]
	assert(moon.moon_type == SolarSystem.ENCELADUS and moon.orbit - moon.radius > planet.radius * 2.4)
	assert(scene.activity.plumes.get_parent() == moon.mesh)
	assert(scene.activity.plumes.visible)
	var saw_saturn := false
	var minimum := INF
	var start := 0.0
	var finish := 0.0
	var d := scene.director
	for step in 1080:
		var before := scene.camera.quaternion
		var eye := scene.camera.position - scene.flight.encounter.moon
		var time := scene.satellite_time
		scene.step_system(1.0 / 60.0)
		assert(before.angle_to(scene.camera.quaternion) < 0.06)
		if d.shot == D.Shot.TRANSFER:
			# A wider collision buffer must not eject the eye from the moon
			# on the first frame of the climb. Keep its orbital clock slow too.
			assert(eye.distance_to(scene.camera.position - scene.flight.encounter.moon) < 0.001)
			assert(scene.satellite_time - time < 0.003)
			break
		var encounter := scene.flight.encounter
		var offset := (scene.camera.position - encounter.moon) / moon.radius
		var forward := encounter.moon.direction_to(encounter.host)
		var along := offset.dot(forward)
		if d.phase < 0.36:
			start = along
		if d.phase > 0.65:
			finish = along
		minimum = minf(minimum, offset.length())
		if d.phase > 0.74 and d.phase < 0.81:
			assert(offset.dot(encounter.pole) < -1.0)
			saw_saturn = saw_saturn or -scene.camera.basis.z.dot(scene.camera.position.direction_to(encounter.host)) > 0.97
	assert(start < 0.0 and finish > 0.0 and minimum > 1.09 and minimum < 1.18)
	assert(saw_saturn and not scene.activity.plumes.visible)
	assert(d.shot == D.Shot.TRANSFER and d.launch == D.Shot.PLUMES)
	scene.free()
	pass


## Two approaches that used to kink at speed. The first leaves Enceladus
## inverted. The second crosses Jupiter's orbit on the way to Uranus.
func moving_orbits_do_not_reverse_the_transfer_arc_test() -> void:
	for key: int in [967259, 967292]:
		var scene := SolarSystem.new()
		scene.on_agent_start(1)
		var d := scene.director
		d.cruise(-1, key)
		for event: Event in Route.ENCOUNTERS.values():
			d.pending.feature(event)
		var rng := RandomNumberGenerator.new()
		rng.seed = key
		scene.clock = rng.randf_range(0.0, 2000.0)
		scene.satellite_time = scene.clock
		scene.comet_time = scene.clock
		scene.camera_phase = rng.randf() * TAU
		scene.belt_angle = rng.randf() * TAU
		scene.energy = rng.randf()
		scene.target_energy = scene.energy
		scene.orbit_gain = 0.64
		scene.camera_aspect = 1.78 if key == 967259 else 0.706
		scene.portrait_blend = 1.0 - smoothstep(0.76, 1.62, scene.camera_aspect)
		for body in scene.planets:
			body.orbit_angle = rng.randf() * TAU
		var previous := Vector3.ZERO
		var source := D.SATURN if key == 967259 else D.NEPTUNE
		var crossed := false
		for i in 6600:
			var before := scene.camera.position
			scene.step_system(0.05)
			var step := scene.camera.position - before
			if d.subject == source and d.shot == D.Shot.TRANSFER:
				assert(step.distance_to(previous) < 0.40)
				if d.phase > 0.93:
					crossed = true
					break
			previous = step
		assert(crossed)
		scene.free()
	pass


func spacecraft_chart_tracks_the_real_planets_on_both_sides_test() -> void:
	var faces := {}
	for key: int in [33, 94, 226, 658]:
		var scene := scheduled(D.NEPTUNE, Event.RELAY, key)
		var side := scene.director.route.views[D.NEPTUNE].side
		var face: int = SolarSystem.Observation.CHART_FACES[1 if side > 0.0 else 0]
		faces[face] = true
		scene.camera_aspect = 0.51 if key > 200 else 1.78
		seek(scene, 0.565)
		var chart := scene.relay.transform * SolarSystem.Observation.chart_site(face)
		var ray := scene.camera.position.direction_to(chart)
		assert(-scene.camera.basis.z.dot(ray) > 0.999)
		var half_height := scene.camera.position.distance_to(chart) * tan(deg_to_rad(scene.camera.fov) * 0.5)
		var radius := scene.relay.basis.x.length() * SolarSystem.Observation.CHART_RADIUS
		var span := radius / (half_height * minf(1.0, scene.camera_aspect))
		assert(span > 0.35 and span < 0.51)
		var last := 0.0
		for id in scene.planets.size():
			var world := scene.planet_position(scene.planets[id])
			var mark := scene.relay.ephemeris[id]
			assert(mark.length() > last and mark.length() < 0.9)
			assert(mark.normalized().dot(Vector2(world.x, -world.z).normalized()) > 0.99999)
			last = mark.length()
		# The wide side of the lens can still see the craft as the assist
		# begins. Do not restart its orbit or remove it at this boundary.
		seek(scene, 0.9999)
		var before := scene.relay.position - scene.flight.centers[D.NEPTUNE]
		scene.step_system(0.004)
		var after := scene.relay.position - scene.flight.centers[D.NEPTUNE]
		assert(scene.director.shot == D.Shot.ASSIST and scene.relay.visible)
		assert(before.distance_to(after) < 0.001)
		scene.free()
	assert(faces.size() == 2)
	pass


## Intersect the actual source ray with Uranus' equatorial plane. The
## shadowed globe precedes the first band, the final contact clears the last.
func sunlight_crosses_the_ice_rings_in_order_test() -> void:
	var scene := scheduled(D.URANUS, Event.OCCULTATION, 33)
	var planet := scene.planets[D.URANUS]
	var last := 0.0
	for t: float in [0.29, 0.36, 0.41, 0.50, 0.61, 0.68, 0.732]:
		seek(scene, t)
		var eye := scene.camera.position
		var axis := scene.flight.poles[D.URANUS]
		var center := scene.planet_position(planet)
		var ray := -eye.normalized()
		var hit := eye + ray * (center - eye).dot(axis) / ray.dot(axis)
		var radius := (hit - center).length() / planet.radius
		assert(radius > last and -scene.camera.basis.z.dot(ray) > 0.98)
		assert(float(planet.ring_material.get_shader_parameter("backlight")) > 0.99)
		var distance := center.slide(ray).length() / planet.radius
		if t <= 0.36:
			assert(distance < 1.0)
		if t == 0.36:
			scene.update_solar_glare()
			var diamond: Vector4 = scene.composite.get_shader_parameter("diamond")
			var point := scene.camera.basis * Vector3(diamond.x, diamond.y, diamond.z)
			assert(diamond.w > 0.4)
			assert(absf(eye.slide(point).length() - SolarSystem.SUN_RADIUS) < 0.0001)
		if t >= 0.5:
			assert(distance > 1.0)
		last = radius
	assert(last > 2.06)
	scene.free()
	pass


func preview_encounters_pause_jump_and_release_every_effect_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var preview := PREVIEW.instantiate() as Preview
	tree.root.add_child.call_deferred(preview)
	await tree.process_frame
	var scene := preview.effect
	var input := InputEventKey.new()
	input.pressed = true
	for key: Key in [KEY_SPACE, KEY_I, KEY_P, KEY_U, KEY_D, KEY_T, KEY_F, KEY_L, KEY_E, KEY_J, KEY_A, KEY_V, KEY_N]:
		input.keycode = key
		preview._unhandled_key_input(input)
		assert(not scene.is_processing())
		if key == KEY_SPACE:
			continue
		var event: Event = Preview.SKY_KEYS.get(key, Event.NONE)
		assert(scene.activity.cloud_sea.visible == (event == Event.CLOUDS))
		assert(scene.activity.meteors.visible == (event == Event.METEORS))
		assert(scene.activity.plumes.visible == (event == Event.PLUMES))
		assert(scene.relay.visible == (event == Event.RELAY))
		assert((scene.activity.spark.w > 0.0) == (event == Event.METEORS))
		var rings := scene.planets[D.URANUS].ring_material
		assert((float(rings.get_shader_parameter("backlight")) > 0.0) == (event == Event.OCCULTATION))
		if event != Event.NONE:
			assert(scene.director.observing(event) and scene.camera.transform.is_finite())
			assert(absf(scene.director.phase - float(Preview.HIGHLIGHTS.get(event, 0.50))) < 0.00002)
			var same_route := scene.director.route
			preview._unhandled_key_input(input)
			assert(scene.director.route == same_route and not scene.is_processing())
			assert(absf(scene.director.phase - float(Preview.LATER[event])) < 0.00002)
		else:
			assert(scene.director.shot == D.Shot.APPROACH)
			for entry: Event in Preview.SKY_KEYS.values():
				if key == KEY_V:
					assert(scene.director.route.has_event(entry))
			if key == KEY_N:
				assert(scene.director.route.events != (1 << Event.size()) - 2)
	preview.queue_free()
	await tree.process_frame
	pass


func complete_screening_tracks_all_ten_events_without_a_wide_reset_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var preview := PREVIEW.instantiate() as Preview
	preview.route_seed = 225
	preview.all_events = true
	tree.root.add_child.call_deferred(preview)
	await tree.process_frame
	var scene := preview.effect
	scene.set_process(false)
	var d := scene.director
	var seen := {}
	for frame in 7900:
		var before := scene.camera.quaternion
		scene.step_system(0.05)
		var eye := scene.camera.position
		assert(scene.camera.transform.is_finite())
		if frame > 0:
			assert(before.angle_to(scene.camera.quaternion) < 0.14)
		if d.shot == D.Shot.WIDE:
			if not seen.is_empty():
				break
			continue
		if scene.relay.visible:
			assert(scene.relay.mesh.get_surface_count() == 1)
			assert(eye.distance_to(scene.relay.position) > scene.relay.basis.x.length() * 3.0)
			assert(eye.distance_to(scene.relay.nearest_on_mast(eye)) > scene.camera.near)
		if scene.activity.cloud_sea.visible:
			assert(eye.distance_to(scene.flight.centers[D.VENUS]) > scene.flight.radii[D.VENUS] * 1.092 + scene.camera.near)
		if d.shot == D.Shot.ECLIPSE:
			seen[Event.ECLIPSE] = true
		elif d.shot == D.Shot.PLUMES:
			seen[Event.PLUMES] = true
		elif d.shot == D.Shot.SKIM:
			var event := d.route.event_for(d.subject)
			assert(event != Event.NONE)
			seen[event] = true
	assert(seen.size() == 10 and d.shot == D.Shot.WIDE)
	assert(d.route.seen_events == (1 << Event.size()) - 2)
	assert(not scene.relay.visible and not scene.activity.plumes.visible)
	assert(not scene.activity.cloud_sea.visible and not scene.activity.meteors.visible)
	preview.queue_free()
	await tree.process_frame
	pass
