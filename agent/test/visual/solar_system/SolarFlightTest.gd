extends RefCounted

const Director := SolarSystem.SolarDirector
const Flight := SolarSystem.SolarFlight


## Exercise the actual Camera3D against the moving meshes. Tests against the
## director alone cannot detect a sign error in a ring transform or an inclined orbit.
func camera_skims_each_world_and_crosses_the_two_debris_fields_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.director.start()
	var director := effect.director
	var camera := effect.camera
	var dived: Array[int] = []
	var ring_crossings := 0
	var belt_crossings := 0
	var belt_min := INF
	var belt_max := 0.0
	var last_height := 0.0
	var saw_dust := false
	var saw_sunrise := false
	for frame in 3240:
		var previous := director.shot
		var pose := camera.transform
		var lens := camera.fov
		effect.step_system(0.05)
		# Sample at 20 fps. Bound translation, rotation and zoom across every join.
		if frame > 0:
			assert(pose.origin.distance_to(camera.position) < 1.4)
			assert(pose.basis.get_rotation_quaternion().angle_to(camera.quaternion) < 0.14)
			assert(absf(lens - camera.fov) < 4.0)
		var eye := camera.global_position
		assert(eye.length() > SolarSystem.SUN_RADIUS + camera.near)
		for planet in effect.planets:
			assert(eye.distance_to(planet.body.global_position) > planet.radius + camera.near)
			for satellite in planet.satellites:
				assert(eye.distance_to(satellite.mesh.global_position) > satellite.radius + camera.near)
		if director.shot == Director.Shot.TRANSFER:
			var expected := SolarSystem.FLIGHT_MASK if director.portrait() < 1.0 else 1 << (director.focus_id() + 1)
			assert(camera.cull_mask == expected)
			saw_dust = saw_dust or effect.debris.dust.is_visible_in_tree()
			continue
		if director.shot not in [Director.Shot.SKIM, Director.Shot.RINGS, Director.Shot.BELT] or director.phase < 0.02:
			continue
		assert(effect.starfield_background.star_material.get_shader_parameter("camera_basis").is_equal_approx(camera.basis))
		if director.phase > 0.48:
			assert(camera.cull_mask == SolarSystem.FLIGHT_MASK)
			assert(is_zero_approx(director.portrait()))
		if director.shot == Director.Shot.SKIM:
			var id := director.subject
			var altitude := eye.distance_to(effect.flight.centers[id]) / effect.flight.radii[id] - 1.0
			if director.phase > 0.65 and id not in dived:
				assert(absf(altitude - Flight.HEIGHT[id]) < 0.0001)
				assert(altitude < (0.3 if id == Director.SUN else 0.1))
				dived.append(id)
			if id == Director.EARTH and director.phase > 0.69:
				saw_sunrise = saw_sunrise or effect.composite.get_shader_parameter("glare") > 0.65
			continue
		if director.shot == Director.Shot.RINGS:
			var saturn := effect.planets[Director.SATURN]
			var local := (saturn.anchor.global_transform.affine_inverse() * eye) / saturn.radius
			if director.phase > 0.46:
				assert(effect.debris.rings.is_visible_in_tree())
			if last_height > 0.0 and local.y <= 0.0:
				assert(absf(Vector2(local.x, local.z).length() - 0.816 * 2.4) < 0.012)
				var ice := effect.debris.rings.global_transform.affine_inverse() * eye
				assert(absf(ice.x) < 0.03 and absf(ice.z - Flight.GAP) < 0.012)
				ring_crossings += 1
			last_height = local.y
		else:
			assert(effect.debris.belt.is_visible_in_tree())
			var radial := Vector2(eye.x, eye.z).length() / director.orbit_scale()
			belt_min = minf(belt_min, radial)
			belt_max = maxf(belt_max, radial)
			if previous == director.shot and last_height * eye.y < 0.0:
				belt_crossings += 1
			last_height = eye.y
	assert(dived == [Director.SUN, Director.MERCURY, Director.VENUS, Director.EARTH,
		Director.MARS, Director.JUPITER, Director.URANUS, Director.NEPTUNE])
	assert(saw_dust and saw_sunrise)
	assert(ring_crossings == 1 and belt_crossings == 2)
	assert(belt_min < SolarSystem.BELT_INNER and belt_max > SolarSystem.BELT_OUTER)
	assert(director.shot == Director.Shot.WIDE and camera.cull_mask == 1)
	assert(not effect.debris.is_visible_in_tree())
	effect.queue_free()
	await tree.process_frame
	pass


## A queued run can arrive at the plane crossing itself. Its new cursor must
## not replace the target of the live shot while the lens is still withdrawing.
func a_new_request_can_interrupt_any_leg_without_teleporting_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	for id: int in [Director.EARTH, Director.MARS, Director.SATURN]:
		var times: Vector4 = Director.TIMING[id]
		var stops := [times.z * Flight.RING_CROSSING, times.z + times.w * 0.33, times.z + times.w * 0.74]
		if id == Director.MARS:
			stops.append(times.z + times.w + Director.BELT_SECONDS * 0.5)
			stops.append(times.z + times.w + Director.BELT_SECONDS + Director.BELT_EXIT_SECONDS * 0.76)
		for time: float in stops:
			effect.director.start(Director.SUBJECTS.find(id))
			effect.step_system(Director.OPENING + times.x + times.y + time)
			var pose := effect.camera.transform
			var lens := effect.camera.fov
			var take := effect.director.take
			effect.director.start(Director.SUBJECTS.find(Director.MERCURY))
			effect.step_system(0.0)
			assert(effect.director.shot == Director.Shot.RETURN and effect.director.take == take)
			assert(effect.camera.transform.is_equal_approx(pose) and effect.camera.fov == lens)
			for frame in 80:
				effect.step_system(1.0 / 60.0)
				assert(effect.camera.transform.is_finite())
			assert(effect.director.shot == Director.Shot.WIDE and is_zero_approx(effect.director.weight))
			assert(effect.director.next_subject == Director.SUBJECTS.find(Director.MERCURY))
	effect.free()
	pass


## Trace the actual centre ray in the rotating mesh, including its axis tilt.
## Both display orientations should track the same canyon and storms.
func landmarks_stay_in_view_across_layouts_and_activity_test() -> void:
	for portrait: bool in [false, true]:
		for id: int in Flight.LANDMARKS:
			var effect := SolarSystem.new()
			effect.on_agent_start(1)
			effect.director.start(Director.SUBJECTS.find(id))
			effect.camera_aspect = 0.55 if portrait else 16.0 / 9.0
			effect.portrait_blend = 1.0 if portrait else 0.0
			var timing: Vector4 = Director.TIMING[id]
			var mark: Vector2 = Flight.LANDMARKS[id]
			var remaining := Director.OPENING + timing.x + timing.y + mark.x * timing.z
			while remaining > 0.0:
				var delta := minf(remaining, 1.0 / 30.0)
				effect.target_energy = 1.0 if portrait else 0.0
				effect.step_system(delta)
				remaining -= delta
			assert(effect.director.shot == Director.Shot.SKIM and effect.director.subject == id)
			var planet := effect.planets[id]
			var globe := planet.inclination.transform * planet.pivot.transform * planet.anchor.transform * planet.body.transform
			var local := globe.affine_inverse() * effect.camera.transform
			var ray := -local.basis.z.normalized()
			var tangent := local.origin.slide(ray)
			assert(tangent.length_squared() < 1.0)
			var site := tangent - ray * sqrt(1.0 - tangent.length_squared())
			assert(absf(angle_difference(atan2(site.x, site.z), mark.y)) < 0.11)
			effect.free()
	pass
