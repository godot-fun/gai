static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SHELLS)
	assert(effect is Shells)
	effect.free()
	pass


## One loop is one mass-loss period, so the phase wraps and every shell keeps the same shape.
func phase_wraps_one_loop_period_test() -> void:
	var effect := make_effect()
	assert(is_equal_approx(effect.phase, 0.0))
	effect.step(Shells.LOOP_SECONDS * 0.25)
	assert(is_equal_approx(effect.phase, 0.25))
	effect.step(Shells.LOOP_SECONDS * 0.9)
	assert(is_equal_approx(effect.phase, 0.15))
	effect.free()
	pass


## The shader must build every shell from its own age, which is what makes the loop seamless.
func shader_derives_shells_from_age_test() -> void:
	var source: String = Shells.SHELLS_SHADER.code
	assert(source.contains("float age = k + phase;"))
	assert(source.contains("if (k > shell_number)"))
	assert(source.contains("smoothstep(0.0, 0.8, age)"))
	assert(source.contains("1.0 - smoothstep(0.7, 1.0, life)"))
	pass


## The reference renders in a y-up texture space; without the flip the whole nebula is mirrored.
static func nebula_is_flipped_into_godot_uv_test() -> void:
	var source: String = Shells.SHELLS_SHADER.code
	assert(source.contains("vec2 uv = vec2(UV.x, 1.0 - UV.y);"))
	# A tool anchor arrives as viewport UV, so its jet has to be converted in the same space.
	assert(source.contains("vec2(spot.x - 0.5, 0.5 - spot.y)"))
	pass


## Every constant of the reference shell rule survives the port.
static func shader_keeps_the_reference_rule_test() -> void:
	var source: String = Shells.SHELLS_SHADER.code
	assert(source.contains("float age = k + phase;"))
	assert(source.contains("vec2 offset = 0.008 * age"))
	# The bend of the ring is the reference's 0.14, widened slightly by the load on the run.
	assert(source.contains("float bend = 0.14 + 0.06 * activity;"))
	assert(source.contains("warp(direction * 1.3 + age * 0.3, vec2(0.0)) - 0.5)"))
	assert(source.contains("float width = 0.012 + 0.02 * life;"))
	assert(source.contains("float birth = smoothstep(0.0, 0.8, age);"))
	assert(source.contains("float death = 1.0 - smoothstep(0.7, 1.0, life);"))
	assert(source.contains("exp(-pow(radius / 0.42, 3.0))"))
	assert(source.contains("smoothstep(0.12, 0.75, density)"))
	pass


## Dark themes keep the reference swatches untouched; a neon floor would pink the crimson.
func palette_matches_the_reference_test() -> void:
	var effect := make_effect()
	effect.update_theme_presentation()
	if ThemeColor.is_dark_theme():
		assert(effect.shell_material.get_shader_parameter("shell_cold") == Shells.SHELL_COLD_COLOR)
		assert(effect.shell_material.get_shader_parameter("spark_tint") == Shells.HOT_CORE_COLOR)
	else:
		# On paper the same swatches are compressed into the ink band instead.
		assert(effect.shell_material.get_shader_parameter("shell_cold") == VisualColor.ink_color(Shells.SHELL_COLD_COLOR, 0.0, 1.2, 0.68))
	effect.free()
	pass


## A new run draws its own star, so two runs never share the same nebula.
func agent_start_draws_a_fresh_seed_test() -> void:
	var effect := make_effect()
	assert(effect.nebula_seed >= float(Shells.SEED_MIN))
	assert(effect.nebula_seed <= float(Shells.SEED_MAX))
	assert(is_equal_approx(effect.nebula_seed, floorf(effect.nebula_seed)))
	effect.on_agent_start(1)
	assert(effect.nebula_seed >= float(Shells.SEED_MIN) and effect.nebula_seed <= float(Shells.SEED_MAX))
	assert(is_equal_approx(effect.phase, 0.0))
	assert(effect.spots.is_empty())
	effect.free()
	pass


## Streaming thickens the gas and the pressure decays on its own once the reply stops.
func streaming_pressure_builds_and_decays_test() -> void:
	var effect := make_effect()
	effect.on_message_update(1, "a sentence of the reply", OpenAiClient.STREAM_KIND_CONTENT)
	var streamed := effect.activity
	assert(streamed > 0.0)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.activity, streamed))
	effect.step(1.0 / 60.0)
	assert(effect.activity < streamed)
	effect.step(10.0)
	assert(is_equal_approx(effect.activity, 0.0))
	effect.free()
	pass


## Tokens can arrive in bursts. Only the eased pressure should reach the shock fronts.
func pressure_eases_and_resets_test() -> void:
	var effect := make_effect()
	effect.on_turn_start(1)
	assert(is_zero_approx(effect.pressure))
	effect.step(1.0 / 60.0)
	assert(effect.pressure > 0.0 and effect.pressure < effect.activity)
	effect.apply_shader_state()
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("activity"), effect.pressure))
	effect.on_agent_start(2)
	assert(is_zero_approx(effect.pressure))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_seed"), effect.nebula_seed))
	effect.free()
	pass


## At 144 Hz, discarding the remainder would only give 28 gas updates per second.
func gas_keeps_fractional_frame_time_test() -> void:
	var effect := make_effect()
	var updates := 0
	for index in range(144):
		effect.nebula_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		effect._process(1.0 / 144.0)
		if effect.nebula_viewport.render_target_update_mode == SubViewport.UPDATE_ONCE:
			updates += 1
	assert(updates == int(Shells.NEBULA_FRAMES_PER_SECOND))
	effect.free()
	pass


## The gas shell and falling plasma must not stall on alternate frames
## while the full-resolution camera keeps moving.
func gas_follows_the_camera_in_flight_test() -> void:
	var effect := make_effect()
	for seconds: float in [33.0, 43.0, 55.0, 58.0, 60.0, 65.0, 76.0, 81.0, 83.5, 89.0, 95.0, 102.5, 107.5, 111.5, 120.0, 124.0, 133.0, 137.5, 142.0, 157.0, 166.0]:
		effect.star_time = seconds
		effect.nebula_age = 0.0
		for index in 60:
			effect.nebula_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
			effect._process(1.0 / 60.0)
			assert(effect.nebula_viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
			assert(effect.shell_material.get_shader_parameter("camera_path") == effect.composite_material.get_shader_parameter("camera_path"))
	assert(is_equal_approx(Shells.gas_interval(Shells.JOURNEY_SECONDS + 3.0), 1.0 / Shells.NEBULA_FRAMES_PER_SECOND))
	assert(is_equal_approx(Shells.gas_interval(Shells.JOURNEY_SECONDS + 67.0), 1.0 / Shells.FLIGHT_FRAMES_PER_SECOND))
	effect.free()
	pass


## Finishing a message churns the gas a little harder and throws nothing at the centre: any extra
## brightness there would read as a regular blink rather than as the rhythm of the shells.
func message_complete_never_brightens_the_core_test() -> void:
	var effect := make_effect()
	var before := effect.activity
	effect.on_message_complete(1, OpenAiUsage.new())
	assert(effect.activity > before)
	assert(effect.spots.is_empty())
	# Nothing in the gas pass can pulse the emission any more.
	var source: String = Shells.SHELLS_SHADER.code
	assert(not source.contains("flare"))
	assert(source.contains("shell_hue * density * 0.95"))
	assert(not Shells.SHELLS_SHADER.code.contains("EMISSION_GAIN = 1.15"))
	effect.free()
	pass


## Each tool call throws its jet at that tool's own anchor and merges with its own repeat.
func tool_call_throws_one_jet_per_anchor_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "a", "bash", {})
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(SimulationEffect.tool_anchor("bash")))
	effect.step(1.0)
	effect.on_tool_execution_start(1, "b", "bash", {})
	assert(effect.spots.size() == 1)
	assert(is_equal_approx(effect.spots[0].age, 0.0))
	effect.free()
	pass


## A failing tool shifts the nebula to the error tint and scatters extra jets.
func failing_tool_tints_the_nebula_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "call", "grep", {})
	var failed := AgentToolResult.new()
	failed.is_error = true
	effect.on_tool_execution_end(1, "call", "grep", failed)
	assert(is_equal_approx(effect.failure_tint, 1.0))
	assert(effect.spots.size() == 4)
	assert(effect.spots[0].returning)
	effect.step(1.0)
	assert(effect.failure_tint < 1.0)
	effect.free()
	pass


## A tool that was never seen starting still gets its jet when its result arrives.
func tool_result_without_start_still_throws_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.new())
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(SimulationEffect.tool_anchor("read")))
	effect.free()
	pass


## Jets expand and expire, so a long run never keeps yesterday's tools lit.
func jets_expire_and_stay_capped_test() -> void:
	var effect := make_effect()
	for index in range(Shells.MAX_SPOTS + 4):
		effect.spawn_spot(Vector2(0.05 + 0.07 * float(index), 0.5), 1.0)
	assert(effect.spots.size() == Shells.MAX_SPOTS)
	effect.step(Shells.SPOT_LIFE_SECONDS + 0.1)
	assert(effect.spots.is_empty())
	effect.free()
	pass


## The shader receives the loop phase, the seed and the jets through one parameter push.
func shader_state_is_pushed_test() -> void:
	var effect := make_effect()
	effect.nebula_seed = 42.0
	effect.on_tool_execution_start(1, "call", "write", {})
	effect.apply_shader_state()
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("seed"), 42.0))
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("phase"), effect.phase))
	assert(effect.shell_material.get_shader_parameter("spot_count") == 1)
	var shapes: PackedVector4Array = effect.shell_material.get_shader_parameter("spot_shape")
	assert(shapes.size() == Shells.MAX_SPOTS)
	assert(Vector2(shapes[0].x, shapes[0].y).is_equal_approx(SimulationEffect.tool_anchor("write")))
	effect.free()
	pass


## The sky is a full-resolution field in the composite, drifting and twinkling on its own clock,
## with many more stars than the single layer the reference drew inside the gas pass.
func star_field_lives_in_the_composite_test() -> void:
	assert(not Shells.SHELLS_SHADER.code.contains("starfield"))
	var source: String = Shells.COMPOSITE_SHADER.code
	assert(source.contains("star_layer"))
	assert(source.contains("STAR_DRIFT"))
	assert(source.contains("star_time * (0.25 + gate * 1.6)"))
	# Every depth layer drifts at its own speed, so the field has parallax.
	assert(source.contains("star_time * STAR_DRIFT * depth"))
	pass


## The sky keeps its own clock: it never jumps when the nebula loop wraps, and restarts per run.
func star_clock_advances_and_resets_test() -> void:
	var effect := make_effect()
	effect.step(1.5)
	assert(is_equal_approx(effect.star_time, 1.5))
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.star_time, 0.0))
	effect.free()
	pass


## The composite receives the sky clock and seed every frame; light themes switch the sky off.
func star_state_is_pushed_test() -> void:
	var effect := make_effect()
	effect.nebula_seed = 42.0
	effect.star_time = 12.5
	effect.apply_star_state()
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_time"), 12.5))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_seed"), 42.0))
	effect.update_theme_presentation()
	var expected := Shells.DARK_STAR_STRENGTH if ThemeColor.is_dark_theme() else 0.0
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_strength"), expected))
	effect.free()
	pass


## The nebula is added over the screen on dark themes and blended in as ink on light ones.
func theme_presentation_picks_the_blend_test() -> void:
	var effect := make_effect()
	effect.update_theme_presentation()
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("glow_gain"), Shells.DARK_GLOW_GAIN))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("ink_strength"), Shells.LIGHT_INK_STRENGTH))
	var source: String = Shells.COMPOSITE_SHADER.code
	# The composite keeps the screen and only adds the emission, which keeps the chat legible.
	assert(source.contains("hint_screen_texture"))
	assert(source.contains("screen + emission"))
	assert(source.contains("nebula.rgb + stars"))
	assert(source.contains("mix(screen, nebula.rgb"))
	effect.free()
	pass


## The gas is several hundred noise samples per pixel, so it runs offscreen at a fraction of the
## window size and never touches the screen; only the cheap composite reads it.
func gas_runs_offscreen_at_a_fraction_of_the_window_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1000.0, 800.0)
	effect.update_render_size()
	assert(effect.nebula_viewport.size == Vector2i(750, 600))
	assert(effect.nebula_surface.size == Vector2(750.0, 600.0))
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("render_size").x, 750.0))
	assert(not Shells.SHELLS_SHADER.code.contains("hint_screen_texture"))
	assert(Shells.SHELLS_SHADER.code.contains("blend_disabled"))
	effect.free()
	pass


## Keep landscape and portrait renders within the same budget at high DPI.
func gas_respects_pixel_budget_test() -> void:
	var effect := make_effect()
	for window_size: Vector2 in [Vector2(3840, 2160), Vector2(2160, 3840), Vector2(5120, 1440)]:
		effect.size = window_size
		effect.update_render_size()
		var pixels := effect.nebula_viewport.size
		assert(pixels.x * pixels.y <= Shells.NEBULA_PIXEL_BUDGET)
		assert(absf(Vector2(pixels).aspect() - window_size.aspect()) < 0.01)
		assert(effect.composite_material.get_shader_parameter("render_size") == window_size)
	effect.free()
	pass


## Timing samples follow actual gas submissions, independently of the
## display clock. A single slow frame should not cause a resize.
func gas_resolution_follows_sustained_gpu_load_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(3840, 2160)
	effect.update_render_size()
	var base := effect.nebula_viewport.size
	assert(base == Vector2i(1440, 810))
	for i in Shells.TIMING_WINDOW * 2:
		effect.sample_gas_time(0.0)
	effect.sample_gas_time(80.0)
	for i in Shells.TIMING_WINDOW - 1:
		effect.sample_gas_time(3.0)
	assert(effect.nebula_viewport.size == base)
	for i in Shells.TIMING_WINDOW * 9:
		effect.sample_gas_time(3.0)
	assert(effect.nebula_viewport.size == Vector2i(effect.size))
	assert(is_equal_approx(effect.ejecta_material.get_shader_parameter("particle_scale"), effect.size.y / base.y))
	effect.size = Vector2(5120, 2880)
	effect.update_render_size()
	var pixels := effect.nebula_viewport.size
	assert(pixels.x * pixels.y <= Shells.MAX_GAS_PIXELS)
	for i in Shells.TIMING_WINDOW * 8:
		effect.sample_gas_time(14.0)
	assert(is_equal_approx(effect.gas_quality, Shells.MIN_QUALITY))
	assert(effect.nebula_viewport.size.x < base.x)
	assert(effect.ejecta_material.get_shader_parameter("render_size") == effect.nebula_surface.size)
	assert(effect.composite_material.get_shader_parameter("render_size") == effect.size)
	effect.free()
	pass


## An immediate tool result keeps the outgoing path intact until the knot hits the anchor.
func fast_tool_result_waits_for_impact_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "call", "read", {})
	effect.step(Shells.FLIGHT_SECONDS * 0.25)
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.new())
	effect.apply_shader_state()
	var shapes: PackedVector4Array = effect.shell_material.get_shader_parameter("spot_shape")
	assert(effect.spots.size() == 1)
	assert(is_equal_approx(shapes[0].z, -Shells.FLIGHT_SECONDS * 0.75))
	assert(shapes[0].w < 0.0)
	effect.step(Shells.FLIGHT_SECONDS)
	effect.apply_shader_state()
	shapes = effect.shell_material.get_shader_parameter("spot_shape")
	assert(is_equal_approx(shapes[0].z, Shells.FLIGHT_SECONDS * 0.25))
	effect.free()
	pass


## The 3D wind does not restart with each short shell cycle. Only a full
## precession returns to the same pose. Both GPU passes must agree on it.
func wind_and_ejecta_share_precession_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	effect.step(Shells.LOOP_SECONDS)
	effect.apply_shader_state()
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material]:
		assert(is_zero_approx(layer.get_shader_parameter("phase")))
		assert(is_equal_approx(layer.get_shader_parameter("precession_phase"), 0.25))
		assert(is_equal_approx(layer.get_shader_parameter("seed"), effect.nebula_seed))
	effect.step(Shells.PRECESSION_SECONDS - Shells.LOOP_SECONDS)
	effect.apply_shader_state()
	assert(is_zero_approx(effect.shell_material.get_shader_parameter("precession_phase")))
	effect.step(4.0)
	effect.on_agent_start(2)
	assert(is_zero_approx(effect.ejecta_material.get_shader_parameter("precession_phase")))
	effect.free()
	pass


## All instances sample the same immutable volume. Ejecta are drawn inside
## the gas target so they respect the screen-space text mask and theme.
func volume_and_ejecta_resources_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1280, 720)
	effect.update_render_size()
	effect.update_theme_presentation()
	var volume: ImageTexture3D = effect.shell_material.get_shader_parameter("turbulence")
	assert(volume == Shells.volume_texture())
	assert(volume.get_depth() == Shells.VOLUME_SIZE)
	assert(effect.ejecta.get_parent() == effect.nebula_viewport)
	var ordinary := Shells.EJECTA_COUNT + Shells.DUST_COUNT
	assert(effect.ejecta.multimesh.instance_count == ordinary + Shells.TRACER_COUNT)
	assert(effect.ejecta.multimesh.visible_instance_count == ordinary)
	assert(effect.ejecta_material.get_shader_parameter("wind_count") == Shells.EJECTA_COUNT)
	assert(effect.ejecta_material.get_shader_parameter("tracer_start") == ordinary)
	assert(effect.ejecta.multimesh.get_instance_transform_2d(ordinary - 1) == Transform2D.IDENTITY)
	assert(effect.ejecta.multimesh.get_instance_transform_2d(ordinary) == Transform2D.IDENTITY)
	assert(effect.ejecta.multimesh.get_instance_transform_2d(ordinary + Shells.TRACER_COUNT - 1) == Transform2D.IDENTITY)
	assert(effect.composite_material.get_shader_parameter("turbulence") == volume)
	assert(effect.ejecta.visible == ThemeColor.is_dark_theme())
	assert(effect.ejecta_material.get_shader_parameter("render_size") == effect.nebula_surface.size)
	effect.free()
	pass


## The trip enters the 0.57-unit gas volume and clears the growing star
## at every point. Portrait comes in a little higher to keep the arch visible.
static func camera_traverses_the_cloud_test() -> void:
	var duration := Shells.JOURNEY_SECONDS
	var aspect := 16.0 / 9.0
	var start := Shells.camera_at(0.0, aspect)
	var crossing := Shells.camera_at(43.5, aspect)
	var radius := Shells.radii_at(crossing.w).x
	assert(start.x > 0.57)
	assert(crossing.x > radius and crossing.x < 1.02 * radius)
	assert(Shells.camera_at(43.5, 9.0 / 16.0).x > crossing.x)
	assert(Shells.camera_at(duration, aspect).is_equal_approx(start))
	for ratio: float in [aspect, 9.0 / 16.0, 1.0, 32.0 / 9.0]:
		var previous := start
		var attitude := Shells.attitude_at(start)
		for frame in range(1, int(duration * 10.0) + 1):
			var seconds := frame / 10.0
			var pose := Shells.camera_at(seconds, ratio)
			var orientation := Shells.attitude_at(pose)
			assert(pose.is_finite() and orientation.is_finite())
			assert(pose.x > Shells.radii_at(pose.w).x)
			if seconds <= Shells.PRECESSION_SECONDS:
				assert(absf(pose.x - previous.x) < 0.012)
				assert(absf(orientation.x - attitude.x) < 0.012)
			else:
				assert(absf(log(pose.x / previous.x)) < 0.095)
				assert(absf(orientation.x - attitude.x) < 0.023)
			assert(absf(pose.y - previous.y) < 0.01 and absf(pose.z - previous.z) < 0.01)
			assert(absf(orientation.y - attitude.y) < 0.045)
			assert(absf(orientation.z - attitude.z) < 0.012 and absf(angle_difference(attitude.w, orientation.w)) < 0.08)
			previous = pose
			attitude = orientation
	pass


## The camera crosses the arch's meridian while pointed along the tangent,
## then overtakes the inner and outer gas layers before turning back.
static func arch_and_blast_crossings_test() -> void:
	for aspect: float in [16.0 / 9.0, 9.0 / 16.0]:
		var approach := Shells.attitude_at(Shells.camera_at(37.0, aspect))
		var crossing := Shells.attitude_at(Shells.camera_at(43.5, aspect))
		var departure := Shells.attitude_at(Shells.camera_at(47.0, aspect))
		assert(approach.x < -0.18 and is_zero_approx(crossing.x) and departure.x > 0.10)
		assert(crossing.y > 1.2 and crossing.y < PI * 0.5)
		var inside := Shells.camera_at(64.0, aspect)
		var outside := Shells.camera_at(68.0, aspect)
		assert(inside.x < Shells.radii_at(inside.w).y * 0.821)
		assert(outside.x > Shells.radii_at(outside.w).y * 1.108)
		assert(is_equal_approx(Shells.attitude_at(inside).w, PI))
		assert(is_equal_approx(Shells.attitude_at(outside).w, PI))
		assert(is_equal_approx(Shells.attitude_at(Shells.camera_at(80.0, aspect)).w, TAU))
	pass


## The giant shrinks to its compact core before the advancing front
## is launched. Remnants from the previous cycle survive the time wrap.
static func core_collapse_and_remnant_test() -> void:
	var duration := Shells.JOURNEY_SECONDS
	var launch := Shells.BREAKOUT_SECONDS
	var giant := Shells.radii_at((launch - 1.0) / duration)
	var core := Shells.radii_at((launch - 0.05) / duration)
	var front := Shells.radii_at(launch / duration)
	assert(giant.x > 90.0 * core.x)
	assert(is_equal_approx(front.x, core.x))
	assert(front.y > front.x and front.y < giant.x * 0.1)
	var previous := front.y
	for second in range(1, int(Shells.PRECESSION_SECONDS - launch) + 1):
		var cycle := (launch + second) / duration
		var radius := Shells.radii_at(cycle).y
		assert(radius > previous)
		previous = radius
	var orbit := Shells.radii_at(102.0 / duration)
	assert(is_equal_approx(orbit.y, previous) and is_equal_approx(orbit.x, Shells.CORE_RADIUS))
	var before := Shells.radii_at(1.0 - 0.000001)
	var after := Shells.radii_at(0.000001)
	assert(before.distance_to(after) < 0.00001)
	pass


## The wave must overtake the lens while it still faces the star. The
## next crossing is in the opposite direction, looking out into space.
static func shock_overtakes_camera_before_turn_test() -> void:
	for aspect: float in [16.0 / 9.0, 1.0, 9.0 / 16.0]:
		var crossings := 0
		var inside := false
		for frame in range(1, 15 * 60):
			var seconds := Shells.BREAKOUT_SECONDS + frame / 60.0
			var camera := Shells.camera_at(seconds, aspect)
			var reached := camera.x < Shells.radii_at(camera.w).y
			if reached == inside:
				continue
			inside = reached
			crossings += 1
			var yaw := Shells.attitude_at(camera).w
			if inside:
				assert(seconds > 58.25 and seconds < 58.75)
				assert(is_zero_approx(yaw))
			else:
				assert(seconds > 64.0 and seconds < 68.0)
				assert(is_equal_approx(yaw, PI))
		assert(crossings == 2 and not inside)
		assert(is_equal_approx(Shells.attitude_at(Shells.camera_at(77.0, aspect)).w, TAU))
	pass


## The camera crosses the remnant, orbits outside the crust, then
## climbs back through the same gas wall to the original view.
static func remnant_dive_and_clearance_test() -> void:
	for aspect: float in [16.0 / 9.0, 9.0 / 16.0, 1.0, 32.0 / 9.0]:
		var previous := Shells.camera_at(Shells.PRECESSION_SECONDS, aspect)
		var wall := Shells.radii_at(previous.w).y
		var crossings := 0
		var closest := previous.x
		assert(previous.x > wall)
		for frame in range(1, int((Shells.JOURNEY_SECONDS - Shells.PRECESSION_SECONDS) * 60.0) + 1):
			var seconds := Shells.PRECESSION_SECONDS + frame / 60.0
			var camera := Shells.camera_at(seconds, aspect)
			if (camera.x < wall) != (previous.x < wall):
				crossings += 1
				assert(camera.x < wall if crossings == 1 else camera.x > wall)
			assert(camera.x > Shells.CORE_RADIUS * 3.1)
			closest = minf(closest, camera.x)
			previous = camera
		assert(closest < 3.7 * Shells.CORE_RADIUS and crossings == 2)
		assert(previous.is_equal_approx(Shells.camera_at(0.0, aspect)))
		var orbit := Shells.pulsar_at(Shells.JOURNEY_SECONDS - Shells.PRECESSION_SECONDS)
		assert(is_zero_approx(angle_difference(orbit.y, 0.0)))
	pass


## Sample the same sightline as the shaders. Each pole must pass
## through the lens once, with time to see the beam on both sides.
static func both_magnetic_poles_cross_the_lens_test() -> void:
	var inside := false
	var hits := 0
	var dwell := 0
	var previous_spin := Shells.pulsar_at(0.0).z
	for frame in range(1, int((Shells.REVEAL_SECONDS - Shells.PRECESSION_SECONDS) * 60.0)):
		var age := frame / 60.0
		var camera := Shells.camera_at(Shells.PRECESSION_SECONDS + age, 16.0 / 9.0)
		var latitude := Shells.attitude_at(camera).x
		var path := Shells.pulsar_at(age)
		var axis := Shells.magnetic_axis(path.z)
		var eye := Vector3(-sin(path.y) * cos(latitude), sin(latitude), cos(path.y) * cos(latitude))
		var alignment := eye.dot(axis)
		assert(axis.is_normalized() and eye.is_normalized())
		assert(path.z > previous_spin and path.z - previous_spin < 0.19)
		previous_spin = path.z
		var in_beam := absf(alignment) > cos(0.065) and camera.x < 18.0 * Shells.CORE_RADIUS
		if in_beam and not inside:
			hits += 1
			dwell = 0
		if in_beam:
			dwell += 1
		elif inside:
			assert(dwell >= 5 and dwell < 20)
		if age == Shells.NORTH_PASS or age == Shells.SOUTH_PASS:
			assert(in_beam)
			assert(alignment > 0.99999 if age == Shells.NORTH_PASS else alignment < -0.99999)
		inside = in_beam
	assert(hits == 2 and not inside)
	pass


func pulsar_render_layers_share_the_same_axis_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1280, 720)
	effect.update_render_size()
	for seconds: float in [94.5, 103.42, 112.0, 115.5, Shells.JOURNEY_SECONDS + 103.42]:
		effect.star_time = seconds
		effect.render_nebula()
		var age := fposmod(seconds, Shells.JOURNEY_SECONDS) - Shells.PRECESSION_SECONDS
		var expected := Shells.pulsar_at(age)
		var exposure: float = effect.composite_material.get_shader_parameter("angular_exposure")
		assert(exposure > 0.0 and exposure < 0.05)
		assert(is_equal_approx(exposure, Shells.pulsar_at(age + Shells.SHUTTER_SECONDS).z - expected.z))
		for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
			var path: Vector3 = layer.get_shader_parameter("pulsar_path")
			var pole: Vector3 = layer.get_shader_parameter("magnetic_axis")
			assert(path.distance_to(expected) < 0.00005)
			assert(pole.distance_to(Shells.magnetic_axis(expected.z)) < 0.00005)
			assert(is_equal_approx(layer.get_shader_parameter("stellar_cycle"), 1.0))
			assert(is_equal_approx(layer.get_shader_parameter("blast_age"), Shells.PRECESSION_SECONDS - Shells.BREAKOUT_SECONDS))
	effect.on_agent_start(2)
	assert(is_zero_approx(effect.composite_material.get_shader_parameter("angular_exposure")))
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
		assert(layer.get_shader_parameter("pulsar_path") == Vector3(-Shells.PRECESSION_SECONDS, 0.0, 0.0))
		assert(is_zero_approx(layer.get_shader_parameter("stellar_cycle")))
	effect.free()
	pass


## The inspiral accelerates continuously without stepping the orbit
## frame by frame. The elongated surfaces first touch at 138 seconds.
static func binary_inspiral_test() -> void:
	var duration := Shells.CONTACT_SECONDS - Shells.REVEAL_SECONDS
	var start := Shells.binary_at(0.0)
	var previous := start
	var invariant := pow(start.y, 3.0) * start.w * start.w
	for frame in range(1, int(duration * 60.0) + 1):
		var orbit := Shells.binary_at(frame / 60.0)
		assert(orbit.is_finite() and orbit.y < previous.y)
		assert(orbit.w > previous.w and orbit.z > previous.z)
		assert(is_equal_approx(pow(orbit.y, 3.0) * orbit.w * orbit.w, invariant))
		var angular_step := (orbit.z - previous.z) * 60.0
		assert(absf(angular_step - 0.5 * (orbit.w + previous.w)) < 0.001)
		var strain := pow(Shells.CONTACT_DISTANCE / orbit.y, 2.62)
		var extent := (1.0 + 0.20 * strain) + (0.91 + 0.17 * strain)
		assert(orbit.y > extent if orbit.x < 0.0 else is_equal_approx(orbit.y, extent))
		previous = orbit
	assert(is_zero_approx(previous.x) and is_equal_approx(previous.y, Shells.CONTACT_DISTANCE))
	assert(previous.z - start.z > 5.0 * TAU and previous.w > start.w * 10.0)
	for frame in range(1, 61):
		var orbit := Shells.binary_at(duration + frame / 60.0)
		assert(orbit.y >= 0.0 and orbit.y <= previous.y)
		assert(orbit.w < previous.w and orbit.z >= previous.z)
		previous = orbit
	assert(is_zero_approx(previous.y))
	pass


## Project both centres through the same inclined lens as the GPU.
## The companion sweeps in from outside the frame, then both stars
## remain inside it through contact, including on narrow displays.
static func companion_reveal_and_framing_test() -> void:
	for aspect: float in [16.0 / 9.0, 1.0, 9.0 / 16.0, 32.0 / 9.0]:
		var focal := 1.13 / (1.45 * lerpf(1.0, 0.78, smoothstep(0.9, 1.45, aspect)) * maxf(1.0, 0.63 / aspect))
		var entered := false
		for frame in range(0, int((Shells.CONTACT_SECONDS - Shells.REVEAL_SECONDS) * 60.0) + 1):
			var age := frame / 60.0
			var seconds := Shells.REVEAL_SECONDS + age
			var camera := Shells.camera_at(seconds, aspect)
			var attitude := Shells.attitude_at(camera)
			var orbit := Shells.binary_at(age)
			var longitude := Shells.pulsar_at(seconds - Shells.PRECESSION_SECONDS).y
			var angle := orbit.z - longitude
			var shift := 0.46 * smoothstep(0.0, 6.0, age)
			for index in 2:
				var offset := (shift - index) * orbit.y
				var depth := camera.x / Shells.CORE_RADIUS - offset * cos(angle) * cos(attitude.x)
				var projected := Vector2(-sin(angle), -cos(angle) * sin(attitude.x)).rotated(-attitude.z)
				projected = projected * (offset * focal / depth) + Vector2(camera.y, camera.z)
				var margin := minf(aspect * 0.5 - absf(projected.x), 0.5 - absf(projected.y))
				assert(depth > 1.21)
				if index == 1 and frame == 0:
					assert(margin < -0.91 * focal / depth)
				if index == 1 and margin > 0.0:
					entered = true
				if index == 0 or age >= 5.5:
					assert(margin > 1.21 * focal / depth)
		assert(entered)
	pass


## Plasma, tidal tracers and both stars must agree on the moment of
## contact even after a seek or when only the display pass advances.
func binary_clock_is_shared_and_resets_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1920.0, 1080.0)
	effect.update_render_size()
	for seconds: float in [114.0, 119.5, 132.0, 137.99, 138.0, 138.24, 146.0, 159.0, Shells.JOURNEY_SECONDS + 138.0]:
		effect.star_time = seconds
		effect.render_nebula()
		var expected := Shells.binary_at(fposmod(seconds, Shells.JOURNEY_SECONDS) - Shells.REVEAL_SECONDS)
		for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
			var current: Vector4 = layer.get_shader_parameter("binary_orbit")
			assert(current.is_equal_approx(expected))
		effect.step(1.0 / 120.0)
		effect.apply_star_state()
		assert(effect.composite_material.get_shader_parameter("binary_orbit") != expected)
		assert(effect.ejecta_material.get_shader_parameter("binary_orbit") == expected)
	effect.on_agent_start(1)
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
		var initial: Vector4 = layer.get_shader_parameter("binary_orbit")
		assert(is_equal_approx(initial.x, -Shells.CONTACT_SECONDS))
	effect.free()
	pass


static func merger_pullback_and_loop_test() -> void:
	for aspect: float in [16.0 / 9.0, 9.0 / 16.0]:
		var previous := Shells.camera_at(Shells.CONTACT_SECONDS, aspect)
		for frame in range(1, int((Shells.JOURNEY_SECONDS - Shells.CONTACT_SECONDS) * 60.0) + 1):
			var pose := Shells.camera_at(Shells.CONTACT_SECONDS + frame / 60.0, aspect)
			var time := Shells.CONTACT_SECONDS + frame / 60.0
			if time <= Shells.FLYBY[0].x or time > 180.0:
				assert(pose.x >= previous.x)
			else:
				assert(pose.x <= previous.x)
			assert(absf(log(pose.x / previous.x)) < 0.01)
			previous = pose
		assert(previous.is_equal_approx(Shells.camera_at(0.0, aspect)))
		assert(Shells.attitude_at(previous).is_equal_approx(Vector4.ZERO))
		for seconds: float in [114.0, 128.6, 137.7, 138.1, 157.0, 166.0, 180.0, 198.0]:
			var second_pass := Shells.camera_at(Shells.JOURNEY_SECONDS + seconds, aspect)
			assert(second_pass.is_equal_approx(Shells.camera_at(seconds, aspect)))
	pass


## The critical ray tends to r = 1.5. Nearby rays either reach the
## horizon or escape. In the weak field the bend tends to 2/b.
static func capture_and_escape_test() -> void:
	const Rays := Shells.LightBending
	var mid := Rays.COLUMNS >> 1
	var far := Rays.COLUMNS - 1
	assert(is_zero_approx(Rays.impact_at(0)))
	assert(is_equal_approx(Rays.impact_at(mid), Rays.CRITICAL))
	var values := PackedFloat32Array()
	values.resize(Rays.COLUMNS * (Rays.ANGLE_STEPS + 2))
	for column in [mid - 11, mid, mid + 11, far - 60, far]:
		Rays.trace(values, column, Rays.impact_at(column))
	var last := Rays.COLUMNS * (Rays.ANGLE_STEPS + 1)
	assert(is_equal_approx(values[last + mid - 11], Rays.impact_at(mid - 11)))
	assert(absf(Rays.CRITICAL / values[last + mid] - 1.5) < 0.001)
	assert(is_zero_approx(values[last + mid + 11]))
	assert(values[mid + 11] < Rays.ANGLE_SPAN and values[mid + 11] > TAU)
	assert(values[mid + 11] > values[far - 60] and values[far - 60] > values[far])
	for column in [far - 60, far]:
		var deflection := values[column] - PI
		assert(absf(0.5 * deflection * Rays.impact_at(column) - 1.0) < 0.025)
	pass


## Recover the direction derivative independently from the cached
## positions. The integral of the ray equation is constant up to the
## absorbing or escaping endpoint, even at the radial turning point.
static func ray_orbit_invariant_test() -> void:
	const Rays := Shells.LightBending
	var values := PackedFloat32Array()
	values.resize(Rays.COLUMNS * (Rays.ANGLE_STEPS + 2))
	var count := 0
	for column in range(510, Rays.COLUMNS, 43):
		var impact := Rays.impact_at(column)
		Rays.trace(values, column, impact)
		for step in range(1, Rays.ANGLE_STEPS, 7):
			var i := (step + 1) * Rays.COLUMNS + column
			var q := values[i]
			var next := values[i + Rays.COLUMNS]
			if next >= impact - 0.000001 or next <= 0.0:
				break
			var speed := (next - values[i - Rays.COLUMNS]) / (2.0 * Rays.ANGLE_STEP)
			assert(absf(speed * speed + q * q * (1.0 - q / impact) - 1.0) < 0.0004)
			count += 1
	assert(count > 500)
	pass


static func ejecta_crossing_and_disk_clearance_test() -> void:
	for aspect: float in [16.0 / 9.0, 1.0, 9.0 / 16.0]:
		for seconds: float in [148.5, 155.0]:
			var age := seconds - Shells.CONTACT_SECONDS
			var expansion := 0.5 * (age - 4.0 + sqrt((age - 4.0) * (age - 4.0) + 0.81))
			var extent := (0.63 + 1.35 * age) * exp(0.134 * expansion)
			var ratio := Shells.camera_at(seconds, aspect).x / (Shells.CORE_RADIUS * extent)
			assert(ratio > 1.55 if seconds == 148.5 else ratio < 0.31)
		var previous := 145.9
		for frame in range(146 * 60, 201 * 60):
			var seconds := frame / 60.0
			var aim := Shells.alignment_time(seconds)
			assert(aim > previous)
			previous = aim
			var camera := Shells.camera_at(seconds, aspect)
			var horizon := Shells.horizon_at(seconds, camera.x)
			assert(horizon.y > 5.37 and horizon.is_finite())
			if horizon.z > 0.0:
				assert(sin(Shells.attitude_at(camera).x) > 0.053)
			if seconds < Shells.SHADOW_SECONDS or seconds >= 200.0:
				assert(is_zero_approx(horizon.z))
		var closest := Shells.camera_at(180.0, aspect)
		assert(closest.x / Shells.SCHWARZSCHILD_RADIUS < 7.4)
	pass


static func background_stars_cross_the_optical_axis_test() -> void:
	for centre: float in [164.6, 190.5]:
		var star := Vector3(-0.11, -0.177, -1.0) if centre < 180.0 else Vector3(-0.86243, -0.488, -0.04915)
		for delta: float in [-2.0, 0.0, 2.0]:
			var time := centre + delta
			var camera := Shells.camera_at(time, 16.0 / 9.0)
			var latitude := Shells.attitude_at(camera).x
			var longitude := Shells.pulsar_at(time - Shells.PRECESSION_SECONDS).y
			var sight := Vector3(sin(longitude) * cos(latitude), -sin(latitude), -cos(longitude) * cos(latitude))
			var angle := sight.angle_to(star.normalized())
			assert(angle < 0.016 if delta == 0.0 else angle > 0.042)
			assert(is_equal_approx(Shells.horizon_at(time, camera.x).z, 1.0))
	pass


func light_paths_are_shared_across_passes_and_runs_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1920, 1080)
	assert(not effect.paths_bound)
	for seconds: float in [153.5, 164.6, 180.0, 190.5, Shells.JOURNEY_SECONDS + 180.0]:
		effect.star_time = seconds
		effect.render_nebula()
		var time := fposmod(seconds, Shells.JOURNEY_SECONDS)
		var expected := Shells.horizon_at(time, Shells.camera_at(time, effect.size.aspect()).x)
		for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
			var horizon: Vector3 = layer.get_shader_parameter("horizon_path")
			assert(horizon.is_equal_approx(expected))
		assert(effect.shell_material.get_shader_parameter("light_paths") == Shells.LightBending.texture())
		assert(effect.composite_material.get_shader_parameter("light_paths") == Shells.LightBending.texture())
	effect.star_time = 196.0
	effect.render_nebula()
	assert(effect.ejecta.multimesh.visible_instance_count == Shells.EJECTA_COUNT + Shells.DUST_COUNT)
	effect.on_agent_start(1)
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
		var initial: Vector3 = layer.get_shader_parameter("horizon_path")
		assert(is_zero_approx(initial.z) and is_equal_approx(initial.x, -Shells.RETURN_SECONDS))
	effect.free()
	pass


func foreground_particles_follow_the_flight_test() -> void:
	var effect := make_effect()
	for seconds: float in [36.0, 43.5, 56.5, 58.5, 65.0, 94.5, 103.0, 112.0, 120.5, 134.0, 138.3, 148.0, 159.0]:
		effect.star_time = seconds
		effect.render_nebula()
		assert(effect.ejecta.multimesh.visible_instance_count == -1)
	effect.on_agent_start(1)
	assert(effect.ejecta.multimesh.visible_instance_count == Shells.EJECTA_COUNT + Shells.DUST_COUNT)
	effect.free()
	pass


## Gas, ejecta and photosphere agree when a gas frame is drawn. Between
## updates the photosphere tracks the camera independently at display rate.
func camera_uniforms_follow_their_render_clocks_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1280, 720)
	effect.update_render_size()
	effect.step(35.0)
	effect.render_nebula()
	var expected := Shells.camera_at(35.0, effect.size.aspect())
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
		var camera: Vector4 = layer.get_shader_parameter("camera_path")
		assert(camera.is_equal_approx(expected))
		assert(layer.get_shader_parameter("camera_attitude") == Shells.attitude_at(expected))
		assert(layer.get_shader_parameter("stellar_radii") == Shells.radii_at(expected.w))
		assert(is_equal_approx(layer.get_shader_parameter("blast_age"), 35.0 - Shells.BREAKOUT_SECONDS))
	effect.step(1.0 / 120.0)
	effect.apply_star_state()
	assert(effect.composite_material.get_shader_parameter("camera_path") != expected)
	assert(effect.shell_material.get_shader_parameter("camera_path") == expected)
	effect.star_time = Shells.JOURNEY_SECONDS + Shells.BREAKOUT_SECONDS + 3.5
	effect.render_nebula()
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
		assert(is_equal_approx(layer.get_shader_parameter("blast_age"), 3.5))
	effect.on_agent_start(1)
	assert(effect.composite_material.get_shader_parameter("camera_path") == Shells.camera_at(0.0, effect.size.aspect()))
	for layer: ShaderMaterial in [effect.shell_material, effect.ejecta_material, effect.composite_material]:
		assert(is_equal_approx(layer.get_shader_parameter("blast_age"), -Shells.BREAKOUT_SECONDS))
	effect.free()
	pass


## The gas only re-renders on demand: the composite keeps showing the last texture in between.
func gas_renders_on_demand_test() -> void:
	var effect := make_effect()
	effect.nebula_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	effect.render_nebula()
	assert(effect.nebula_viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	effect.free()
	pass


static func locale_has_the_label_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_shells\""))
	pass


## Run the actual preview scene so chapter keys and slow motion exercise
## the same camera, gas and particle clocks as interactive playback.
func preview_transport_test() -> void:
	const Preview := preload("res://agent/test/visual/shells/ShellsPreview.gd")
	var scene := preload("res://agent/test/visual/shells/ShellsPreview.tscn")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var preview := scene.instantiate() as Preview
	tree.root.add_child(preview)
	var effect := preview.effect
	assert(effect.star_time == Preview.MERGER and effect.ejecta.visible)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_SPACE
	preview._unhandled_key_input(key)
	assert(not effect.is_processing())
	key.keycode = KEY_0
	preview._unhandled_key_input(key)
	assert(effect.star_time == Shells.CONTACT_SECONDS)
	for layer: ShaderMaterial in [effect.composite_material, effect.shell_material, effect.ejecta_material]:
		var orbit: Vector4 = layer.get_shader_parameter("binary_orbit")
		assert(is_zero_approx(orbit.x) and is_equal_approx(orbit.y, Shells.CONTACT_DISTANCE))
	key.keycode = KEY_LEFT
	preview._unhandled_key_input(key)
	assert(is_equal_approx(effect.star_time, Shells.CONTACT_SECONDS - Preview.FRAME))
	key.keycode = KEY_1
	preview._unhandled_key_input(key)
	assert(effect.star_time == 0.0 and effect.phase == 0.0)
	for shortcut: Key in Preview.ENCOUNTERS:
		key.keycode = shortcut
		preview._unhandled_key_input(key)
		assert(is_equal_approx(effect.star_time, Preview.ENCOUNTERS[shortcut]))
		assert(not effect.is_processing())
	key.keycode = KEY_7
	preview._unhandled_key_input(key)
	assert(effect.star_time == Preview.BEAM)
	key.keycode = KEY_S
	preview._unhandled_key_input(key)
	key.keycode = KEY_SPACE
	preview._unhandled_key_input(key)
	assert(effect.is_processing())
	effect._process(Preview.FRAME)
	assert(is_equal_approx(effect.star_time - Preview.BEAM, Preview.FRAME / 8.0))
	assert(is_zero_approx(effect.nebula_age))
	key.keycode = KEY_L
	preview._unhandled_key_input(key)
	assert(is_equal_approx(effect.star_time, Preview.ENCOUNTERS[KEY_L] - 2.0))
	preview.free()
	pass


func make_effect() -> Shells:
	var effect := Shells.new()
	effect.build_surface()
	return effect
