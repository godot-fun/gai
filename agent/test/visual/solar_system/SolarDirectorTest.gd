extends RefCounted

const Director := SolarSystem.SolarDirector


## The three subjects repeat in order with a wide establishing shot between them.
func camera_tour_repeats_at_different_frame_rates_test() -> void:
	for fps in [20, 60, 144]:
		var director := Director.new()
		var visited: Array[int] = []
		var returned := true
		for i in range(55 * fps):
			var previous := director.shot
			var weight := director.weight
			director.advance(1.0 / fps, false, false)
			assert(director.weight >= 0.0 and director.weight <= 1.0)
			assert(absf(director.weight - weight) < 0.5 / fps)
			if director.shot == Director.Shot.WIDE:
				assert(director.subject == -1 and is_zero_approx(director.weight))
				returned = true
			elif director.shot == Director.Shot.TRACK and director.shot != previous:
				assert(returned and is_equal_approx(director.isolation, 1.0))
				returned = false
				visited.append(director.subject)
		assert(visited == [Director.EARTH, Director.JUPITER, Director.SATURN, Director.EARTH])
	pass


## A tool or a stop can interrupt any part of the flight. At the handoff both the
## magnification and the slope must match the preceding frame.
func interrupted_shots_keep_their_zoom_velocity_and_finish_test() -> void:
	for moment: float in [0.2, 1.1, 2.85, 4.5, 8.0, 9.4, 10.8]:
		var director := Director.new()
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
	assert(effect.director.subject == Director.JUPITER)
	effect.free()
	pass


func detached_session_releases_the_camera_and_preserves_the_other_probe_test() -> void:
	var effect := SolarSystem.new()
	effect.on_agent_start(1)
	for step in 70:
		effect.step_system(0.1)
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
	for step in 95:
		effect.step_system(0.1)
	assert(effect.director.subject == Director.JUPITER and effect.director.shot == Director.Shot.TRACK)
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


## Test projected geometry on the live camera, including the return flight. A centre
## inside the frame alone does not guarantee the far moon or the ring rim is visible.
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
		effect.step_system(0.0)
		var frame := Rect2(Vector2.ZERO, Vector2(effect.viewport.size)).grow(-4.0)
		for step in 920:
			var previous := effect.camera.basis.get_rotation_quaternion()
			effect.target_energy = 0.0 if step < 440 else 1.0
			effect.step_system(0.1)
			assert(effect.camera.transform.is_finite())
			assert(previous.angle_to(effect.camera.basis.get_rotation_quaternion()) < 0.26)
			if effect.director.weight < 0.6:
				continue
			var planet := effect.planets[effect.director.subject]
			for moon in planet.satellites:
				var point := moon.mesh.global_position
				assert(not effect.camera.is_position_behind(point))
				var center := effect.camera.unproject_position(point)
				var edge := effect.camera.unproject_position(point + effect.camera.basis.x * moon.radius)
				assert(frame.grow(-center.distance_to(edge)).has_point(center))
			if planet.ring_material != null:
				for index in 32:
					var angle := index * TAU / 32.0
					var rim := planet.anchor.global_transform * (Vector3(cos(angle), 0.0, sin(angle)) * planet.radius * 2.4)
					assert(frame.has_point(effect.camera.unproject_position(rim)))
	effect.queue_free()
	await tree.process_frame
	pass
