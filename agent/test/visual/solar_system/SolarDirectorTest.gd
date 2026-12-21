extends RefCounted

const Director := SolarSystem.SolarDirector


## Only a complete lap returns to the atlas. Mars has one additional transfer
## through the main belt. Frames that straddle a cut must preserve residual time.
func camera_tour_repeats_at_different_frame_rates_test() -> void:
	for fps: int in [20, 60, 144]:
		var director := Director.new()
		var visited: Array[int] = []
		var legs: Array[int] = []
		var returns := 0
		var ring_passes := 0
		var belt_passes := 0
		for i in range(168 * fps):
			var previous := director.shot
			var weight := director.weight
			director.advance(1.0 / fps, false, false)
			assert(director.weight >= 0.0 and director.weight <= 1.0)
			assert(absf(director.weight - weight) < 0.5 / fps)
			if director.shot == Director.Shot.WIDE:
				assert(director.subject == -1 and is_zero_approx(director.weight))
				assert(visited.size() == 0 or visited.size() == 9)
			elif director.shot != Director.Shot.APPROACH and director.shot != Director.Shot.RETURN:
				assert(is_equal_approx(director.weight, 1.0) and is_equal_approx(director.isolation, 1.0))
			if director.shot == previous:
				continue
			match director.shot:
				Director.Shot.TRACK:
					assert(previous == (Director.Shot.APPROACH if director.subject == Director.SUN else Director.Shot.TRANSFER))
					visited.append(director.subject)
				Director.Shot.TRANSFER:
					legs.append(director.subject)
				Director.Shot.BELT:
					assert(previous == Director.Shot.TRANSFER and director.subject == Director.MARS)
					belt_passes += 1
				Director.Shot.RINGS:
					assert(previous == Director.Shot.TRACK and director.subject == Director.SATURN)
					ring_passes += 1
				Director.Shot.RETURN:
					assert(director.subject == Director.NEPTUNE and previous == Director.Shot.SKIM)
					returns += 1
		assert(returns == 1 and ring_passes == 1 and belt_passes == 1)
		assert(legs == [Director.SUN, Director.MERCURY, Director.VENUS, Director.EARTH, Director.MARS,
			Director.MARS, Director.JUPITER, Director.SATURN, Director.URANUS])
		assert(visited == [Director.SUN, Director.MERCURY, Director.VENUS, Director.EARTH, Director.MARS,
			Director.JUPITER, Director.SATURN, Director.URANUS, Director.NEPTUNE, Director.SUN])
	pass


## A tool or a stop can interrupt any part of the flight. At the handoff both the
## magnification and the slope must match the preceding frame.
func interrupted_shots_keep_their_zoom_velocity_and_finish_test() -> void:
	for cursor in Director.SUBJECTS.size():
		var times: Vector4 = Director.TIMING[Director.SUBJECTS[cursor]]
		var exit_at := times.x + times.y
		for moment: float in [0.2, 1.1, times.x - 0.2, times.x, exit_at - 0.1, exit_at + 0.6, exit_at + times.z - 0.5]:
			var director := Director.new()
			director.start(cursor)
			director.advance(Director.OPENING + moment, false, false)
			var weight := director.weight
			var velocity := director.velocity
			director.request_wide(Director.END_RETURN)
			assert(weight == director.weight)
			director.advance(0.0001, false, true)
			assert(absf((director.weight - weight) / 0.0001 - velocity) < 0.002)
			for frame in 81:
				director.advance(1.0 / 60.0, false, true)
				assert(director.weight >= 0.0 and director.weight <= 1.0)
			assert(director.shot == Director.Shot.WIDE)
	pass


func single_tool_keeps_tracking_and_parallel_tools_restore_all_orbits_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	effect.director.start(Director.SUBJECTS.find(Director.EARTH))
	for frame in 75:
		effect.step_system(0.1)
	assert(effect.director.subject == Director.EARTH)
	var body := effect.planets[Director.EARTH]
	var position := effect.planet_position(body)
	effect.on_tool_execution_start(1, "a", "read_file", {} as Dictionary[String, Variant])
	effect.step_system(0.2)
	assert(effect.director.shot == Director.Shot.TRACK)
	assert(not position.is_equal_approx(effect.planet_position(body)))
	effect.on_tool_execution_start(1, "b", "grep", {} as Dictionary[String, Variant])
	assert(effect.director.shot == Director.Shot.RETURN)
	for frame in 75:
		effect.step_system(0.1)
	assert(effect.director.shot == Director.Shot.WIDE and effect.probes.size() == 2)
	assert(is_equal_approx(effect.camera.fov, effect.wide_fov))
	effect.on_tool_execution_end(1, "b", "grep", AgentToolResult.ok("ok"))
	for frame in 75:
		effect.step_system(0.1)
	assert(effect.director.subject == Director.MARS)
	effect.free()
	pass


func detached_session_releases_the_camera_and_preserves_the_other_probe_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	effect.director.cruise(Director.EARTH, 2)
	for step in 80:
		effect.step_system(0.1)
	assert(effect.director.shot == Director.Shot.TRACK)
	var scheduled: int = effect.director.route.order[1]
	for session_id: int in [1, 12]:
		effect.on_tool_execution_start(session_id, "same", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "other", "read_file", {} as Dictionary[String, Variant])
	assert(effect.probes.size() == 3 and effect.director.shot == Director.Shot.RETURN)
	effect.on_session_detached(1)
	effect.on_tool_execution_end(1, "same", "grep", AgentToolResult.error("late"))
	assert(effect.probes.size() == 1 and effect.starfield_background.running_tools == 1)
	assert(effect.probes.has(SolarSystem.tool_key(12, "same")))
	assert(effect.planets[1].halo_target == 1.0 and effect.planets[0].halo_target == 0.0)
	assert(is_zero_approx(effect.starfield_background.result_pulse))
	for step in 110:
		effect.step_system(0.1)
	assert(effect.director.subject == scheduled and effect.director.shot == Director.Shot.TRACK)
	effect.free()
	pass


func queued_run_preserves_parallax_and_current_pose_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	for step in 55:
		effect.step_system(0.1)
	var sky := effect.starfield_background
	sky.layer_offsets = Vector3(0.123, 0.26, 0.79)
	sky.elapsed = 5.5
	var pose := effect.camera.transform
	var weight := effect.director.weight
	var phase := effect.planets[Director.EARTH].orbit_angle
	effect.on_agent_start(2)
	effect.step_system(0.0)
	assert(sky.layer_offsets == Vector3(0.123, 0.26, 0.79) and sky.elapsed == 5.5)
	assert(effect.director.shot == Director.Shot.RETURN and effect.director.weight == weight)
	assert(effect.camera.transform.is_equal_approx(pose))
	assert(effect.planets[Director.EARTH].orbit_angle == phase)
	effect.free()
	pass


func tool_result_rises_at_the_limb_without_a_surface_flash_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.director.start(Director.SUBJECTS.find(Director.EARTH))
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var sky := effect.starfield_background
	sky.set_process(false)
	for step in 74:
		effect.step_system(0.1)
	effect.next_tool_planet = Director.EARTH
	effect.on_tool_execution_start(1, "a", "read_file", {} as Dictionary[String, Variant])
	effect.step_system(0.3)
	var earth := effect.planets[Director.EARTH]
	var exposure: float = earth.body_material.get_shader_parameter("emit")
	effect.on_tool_execution_end(1, "a", "read_file", AgentToolResult.error("failure"))
	effect.step_system(1.0 / 60.0)
	sky._process(1.0 / 60.0)
	assert(absf(earth.body_material.get_shader_parameter("emit") - exposure) < 0.005)
	var onset: float = sky.star_material.get_shader_parameter("result_pulse")
	assert(onset < 0.0 and onset > -0.3)
	for frame in 7:
		sky._process(1.0 / 60.0)
	assert(sky.star_material.get_shader_parameter("result_pulse") < -0.6)
	for frame in 60:
		sky._process(1.0 / 60.0)
	assert(absf(sky.star_material.get_shader_parameter("result_pulse")) < 0.001)
	effect.queue_free()
	await tree.process_frame
	pass


func camera_and_focus_pass_share_world_and_projection_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.director.start(Director.SUBJECTS.find(Director.EARTH))
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	assert(effect.viewport.find_world_3d() == effect.focus_viewport.find_world_3d())
	for count in 48:
		effect.step_system(0.1)
	for size: Vector2 in [Vector2(1920, 1080), Vector2(520, 740), Vector2(3840, 2160)]:
		effect.size = size
		await tree.process_frame
		effect.step_system(0.0)
		assert(effect.director.isolation > 0.0 and effect.director.isolation < 1.0)
		assert(effect.viewport.size == effect.focus_viewport.size)
		assert(effect.camera.transform.is_equal_approx(effect.focus_camera.transform))
		assert(effect.camera.fov == effect.focus_camera.fov)
		assert(effect.moon.layers & effect.focus_camera.cull_mask)
		assert(not (effect.sun_body.layers & effect.focus_camera.cull_mask))
		assert(is_equal_approx(effect.projection_scale.y, 1.0 / tan(deg_to_rad(effect.camera.fov) * 0.5)))
		assert(effect.composite.get_shader_parameter("portrait_map") == effect.focus_viewport.get_texture())
	effect.step_system(2.0)
	assert(not effect.orbit_layer.visible and effect.starfield_background.framing)
	assert(effect.camera.cull_mask == effect.focus_camera.cull_mask)
	assert(effect.planets[Director.EARTH].body.layers & effect.camera.cull_mask)
	effect.director.request_wide(Director.END_RETURN)
	effect.step_system(SolarSystem.END_SECONDS)
	assert(effect.orbit_layer.visible and not effect.starfield_background.framing)
	assert(effect.camera.cull_mask == 1 and effect.orbit_layer.self_modulate.a == 1.0)
	assert(is_zero_approx(effect.composite.get_shader_parameter("separation")))
	effect.queue_free()
	await tree.process_frame
	pass


## Check camera continuity through every leg. During a portrait the frame must
## contain the far moon or ring rim too. A low pass deliberately fills the screen.
func moving_satellites_and_rings_stay_in_portrait_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for layout: Vector2 in [Vector2(360, 900), Vector2(520, 740), Vector2(880, 800), Vector2(1280, 960), Vector2(1920, 1080)]:
		effect.size = layout
		await tree.process_frame
		effect.director = Director.new()
		effect.on_agent_start(1)
		effect.director.cruise(-1, int(layout.x))
		effect.step_system(0.0)
		var frame := Rect2(Vector2.ZERO, Vector2(effect.viewport.size)).grow(-4.0)
		for step in 3300:
			var previous := effect.camera.basis.get_rotation_quaternion()
			effect.target_energy = 0.0 if step < 1650 else 1.0
			effect.step_system(0.1)
			assert(effect.camera.transform.is_finite())
			assert(previous.angle_to(effect.camera.basis.get_rotation_quaternion()) < 0.26)
			if effect.director.shot != Director.Shot.TRACK:
				continue
			var solar := effect.director.subject == Director.SUN
			var planet: SolarSystem.Planet = null if solar else effect.planets[effect.director.subject]
			var focus := Vector3.ZERO if solar else effect.planet_position(planet)
			var radius := SolarSystem.SUN_RADIUS if solar else planet.radius
			var screen := effect.camera.unproject_position(focus)
			var limb := effect.camera.unproject_position(focus + effect.camera.basis.x * radius)
			assert(frame.grow(-screen.distance_to(limb)).has_point(screen))
			if solar:
				continue
			for moon in planet.satellites:
				var point := moon.mesh.global_position
				assert(not effect.camera.is_position_behind(point))
				var center := effect.camera.unproject_position(point)
				var edge := effect.camera.unproject_position(point + effect.camera.basis.x * moon.radius)
				assert(frame.grow(-center.distance_to(edge)).has_point(center))
			if planet.ring_material != null:
				var extent := 2.05 if effect.director.subject == Director.URANUS else 2.4
				for index in 32:
					var angle := index * TAU / 32.0
					var rim := planet.anchor.global_transform * (Vector3(cos(angle), 0.0, sin(angle)) * planet.radius * extent)
					assert(frame.has_point(effect.camera.unproject_position(rim)))
	effect.queue_free()
	await tree.process_frame
	pass


## Only the selected world and its satellites or rings survive the transition.
## Projected coronal light belongs to the Sun even when no orbit lines are visible.
func portraits_use_disjoint_layers_and_restore_the_wide_view_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	assert(effect.planets.size() == 8)
	assert(effect.planets[Director.URANUS].ring_material != null)
	assert(effect.planets[Director.SATURN].ring_material != null)
	for cursor in Director.SUBJECTS.size():
		var subject: int = Director.SUBJECTS[cursor]
		effect.director.start(cursor)
		effect.step_system(Director.OPENING + 1.6)
		var mask := 1 << (subject + 1)
		assert(effect.camera.cull_mask == 1 and effect.focus_camera.cull_mask == mask)
		assert(effect.director.isolation > 0.0 and effect.director.isolation < 1.0)
		effect.step_system(2.0)
		assert(effect.camera.cull_mask == mask and effect.director.shot == Director.Shot.TRACK)
		var solar := subject == Director.SUN
		assert(effect.orbit_layer.visible == solar)
		assert(effect.orbit_material.get_shader_parameter("sun_focus") == (1.0 if solar else 0.0))
		assert(bool(effect.sun_body.layers & mask) == solar)
		assert(effect.prominences.layers == effect.sun_body.layers)
		for index in effect.planets.size():
			assert(effect.planets[index].halo.layers == 1)
			for child in effect.planets[index].anchor.get_children():
				if child is MeshInstance3D:
					assert(bool(child.layers & mask) == (subject == index))
		effect.director.request_wide(Director.END_RETURN)
		effect.step_system(SolarSystem.END_SECONDS)
		assert(effect.director.shot == Director.Shot.WIDE and effect.camera.cull_mask == 1)
		assert(effect.orbit_layer.visible and is_zero_approx(effect.orbit_material.get_shader_parameter("sun_focus")))
	effect.queue_free()
	await tree.process_frame
	pass


## The slowest part of the pan must still cross the optical axis at constant speed.
## A lens that snaps small rotations to zero would hold and then skip several pixels.
func solar_tracking_crosses_the_frame_centre_without_a_pause_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.director.start(Director.SUBJECTS.find(Director.SUN))
	var times: Vector4 = Director.TIMING[Director.SUN]
	effect.step_system(Director.OPENING + times.x + 0.5 * times.y - 0.1)
	var last := effect.camera.unproject_position(Vector3.ZERO)
	var first_delta := 0.0
	for frame in 12:
		effect.step_system(1.0 / 60.0)
		var current := effect.camera.unproject_position(Vector3.ZERO)
		assert(current.x < last.x)
		if frame == 0:
			first_delta = current.x - last.x
		assert(absf(current.x - last.x - first_delta) < 0.01)
		last = current
	effect.queue_free()
	await tree.process_frame
	pass


func flare_exposure_rises_across_frames_and_fades_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	for frame in 72:
		effect.step_system(0.1)
	effect.on_message_complete(1, null)
	effect.step_system(1.0 / 60.0)
	var onset: Vector4 = effect.prominence_material.get_shader_parameter("state")
	assert(onset.z > 0.0 and onset.z < 0.15)
	for frame in 6:
		effect.step_system(1.0 / 60.0)
	assert(effect.flare_light > onset.z * 2.0)
	for frame in 60:
		effect.step_system(1.0 / 60.0)
	assert(effect.flare_light < 0.001)
	effect.free()
	pass


## A fresh visual created for the next short run should pick up at the first unseen body.
func a_new_run_resumes_from_the_last_completed_approach_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var cursor := SolarSystem.tour_cursor
	var previous := SolarSystem.previous_route
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.set_process(false)
	effect.director.start(Director.SUBJECTS.find(Director.URANUS))
	effect.step_system(Director.OPENING + 3.6)
	effect.on_agent_end(1, "")
	var next := SolarSystem.new()
	next.on_agent_start(2)
	next.step_system(Director.OPENING + 0.5)
	SolarSystem.tour_cursor = cursor
	SolarSystem.previous_route = previous
	assert(next.director.subject == Director.NEPTUNE and next.director.shot == Director.Shot.APPROACH)
	next.free()
	effect.queue_free()
	await tree.process_frame
	pass
