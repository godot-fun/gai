extends RefCounted


func new_effect() -> SolarSystem:
	var effect := SolarSystem.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	return effect


## Asserted from source for the same reason as [GoBoard] and [Orrery]: loading the factory script
## makes the headless runner crash at shutdown, so it is not instantiated here.
static func visual_type_is_registered_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	assert(source.contains("\tSOLAR_SYSTEM,"))
	assert(source.contains("Type.SOLAR_SYSTEM:"))
	assert(source.contains("return SolarSystem.new()"))
	pass


static func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		assert(text.contains("\"visual_solar_system\""), "missing visual_solar_system in %s" % locale_path)
	pass


static func terminal_starfield_is_not_a_standalone_visual_type_test() -> void:
	var control_source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	var preview_source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(not control_source.contains("TERMINAL_STAR_FIELD"))
	assert(not preview_source.contains("Terminal Star Field"))
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(not FileAccess.get_file_as_string(locale_path).contains("visual_terminal_star_field"))
	pass


func system_builds_upstream_planets_test() -> void:
	var effect := new_effect()
	assert(effect.planets.size() == SolarSystem.PLANET_SPECS.size())
	var earth := effect.planets[2]
	assert(earth.body_material.shader == SolarSystem.BODY_SHADER)
	assert(earth.body_material.get_shader_parameter("noise") != null)
	assert(earth.cloud_material != null)
	assert(earth.body_material.next_pass == earth.cloud_material)
	var ring_count := 0
	for child: Node in effect.planets[5].anchor.get_children():
		if child is MeshInstance3D and child.mesh is QuadMesh:
			ring_count += 1
	assert(ring_count == 1)
	assert(effect.sun_body_material.get_shader_parameter("noise") != null)
	assert(effect.sun_body_material.get_shader_parameter("noise") == SolarSystem.NOISE_STAR)
	assert(effect.sun_body_material.get_shader_parameter("noise_gaseous") == true)
	assert(effect.planets[2].atmosphere_material.shader == SolarSystem.ATMOSPHERE_SHADER)
	assert(effect.planets[2].anchor.get_node_or_null("Atmosphere") != null)
	# Only the star drops its shell: it rendered as a grey ring instead of a corona.
	assert(effect.sun_body.get_child_count() == 0)
	effect.free()
	pass


func overlay_stays_readable_test() -> void:
	var effect := new_effect()
	assert(effect.overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.container.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(is_equal_approx(effect.overlay.modulate.a, SolarSystem.OVERLAY_ALPHA_DARK if ThemeColor.is_dark_theme() else SolarSystem.OVERLAY_ALPHA_LIGHT))
	effect.free()
	pass


func transparent_scene_keeps_the_orbit_mask_and_palette_on_resize_test() -> void:
	var effect := new_effect()
	assert(effect.viewport.transparent_bg)
	assert((effect.container.material as ShaderMaterial).shader == SolarSystem.COMPOSITE_SHADER)
	for canvas: Vector2 in [Vector2(520, 740), Vector2(3840, 2160)]:
		effect.size = canvas
		effect.on_resized()
		effect.on_theme_changed()
		assert(effect.orbit_material.get_shader_parameter("scene_coverage") == effect.viewport.get_texture())
		assert(effect.comet.light_theme == (not ThemeColor.is_dark_theme()))
		var ring := effect.planets[5].ring_material
		assert(is_equal_approx(ring.get_shader_parameter("brightness"), 1.15 if ThemeColor.is_dark_theme() else 0.80))
	effect.free()
	pass


func solar_starfield_replaces_the_old_white_dot_background_test() -> void:
	var effect := new_effect()
	assert(effect.starfield_background is SolarStarfield)
	assert(effect.starfield_background.presentation_strength == 0.55)
	assert(effect.get_child(0) == effect.starfield_background)
	assert(effect.get_child(1) == effect.overlay)
	assert(effect.starfield_background.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.viewport.get_node_or_null("Starfield") == null)
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/solar_system/SolarSystem.gd")
	assert(not source.contains("SolarStarfield.gdshader"))
	assert(not source.contains("build_starfield"))
	assert(not source.contains("starfield_material"))
	effect.free()
	pass


func solar_events_drive_the_starfield_background_test() -> void:
	var effect := new_effect()
	effect.on_message_update(1, "streamed answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.starfield_background.activity > 0.2)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.starfield_background.running_tools == 1)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.starfield_background.running_tools == 0)
	assert(effect.starfield_background.failure_energy == 1.0)
	effect.free()
	pass


func streamed_tokens_charge_the_star_test() -> void:
	var effect := new_effect()
	assert(effect.sun_body_material.get_shader_parameter("emit") == SolarSystem.SUN_EMIT_BASE)
	for _index in range(40):
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_energy > 0.0)
	effect.step_system(0.4)
	assert(effect.energy > 0.0)
	assert(effect.sun_body_material.get_shader_parameter("emit") > SolarSystem.SUN_EMIT_BASE)
	effect.free()
	pass


func orbits_are_sampled_flat_ellipses_test() -> void:
	var effect := new_effect()
	var paths := effect.orbit_paths
	assert(paths.size() == SolarSystem.PLANET_SPECS.size())
	for index in range(paths.size()):
		var path := paths[index]
		assert(path.size() == SolarSystem.ORBIT_SAMPLES + 1)
		var expected := float(SolarSystem.PLANET_SPECS[index]["orbit"])
		for point: Vector3 in path:
			assert(absf(point.length() - expected) < 0.05)
		assert(path[0].is_equal_approx(path[path.size() - 1]))
	effect.free()
	pass


func orbit_layer_draws_the_rings_with_the_screen_space_shader_test() -> void:
	var effect := new_effect()
	assert(effect.orbit_layer.material == effect.orbit_material)
	assert(effect.orbit_material.shader == SolarSystem.ORBITS_SHADER)
	assert(effect.overlay.get_child(0) == effect.orbit_layer)
	assert(effect.orbit_normals.size() == SolarSystem.PLANET_SPECS.size())
	assert(effect.orbit_radii.size() == SolarSystem.PLANET_SPECS.size())
	assert(effect.orbit_normals[0].is_normalized())
	assert(effect.orbit_layer.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect.free()
	pass


func orbit_strokes_follow_the_theme_accent_and_stay_translucent_test() -> void:
	var effect := new_effect()
	var accent := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	var color := effect.orbit_line_color()
	assert(is_equal_approx(color.h, accent.h))
	assert(color.s < accent.s - 0.001, "ring stroke must stay muted against the warm planets")
	assert(color.a > 0.0 and color.a < 1.0)
	effect.free()
	pass


func orbit_angles_follow_the_pivots_test() -> void:
	var effect := new_effect()
	var before := effect.planets[0].orbit_angle
	effect.step_system(1.0)
	assert(effect.planets[0].orbit_angle != before)
	assert(is_equal_approx(effect.planets[0].pivot.rotation.y, effect.planets[0].orbit_angle))
	for planet: SolarSystem.Planet in effect.planets:
		assert(planet.orbit_angle >= 0.0 and planet.orbit_angle < TAU)
	effect.free()
	pass


func planet_effect_position_includes_orbit_inclination_test() -> void:
	var effect := new_effect()
	var planet := effect.planets[6]
	assert(not is_zero_approx(planet.inclination.rotation.x))
	var expected := planet.anchor.position.rotated(Vector3.UP, planet.pivot.rotation.y)
	expected = expected.rotated(Vector3.RIGHT, planet.inclination.rotation.x)
	assert(effect.planet_position(planet).is_equal_approx(expected))
	effect.free()
	pass


func tool_claims_a_planet_and_sends_a_probe_test() -> void:
	var effect := new_effect()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	var key := SolarSystem.tool_key(1, "t1")
	assert(effect.tool_planets.has(key))
	assert(effect.probes.has(key))
	var index := effect.tool_planets[key]
	assert(effect.planets[index].halo_target == 1.0)
	assert(not effect.planets[index].halo.visible)
	effect.step_system(0.3)
	assert(effect.planets[index].halo_energy > 0.0)
	assert(effect.planets[index].halo.visible)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(not effect.probes.has(key))
	assert(effect.planets[index].halo_target == 0.0)
	assert(effect.planets[index].flash == 1.0)
	assert(effect.bursts.size() >= 1)
	effect.free()
	pass


func parallel_tools_land_on_different_planets_test() -> void:
	var effect := new_effect()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	var second := effect.tool_planets[SolarSystem.tool_key(1, "t2")]
	assert(effect.tool_planets[SolarSystem.tool_key(1, "t1")] != second)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(effect.planets[second].halo_target == 1.0)
	effect.free()
	pass


func failed_tool_flashes_the_error_color_test() -> void:
	var effect := new_effect()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	var index := effect.tool_planets[SolarSystem.tool_key(1, "t1")]
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.planets[index].flash_color == VisualColor.neon_color(Colors.error))
	effect.free()
	pass


func agent_end_clears_probes_test() -> void:
	var effect := new_effect()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	await effect.on_agent_end(1, "boom")
	assert(effect.probes.is_empty())
	assert(effect.tool_planets.is_empty())
	assert(not effect.ending)
	for planet: SolarSystem.Planet in effect.planets:
		assert(planet.halo_target == 0.0)
	effect.free()
	pass


func system_renders_inside_the_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	for _frame in range(3):
		await scene_tree.process_frame
	# The running tool locks its planet with a screen-space reticle rather than a ring sprite.
	assert(effect.orbit_material.get_shader_parameter("reticle_count") >= 1)
	assert(effect.planets[effect.tool_planets[SolarSystem.tool_key(1, "t1")]].halo.texture == effect.glow_texture)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
	effect.on_message_complete(1, null)
	effect.on_turn_end(1)
	for _frame in range(3):
		await scene_tree.process_frame
	assert(effect.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.queue_free()
	await scene_tree.process_frame
	pass


func moon_and_cloud_motion_test() -> void:
	var effect := new_effect()
	assert(effect.planets.size() == 8)
	assert(effect.moon.get_parent() == effect.planets[2].anchor)
	var start := effect.moon.position
	effect.step_system(0.5)
	assert(not effect.moon.position.is_equal_approx(start))
	assert(is_equal_approx(effect.moon.position.length(), start.length()))
	var before := effect.cloud_drift
	effect.target_energy = 1.0
	effect.step_system(0.01)
	assert(effect.cloud_drift > before and effect.cloud_drift - before < 0.001)
	assert(is_equal_approx(effect.planets[2].cloud_material.get_shader_parameter("drift"), effect.cloud_drift))
	assert(is_equal_approx(effect.planets[2].body_material.get_shader_parameter("cloud_drift"), effect.cloud_drift))
	assert(effect.planets[2].body_material.get_shader_parameter("earth_clouds") == effect.planets[2].cloud_material.get_shader_parameter("noise_texture"))
	effect.free()
	pass


func probe_arrival_is_continuous_test() -> void:
	var effect := new_effect()
	effect.on_tool_execution_start(1, "probe", "read_file", {} as Dictionary[String, Variant])
	var probe := effect.probes[SolarSystem.tool_key(1, "probe")]
	effect.step_system(SolarSystem.PROBE_TRAVEL_SECONDS - 0.001)
	var before := probe.sprite.position
	effect.step_system(0.002)
	assert(probe.progress == 1.0)
	assert(probe.sprite.position.distance_to(before) < 0.02)
	assert(probe.sprite.position.distance_to(effect.planet_position(effect.planets[0])) > effect.planets[0].radius)
	effect.free()
	pass


## Sample the full revolution, including the near limb where perspective magnifies Neptune.
func orbit_framing_and_trails_survive_resize_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "lock", "grep", {} as Dictionary[String, Variant])
	effect.step_system(0.1)
	var paths := effect.orbit_paths
	for canvas: Vector2 in [Vector2(1280, 720), Vector2(520, 740), Vector2(3840, 2160)]:
		effect.size = canvas
		await tree.process_frame
		await tree.process_frame
		assert(effect.container.stretch_shrink == (2 if canvas.x == 3840 else 1))
		var screen := Vector2(effect.viewport.size)
		assert(screen.is_equal_approx(canvas / effect.container.stretch_shrink))
		var reticles: PackedVector4Array = effect.orbit_material.get_shader_parameter("reticles")
		var center_uv := effect.camera.unproject_position(effect.planet_position(effect.planets[0])) / screen
		assert(Vector2(reticles[0].x, reticles[0].y).is_equal_approx(center_uv))
		var phases: PackedFloat32Array = effect.orbit_material.get_shader_parameter("phases")
		assert(phases.size() == SolarSystem.ORBIT_MAX)
		for index in range(effect.planets.size()):
			var planet := effect.planets[index]
			assert(is_equal_approx(phases[index], planet.orbit_angle))
			for point: Vector3 in paths[index]:
				var center := effect.camera.unproject_position(point)
				var edge := effect.camera.unproject_position(point + effect.camera.global_basis.x * planet.radius)
				var margin := center.distance_to(edge)
				assert(Rect2(Vector2.ZERO, screen).grow(-margin).has_point(center))
	effect.on_tool_execution_end(1, "lock", "grep", AgentToolResult.ok("done"))
	effect.step_system(0.5)
	assert(effect.orbit_material.get_shader_parameter("reticle_count") == 0)
	effect.queue_free()
	await tree.process_frame
	pass


func spin_axis_stays_fixed_in_orbit_test() -> void:
	var effect := new_effect()
	var saturn := effect.planets[5]
	var axis := saturn.pivot.basis * saturn.anchor.basis.y
	var initial := effect.planet_position(saturn)
	effect.step_system(12.0)
	assert(axis.is_equal_approx(saturn.pivot.basis * saturn.anchor.basis.y))
	assert(initial.distance_to(effect.planet_position(saturn)) > 1.0)
	effect.free()
	pass


func probe_history_has_the_same_duration_across_frame_rates_test() -> void:
	var effect := new_effect()
	effect.on_tool_execution_start(1, "a", "read_file", {} as Dictionary[String, Variant])
	var probe := effect.probes[SolarSystem.tool_key(1, "a")]
	for fps: int in [20, 60, 144]:
		probe.trail_clock = 0.0
		probe.history.fill(Vector3.ZERO)
		for frame in range(1, fps + 1):
			probe.sprite.position = Vector3.RIGHT * float(frame) / float(fps)
			effect.update_probe_trail(probe, 1.0 / float(fps))
		assert(probe.history[0].is_equal_approx(Vector3.RIGHT))
		assert(absf(probe.history[-1].x - 0.6) <= SolarSystem.TRAIL_INTERVAL + 0.0001)
		for i in range(2, probe.history.size()):
			assert(is_equal_approx(probe.history[i - 1].x - probe.history[i].x, SolarSystem.TRAIL_INTERVAL))
	effect.free()
	pass


func simultaneous_probes_reuse_the_free_planet_and_ignore_duplicate_events_test() -> void:
	var effect := new_effect()
	for i in range(8):
		effect.on_tool_execution_start(1, str(i), "read_file", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "0", "read_file", {} as Dictionary[String, Variant])
	assert(effect.probes.size() == 8)
	assert(effect.starfield_background.running_tools == 8)
	effect.on_tool_execution_end(1, "3", "read_file", AgentToolResult.error("failed"))
	assert(effect.planets[3].result_pulse < 0.0)
	effect.on_tool_execution_end(1, "3", "read_file", AgentToolResult.ok("done"))
	assert(effect.starfield_background.running_tools == 7)
	effect.on_tool_execution_start(1, "new", "read_file", {} as Dictionary[String, Variant])
	assert(effect.tool_planets[SolarSystem.tool_key(1, "new")] == 3)
	effect.on_tool_execution_end(1, "new", "read_file", AgentToolResult.ok("done"))
	assert(effect.planets[3].result_pulse > 0.0)
	effect.on_message_complete(1, null)
	assert(effect.wave_progress == 0.0)
	effect.step_system(SolarSystem.WAVE_SECONDS)
	assert(effect.wave_progress == 1.0)
	assert(effect.planets[3].result_pulse == 0.0)
	effect.free()
	pass


## Compare analytic bounds to independent screen projections through a complete camera cycle.
func full_camera_sweep_keeps_orbits_and_targets_in_frame_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SolarSystem.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	var paths := effect.orbit_paths
	for index in range(8):
		effect.on_tool_execution_start(1, str(index), "read_file", {} as Dictionary[String, Variant])
	effect.step_system(0.3)
	for size: Vector2 in [Vector2(1920, 1080), Vector2(1500, 1000), Vector2(1300, 1000), Vector2(950, 900), Vector2(520, 740)]:
		effect.size = size
		await tree.process_frame
		await tree.process_frame
		assert(effect.orbit_material.get_shader_parameter("reticle_count") == 8)
		if size.x < size.y:
			assert(effect.portrait_blend > 0.99)
		elif size.x / size.y > 1.7:
			assert(is_zero_approx(effect.portrait_blend))
		var screen := Vector2(effect.viewport.size)
		for sample in range(24):
			effect.camera_phase = TAU * sample / 24.0
			effect.update_camera_pose()
			var bounds := effect.orbit_screen_bounds()
			for index in range(paths.size()):
				var box := bounds[index]
				var projected := Rect2(box.x, box.y, box.z - box.x, box.w - box.y)
				var radius := effect.planets[index].radius * (2.4 if index == 5 else SolarSystem.RETICLE_RADIUS_SCALE)
				for step in range(0, SolarSystem.ORBIT_SAMPLES, 4):
					var point := paths[index][step]
					var center := effect.camera.unproject_position(point)
					assert(projected.has_point(center / screen))
					var edge := effect.camera.unproject_position(point + effect.camera.basis.x * radius)
					var margin := maxf(15.0, center.distance_to(edge))
					assert(Rect2(Vector2.ZERO, screen).grow(-margin).has_point(center))
	effect.queue_free()
	await tree.process_frame
	pass


func comet_orbit_is_closed_and_faster_at_perihelion_test() -> void:
	const Orbit := SolarSystem.SolarComet
	var near_time := Orbit.PERIHELION_TIME
	var far_time := near_time + 0.5 * Orbit.PERIOD
	var near_point := Orbit.orbital_position(near_time)
	var far_point := Orbit.orbital_position(far_time)
	assert(is_equal_approx(near_point.length(), Orbit.SEMIMAJOR * (1.0 - Orbit.ECCENTRICITY)))
	assert(is_equal_approx(far_point.length(), Orbit.SEMIMAJOR * (1.0 + Orbit.ECCENTRICITY)))
	assert(near_point.is_equal_approx(Orbit.orbital_position(near_time + Orbit.PERIOD)))
	var near_velocity := Orbit.orbital_position(near_time + 0.01) - Orbit.orbital_position(near_time - 0.01)
	var far_velocity := Orbit.orbital_position(far_time + 0.01) - Orbit.orbital_position(far_time - 0.01)
	assert(near_velocity.length() > 3.0 * far_velocity.length())
	var near_area := near_point.cross(near_velocity).length()
	var far_area := far_point.cross(far_velocity).length()
	assert(absf(near_area - far_area) < 0.001)
	pass


func comet_tails_keep_their_solar_orientation_test() -> void:
	var effect := new_effect()
	var comet := effect.comet
	assert(comet.ion != comet.dust)
	assert(comet.ion.get_shader_parameter("plasma"))
	assert(not comet.dust.get_shader_parameter("plasma"))
	for i in 96:
		var time := float(i) * SolarSystem.SolarComet.PERIOD / 96.0
		comet.advance(time, 0.25)
		if not comet.visible:
			continue
		assert(comet.basis.y.is_equal_approx(comet.position.normalized()))
		assert(is_equal_approx(comet.basis.determinant(), 1.0))
		var displacement := SolarSystem.SolarComet.orbital_position(time + 0.01) - comet.position
		assert(comet.basis.x.dot(displacement) < 0.0)
		assert(comet.ion.get_shader_parameter("state") == comet.dust.get_shader_parameter("state"))
	comet.advance(SolarSystem.SolarComet.PERIHELION_TIME + SolarSystem.SolarComet.PERIOD * 0.5, 0.0)
	assert(not comet.visible)
	comet.advance(SolarSystem.SolarComet.PERIHELION_TIME, 1.0)
	assert(comet.visible and is_equal_approx(comet.activity, 1.0))
	effect.free()
	pass


func satellites_and_eclipse_uniforms_follow_their_hosts_test() -> void:
	var effect := new_effect()
	var earth := effect.planets[2]
	var jupiter := effect.planets[4]
	assert(earth.satellites.size() == 1 and jupiter.satellites.size() == 4)
	assert(earth.body_material.get_shader_parameter("earth_surface") == SolarSystem.EARTH_SURFACE)
	assert(earth.body_material.get_shader_parameter("earth_lights") == SolarSystem.EARTH_LIGHTS)
	assert(earth.cloud_material.get_shader_parameter("noise_texture") == SolarSystem.EARTH_CLOUDS)
	for step in 12:
		effect.step_system(0.25)
		for host: SolarSystem.Planet in [earth, jupiter]:
			var centers: PackedVector4Array = host.body_material.get_shader_parameter("occluders")
			assert(host.body_material.get_shader_parameter("occluder_count") == host.satellites.size())
			if host == earth:
				assert(centers == host.cloud_material.get_shader_parameter("occluders"))
			var last_radius := host.radius
			var last_rate := INF
			for i in range(host.satellites.size()):
				var satellite := host.satellites[i]
				var center := Vector3(centers[i].x, centers[i].y, centers[i].z)
				var parent_center := effect.planet_position(host)
				assert(is_equal_approx(center.distance_to(parent_center), satellite.orbit))
				assert(is_equal_approx(centers[i].w, satellite.radius))
				assert(satellite.orbit - satellite.radius > last_radius and satellite.rate < last_rate)
				var shadow: PackedVector4Array = satellite.material.get_shader_parameter("occluders")
				assert(Vector3(shadow[0].x, shadow[0].y, shadow[0].z).is_equal_approx(parent_center))
				assert(is_equal_approx(shadow[0].w, host.radius))
				last_radius = satellite.orbit + satellite.radius
				last_rate = satellite.rate
	effect.free()
	pass
