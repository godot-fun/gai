extends RefCounted


func flock_birds_use_dedicated_shader_renderer_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.create_bird_renderer()
	effect.on_agent_start(1)
	effect.update_bird_renderer()
	assert(effect.bird_instances != null)
	assert(effect.bird_instances.material is ShaderMaterial)
	assert(effect.bird_multimesh.visible_instance_count == Murmuration.START_BIRDS)
	assert(effect.bird_multimesh.use_colors)
	assert(effect.bird_multimesh.use_custom_data)
	assert(effect.flock_instances.multimesh.visible_instance_count == Murmuration.FLOCK_SIZE)
	assert(effect.flock_instances.multimesh.get_instance_transform_2d(1) == Transform2D.IDENTITY)
	assert(effect.flock_instances.get_parent() == effect.sky.view)
	assert(effect.sky.get_index() < effect.bird_instances.get_index())
	assert(effect.bird_instances.get_index() < effect.passage.get_index())
	effect.free()
	pass


func flock_companion_mesh_and_joints_follow_each_bird_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280, 720)
	effect.create_bird_renderer()
	effect.on_agent_start(1)
	var atlas := effect.atlas
	assert(atlas.batch.mesh == Murmuration.Sculpt.companion)
	assert(atlas.batch.mesh != Murmuration.Sculpt.shared)
	assert(atlas.batch.instance_count == Murmuration.MAX_BIRDS)
	assert(atlas.batch.visible_instance_count == effect.positions.size())
	assert(atlas.grid.x * atlas.grid.y >= atlas.batch.instance_count)
	assert(atlas.poses[0] != atlas.poses[4])
	var beat := atlas.poses[0].x
	effect.advance_animation(1.0 / 60.0, -Vector2.ONE)
	assert(atlas.poses[0].x > beat)
	for i in effect.positions.size():
		var track := atlas.poses[i * 4 + 3]
		assert(track.is_finite() and track.x == effect.tags[i])
		assert(is_equal_approx(track.z, effect.velocities[i].angle()))
		assert(track.w == effect.banks[i])
	effect.free()
	pass


func flock_start_before_layout_defers_drawing_test() -> void:
	var effect := Murmuration.new()
	effect.create_bird_renderer()
	effect.on_agent_start(1)
	assert(effect.bird_multimesh.visible_instance_count == 0)
	effect.size = Vector2(960, 540)
	effect.on_resized()
	assert(effect.bird_multimesh.visible_instance_count == Murmuration.START_BIRDS)
	assert(effect.sky.size == effect.size)
	effect.free()
	pass


func flock_tokens_hatch_birds_up_to_cap_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	assert(effect.positions.size() == Murmuration.START_BIRDS)
	for _index in range(400):
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_flock(1.0 / 60.0)
	assert(effect.positions.size() == Murmuration.MAX_BIRDS)
	assert(effect.velocities.size() == effect.positions.size())
	assert(effect.tags.size() == effect.positions.size())
	assert(effect.depths.size() == effect.positions.size())
	assert(effect.banks.size() == effect.positions.size())
	assert(effect.lanes.size() == effect.positions.size())
	assert(effect.distances.size() == effect.positions.size())
	effect.free()
	pass


func flock_speeds_stay_in_bounds_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	for _index in range(120):
		effect.step_flock(1.0 / 60.0)
	for velocity: Vector2 in effect.velocities:
		assert(velocity.length() >= Murmuration.MIN_SPEED - 0.01)
		assert(velocity.length() <= Murmuration.STREAM_SPEED * 1.6 + 0.01)
	effect.free()
	pass


func flock_grid_finds_close_neighbors_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.hatch(Vector2(100.0, 100.0), Vector2.RIGHT * 100.0, 0.5)
	effect.hatch(Vector2(110.0, 100.0), Vector2.RIGHT * 100.0, 0.5)
	effect.hatch(Vector2(900.0, 600.0), Vector2.LEFT * 100.0, 0.5)
	effect.build_grid()
	assert(effect.flock_force(0, Murmuration.COHESION_WEIGHT).x < 0.0)
	assert(effect.flock_force(2, Murmuration.COHESION_WEIGHT) == Vector2.ZERO)
	effect.free()
	pass


func flock_roosts_on_running_tools_and_flees_hawks_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	var anchor := SimulationEffect.tool_anchor("grep") * effect.size
	effect.hatch(anchor + Vector2(300.0, 0.0), Vector2.ZERO, 0.5)
	assert(effect.roost_force(0).x < 0.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.roosts.is_empty())
	assert(effect.hawks.size() == 1 and effect.hawks[0].z == 1.0)
	effect.positions[0] = anchor + Vector2(50.0, 0.0)
	assert(effect.hawk_force(0).x > 0.0)
	effect.free()
	pass


func flock_leaves_the_window_at_the_end_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	await effect.on_agent_end(1, "")
	assert(effect.leaving)
	for _index in range(600):
		effect.step_flock(1.0 / 60.0)
	assert(effect.count_visible() == 0)
	effect.free()
	pass


func flock_additional_roosts_keep_their_birds_until_release_test() -> void:
	var sites := Murmuration.Roosts.new()
	var first := Vector2(0.2, 0.3)
	var second := Vector2(0.8, 0.7)
	var third := Vector2(0.5, 0.5)
	var fourth := Vector2(0.4, 0.7)
	sites.assign([first, second, third, fourth, third], first, second)
	sites.advance(1.0)
	assert(sites.active and sites.nearby.size() == 4)
	assert(sites.circles[0].z == 1.0 and sites.circles[2] == Vector4.ZERO)
	var held := sites.circles[1]
	sites.assign([first, second, fourth], first, second)
	sites.advance(0.1)
	assert(sites.circles[0].z > 0.0 and sites.circles[0].z < 1.0)
	assert(sites.circles[1] == held)
	sites.assign([first, second], first, second)
	sites.advance(0.6)
	assert(not sites.active)
	sites.assign([first, second, fourth], first, second)
	sites.advance(0.2)
	assert(sites.active and sites.circles[0].z > 0.0)
	sites.reset()
	assert(not sites.active and sites.nearby.is_empty() and sites.pending.is_empty())
	pass


func flock_diving_swift_turns_continuously_during_departure_test() -> void:
	var passage := Murmuration.Passage.new()
	var flight := Murmuration.Flight.new()
	flight.reset(Vector2(590, 950), 3)
	flight.anchor = Vector2(430.7, 655.5)
	var lead := passage.swifts[0]
	for i in 39:
		var age := i / 60.0
		flight.clock = 0.73 + age
		flight.gathering = 1.0 - 0.84 * age
		var before := lead.position
		var heading := lead.rotation
		passage.fly(flight, age, Vector3.ZERO)
		if i > 0:
			assert(lead.position.distance_to(before) < 30.0)
			assert(absf(angle_difference(heading, lead.rotation)) < deg_to_rad(18.0))
	passage.free()
	pass


func flock_reasoning_folds_and_streaming_extends_the_course_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	for i in 60:
		effect.step_flock(1.0 / 30.0)
	var folded := effect.flight.reach
	var progress := effect.flight.progress
	assert(effect.flight.focus > 0.95 and effect.flight.heat == 0.0)
	for i in 60:
		effect.on_message_update(1, "streamed answer", OpenAiClient.STREAM_KIND_CONTENT)
		effect.step_flock(1.0 / 30.0)
	assert(effect.flight.heat > 0.95 and effect.flight.focus < 0.05)
	assert(effect.flight.reach > folded and effect.flight.progress > progress)
	effect.free()
	pass


func flock_wing_and_tail_records_match_the_near_flight_test() -> void:
	var flight := Murmuration.Flight.new()
	flight.reset(Vector2(1280, 720), 1)
	for i in 150:
		flight.advance(1.0 / 30.0, false, 0.0, Vector2.ZERO, Vector2.ZERO)
	assert(is_equal_approx(flight.glide, 1.0))
	var left := flight.location(flight.points, 0.0, Vector3.ZERO)
	var right := flight.location(flight.points, 1.0, Vector3.ZERO)
	var tail := flight.location(flight.points, 0.0, Vector3.BACK)
	var head := flight.location(flight.points, 1.0, Vector3.BACK)
	assert(right.x - left.x > flight.sky.x * 0.5 and tail.y - head.y > flight.sky.y * 0.4)
	flight.write_records()
	for row in Murmuration.Flight.ROWS:
		for i in Murmuration.Flight.SAMPLES:
			var point := flight.records.get_pixel(i, row)
			var velocity := flight.records.get_pixel(i, row + Murmuration.Flight.ROWS)
			var index := row * Murmuration.Flight.SAMPLES + i
			assert(Vector3(point.r, point.g, point.b).is_equal_approx(flight.points[index]))
			assert(Vector3(velocity.r, velocity.g, velocity.b).is_equal_approx(flight.speeds[index]))
	pass


func flock_pointer_and_tool_disturbances_settle_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	effect.advance_animation(1.0 / 30.0, Vector2(520, 330))
	assert(effect.breeze.z == 0.0)
	effect.advance_animation(1.0 / 30.0, Vector2(610, 330))
	assert(effect.breeze.z > 0.0)
	for i in 40:
		effect.scare(effect.size * 0.5, i % 2 == 0)
	assert(effect.hawks.size() == Murmuration.MAX_HAWKS)
	for i in 60:
		effect.advance_animation(1.0 / 30.0, Vector2(610, 330))
	assert(effect.hawks.is_empty() and effect.breeze.z < 0.001)
	effect.begin_departure("Stop..")
	assert(effect.hawks.is_empty())
	effect.on_agent_start(2)
	effect.begin_departure("connection lost")
	assert(effect.hawks.size() == 1)
	effect.free()
	pass


func flock_large_batches_enter_from_outside_and_turn_smoothly_test() -> void:
	var effect := Murmuration.new()
	effect.rng.seed = 203
	effect.size = Vector2(3840, 2160)
	effect.on_agent_start(1)
	for i in 24:
		effect.hatch_from_edge()
		var pos := effect.positions[-1]
		var margin := 32.0 * effect.flight.scale
		assert(pos.x < -margin or pos.x > effect.size.x + margin)
		assert((pos.x < 0.0) == (effect.velocities[-1].x > 0.0))
	effect.scare(effect.positions[0], true)
	for i in 60:
		var before := effect.velocities.duplicate()
		effect.step_flock(1.0 / 30.0)
		for j in before.size():
			var turn := before[j].angle_to(effect.velocities[j])
			assert(absf(turn) <= Murmuration.MAX_TURN_RATE / 30.0 + 0.0001)
			assert(absf(effect.banks[j]) <= 1.0)
	effect.free()
	pass


func flock_resizing_while_paused_preserves_heading_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(2)
	var speed := effect.flight.speeds[0]
	var elapsed := effect.flight.clock
	var old_sky := effect.flight.sky
	assert(not speed.is_zero_approx())
	effect.size = Vector2(460, 800)
	effect.on_resized()
	var scaled := effect.flight.speeds[0]
	var ratio := effect.flight.sky / old_sky
	assert(Vector2(scaled.x, scaled.y).is_equal_approx(Vector2(speed.x, speed.y) * ratio))
	assert(effect.flight.clock == elapsed)
	effect.free()
	pass


func flock_sunlight_and_close_pass_share_geometry_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1600, 900)
	effect.create_bird_renderer()
	effect.on_agent_start(1)
	var far := effect.flock_instances.multimesh
	assert(far.get_instance_transform_2d(far.instance_count - 1) == Transform2D.IDENTITY)
	assert(effect.sky.sun.get_child(0).multimesh == far)
	var reference := effect.passage.swifts[0].model.mesh
	assert(reference.get_surface_count() == 1)
	for swift in effect.passage.swifts:
		assert(swift.model.mesh == reference and swift.occluder.mesh == reference)
		assert(swift.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		swift.pose(1.4, 0.76, 0.22, 0.11, 0.42, 0.17)
		var high := swift.wingtip(1.0)
		swift.pose(4.4, 0.76, 0.22, 0.34, 0.42, 0.17)
		assert(high.is_finite() and high.distance_to(swift.wingtip(1.0)) > 1.0)
	assert(effect.sky.view.size == Vector2i(3200, 1800))
	effect.size = Vector2(5120, 2880)
	effect.on_resized()
	assert(effect.sky.view.size == Vector2i(7680, 4320))
	assert(effect.sky.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect.free()
	pass


func flock_trail_sample_times_are_independent_of_refresh_test() -> void:
	for fps: int in [20, 60, 144]:
		var trail := Murmuration.Trail.new(32, 1.0 / 48.0)
		for i in range(fps + 1):
			var t := float(i) / fps
			trail.record(t, Vector4(t, 1.0 - t, t * 0.1, 1.0), t)
		assert(trail.active)
		for j in range(1, 32):
			var expected := 1.0 - j / 48.0
			assert(is_equal_approx(trail.sample(j).x, expected))
			assert(is_equal_approx(trail.pressure(j), expected))
		trail.record(2.0, Vector4.ONE, 0.0)
		assert(not trail.active and trail.sample(14) == Vector4.ONE)
		trail.record(0.0, Vector4.ZERO, 1.0)
		assert(trail.active and trail.sample(29) == Vector4.ZERO)
	pass


func flock_cursor_reentry_and_warps_do_not_cut_the_sky_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1440, 810)
	effect.create_bird_renderer()
	effect.on_agent_start(1)
	for i in 9:
		effect.advance_animation(1.0 / 60.0, Vector2(130 + i * 28, 330))
	assert(effect.wind_path.active and effect.breeze.z > 0.6)
	assert(effect.sky.draft.visible)
	effect.advance_animation(1.0 / 60.0, Vector2(1320, 60))
	assert(not effect.wind_path.active and not effect.sky.draft.visible)
	effect.advance_animation(1.0 / 60.0, Vector2(1260, 96))
	assert(effect.wind_path.active)
	effect.advance_animation(1.0 / 60.0, -Vector2.ONE)
	effect.advance_animation(1.0 / 60.0, Vector2(270, 160))
	assert(not effect.wind_path.active and effect.breeze.z == 0.0)
	assert(not effect.sky.draft.visible)
	effect.free()
	pass


func flock_success_can_interrupt_a_duet_without_overwriting_it_test() -> void:
	var effect := Murmuration.new()
	effect.size = Vector2(1440, 810)
	effect.create_bird_renderer()
	effect.on_agent_start(1)
	var duet := effect.flight.duet
	effect.flight.clock = duet.MIDPOINT
	effect.advance_animation(1.0 / 60.0, -Vector2.ONE)
	assert(duet.weight > 0.99)
	effect.begin_departure("")
	assert(effect.completed)
	var pair := duet.poses.slice(0, 4 * duet.STRIDE)
	duet.ascend(0.68, effect.flight.sky, effect.flight.top, 0)
	var first := duet.ascent
	duet.ascend(0.68, effect.flight.sky, effect.flight.top, 1)
	assert(duet.poses.slice(0, 4 * duet.STRIDE) == pair)
	assert(is_equal_approx(first.x + duet.ascent.x, effect.size.x))
	assert(is_equal_approx(first.y, duet.ascent.y))
	for i in 40:
		effect.advance_animation(1.0 / 30.0, -Vector2.ONE)
		for vector in duet.poses:
			assert(vector.is_finite())
	assert(duet.ascent.y < effect.flight.top)
	for error: String in ["Stop.", "Stop..", "Stop...", "connection lost"]:
		effect.on_agent_start(1)
		assert(not effect.completed)
		effect.begin_departure(error)
		assert(not effect.completed and effect.hawks.is_empty() == VisualEffect.is_user_stop(error))
	effect.free()
	pass


func flock_duet_wingtips_remain_inside_the_sky_test() -> void:
	var duet := Murmuration.Flight.Duet.new()
	var period := Murmuration.Flight.GLIDE_INTERVAL
	for sky: Vector2 in [Vector2(580, 970), Vector2(960, 960), Vector2(1600, 860), Vector2(2560, 1024)]:
		var visible := Rect2(Vector2(0, 46), sky)
		for i in 41:
			var t := duet.MIDPOINT - 2.5 + i / 8.0
			duet.sample(t, period, sky, 46.0, i % 2, 0.0)
			assert(is_equal_approx(duet.weight, 1.0))
			for trail in duet.trails:
				assert(visible.has_point(Vector2(trail.x, trail.y)))
				assert(visible.has_point(Vector2(trail.z, trail.w)))
	var now := duet.trails[0]
	duet.sample(duet.MIDPOINT + 2.5 + duet.SPACING, period, Vector2(2560, 1024), 46.0, 0, 0.0)
	assert(duet.trails[2].is_equal_approx(now))
	pass


func flock_sustained_tool_interrupts_the_duet_and_releases_test() -> void:
	var flight := Murmuration.Flight.new()
	flight.reset(Vector2(1280, 720), 1)
	flight.clock = flight.duet.MIDPOINT - 1.4
	var anchor := Vector2(713, 410)
	for i in 39:
		flight.advance(1.0 / 30.0, false, 0.0, anchor, anchor)
	assert(flight.duet.weight == 0.0 and flight.gathering == 1.0)
	for i in 3:
		flight.orbit_time = 7.28 + i * 9.0
		flight.sample(0.0)
		assert(is_equal_approx(flight.orbit_form[i], 1.0))
		for point in flight.points:
			assert(point.is_finite())
	for i in 39:
		flight.advance(1.0 / 30.0, false, 0.0, Vector2.ZERO, Vector2.ZERO)
	assert(flight.duet.weight > 0.99 and flight.gathering == 0.0)
	assert(flight.orbit_form == Vector3.ZERO)
	pass
