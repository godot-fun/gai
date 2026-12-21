class_name EventHorizonTest

## Contract checks for the EVENT HORIZON visual effect: registration, the original page
## colours on torn pieces (no heat tint), audio removal, camera framing, the mini
## timeline and the Paczynski-Wiita pull direction.

const INFALL := EventHorizonPipeline.EventHorizonInfall
const EFFECT_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizon.gd"
const DEBRIS_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizonDebris.gd"
const SHARD_SHADER := "res://agent/views/visuals/event_horizon/eh_shard.gdshader"
const FINAL_SHADER := "res://agent/views/visuals/event_horizon/eh_final.gdshader"
const BLACKHOLE_SHADER := "res://agent/views/visuals/event_horizon/eh_blackhole.gdshader"
const PIPELINE_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizonPipeline.gd"
const BEAM_SHADER := "res://agent/views/visuals/event_horizon/eh_beam.gdshader"
const AUDIO_SCRIPT := "res://agent/views/visuals/event_horizon/EventHorizonAudio.gd"


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.EVENT_HORIZON)
	assert(effect != null)
	assert(effect.get_script() == EventHorizon)
	assert(effect is EventHorizon)
	effect.free()
	pass


static func showing_the_overlay_actually_shows_it_test() -> void:
	# The override must hand the show/hide over to the base contract: when `super` was
	# nested inside the hide branch, the overlay stayed invisible and the whole film never
	# reached the screen.
	var effect := VisualControl.create_effect(VisualControl.Type.EVENT_HORIZON)
	effect.set_visual_visible(true, false)
	assert(effect.visible)
	effect.set_visual_visible(false, false)
	assert(not effect.visible)
	effect.free()
	pass


static func preview_registers_effect_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(source.contains("VisualControl.Type.EVENT_HORIZON"))
	pass


static func stop_keeps_completion_film_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("film_pending = true"))
	assert(effect_source.contains("func on_agent_end(_session_id: int, _error_message: String) -> void:"))
	assert(effect_source.contains("var stop_requested := _error_message.strip_edges().begins_with(\"Stop\")"))
	assert(effect_source.contains("snapshot_refresh_pending = not stop_requested and snapshot_ready"))
	assert(effect_source.contains("if snapshot_refresh_pending:"))
	assert(effect_source.contains("capture_snapshot(true)"))
	assert(effect_source.contains("params.exposure = 1.05"))
	assert(not effect_source.contains("flash_k"))
	assert(not effect_source.contains("activation_exposure"))
	assert(not effect_source.contains("func start_clock()"))
	var end_start := effect_source.find("func on_agent_end(_session_id: int, _error_message: String) -> void:")
	var end_end := effect_source.find("## Agent events never drive", end_start)
	assert(end_start >= 0 and end_end > end_start)
	var end_block := effect_source.substr(end_start, end_end - end_start)
	assert(not end_block.contains("reset_instant()"))
	assert(effect_source.contains("pipeline.visible = pipeline_was_visible and view_wanted"))
	assert(effect_source.contains("view_wanted = false"))
	var preview_source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(preview_source.contains("AgentEvents.events.session_stop.emit(session_id, \"Stop.\")"))
	assert(not preview_source.contains("AgentEvents.events.agent_end.emit(session_id, \"Stop.\")"))
	pass


static func completion_film_waits_for_the_swallow_test() -> void:
	# The film runs to the end before the overlay is hidden: swallowing the page takes the
	# whole timeline, so the host must wait for the completion coroutine instead of fading
	# the effect out on the spot.
	var control_source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	var stop_start := control_source.find("func on_session_stop(session_id: int, error_message: String) -> void:")
	var stop_end := control_source.find("func on_turn_start", stop_start)
	assert(stop_start >= 0 and stop_end > stop_start)
	var stop_block := control_source.substr(stop_start, stop_end - stop_start)
	assert(stop_block.contains("await effect.on_agent_end(session_id, error_message)"))
	pass


static func render_quality_paths_are_bounded_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("scaler.sample(dt)"))
	var pipeline_source := FileAccess.get_file_as_string(PIPELINE_SCRIPT)
	assert(pipeline_source.contains("var universe_active := false"))
	assert(pipeline_source.contains("uni_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED"))
	assert(pipeline_source.contains("set_universe_active(effect_params.uni > 0.002)"))
	assert(pipeline_source.contains("if universe_active:"))
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	assert(debris_source.contains("beam_cap = maxi(1600, tier.particles * 2)"))
	pass


static func no_audio_remains_test() -> void:
	assert(not FileAccess.file_exists(AUDIO_SCRIPT))
	var source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(not source.contains("EventHorizonAudio"))
	assert(not source.contains("audio."))
	assert(not source.contains("sound_enabled"))
	assert(not source.contains("KEY_M"))
	pass


static func torn_pieces_keep_page_colours_test() -> void:
	var source := FileAccess.get_file_as_string(SHARD_SHADER)
	assert(source.contains("COLOR = vec4(tex.rgb * m, tex.a * m)"))
	assert(not source.contains("vec3(1.0, 0.42, 0.1)"))
	assert(not source.contains("red = vec3(1.0, g * g"))
	pass


static func shake_continues_into_flight_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The piece must leave from its shaken position instead of snapping back home.
	assert(source.contains("body[\"fly_start\"] = body[\"screen\"]"))
	assert(source.contains("body[\"fly_start\"] if body.has(\"fly_start\")"))
	pass


static func pieces_shrink_into_golden_rim_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The flying quad is scaled down by its remaining distance to the shadow…
	assert(source.contains("body[\"scale\"] = pow(clampf(shrink, 0.0, 1.0), 0.85)"))
	assert(source.contains("var outside := maxf(radius - shadow_px, 0.0)"))
	# …and hands over to golden light exactly at the rim, orbiting just outside it.
	assert(source.contains("shadow_px * (1.02 + pow(randf(), 1.6) * 2.6)"))
	assert(source.contains("Color(1.0, 0.5, 0.14)"))
	assert(source.contains("var pull := shadow_px * (2.2 + params.consume * 4.5) * (1.0 + 26.0 * collapse)"))
	pass


static func sparks_scatter_on_random_velocities_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# Fireworks, not orbits: every spark gets its own chaotic burst velocity and is drawn
	# along that velocity, so the field never settles into a rotating ring.
	assert(source.contains("var spin_sign := 1.0 if randf() < 0.62 else -1.0"))
	assert(source.contains("var burst := randf_range(120.0, 620.0)"))
	assert(source.contains("beam_vel[index] = direction * burst"))
	assert(source.contains("var direction := velocity / speed if speed > 0.5 else Vector2(1.0, 0.0)"))
	assert(source.contains("var length := clampf(beam_scale * 2.0 + speed * 0.075, 3.0, 92.0)"))
	# The swarm keeps filling the whole frame instead of hugging the photon ring.
	assert(source.contains("shadow_px * (1.02 + pow(randf(), 1.25) * 7.0)"))
	assert(source.contains("ambient_accum += dt * (14.0 + 2600.0 * pow(ring_energy, 2.0)) * (1.0 - collapse * 2.8)"))
	pass


static func pieces_stop_at_the_rim_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	assert(source.contains("var rim := maxf(shadow_px * 1.02, 6.0)"))
	assert(source.contains("radius = maxf(radius, rim)"))
	assert(source.contains("if state == St.FLY and (screen - bh_pos).length() <= shadow_px * 1.005:"))
	pass


static func rays_are_spindle_shaped_test() -> void:
	var source := FileAccess.get_file_as_string(BEAM_SHADER)
	# Longitudinally the ray is a spindle: zero at both tips, widest in the middle.
	assert(source.contains("float taper = sin(x * PI);"))
	assert(source.contains("float cross_section = max(pow(taper, 0.6), 0.06);"))
	assert(source.contains("float along = pow(taper, 0.9);"))
	pass


static func ring_grows_gradually_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# A ring density envelope eases toward the accretion climax and drives both the alpha
	# and the spawn rate, so the golden light goes from a few faint arcs to a dense ring.
	assert(source.contains("var ring_energy := 0.0"))
	assert(source.contains("ring_energy += (ring_target - ring_energy) * (1.0 - exp(-dt / 1.1))"))
	assert(source.contains("ambient_accum += dt * (14.0 + 2600.0 * pow(ring_energy, 2.0)) * (1.0 - collapse * 2.8)"))
	assert(source.contains("fade *= clampf(pow(ring_energy, 1.5) * 1.25, 0.02, 1.0)"))
	# Absorbed pieces queue their rays with staggered delays instead of spawning a block.
	assert(source.contains("var pending_rays: Array[Dictionary] = []"))
	assert(source.contains("pending_rays.append({"))
	assert(source.contains("var spread := lerpf(1.6, 0.35, ring_energy)"))
	pass


static func tremble_accelerates_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	assert(source.contains("func _update_shake(body: Dictionary, dt: float) -> void:"))
	# The rate and the amplitude both ramp steeply: a faint sway first, then a violent shake.
	assert(source.contains("var phase := float(body.get(\"shake_phase\", 0.0)) + dt * (0.6 + 7.5 * pow(energy, 2.2))"))
	assert(source.contains("var amp: float = pow(energy, 1.9) * (2.2 + 8.5 * force) * boost"))
	assert(source.contains("var sway := Vector2("))
	assert(source.contains("_update_shake(body, dt)"))
	# The tremble must never ease off before the element is released.
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(not effect_source.contains("{\"tremor\": 0.35}"))
	assert(effect_source.contains("master.set_value(params, {\"tremor\": 1.0}, 3.4)"))
	pass


static func camera_framing_test() -> void:
	var landscape := EventHorizonCamera.observatory_framing(16.0 / 9.0)
	assert(float(landscape["shift_x"]) > 0.0)
	var portrait := EventHorizonCamera.observatory_framing(9.0 / 16.0)
	assert(float(portrait["shift_y"]) > 0.0)
	var camera := EventHorizonCamera.new()
	camera.set_viewport(1280.0, 720.0)
	camera.set_lens(0.3)
	camera.orbit(29.0, 0.0, 0.0)
	assert(camera.shadow_radius_px() > 1.0)
	var projected := camera.project(Vector3.ZERO)
	assert(projected["front"])
	assert((projected["screen"] as Vector2).distance_to(Vector2(640.0, 360.0)) < 1.0)
	pass


static func banked_camera_projection_test() -> void:
	var camera := EventHorizonCamera.new()
	camera.set_viewport(1280.0, 720.0)
	camera.set_lens(0.3, 0.3, 0.03)
	for bank: float in [-8.0, 12.0, 47.0]:
		camera.orbit(12.0, 0.28, 0.65, deg_to_rad(bank))
		assert(is_zero_approx(camera.right.dot(camera.up)))
		assert(camera.right.cross(camera.up).is_equal_approx(-camera.fwd))
		var point := camera.unproject_to_sky_plane(342.0, 175.0)
		var projected := camera.project_fast(point.x, point.y, point.z)
		assert(Vector2(projected.x, projected.y).distance_to(Vector2(342.0, 175.0)) < 0.001)
		var edge := camera.target_screen() + Vector2.RIGHT * camera.shadow_radius_px()
		var ray := (camera.unproject_to_sky_plane(edge.x, edge.y) - camera.pos).normalized()
		assert(absf(camera.pos.cross(ray).length() - camera.critical_impact()) < 0.0001)
	pass


static func idle_orbit_holds_the_page_anchor_test() -> void:
	var effect := EventHorizon.new()
	for viewport: Vector2 in [Vector2(1920, 1080), Vector2(800, 800), Vector2(450, 800)]:
		effect.camera.set_viewport(viewport.x, viewport.y)
		effect.framing = EventHorizonCamera.observatory_framing(viewport.aspect())
		var anchor := effect.resting_bh()
		effect.params.observatory = 0.0
		effect.update_camera()
		var base_radius := effect.shadow_px
		var base_right := effect.camera.right
		effect.params.observatory = 1.0
		for clock: float in [0.0, 2.5, 12.0, 23.4, 3600.0]:
			effect.time = clock
			effect.disk_time = clock
			effect.update_camera()
			assert(effect.bh_px.distance_to(anchor) < 0.001)
			assert(effect.shadow_px > base_radius * 1.1 and effect.shadow_px < base_radius * 1.2)
			assert(not effect.camera.right.is_equal_approx(base_right))
			assert(effect.hot_pos.length() >= 3.0 and effect.hot_pos.length() <= 11.0)
			assert(is_zero_approx(effect.params.flash) and is_zero_approx(effect.params.shake))
	effect.free()
	pass


static func observer_radius(effect: EventHorizon, clock: float) -> float:
	effect.time = clock
	effect.disk_time = clock
	effect.update_camera()
	assert(effect.bh_px.distance_to(effect.resting_bh()) < 0.001)
	assert(effect.camera.pos.is_finite() and effect.camera.distance() > 6.0)
	return effect.shadow_px


static func observer_drops_toward_the_shadow_then_banks_away_test() -> void:
	var effect := EventHorizon.new()
	var camera := effect.camera
	for viewport: Vector2 in [Vector2(1920, 1080), Vector2(800, 800), Vector2(450, 800)]:
		camera.set_viewport(viewport.x, viewport.y)
		effect.framing = EventHorizonCamera.observatory_framing(viewport.aspect())
		var far_radius := observer_radius(effect, 0.0)
		var far_distance := camera.distance()
		var falling := observer_radius(effect, 6.15)
		assert(camera.rush > 0.9 and camera.swing > 0.0 and falling > far_radius * 1.3)
		var near_radius := observer_radius(effect, 7.6)
		var height := camera.pos.y
		assert(near_radius > far_radius * 2.6 and near_radius < far_radius * 3.0)
		assert(camera.distance() < far_distance * 0.4)
		var rising := observer_radius(effect, 9.63)
		assert(camera.lift > 0.9 and camera.pos.y > height * 2.0)
		assert(rising < near_radius and rising > far_radius)
		observer_radius(effect, 12.65)
		assert(camera.approach < 0.001 and camera.distance() > 0.99 * far_distance)
		var next := observer_radius(effect, 7.6 + INFALL.PERIOD[0])
		assert(camera.swing < 0.0 and next < near_radius * 0.8)
	effect.free()
	pass


static func foreground_travel_matches_shutter_speed_across_orbits_test() -> void:
	var camera := EventHorizonCamera.new()
	var period: float = INFALL.PERIOD[0]
	var wrap := EventHorizonCamera.FLIGHT_WRAP
	for start: float in [0.0, period * (wrap - 1.0), 86380.0]:
		camera.follow_infall(start, period, 1.0)
		var peak := 0.0
		for frame in range(1, 1441):
			var previous := camera.flight
			var depth := camera.approach
			camera.follow_infall(start + frame / 60.0, period, 1.0)
			var speed := fposmod(camera.flight.x - previous.x, wrap) * 60.0
			assert(camera.flight.is_finite() and camera.flight.x >= 0.0 and camera.flight.x < wrap)
			assert(speed > 0.018 and speed < 0.43)
			assert(absf(speed - 0.5 * (previous.y + camera.flight.y)) < 0.003)
			assert(absf(camera.approach - depth) < 0.01)
			peak = maxf(peak, speed)
		assert(peak > 0.4)
	pass


static func foreground_projection_tracks_resolution_and_disables_on_handover_test() -> void:
	var fall := INFALL.new()
	fall.build(null)
	var mesh := fall.boulders.multimesh
	var camera := EventHorizonCamera.new()
	camera.orbit(17.0, 0.12, 0.45, -0.32)
	camera.set_lens(0.25)
	camera.follow_infall(6.1, INFALL.PERIOD[0], 1.0)
	var anchor := Vector2(0.65, 0.485)
	for pixels: Vector2i in [Vector2i(1600, 900), Vector2i(800, 450)]:
		fall.update_capture(6.1, pixels, anchor, 0.24, 1.0, camera)
		assert(fall.flecks.visible and fall.boulders.visible and fall.boulders.multimesh == mesh)
		var material := fall.passage_material
		assert(material.get_shader_parameter("u_center") == Vector2(pixels) * anchor)
		assert(is_equal_approx(material.get_shader_parameter("u_shadow"), 0.24 * pixels.y))
		assert(is_equal_approx(material.get_shader_parameter("u_focus"), 2.0 * pixels.y))
		assert(is_equal_approx(material.get_shader_parameter("u_distance"), 17.0))
		assert(is_equal_approx(material.get_shader_parameter("u_bank"), -0.32))
		var flight: Vector4 = material.get_shader_parameter("u_flight")
		assert(flight == Vector4(camera.flight.x, camera.flight.y, camera.rush, camera.swing))
	fall.update_capture(6.1, Vector2i(800, 450), anchor, 0.24, 0.0, camera)
	assert(not fall.visible and not fall.flecks.visible and not fall.boulders.visible)
	camera.follow_infall(6.1, INFALL.PERIOD[0], 0.0)
	fall.update_capture(6.1, Vector2i(800, 450), anchor, 0.24, 1.0, camera)
	assert(fall.visible and not fall.flecks.visible and not fall.boulders.visible)
	fall.free()
	pass


static func quiet_idle_keeps_the_camera_still_test() -> void:
	var effect := EventHorizon.new()
	effect.framing = EventHorizonCamera.observatory_framing(16.0 / 9.0)
	effect.reduced_motion = true
	effect.phase = EventHorizon.Phase.IDLE
	effect._bake_started = true
	effect.update_camera()
	var right := effect.camera.right
	var eye := effect.camera.pos
	var radius := effect.shadow_px
	effect._process(0.1)
	assert(effect.disk_time > 0.0 and effect.disk_time < 0.1)
	assert(is_equal_approx(effect.params.idle_rate, 0.28))
	effect.time = 240.0
	effect.disk_time = 6.15
	effect.update_camera()
	assert(effect.camera.flight == Vector2.ZERO and is_zero_approx(effect.camera.rush))
	assert(effect.camera.right.is_equal_approx(right))
	assert(effect.camera.pos.is_equal_approx(eye))
	assert(is_equal_approx(effect.shadow_px, radius))
	effect.free()
	pass


static func reopening_idle_preserves_page_transparency_test() -> void:
	var effect := EventHorizon.new()
	effect.pipeline = EventHorizonPipeline.new()
	effect.add_child(effect.pipeline)
	effect.phase = EventHorizon.Phase.CROSSING
	effect.pipeline.fullscreen_mix = 1.0
	effect.finish_film()
	effect.set_visual_visible(true, false)
	assert(effect.phase == EventHorizon.Phase.IDLE)
	assert(is_zero_approx(effect.pipeline.fullscreen_mix))
	effect.free()
	pass


static func idle_releases_film_targets_test() -> void:
	var pipeline := EventHorizonPipeline.new()
	var debris := EventHorizonDebris.new()
	debris._ready()
	pipeline.attach_debris(debris)
	pipeline.configure(EventHorizonQuality.tiers()["low"])
	pipeline.build()
	var layers: Array[SubViewport] = [pipeline.trail_a, pipeline.trail_b, debris.front_color, debris.back_color, debris.front_glow, debris.back_glow]
	for layer in layers:
		assert(layer.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	pipeline.set_debris_active(true)
	for layer in layers:
		assert(layer.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	pipeline.trail_energy = 50
	pipeline.set_debris_active(false)
	assert(pipeline.trail_energy == 0)
	for layer in layers:
		assert(layer.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	pipeline.free()
	debris.free()
	pass


static func small_viewport_respects_the_tier_budget_test() -> void:
	var pipeline := EventHorizonPipeline.new()
	for name: String in EventHorizonQuality.tier_order():
		var spec := EventHorizonQuality.tiers()[name]
		pipeline.configure(spec)
		pipeline.resize_stage(Vector2(1280, 720))
		var reference := pipeline._world_resolution()
		pipeline.resize_stage(Vector2(450, 800))
		var small := pipeline._world_resolution()
		assert(small.x > int(450 * spec.world_scale) and small.x <= 450)
		assert(small.y <= 800 and small.x * small.y <= reference.x * reference.y)
		pipeline.set_world_scale(spec.min_world_scale)
		assert(pipeline.world_size == Vector2i(int(450 * spec.min_world_scale), int(800 * spec.min_world_scale)))
	pipeline.free()
	pass


static func tidal_orbit_repeats_only_after_the_tail_test() -> void:
	for i in INFALL.TRACKS:
		var period: float = INFALL.PERIOD[i]
		var start := INFALL.orbit(i, 0.0, 1.8)
		var next := INFALL.orbit(i, period, 1.8)
		assert(is_equal_approx(start.x, INFALL.OFFSET[i]) and is_equal_approx(start.x, next.x))
		assert(start.w * next.w < 0.0)
		var wrap := period * (1.0 - start.x / INFALL.ORBIT_END)
		assert(INFALL.orbit(i, wrap - 0.001, 1.8).x > 1.44)
		assert(INFALL.orbit(i, wrap + 0.001, 1.8).x < 0.001)
		for clock: float in [0.0, 2.5, 7.2, 11.6, 57.8, 3600.0, 86400.0]:
			var track := INFALL.orbit(i, clock, 1.8)
			assert(track.is_finite() and track.x >= 0.0 and track.x < INFALL.ORBIT_END)
			assert(track.z > 0.0 and absf(track.w) <= 1.0)
			assert(track == INFALL.orbit(i, clock, 1.8))
	pass


static func gravel_accelerates_without_reversing_at_orbit_boundaries_test() -> void:
	var previous := INFALL.gravel_motion(0.0, INFALL.OFFSET[0])
	var peak := 0.0
	for i in range(1, 1441):
		var clock := i / 60.0
		var motion := INFALL.gravel_motion(clock, INFALL.orbit(0, clock, 1.8).x)
		var speed := (motion.x - previous.x) * 60.0
		assert(speed > 0.75 and speed < 2.0)
		assert(motion.y >= 0.0 and motion.y <= 1.0)
		if motion.y > 0.95:
			assert(speed > 1.8)
		peak = maxf(peak, speed)
		previous = motion
	assert(peak > 1.9)
	pass


static func star_travel_crosses_orbits_and_clock_wraps_test() -> void:
	for start: float in [0.0, 1014.0, 86380.0]:
		var previous := INFALL.light_flow(start, INFALL.orbit(0, start, 1.8).x, 1.0)
		var peak := 0.0
		for i in range(1, 1441):
			var clock := start + i / 60.0
			var age := INFALL.orbit(0, clock, 1.8).x
			var flow := INFALL.light_flow(clock, age, 1.0)
			var speed := fposmod(flow.x - previous.x, INFALL.LIGHT_TRAVEL) * 60.0
			assert(flow.is_finite() and flow.x >= 0.0 and flow.x < INFALL.LIGHT_TRAVEL)
			assert(speed > 0.47 and speed < 2.65)
			assert(flow.y >= 0.0 and flow.y <= 1.0)
			assert(absf(previous.z - flow.z) < 0.002 and absf(previous.w - flow.w) < 0.001)
			var quiet := INFALL.light_flow(clock, age, 0.28)
			assert(is_equal_approx(quiet.y, flow.y * 0.28))
			assert(quiet.z == flow.z and quiet.w == flow.w)
			peak = maxf(peak, speed)
			previous = flow
		assert(peak > 2.5)
	pass


static func galaxy_passes_behind_the_hole_on_alternate_sides_test() -> void:
	var period: float = INFALL.PERIOD[0]
	var start := INFALL.light_flow(0.0, INFALL.OFFSET[0], 1.0)
	var next := INFALL.light_flow(period, INFALL.OFFSET[0], 1.0)
	assert(start.z < -0.30 and next.z > 0.11)
	var alignment: float = (INFALL.LIGHT_ALIGNMENT - INFALL.OFFSET[0]) / INFALL.ORBIT_END * period
	for i in 2:
		var clock := alignment + i * period
		var center := INFALL.light_flow(clock, INFALL.orbit(0, clock, 1.8).x, 1.0)
		assert(is_zero_approx(center.z) and is_equal_approx(center.w, 0.019))
		var before := INFALL.light_flow(clock - 1.0, INFALL.orbit(0, clock - 1.0, 1.8).x, 1.0)
		var after := INFALL.light_flow(clock + 1.0, INFALL.orbit(0, clock + 1.0, 1.8).x, 1.0)
		assert(before.z * after.z < 0.0)
	pass


static func lens_follows_idle_motion_and_switches_off_for_the_film_test() -> void:
	var pipeline := EventHorizonPipeline.new()
	pipeline.configure(EventHorizonQuality.tiers()["low"])
	pipeline.build()
	var camera := EventHorizonCamera.new()
	camera.set_viewport(1280.0, 720.0)
	camera.orbit(29.0, 0.129, 0.0)
	var center := Vector2(0.65, 0.485)
	var params := EventHorizonParams.new()
	params.idle_rate = 0.28
	params.observatory = 1.0
	var time := TAU * 100.0 + 5.4
	pipeline.infall.update_capture(time, pipeline.world_size, center, 0.17, 1.0)
	pipeline._update_blackhole(params, camera, center, 16.0 / 9.0, time, time, Vector3.ZERO)
	var clock: Vector2 = pipeline.bh_material.get_shader_parameter("u_light_clock")
	assert(clock.is_equal_approx(Vector2(5.4, 0.28)))
	var flow: Vector4 = pipeline.bh_material.get_shader_parameter("u_light_flow")
	assert(flow.is_equal_approx(INFALL.light_flow(time, pipeline.infall.capture_age(), 0.28)))
	assert(is_zero_approx(pipeline.bh_material.get_shader_parameter("u_film")))
	params.observatory = 0.0
	pipeline.infall.update_capture(time, pipeline.world_size, center, 0.17, 0.0)
	pipeline._update_blackhole(params, camera, center, 16.0 / 9.0, time, time, Vector3.ZERO)
	assert(pipeline.bh_material.get_shader_parameter("u_light_clock") == Vector2.ZERO)
	pipeline.free()
	pass


static func tidal_capture_survives_resizing_and_handover_test() -> void:
	var fall := INFALL.new()
	fall.build(null)
	var anchor := Vector2(0.65, 0.485)
	fall.update_capture(0.0, Vector2i(1600, 900), anchor, 0.15, 1.0)
	assert(fall.visible and not fall.nucleus.visible)
	assert(fall.tracks[0].z > fall.tracks[1].z and fall.tracks[0].z > fall.tracks[2].z)
	fall.update_capture(7.2, Vector2i(1600, 900), anchor, 0.15, 1.0)
	var wide := fall.tracks[0]
	assert(fall.nucleus.visible and cos(wide.y) < -0.9)
	fall.update_capture(7.2, Vector2i(450, 800), Vector2(0.5, 0.35), 0.07, 1.0)
	var tall := fall.tracks[0]
	assert(sin(tall.y) > 0.9 and tall.x == wide.x and tall.z == wide.z and tall.w == wide.w)
	for material in fall.materials:
		assert(material.get_shader_parameter("u_fall") == fall.tracks)
		assert(material.get_shader_parameter("u_center") == Vector2(225, 280))
		assert(is_equal_approx(material.get_shader_parameter("u_shadow"), 56.0))
	fall.update_capture(9.0, Vector2i(450, 800), anchor, 0.07, 0.0)
	assert(not fall.visible and is_zero_approx(fall.capture_age()))
	fall.update_capture(11.6, Vector2i(1600, 900), anchor, 0.15, 1.0)
	assert(fall.visible and not fall.nucleus.visible and is_equal_approx(fall.capture_age(), INFALL.OFFSET[0]))
	fall.free()
	pass


static func neighbouring_plates_share_a_fault_test() -> void:
	var cell := PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	var left := INFALL.cut(cell, Vector2.LEFT, Vector2.RIGHT)
	var right := INFALL.cut(cell, Vector2.RIGHT, Vector2.LEFT)
	assert(left.size() == 4 and right.size() == 4)
	assert(left[1] == right[0] and left[2] == right[3])
	var a := INFALL.fault_line(left)
	var b := INFALL.fault_line(right)
	for i in 5:
		assert(a[4 + i].distance_to(b[(16 - i) % 16]) < 0.00001)
	assert(not is_zero_approx(a[5].x))
	pass


static func idle_strand_budget_test() -> void:
	var pipeline := EventHorizonPipeline.new()
	pipeline.configure(EventHorizonQuality.tiers()["ultra"])
	pipeline.build()
	var loops := pipeline.flux_loops.multimesh
	var grains := pipeline.charged_grains.multimesh
	var fall := pipeline.infall
	var shell := fall.bodies.multimesh.mesh
	var layers: Array[MultiMeshInstance2D] = [fall.streams, fall.motes, fall.dust, fall.rocks, fall.flecks, fall.boulders]
	for layer in layers:
		assert(layer.multimesh.visible_instance_count == layer.multimesh.instance_count)
	assert(loops.visible_instance_count == loops.instance_count)
	assert(grains.visible_instance_count == grains.instance_count)
	pipeline.configure(EventHorizonQuality.tiers()["low"])
	assert(pipeline.flux_loops.multimesh == loops and pipeline.charged_grains.multimesh == grains)
	assert(loops.visible_instance_count > 0 and loops.visible_instance_count < loops.instance_count)
	assert(loops.visible_instance_count % EventHorizonPipeline.FLUX_GROUPS == 0)
	assert(pipeline.infall == fall and fall.bodies.multimesh.mesh == shell)
	assert(fall.bodies.multimesh.instance_count == INFALL.TRACKS)
	assert(fall.streams.multimesh.visible_instance_count % (INFALL.TRACKS * INFALL.STREAM_FAMILIES) == 0)
	for layer in layers:
		assert(layer.multimesh.visible_instance_count > 0)
		assert(layer.multimesh.visible_instance_count < layer.multimesh.instance_count)
	assert(grains.visible_instance_count > 0 and grains.visible_instance_count < grains.instance_count)
	pipeline.free()
	pass


static func reduced_motion_stabilizes_the_dive_test() -> void:
	var effect := EventHorizon.new()
	effect.framing = EventHorizonCamera.observatory_framing(16.0 / 9.0)
	effect.reduced_motion = true
	effect.update_camera()
	var right := effect.camera.right
	effect.params.frame = 0.0
	effect.params.observatory = 0.0
	effect.params.roll = 0.8
	effect.params.sky_reveal = 1.0
	effect.update_camera()
	assert(effect.camera.right.is_equal_approx(right))
	effect.reduced_motion = false
	effect.update_camera()
	assert(not effect.camera.right.is_equal_approx(right))
	effect.params.reset()
	assert(is_zero_approx(effect.params.sky_reveal))
	assert(is_zero_approx(effect.params.roll))
	effect.free()
	pass


static func timeline_tween_and_pause_test() -> void:
	var params := EventHorizonParams.new()
	var timeline := EventHorizonTimeline.new()
	timeline.property_tween(params, {"disk_bright": 2.0}, 1.0, 0.0, "linear")
	timeline.set_time(0.5)
	assert(is_equal_approx(params.disk_bright, 1.5))
	timeline.set_time(1.0)
	assert(is_equal_approx(params.disk_bright, 2.0))
	var paused := [false]
	timeline.pause_at(1.2, func() -> void: paused[0] = true)
	timeline.set_time(1.25)
	assert(paused[0])
	assert(timeline.is_paused())
	timeline.resume()
	assert(not timeline.is_paused())
	pass


static func gravity_field_pulls_inward_test() -> void:
	var params := EventHorizonParams.new()
	params.gravity = 1.0
	params.swirl = 1.0
	var camera := EventHorizonCamera.new()
	camera.set_viewport(1280.0, 720.0)
	camera.set_lens(0.3)
	camera.orbit(29.0, 0.13, 0.0)
	var field := EventHorizonPhysics.GravityField.new()
	field.set_frame(params, camera)
	field.accel(10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	assert(field.ax < 0.0)
	field.accel(-10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	assert(field.ax > 0.0)
	pass


static func embers_are_short_and_thick_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# Sparks are drawn along their velocity with a real width, not as long thin orbit arcs.
	assert(source.contains("var width := 1.1 + beam_scale * 0.85"))
	assert(source.contains("beam_tail[index] = randf_range(0.045, 0.12)"))
	pass


static func disk_breaks_into_filaments_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/event_horizon/eh_blackhole.gdshader")
	assert(source.contains("float streamers = textureLod"))
	assert(source.contains("float burst = u_burst"))
	assert(source.contains("float tongue = pow"))
	assert(source.contains("uniform float u_burst"))
	pass



static func swarm_grows_then_collapses_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The swarm is fed continuously, then the feed stops and every spark is reeled in.
	assert(source.contains("var collapse := 0.0"))
	assert(source.contains("collapse = clampf((params.consume - 0.45) / 0.55, 0.0, 1.0)"))
	assert(source.contains("if collapse < 0.35 and params.bh > 0.5 and params.eruption_age < 0.0:"))
	assert(source.contains("var pull := shadow_px * (2.2 + params.consume * 4.5) * (1.0 + 26.0 * collapse)"))
	assert(source.contains("velocity = velocity.lerp(unit * minf(velocity.dot(unit), 60.0)"))
	pass



static func sparks_fall_inside_the_shadow_test() -> void:
	var source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The sparks are swallowed at the singularity, not at the rim: they must be visible
	# falling across the black disc instead of vanishing at its edge.
	assert(source.contains("if distance < shadow_px * 0.04 or beam_life[index] >= beam_max_life[index]:"))
	assert(source.contains("var radius_fade := clampf((point.distance_to(bh_pos) / shadow_px) / 0.14, 0.0, 1.0)"))
	assert(not source.contains("if distance < shadow_px * 0.995"))
	pass



static func observatory_is_a_backdrop_not_a_lid_test() -> void:
	var final_source := FileAccess.get_file_as_string(FINAL_SHADER)
	# The overlay is premultiplied and only as opaque as the hole's own drawing: wherever the
	# observatory has nothing to show, the live page keeps its pixels, its text and its icons.
	assert(final_source.contains("render_mode blend_premul_alpha, unshaded;"))
	assert(final_source.contains("float cover = clamp(texture(world_tex, uv).a, 0.0, 1.0);"))
	assert(final_source.contains("cover = max(cover, clamp(lum * 2.4, 0.0, 1.0));"))
	assert(final_source.contains("float alpha = mix(cover, 1.0, clamp(u_fullscreen, 0.0, 1.0)) * clamp(u_cover, 0.0, 1.0);"))
	assert(final_source.contains("COLOR = vec4(col * alpha, alpha);"))
	assert(not final_source.contains("float observable ="))
	var pipeline_source := FileAccess.get_file_as_string(PIPELINE_SCRIPT)
	assert(pipeline_source.contains("func set_fullscreen(target: float, dt: float) -> void:"))
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("pipeline.set_fullscreen(0.0 if phase < Phase.ACCRETING else 1.0, dt)"))
	pass


static func no_opaque_sky_or_pointer_motion_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	# Lensed light shares the ray pass. The page is still the background.
	assert(not effect_source.contains("eh_stars.gdshader"))
	assert(not effect_source.contains("build_stars"))
	assert(not FileAccess.file_exists("res://agent/views/visuals/event_horizon/eh_stars.gdshader"))
	# The observatory is a fixed backdrop: nothing follows the pointer any more.
	assert(not effect_source.contains("func _input(event: InputEvent) -> void:"))
	assert(not effect_source.contains("mouse_position"))
	assert(not effect_source.contains("var parallax"))
	var bh_source := FileAccess.get_file_as_string(BLACKHOLE_SHADER)
	assert(not bh_source.contains("uniform sampler2D sky_tex"))
	assert(not bh_source.contains("eh_star_field("))
	# The shadow is a solid disc, never a hole-shaped window onto the page behind it.
	assert(bh_source.contains("COLOR = vec4(col, max(fg, absorbed));"))
	var pipeline_source := FileAccess.get_file_as_string(PIPELINE_SCRIPT)
	assert(not pipeline_source.contains("sky_a_texture"))
	assert(not pipeline_source.contains("u_sky_gain"))
	pass


static func painted_on_the_shared_overlay_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	# Like every other effect, the observatory is painted on the one shared overlay above the
	# interface and may cover what is behind it: no scene surgery, no reparenting into the
	# app, no per-effect hook in the host scenes.
	assert(not effect_source.contains("visual_backdrop"))
	assert(not effect_source.contains("reparent("))
	assert(not effect_source.contains("find_backdrop_host"))
	var app_scene := FileAccess.get_file_as_string("res://agent/Agent.tscn")
	assert(not app_scene.contains("visual_backdrop"))
	var preview_scene := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.tscn")
	assert(not preview_scene.contains("visual_backdrop"))
	pass


static func page_matter_stays_in_front_of_the_hole_test() -> void:
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# The interface is the front layer: text and icons leave the page over the black hole,
	# never behind it, so nothing of the app vanishes into the shadow.
	assert(debris_source.contains("front_color_node.points = piece_points"))
	assert(not debris_source.contains("back_color_node.points = piece_points"))
	var final_source := FileAccess.get_file_as_string("res://agent/views/visuals/event_horizon/eh_final.gdshader")
	assert(not final_source.contains("float debris_shadow = smoothstep(0.97, 1.07,"))
	assert(final_source.contains("vec4 front = texture(debris_front_tex, UV);"))
	pass


static func page_reads_in_front_while_it_waits_test() -> void:
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# A control that is still trembling is drawn as its own snapshot quad in the front
	# layer, on top of the black hole, from the first frame of the film.
	assert(debris_source.contains("if state != St.HOME and state != St.FLY:"))
	assert(debris_source.contains("var burn := 0.0"))
	assert(debris_source.contains("if state == St.FLY:\n\t\t\tburn = clampf("))
	pass


static func snapshot_refreshes_with_the_answer_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	# Normal completion refreshes after the overlay is hidden, so the page never flashes
	# between the agent event and the start of the film.
	assert(effect_source.contains("if not snapshot_ready:"))
	assert(effect_source.contains("var snapshot_refresh_pending := false"))
	assert(effect_source.contains("snapshot_ready = false"))
	assert(not effect_source.contains("snapshot_stale"))
	pass


static func pieces_dissolve_instead_of_popping_test() -> void:
	var debris_source := FileAccess.get_file_as_string(DEBRIS_SCRIPT)
	# What reaches the photon ring is a dissolving smear of page pixels, not an intact icon.
	assert(debris_source.contains("burn = clampf(1.0 - ((screen - bh_pos).length() / shadow_px - 1.0) / 2.4, 0.0, 1.0)"))
	assert(debris_source.contains("var color := Color(alpha, 0.0, float(body[\"seed\"]), burn * burn)"))
	assert(debris_source.contains("var tidal := clampf(1.0 - (radius - shadow_px) / (shadow_px * 2.2), 0.0, 1.0)"))
	pass


static func eruption_timing_and_replay_test() -> void:
	# Drive the actual director without a window, frame timing or GPU readback.
	var effect := EventHorizon.new()
	effect.site_root = effect
	effect.framing = EventHorizonCamera.observatory_framing(16.0 / 9.0)
	effect.snapshot_ready = true
	effect.debris = EventHorizonDebris.new()
	effect.debris.exclude_root = effect
	effect.add_child(effect.debris)
	effect.debris._ready()
	effect.reset_instant()
	for reduced: bool in [false, true]:
		effect.reduced_motion = reduced
		effect.destroy()
		assert(is_equal_approx(effect.params.observatory, 1.0))
		effect.timeline.set_time(1.15)
		assert(is_equal_approx(effect.params.observatory, 0.5))
		effect.timeline.set_time(2.3)
		assert(is_zero_approx(effect.params.observatory))
		effect.timeline.set_time(4.08)
		assert(is_equal_approx(effect.params.encounter, 0.0 if reduced else 0.5))
		assert(is_zero_approx(effect.params.sky_reveal))
		effect.timeline.set_time(11.8)
		assert(is_zero_approx(effect.params.eruption_age))
		assert(is_equal_approx(effect.params.eruption_strength, 0.35 if reduced else 1.0))
		effect.timeline.set_time(12.0)
		assert(is_zero_approx(effect.params.frame))
		assert(is_equal_approx(effect.params.dolly, 1.0 if reduced else 1.29))
		effect.timeline.set_time(16.4)
		assert(is_equal_approx(effect.params.tunnel_speed, 14.0))
		effect.reset_instant()
		assert(is_equal_approx(effect.params.observatory, 1.0))
		assert(effect.params.eruption_age < 0.0)
		assert(is_zero_approx(effect.params.encounter))
		assert(is_zero_approx(effect.params.sky_reveal))
	effect.free()
	pass


static func delayed_spark_geometry_test() -> void:
	var debris := EventHorizonDebris.new()
	debris.camera = EventHorizonCamera.new()
	debris.configure(EventHorizonQuality.tiers()["low"])
	debris._spawn_beam(0.1, 100.0, Color.WHITE, 1.0, 1.0)
	debris.beam_life[0] = -0.1
	debris._build_beam_geometry()
	assert(debris.beam_points.is_empty())
	debris.beam_life[0] = 0.5
	debris._build_beam_geometry()
	assert(debris.beam_points.size() == 4)
	assert(debris.beam_colors[0].a > 0.0)
	debris.free()
	pass


static func idle_params_test() -> void:
	var params := EventHorizonParams.new()
	assert(is_equal_approx(params.disk_bright, 1.0))
	assert(is_equal_approx(params.gravity, 0.0))
	params.gravity = 2.0
	params.idle_rate = 0.28
	params.reset()
	assert(is_equal_approx(params.idle_rate, 1.0))
	assert(is_equal_approx(params.gravity, 0.0))
	pass
