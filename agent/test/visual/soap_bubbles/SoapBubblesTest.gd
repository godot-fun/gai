func start_blows_rising_bubbles_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	assert(effect.bubbles.size() == 6)
	var layers := PackedInt32Array([0, 0, 0])
	for bubble: SoapBubbles.Bubble in effect.bubbles:
		assert(bubble.velocity.y < 0.0)
		layers[bubble.depth] += 1
	assert(layers == PackedInt32Array([2, 2, 2]))
	effect.free()
	pass


func stream_spawns_within_cap_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 312
	effect.on_agent_start(1)
	for _index in range(200):
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
		effect.step_bubbles(1.0 / 60.0)
	assert(effect.bubbles.size() == SoapBubbles.MAX_BUBBLES and effect.bubbles.size() == 12)
	effect.free()
	pass


func tool_bubble_inflates_and_pops_on_success_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	var bubble := effect.find_bubble("t1")
	assert(bubble != null)
	assert(bubble.target_radius == SoapBubbles.TOOL_RADIUS)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("fine"))
	assert(bubble.pop >= 0.0)
	assert(effect.find_bubble("t1") == null)
	for _index in range(30):
		effect.step_bubbles(1.0 / 60.0)
	assert(not effect.bubbles.has(bubble))
	effect.free()
	pass


func tool_error_pops_every_bubble_red_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	for bubble: SoapBubbles.Bubble in effect.bubbles:
		assert(bubble.pop >= 0.0)
		assert(bubble.error == 1.0)
	effect.free()
	pass


func end_stops_spawning_and_staggers_pops_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	await effect.on_agent_end(1, "")
	assert(not effect.spawning)
	for _index in range(120):
		effect.step_bubbles(1.0 / 60.0)
	assert(effect.bubbles.is_empty())
	effect.free()
	pass


func stop_clears_pending_stream_without_error_tint_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	for index in 20:
		effect.on_message_update(1, "a".repeat(50), OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.spawn_budget >= 1.0)
	await effect.on_agent_end(1, "Stop..")
	assert(effect.spawn_budget == 0.0)
	for bubble: SoapBubbles.Bubble in effect.bubbles:
		assert(bubble.error == 0.0)
	for index in 6:
		effect.step_bubbles(0.25)
	assert(effect.bubbles.is_empty())
	effect.free()
	pass


func concurrent_tools_separate_and_finish_independently_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 42
	for session in [1, 2]:
		effect.on_tool_execution_start(session, "same", "grep", {} as Dictionary[String, Variant])
	var first := effect.find_bubble("same", 1)
	var second := effect.find_bubble("same", 2)
	assert(first.position == second.position)
	for index in 60:
		effect.step_bubbles(1.0 / 60.0)
	assert(first.position.distance_to(second.position) > SoapBubbles.TOOL_RADIUS * 1.95)
	effect.on_tool_execution_end(2, "same", "grep", AgentToolResult.ok("done"))
	assert(first.pop < 0.0 and second.pop >= 0.0)
	effect.on_session_detached(1)
	assert(first.pop >= 0.0)
	effect.free()
	pass


func full_capacity_preserves_live_tool_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_tool_execution_start(1, "pending", "grep", {} as Dictionary[String, Variant])
	for index in SoapBubbles.MAX_BUBBLES - 1:
		effect.spawn_rising(0.08)
	var fading := effect.bubbles.back() as SoapBubbles.Bubble
	effect.start_pop(fading)
	effect.on_tool_execution_start(1, "new", "read", {} as Dictionary[String, Variant])
	assert(effect.bubbles.size() == SoapBubbles.MAX_BUBBLES)
	assert(not effect.bubbles.has(fading))
	effect.on_tool_execution_start(1, "next", "read", {} as Dictionary[String, Variant])
	assert(effect.find_bubble("pending") != null)
	effect.free()
	pass


func consistent_motion_at_different_frame_rates_test() -> void:
	var fast := SoapBubbles.new()
	var slow := SoapBubbles.new()
	for effect: SoapBubbles in [fast, slow]:
		effect.rng.seed = 123
		effect.size = Vector2(1600, 900)
		effect.on_agent_start(1)
	for index in 120:
		fast.step_bubbles(1.0 / 60.0)
	for index in 30:
		slow.step_bubbles(1.0 / 15.0)
	for index in fast.bubbles.size():
		assert(fast.bubbles[index].position.is_equal_approx(slow.bubbles[index].position))
	fast.free()
	slow.free()
	pass


func reasoning_stirs_without_spawning_or_phase_jump_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	effect.step_bubbles(0.2)
	var phase := effect.flow_time
	for index in 30:
		effect.on_message_update(1, "r".repeat(50), OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.flow_time == phase)
	assert(effect.turbulence > SoapBubbles.RUN_TURBULENCE)
	effect.step_bubbles(0.1)
	assert(effect.flow_time > phase)
	assert(effect.bubbles.size() == SoapBubbles.START_BUBBLES)
	effect.free()
	pass


func film_and_spray_lifecycle_test() -> void:
	var effect := SoapBubbles.new()
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.set_visual_visible(true, false)
	effect.size = Vector2(1200, 800)
	effect.on_agent_start(1)
	effect.apply_shader_state()
	assert(effect.films.visible and not effect.spray.visible)
	var x := effect.bubbles[0].position.x
	effect.size.x *= 0.5
	assert(is_equal_approx(effect.bubbles[0].position.x, x * 0.5))
	effect.on_tool_execution_end(1, "failed", "read", AgentToolResult.error("failed"))
	effect.step_bubbles(0.1)
	effect.apply_shader_state()
	assert(effect.films.visible and effect.spray.visible)
	effect.step_bubbles(0.15)
	effect.apply_shader_state()
	assert(not effect.films.visible and effect.spray.visible)
	effect.step_bubbles(0.2)
	effect.apply_shader_state()
	assert(not effect.films.visible and not effect.spray.visible)
	effect.free()
	pass


func long_tool_stays_near_anchor_until_completion_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 57
	effect.on_tool_execution_start(1, "long", "read", {} as Dictionary[String, Variant])
	var tool := effect.find_bubble("long")
	var home := tool.position
	effect.on_turn_start(1)
	for _index in 240:
		effect.step_bubbles(0.25)
	assert(effect.find_bubble("long") == tool)
	assert(tool.position.distance_to(home) < SoapBubbles.TOOL_RADIUS)
	effect.on_tool_execution_end(1, "long", "read", AgentToolResult.ok("ok"))
	assert(tool.pop >= 0.0)
	effect.free()
	pass


func diagonal_contact_compresses_along_normal_then_settles_test() -> void:
	var effect := SoapBubbles.new()
	var first := effect.add_bubble(Vector2(0.4, 0.4), 0.1, 0.1)
	var second := effect.add_bubble(Vector2(0.53, 0.53), 0.1, 0.1)
	first.velocity = Vector2(0.1, 0.1)
	second.velocity = -first.velocity
	effect.separate_bubbles()
	first.relax(SoapBubbles.MAX_STEP)
	second.relax(SoapBubbles.MAX_STEP)
	assert(first.strain.y > 0.0 and is_zero_approx(first.strain.x))
	assert(first.strain.is_equal_approx(second.strain))
	# The centres squeeze in the same direction, but the impacts face each other.
	assert(first.wave_cos.x < 0.0 and first.wave_sin.x > 0.0)
	assert(is_equal_approx(first.wave_cos.x, -second.wave_cos.x))
	assert(is_equal_approx(first.wave_sin.x, -second.wave_sin.x))
	assert(is_equal_approx(first.wave_cos.y, second.wave_cos.y))
	for _index in 120:
		first.relax(SoapBubbles.MAX_STEP)
		assert(first.strain.length() < 0.071)
	assert(first.strain.length() < 0.0001)
	assert(not first.waves_active and first.wave_cos == Vector4.ZERO and first.wave_sin == Vector4.ZERO)
	effect.free()
	pass


func capillary_recoil_size_and_time_step_test() -> void:
	var small := SoapBubbles.Bubble.new()
	var large := SoapBubbles.Bubble.new()
	var split := SoapBubbles.Bubble.new()
	small.radius = 0.05
	large.radius = 0.12
	split.radius = large.radius
	for bubble: SoapBubbles.Bubble in [small, large, split]:
		bubble.squeeze(Vector2.RIGHT, 0.8)
		bubble.relax(0.12 if bubble != split else 0.0)
	for _i in 12:
		split.relax(0.01)
	assert(small.strain.x < 0.0 and large.strain.x > 0.0)
	assert(large.strain.distance_to(split.strain) < 0.000001)
	assert(large.strain_speed.distance_to(split.strain_speed) < 0.00001)
	for _i in 120:
		large.relax(SoapBubbles.MAX_STEP, Vector2.UP * 0.15)
	assert(large.strain.x < -0.014 and large.strain.length() < 0.017)
	large.relax(3.0)
	assert(large.strain.length() < 0.00001)
	pass


func standing_wave_nodes_and_damping_test() -> void:
	var bubble := SoapBubbles.Bubble.new()
	bubble.radius = 0.1
	bubble.squeeze(Vector2.UP, SoapBubbles.MIN_WAVE_STRENGTH * 0.5)
	bubble.relax(SoapBubbles.MAX_STEP)
	assert(not bubble.waves_active)
	bubble.squeeze(Vector2.RIGHT, 1.0)
	assert(bubble.waves_active and bubble.wave_cos == Vector4.ZERO)
	var start := bubble.wave_cos_speed
	var reversed := false
	for _frame in 30:
		bubble.relax(SoapBubbles.MAX_STEP)
		# A single axial strike must reverse in place, never travel around the rim.
		assert(bubble.wave_sin == Vector4.ZERO)
		reversed = reversed or bubble.wave_cos.x < 0.0
	assert(reversed)
	var remaining := (bubble.wave_cos * bubble.wave_cos + bubble.wave_cos_speed * bubble.wave_cos_speed) / (start * start)
	assert(remaining.x < 0.1 and remaining.x > remaining.y)
	assert(remaining.y > remaining.z and remaining.z > remaining.w)
	pass


func standing_wave_size_and_frame_rate_test() -> void:
	var large := SoapBubbles.Bubble.new()
	var small := SoapBubbles.Bubble.new()
	var fast := SoapBubbles.Bubble.new()
	for bubble: SoapBubbles.Bubble in [large, small, fast]:
		bubble.radius = 0.06 if bubble == small else 0.12
		bubble.squeeze(Vector2(0.8, 0.6), 0.7)
	for _frame in 9:
		large.relax(1.0 / 60.0)
		small.relax(1.0 / 60.0)
	for _frame in 18:
		fast.relax(1.0 / 120.0)
	assert(large.wave_cos.distance_to(fast.wave_cos) < 0.00001)
	assert(large.wave_sin.distance_to(fast.wave_sin) < 0.00001)
	# The small film has already reversed while the larger one is still compressing.
	assert(small.wave_sin.x < 0.0 and large.wave_sin.x > 0.0)
	pass


func standing_wave_repeated_impacts_test() -> void:
	var bubble := SoapBubbles.Bubble.new()
	bubble.radius = 0.085
	for i in 240:
		var before_cos := bubble.wave_cos
		var before_sin := bubble.wave_sin
		bubble.squeeze(Vector2.from_angle(0.17 * i), 1.9)
		assert(bubble.wave_cos == before_cos and bubble.wave_sin == before_sin)
		var energy := bubble.wave_cos.length_squared() + bubble.wave_sin.length_squared()
		energy += bubble.wave_cos_speed.length_squared() + bubble.wave_sin_speed.length_squared()
		assert(energy <= 1.00001)
		bubble.relax(SoapBubbles.MAX_STEP)
	for _frame in 120:
		bubble.relax(SoapBubbles.MAX_STEP)
	assert(not bubble.waves_active)
	assert(bubble.wave_cos_speed == Vector4.ZERO and bubble.wave_sin_speed == Vector4.ZERO)
	pass


func burst_only_moves_nearby_films_test() -> void:
	var effect := SoapBubbles.new()
	var source := effect.add_bubble(Vector2(0.4, 0.5), 0.1, 0.1)
	var near := effect.add_bubble(Vector2(0.61, 0.5), 0.1, 0.1)
	var far := effect.add_bubble(Vector2(1.2, 0.5), 0.1, 0.1)
	effect.start_pop(source)
	assert(near.velocity.x > 0.0 and near.strain_speed.x > 0.0)
	assert(near.wave_cos_speed.x < 0.0 and not far.waves_active)
	assert(far.velocity == Vector2.ZERO and far.strain_speed == Vector2.ZERO)
	var before := near.velocity
	effect.start_pop(source)
	assert(near.velocity == before)
	effect.free()
	pass


## With no pointer gust, only the tear can make the two neighbours ring.
func touched_film_releases_near_then_far_side_test() -> void:
	for side: float in [-1.0, 1.0]:
		var effect := SoapBubbles.new()
		effect.size = Vector2(1600, 1000)
		effect.spawning = true
		effect.rng.seed = 742
		var center := Vector2(0.8, 0.55)
		var first := effect.add_bubble(center + Vector2(side * 0.187, 0.0), 0.067, 0.067)
		var source := effect.add_bubble(center, 0.1, 0.1)
		var last := effect.add_bubble(center - Vector2(side * 0.187, 0.0), 0.067, 0.067)
		var behind := effect.add_bubble(last.position, 0.067, 0.067)
		behind.depth = SoapBubbles.Depth.FAR
		var distant := effect.add_bubble(center + Vector2.UP * 0.36, 0.067, 0.067)
		source.strain = -source.visible_strain(0.0)
		source.age = source.lifetime * 0.3
		effect.observe_pointer(Vector2(800.0 + side * 105.0, 550), 0.08)
		effect.observe_pointer(Vector2(800.0 + side * 95.0, 550), 0.08)
		assert(source.pop == 0.0 and first.velocity == Vector2.ZERO and last.velocity == Vector2.ZERO)
		assert(behind.recoils.is_empty() and distant.recoils.is_empty())
		effect.step_bubbles(0.010)
		assert(side * first.velocity.x > 0.001 and side * first.velocity.x < 0.01)
		effect.step_bubbles(0.035)
		assert(first.waves_active and side * first.velocity.x > 0.02)
		assert(not last.waves_active and not behind.waves_active)
		effect.step_bubbles(0.13)
		assert(last.waves_active and side * last.velocity.x < -0.02)
		assert(not behind.waves_active and first.pop < 0.0 and last.pop < 0.0)
		effect.free()
	pass


## The first event to finish must not amplify the other, later arrivals.
func simultaneous_recoils_share_one_impulse_test() -> void:
	for rate: float in [30.0, 60.0, 120.0, 144.0, 240.0]:
		var effect := SoapBubbles.new()
		var target := effect.add_bubble(Vector2(0.8, 0.5), 0.1, 0.1)
		var expected := Vector2.ZERO
		for angle: float in [0.0, -1.2, 1.2, -2.4, 2.4]:
			var normal := Vector2.from_angle(angle)
			var source := effect.add_bubble(target.position - normal * 0.202, 0.1, 0.1)
			source.strain = -source.visible_strain(0.0)
			effect.start_pop(source, 0.0)
			expected += normal * (0.045 / 5.0)
		assert(target.recoils.size() == 5)
		var total := 0.0
		for tick in ceili(rate * 0.25):
			var initial := target.velocity
			target.advance_recoils(1.0 / rate)
			total += target.velocity.distance_to(initial)
		assert(target.recoils.is_empty() and total <= 0.04501)
		assert(target.velocity.distance_to(expected) < 0.00001)
		effect.free()
	pass


func pending_recoils_end_with_the_original_films_test() -> void:
	var effect := SoapBubbles.new()
	var source := effect.add_bubble(Vector2(0.5, 0.5), 0.1, 0.1)
	var first := effect.add_bubble(Vector2(0.68, 0.43), 0.07, 0.07)
	var second := effect.add_bubble(Vector2(0.68, 0.57), 0.07, 0.07)
	var tool := effect.add_bubble(Vector2(0.32, 0.43), 0.07, 0.07)
	tool.key = "running"
	effect.start_pop(source, PI)
	assert(tool.recoils[0].z < first.recoils[0].z * 0.4)
	assert(not second.recoils.is_empty())
	effect.merge_pair(first, second)
	assert(first.recoils.is_empty() and second.recoils.is_empty())
	effect.start_pop(tool)
	assert(tool.recoils.is_empty())
	effect.free()
	pass


func glancing_contact_advects_film_then_settles_test() -> void:
	var effect := SoapBubbles.new()
	var a := effect.add_bubble(Vector2(0.4, 0.5), 0.1, 0.1)
	var b := effect.add_bubble(Vector2(0.58, 0.5), 0.1, 0.1)
	a.velocity = Vector2.RIGHT * 0.12
	effect.separate_bubbles()
	assert(a.spin == 0.0 and b.spin == 0.0)
	a.velocity.y = 0.15
	effect.separate_bubbles()
	assert(a.spin < 0.0 and is_equal_approx(a.spin, b.spin))
	assert(is_equal_approx(a.velocity.y, 0.15) and is_zero_approx(b.velocity.y))
	for frame in 240:
		a.advect_film(1.0 / 60.0)
		b.advect_film(1.0 / 120.0)
		b.advect_film(1.0 / 120.0)
	assert(a.spin == 0.0 and b.spin == 0.0)
	assert(a.film_axis.y < 0.0 and is_equal_approx(a.film_axis.length(), 1.0))
	assert(a.film_axis.distance_to(b.film_axis) < 0.00002)
	var axis := a.film_axis
	a.advect_film(1.0)
	assert(a.film_axis == axis)
	effect.free()
	pass


func dripping_film(effect: SoapBubbles) -> SoapBubbles.Bubble:
	effect.size = Vector2(1280, 720)
	effect.rng.seed = 24
	var bubble := effect.add_bubble(Vector2(0.65, 0.4), 0.118, 0.118)
	bubble.lifetime = 12.0
	bubble.age = 6.6
	bubble.velocity = Vector2(0.025, -0.045)
	return bubble


func pendant_release_and_recoil_test() -> void:
	var reference := Vector2.ZERO
	for fps: int in [30, 60, 120]:
		var effect := SoapBubbles.new()
		var bubble := dripping_film(effect)
		var step := 1.0 / fps
		for _i in roundi(0.5 * fps):
			effect.step_bubbles(step)
		var bead := effect.drip
		assert(bead != null and bead.source == bubble)
		assert(bead.neck.x > 1.0 and bead.neck.y < 1.0 and bead.neck.y > 0.0)
		assert(bubble.shed > 0.0 and bubble.shed < bubble.drainage())
		for _i in roundi(0.2 * fps):
			effect.step_bubbles(step)
		assert(bead.source == null and bead.neck == Vector2.ZERO)
		assert(bubble.waves_active and bubble.pop < 0.0)
		assert(absf(bead.velocity.x - bubble.travel_velocity().x) < 0.005)
		assert(bead.center.y > bubble.position.y + bubble.radius)
		var start := bead.center
		var speed := bead.velocity
		effect.step_bubbles(0.12)
		assert(bead.center.y > start.y and bead.velocity.y > speed.y)
		assert(absf(bead.velocity.x) < absf(speed.x))
		if fps == 30:
			reference = bead.center
		else:
			assert(reference.distance_to(bead.center) < 0.001)
		for _i in 4:
			effect.step_bubbles(0.25)
		assert(effect.drip == null and not bubble.can_drip(effect.size.y))
		effect.free()
	pass


func pendant_needs_liquid_and_a_free_lower_rim_test() -> void:
	var effect := SoapBubbles.new()
	var bubble := dripping_film(effect)
	assert(bubble.can_drip(effect.size.y))
	bubble.key = "tool"
	assert(not bubble.can_drip(effect.size.y))
	bubble.key = ""
	bubble.depth = SoapBubbles.Depth.FAR
	assert(not bubble.can_drip(effect.size.y))
	bubble.depth = SoapBubbles.Depth.MIDDLE
	bubble.age = 1.0
	assert(not bubble.can_drip(effect.size.y))
	bubble.age = 6.6
	effect.size = Vector2(640, 340)
	effect.step_bubbles(0.1)
	assert(effect.drip == null)
	effect.size = Vector2(1280, 720)
	effect.step_bubbles(0.1)
	assert(effect.drip != null)
	var blocker := effect.add_bubble(bubble.position + Vector2.DOWN * 0.179, 0.07, 0.07)
	blocker.velocity = bubble.velocity
	effect.step_bubbles(0.075)
	assert(effect.drip == null and bubble.foot_blocked and is_zero_approx(bubble.shed))
	effect.free()
	pass


func falling_drop_crosses_depth_planes_then_joins_film_test() -> void:
	var effect := SoapBubbles.new()
	var source := dripping_film(effect)
	for _i in 42:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	var bead := effect.drip
	assert(bead != null and bead.source == null)
	var far := effect.add_bubble(bead.center + Vector2.DOWN * 0.071, 0.06, 0.06)
	far.depth = SoapBubbles.Depth.FAR
	var receiver := effect.add_bubble(far.position + Vector2.DOWN * 0.055, 0.06, 0.06)
	var absorbed := false
	for _i in 30:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		if effect.drip == null:
			break
		if bead.receiver == receiver:
			absorbed = true
			assert(bead.center.distance_to(receiver.position) <= receiver.radius + bead.radius)
	assert(absorbed)
	assert(effect.drip == null and receiver.waves_active)
	assert(not far.waves_active and source.pop < 0.0)
	effect.free()
	pass


func pendant_survives_interruption_and_resets_test() -> void:
	for merging in [true, false]:
		var effect := SoapBubbles.new()
		var bubble := dripping_film(effect)
		effect.step_bubbles(0.25)
		effect.step_bubbles(0.25)
		var bead := effect.drip
		assert(bead.source == bubble)
		var position := bead.center
		var shed := bubble.shed
		if merging:
			var other := effect.add_bubble(bubble.position + Vector2.LEFT * 0.17, 0.06, 0.06)
			var share := bubble.radius ** 2 / (bubble.radius ** 2 + other.radius ** 2)
			effect.merge_pair(bubble, other)
			assert(bubble.fusion.original_shed == shed)
			assert(is_equal_approx(bubble.shed, shed * share))
		else:
			effect.start_pop(bubble)
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		assert(bead.source == null and bead.center == position)
		effect.on_agent_start(42)
		assert(effect.drip == null)
		effect.free()
	pass


func drained_cap_and_rim_release_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 78
	var bubble := effect.add_bubble(Vector2(0.45, 0.5), 0.1, 0.1)
	bubble.age = bubble.lifetime
	bubble.pool_tilt = 0.15
	var shape := bubble.visible_strain(effect.bubble_time)
	effect.start_pop(bubble)
	assert(bubble.visible_strain(effect.bubble_time + 0.1) == shape)
	var rupture := bubble.rupture
	var pole := Vector2.from_angle(rupture.angle)
	assert(pole.is_equal_approx(Vector2.from_angle(bubble.cap_angle())))
	assert(pole.y < -0.78 and rupture.progress(0.5 * rupture.duration) > 0.5)
	assert(rupture.sites.size() <= SoapBubbles.DROP_COUNT)
	for index in rupture.sites.size() - 1:
		var site := rupture.sites[index]
		var rim := undeformed_point(site, shape)
		assert(is_equal_approx(rim.length(), 1.0))
		assert(site.z > 0.0 and site.z < rupture.duration)
		# Compare each release directly against the shader's clipping plane at z=0.
		var alignment := rim.dot(pole) * SoapBubbles.Rupture.POLE.x
		assert(absf(cos(PI * rupture.progress(site.z)) - alignment) < 0.00001)
	var last := rupture.sites[rupture.sites.size() - 1]
	assert(rupture.progress(last.z) > 0.9 and last.z < rupture.duration)
	var small := effect.add_bubble(Vector2(1.1, 0.5), 0.04, 0.04)
	effect.start_pop(small)
	assert(small.rupture.duration < rupture.duration)
	assert(small.rupture.sites.size() < rupture.sites.size())
	effect.free()
	pass


func undeformed_point(site: Vector4, strain: Vector2) -> Vector2:
	var q := Vector2(site.x, site.y)
	return (q + Vector2(strain.dot(q), strain.y * q.x - strain.x * q.y)) / (1.0 - strain.length_squared())


func interrupted_fusion_releases_drops_from_actual_rim_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 433
	for radius in [0.04, 0.08, 0.1]:
		for phase in [0.0, 0.18, 0.43, 0.83]:
			effect.bubbles.clear()
			var a := effect.add_bubble(Vector2(0.45, 0.4), 0.1, 0.1)
			var b := effect.add_bubble(a.position + Vector2(0.8, 0.6) * (0.099 + radius), radius, radius)
			effect.merge_pair(a, b)
			var join := a.fusion
			join.progress = phase
			effect.start_pop(a)
			for index in a.rupture.sites.size() - 1:
				var site := a.rupture.sites[index]
				var q := undeformed_point(site, a.strain)
				var t := join.blend_at(a.rupture.progress(site.z))
				var d := join.separation * (1.0 - t)
				var ra := (q + d * join.fraction).length() / lerpf(0.1 / a.radius, 1.0, t * t)
				var rb := (q - d * (1.0 - join.fraction)).length() / lerpf(radius / a.radius, 1.0, t * t)
				var width := 1.36 * t * (1.0 - t)
				var overlap := maxf(0.0, width - absf(ra - rb))
				var boundary := minf(ra, rb) - overlap * overlap / maxf(0.000001, 4.0 * width)
				assert(absf(boundary - 1.0) < 0.0001)
	effect.free()
	pass


func burst_retains_drift_and_drops_slow_down_test() -> void:
	var effect := SoapBubbles.new()
	var bubble := effect.add_bubble(Vector2(0.5, 0.5), 0.1, 0.1)
	bubble.velocity = Vector2(0.05, -0.07)
	bubble.wake = Vector2(0.09, 0.0)
	var velocity := bubble.velocity + bubble.wake
	var center := bubble.position
	effect.start_pop(bubble)
	effect.step_bubbles(0.15)
	var travel := (1.0 - exp(-0.15 * SoapBubbles.BURST_DRAG)) / SoapBubbles.BURST_DRAG
	assert(bubble.position.distance_to(center + velocity * travel) < 0.00001)
	var burst := bubble.rupture
	for index in burst.sites.size():
		assert(burst.displacement(index, 0.0) == Vector2.ZERO)
		var first := burst.displacement(index, 0.1)
		var second := burst.displacement(index, 0.2) - first
		assert(absf(second.x) <= absf(first.x))
		var flight := burst.flights[index]
		var drag_only := flight.y * flight.z * (1.0 - exp(-0.1 / flight.z))
		assert(first.y > drag_only)
	effect.free()
	pass


func spray_pair(effect: SoapBubbles, velocity: Vector2 = Vector2.ZERO) -> void:
	effect.rng.seed = 742
	if not effect.is_inside_tree():
		effect.size = Vector2(1600, 1000)
	var source := effect.add_bubble(Vector2(0.689, 0.55), 0.11, 0.11)
	var target := effect.add_bubble(Vector2(0.919, 0.55), 0.09, 0.09)
	source.depth = SoapBubbles.Depth.NEAR
	target.depth = source.depth
	source.noise_seed = 0.87
	source.strain = -source.visible_strain(0.0)
	target.strain = -target.visible_strain(0.0)
	target.velocity = velocity
	pass


func spray_lands_once_and_moves_with_the_receiver_test() -> void:
	for rate: int in [30, 60, 120, 144, 240]:
		var effect := SoapBubbles.new()
		spray_pair(effect)
		var source := effect.bubbles[0]
		var target := effect.bubbles[1]
		effect.start_pop(source, 0.0)
		assert(effect.spray_contacts.size() == 1)
		var contact := effect.spray_contacts[0]
		assert(contact.receiver == target and contact.index == 0)
		var original := source.rupture.sites.duplicate()
		effect.step_bubbles(0.04)
		assert(contact.age < 0.0 and source.rupture.absorbed == 0)
		# Isolate the water impact from the earlier air pulse.
		target.stop_waves()
		for frame in ceili(rate * 0.04):
			effect.step_bubbles(1.0 / rate)
			if contact.age >= 0.0:
				break
		var impact := effect.bubble_time - contact.age
		assert(impact > 0.055 and impact < 0.060)
		assert(contact.axis.x < -0.95 and target.waves_active and target.pop < 0.0)
		assert(source.rupture.absorbed == 1 and contact.age < SoapBubbles.SPRAY_ABSORPTION)
		effect.step_bubbles(0.2)
		assert(effect.spray_contacts.is_empty() and source.rupture.absorbed == 1)
		assert(source.rupture.sites == original and target.pop < 0.0)
		effect.free()
	pass


func spray_follows_a_moving_elliptical_rim_test() -> void:
	var last := 0.0
	for speed: float in [-0.04, 0.0, 0.04]:
		var effect := SoapBubbles.new()
		spray_pair(effect, Vector2(speed, -0.03))
		var target := effect.bubbles[1]
		target.strain = Vector2(0.035, 0.02)
		effect.start_pop(effect.bubbles[0], 0.0)
		var contact := effect.spray_contacts[0]
		for frame in 12:
			effect.step_bubbles(0.01)
			if contact.age >= 0.0:
				break
		assert(contact.age >= 0.0)
		var hit := effect.bubble_time - contact.age
		assert(hit > last)
		last = hit
		var wet := contact.bead_at(effect.bubble_time, effect.size.y)
		var shift := Vector2(0.013, -0.005)
		target.position += shift
		var moved := contact.bead_at(effect.bubble_time, effect.size.y)
		assert(Vector2(moved.x - wet.x, moved.y - wet.y).distance_to(shift * effect.size.y) < 0.001)
		effect.step_bubbles(0.03)
		var soaked := contact.bead_at(effect.bubble_time, effect.size.y)
		assert(soaked.z < wet.z and soaked.w < wet.w)
		var local := target.to_film_space(effect.bubble_time) * (Vector2(soaked.x, soaked.y) / effect.size.y - target.position)
		assert(local.length() < 1.0 and local.normalized().dot(contact.axis) > 0.9999)
		effect.free()
	pass


func resize_does_not_sweep_a_drop_through_the_film_test() -> void:
	var effect := SoapBubbles.new()
	spray_pair(effect)
	effect.on_resized()
	var source := effect.bubbles[0]
	effect.start_pop(source, 0.0)
	effect.step_bubbles(0.04)
	assert(effect.spray_contacts.size() == 1 and source.rupture.absorbed == 0)
	# Rescaling the centres places the bead inside the new outline. It did
	# not physically cross the rim and must not deliver an impact.
	effect.size.x = 1450.0
	effect.on_resized()
	effect.step_bubbles(0.08)
	assert(source.rupture.absorbed == 0)
	effect.free()
	pass


func spray_respects_depth_tools_and_film_lifetime_test() -> void:
	for scenario in ["depth", "far", "tool", "distant", "natural", "evicted", "popped", "merged", "reset"]:
		var effect := SoapBubbles.new()
		spray_pair(effect)
		var source := effect.bubbles[0]
		var target := effect.bubbles[1]
		match scenario:
			"depth": target.depth = SoapBubbles.Depth.MIDDLE
			"far":
				target.depth = SoapBubbles.Depth.FAR
				source.depth = target.depth
			"tool": target.key = "active"
			"distant": target.position.x += 0.3
		effect.start_pop(source, INF if scenario == "natural" else 0.0)
		match scenario:
			"evicted": effect.bubbles.erase(target)
			"popped": effect.start_pop(target)
			"merged": effect.merge_pair(target, effect.add_bubble(Vector2(1.05, 0.55), 0.04, 0.04))
			"reset": effect.on_agent_start(1)
			_: assert(effect.spray_contacts.is_empty())
		effect.step_bubbles(0.12)
		assert(effect.spray_contacts.is_empty() and source.rupture.absorbed == 0)
		effect.free()
	pass


func concurrent_spray_is_bounded_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1600, 1000)
	effect.rng.seed = 749
	for i in SoapBubbles.MAX_BUBBLES:
		effect.add_bubble(Vector2(0.45 + 0.204 * (i % 4), 0.3 + 0.204 * floorf(i / 4.0)), 0.1, 0.1)
	var previous := 0
	for i in 8:
		effect.start_pop(effect.bubbles[i], 0.0)
		assert(effect.spray_contacts.size() - previous <= SoapBubbles.SPRAY_PER_BURST)
		previous = effect.spray_contacts.size()
	assert(previous == SoapBubbles.SPRAY_TRACK_LIMIT)
	for contact in effect.spray_contacts:
		assert(contact.index < contact.source.rupture.sites.size() - 1)
	for i in 3:
		effect.step_bubbles(0.2)
	assert(effect.spray_contacts.is_empty())
	effect.free()
	pass


func stream_burst_spreads_emission_over_time_test() -> void:
	var effect := SoapBubbles.new()
	effect.on_agent_start(1)
	for _index in 25:
		effect.on_message_update(1, "x".repeat(40), OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_bubbles(0.25)
	assert(effect.bubbles.size() == SoapBubbles.START_BUBBLES + 1)
	effect.step_bubbles(0.25)
	assert(effect.bubbles.size() == SoapBubbles.START_BUBBLES + 2)
	while effect.bubbles.size() < SoapBubbles.MAX_BUBBLES:
		effect.spawn_rising(0.08)
	effect.spawn_budget = 2.0
	effect.step_bubbles(0.25)
	assert(effect.spawn_budget == 0.0)
	effect.free()
	pass


func wall_cushion_preserves_slide_and_mirrors_spin_test() -> void:
	var effect := SoapBubbles.new()
	var left := effect.add_bubble(Vector2(0.104, 0.55), 0.1, 0.1)
	var right := effect.add_bubble(Vector2(0.896, 0.55), 0.1, 0.1)
	left.velocity = Vector2(-0.08, -0.07)
	right.velocity = Vector2(0.08, -0.07)
	left.wake = Vector2(-0.04, 0.0)
	right.wake = -left.wake
	left.draft = Vector2(-0.01, 0.0)
	right.draft = -left.draft
	for bubble: SoapBubbles.Bubble in [left, right]:
		effect.keep_inside(bubble, 1.0)
		assert(absf(bubble.velocity.x) < 0.08 and absf(bubble.velocity.x) > 0.0)
		assert(absf(bubble.wake.x) < 0.04 and absf(bubble.draft.x) < 0.01)
		assert(bubble.travel_velocity().y < -0.069)
		assert(bubble.strain_speed.x > 0.0 and is_zero_approx(bubble.strain_speed.y))
	assert(left.spin < 0.0 and is_equal_approx(left.spin, -right.spin))
	assert(is_equal_approx(left.travel_velocity().x, -right.travel_velocity().x))
	# A gust pushing toward the wall cannot erase the bubble's own outward drift.
	left.velocity = Vector2(0.035, 0.0)
	effect.keep_inside(left, 1.0)
	assert(is_equal_approx(left.velocity.x, 0.035))
	left.position.x = 0.19
	var free_speed := left.travel_velocity()
	effect.keep_inside(left, 1.0)
	assert(left.travel_velocity() == free_speed)
	effect.free()
	pass


func soft_ceiling_settles_across_frame_rates_test() -> void:
	var reference := Vector2.ZERO
	for fps in [30, 60, 120]:
		var effect := SoapBubbles.new()
		effect.rng.seed = 80
		var bubble := effect.add_bubble(Vector2(0.5, 0.171), 0.11, 0.11)
		bubble.depth = SoapBubbles.Depth.NEAR
		bubble.age = 2.1
		bubble.velocity = Vector2(0.093, -0.13)
		bubble.last_speed_x = bubble.velocity.x
		var peak_change := 0.0
		var closest := 1.0
		for _i in 4 * fps:
			var previous := bubble.velocity.y
			effect.step_bubbles(1.0 / fps)
			peak_change = maxf(peak_change, absf(bubble.velocity.y - previous))
			closest = minf(closest, bubble.position.y - bubble.radius)
		assert(peak_change < 0.02 and closest > 0.0 and closest < 0.002)
		assert(bubble.position.x > 0.58 and absf(bubble.velocity.y) < 0.001)
		assert(not bubble.waves_active)
		if fps == 30:
			reference = bubble.position
		else:
			assert(bubble.position.distance_to(reference) < 0.001)
		effect.free()
	pass


func compressed_corner_and_bottom_inlet_test() -> void:
	var effect := SoapBubbles.new()
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_process(false)
	var bubble := effect.add_bubble(Vector2(-0.1, 1.05), 0.1, 0.1)
	bubble.velocity = Vector2(-0.25, 0.18)
	bubble.wake = Vector2(-0.07, 0.12)
	effect.keep_inside(bubble, 1.0)
	var bound := bubble.radius * (1.0 + SoapBubbles.WALL_FILM - SoapBubbles.WALL_COMPRESSION)
	assert(bubble.position.is_equal_approx(Vector2(bound, 1.0 - bound)))
	assert(bubble.travel_velocity().x > 0.0 and bubble.travel_velocity().y < 0.0)
	assert(effect.rebuild_contacts() and effect.contact_counts[0] == 2)
	assert(is_equal_approx(effect.contacts[0].w, SoapBubbles.WALL_COMPRESSION - 1.0))
	assert(is_equal_approx(effect.contacts[1].w, effect.contacts[0].w))
	bubble.position.y = 0.55
	effect.keep_inside(bubble, 0.12)
	assert(is_equal_approx(bubble.position.x, 0.06) and is_zero_approx(bubble.travel_velocity().x))
	bubble.position.x = 0.4
	var arriving := effect.spawn_rising(0.085, SoapBubbles.Depth.NEAR)
	arriving.position.x = 0.55
	var speed := arriving.velocity
	effect.keep_inside(arriving, 1.0)
	assert(arriving.entering and arriving.position.y > 1.0 and arriving.velocity == speed)
	assert(not effect.rebuild_contacts())
	arriving.position.y = 0.82
	effect.keep_inside(arriving, 1.0)
	assert(not arriving.entering)
	arriving.position.y = 1.0
	effect.keep_inside(arriving, 1.0)
	assert(arriving.position.y < 1.0 - 0.9 * arriving.radius)
	# All neighbours plus both walls fill the last slot of the shader batch.
	effect.bubbles.clear()
	for i in SoapBubbles.MAX_BUBBLES:
		effect.add_bubble(Vector2(0.098 + i * 0.003, 0.099), 0.1, 0.1)
	assert(effect.rebuild_contacts())
	for count in effect.contact_counts:
		assert(count == SoapBubbles.CONTACT_LIMIT)
	assert(effect.contacts[-1].is_finite() and effect.seams[-1].is_finite())
	effect.free()
	pass


func wall_clearance_tracks_both_lobes_during_coalescence_test() -> void:
	var effect := SoapBubbles.new()
	effect.rng.seed = 121
	var a := effect.add_bubble(Vector2(0.42, 0.1018), 0.1, 0.1)
	var b := effect.add_bubble(Vector2(0.616, 0.1018), 0.1, 0.1)
	var top := a.position.y
	effect.merge_pair(a, b)
	effect.keep_inside(a, SoapBubbles.DEFAULT_ASPECT)
	assert(is_equal_approx(a.position.y, top))
	var gaps := a.wall_gaps(SoapBubbles.DEFAULT_ASPECT) * a.radius
	assert(is_equal_approx(gaps.x, 0.32) and is_equal_approx(gaps.z, 0.0018))
	for _i in 120:
		var previous := a.position.y
		effect.step_bubbles(SoapBubbles.MAX_STEP)
		assert(absf(a.position.y - previous) < 0.003)
		var gap := a.wall_gaps(SoapBubbles.DEFAULT_ASPECT).z
		assert(gap >= SoapBubbles.WALL_FILM - SoapBubbles.WALL_COMPRESSION - 0.00001 and gap < 0.30)
	assert(a.fusion == null and a.position.y > top)
	effect.free()
	pass


func contact_geometry_and_release_test() -> void:
	var effect := SoapBubbles.new()
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(effect)
	var a := effect.add_bubble(Vector2(0.3, 0.4), 0.1, 0.1)
	var b := effect.add_bubble(Vector2(0.48, 0.4), 0.1, 0.1)
	var c := effect.add_bubble(Vector2(0.39, 0.53), 0.1, 0.1)
	assert(effect.rebuild_contacts())
	assert(effect.contact_counts.slice(0, 3) == PackedInt32Array([2, 2, 2]))
	var plane := effect.contacts[0]
	assert(is_zero_approx(plane.z) and is_equal_approx(plane.w, -0.9))
	effect.start_pop(c)
	b.radius = 0.15
	b.position.x = 0.53
	a.velocity = Vector2.ZERO
	b.velocity = Vector2.ZERO
	effect.separate_bubbles()
	assert(effect.rebuild_contacts())
	assert(effect.contact_counts.slice(0, 3) == PackedInt32Array([1, 1, 0]))
	var small := effect.contacts[0]
	var large := effect.contacts[SoapBubbles.CONTACT_LIMIT]
	assert(small.z > 0.0 and large.z < 0.0)
	# Signed distances must agree in world units on both sides of the curved film.
	var point := Vector2(0.39, 0.422)
	var u := (point - a.position) / a.radius
	var v := (point - b.position) / b.radius
	var left := small.dot(Vector4(u.x, u.y, u.length_squared(), 1.0)) * a.radius
	var right := large.dot(Vector4(v.x, v.y, v.length_squared(), 1.0)) * b.radius
	assert(absf(left + right) < 0.000001)
	var first_seam := effect.seams[0]
	var second_seam := effect.seams[SoapBubbles.CONTACT_LIMIT]
	assert(first_seam.z > 0.0 and first_seam.z == second_seam.z)
	var along_a := Vector2(first_seam.x, first_seam.y).dot(u)
	var along_b := Vector2(second_seam.x, second_seam.y).dot(v)
	assert(is_equal_approx(along_a, along_b))
	b.position.x = 0.8
	assert(not effect.rebuild_contacts())
	assert(effect.contact_counts[0] == 0 and effect.contact_counts[1] == 0)
	effect.free()
	pass


func contact_spring_limits_compression_and_rebounds_test() -> void:
	var effect := SoapBubbles.new()
	var left := effect.add_bubble(Vector2(0.5, 0.5), 0.1, 0.1)
	var right := effect.add_bubble(Vector2(0.7, 0.5), 0.1, 0.1)
	left.velocity.x = 0.12
	right.velocity.x = -0.12
	var closest := 1.0
	for _index in 42:
		effect.step_bubbles(1.0 / 60.0)
		closest = minf(closest, left.position.distance_to(right.position))
	assert(closest < 0.195 and closest >= 0.17)
	assert(left.position.distance_to(right.position) > 0.2)
	effect.free()
	pass


func wake_direction_spread_and_turn_test() -> void:
	var source := SoapBubbles.Bubble.new()
	source.radius = 0.1
	source.velocity = Vector2.UP * 0.1
	for _i in 150:
		source.advance_air(SoapBubbles.MAX_STEP)
	var left := source.airflow_at(Vector2(-0.06, 0.28), 0.136, 0.05)
	var right := source.airflow_at(Vector2(0.06, 0.28), 0.136, 0.05)
	assert(left.x > 0.0 and left.y < 0.0 and left.is_equal_approx(Vector3(-right.x, right.y, -right.z)))
	assert(left.z < 0.0 and right.z > 0.0)
	var center := source.airflow_at(Vector2(0.0, 0.28), 0.13, 0.05)
	assert(center.y < left.y and is_zero_approx(center.z))
	var follower := SoapBubbles.Bubble.new()
	follower.air_target = right
	follower.advance_air(SoapBubbles.MAX_STEP)
	assert(follower.spin > 0.0 and follower.film_axis.y > 0.0)
	assert(source.airflow_at(Vector2(0.06, 0.17), 0.03, 0.05).x > 0.0)
	assert(source.airflow_at(Vector2(0.0, 0.35), 0.13, 0.12).y > left.y)
	assert(source.airflow_at(Vector2(0.0, -0.28), 0.13, 0.05) == Vector3.ZERO)
	assert(source.airflow_at(Vector2(0.3, 0.05), 0.154, 0.05) == Vector3.ZERO)
	assert(source.airflow_at(Vector2(0.0, 0.5), 0.35, 0.05) == Vector3.ZERO)
	assert(source.airflow_at(Vector2(0.0, 0.15), 0.0, 0.05) == Vector3.ZERO)
	# The near wake follows the new direction before the distant air does.
	source.velocity = Vector2.RIGHT * 0.1
	for _i in 15:
		source.advance_air(SoapBubbles.MAX_STEP)
	assert(source.airflow_at(Vector2(-0.2, 0.0), 0.05, 0.05).x > 0.0)
	assert(source.airflow_at(Vector2(0.0, 0.4), 0.25, 0.05).y < 0.0)
	pass


func wake_depth_and_step_order_test() -> void:
	var reference := Vector2.ZERO
	for fps in [30, 60, 120]:
		var effect := SoapBubbles.new()
		effect.rng.seed = 123
		var leader := effect.add_bubble(Vector2(0.5, 0.41), 0.1, 0.1)
		var follower := effect.add_bubble(Vector2(0.53, 0.70), 0.05, 0.05)
		var far := effect.add_bubble(follower.position, 0.05, 0.05)
		far.depth = SoapBubbles.Depth.FAR
		leader.velocity = Vector2.UP * 0.085
		follower.velocity = Vector2.UP * 0.05
		if fps == 60:
			effect.bubbles.reverse()
		for _i in fps:
			effect.step_bubbles(1.0 / fps)
		assert(follower.draft.y < -0.008 and follower.draft.x < 0.0)
		assert(leader.draft == Vector2.ZERO and far.draft == Vector2.ZERO)
		if fps == 30:
			reference = follower.position
		else:
			assert(follower.position.distance_to(reference) < 0.0005)
		effect.start_pop(leader)
		for _i in 8:
			effect.step_bubbles(0.25)
		assert(follower.draft.length() < 0.0001)
		effect.free()
	pass


func wake_is_bounded_and_does_not_feed_itself_test() -> void:
	var free := SoapBubbles.Bubble.new()
	var anchored := SoapBubbles.Bubble.new()
	anchored.key = "tool"
	for _i in 180:
		for bubble: SoapBubbles.Bubble in [free, anchored]:
			bubble.air_target = Vector3(1.0, -3.0, 4.0)
			bubble.advance_air(SoapBubbles.MAX_STEP)
			assert(bubble.draft.length() <= SoapBubbles.MAX_DRAFT + 0.000001)
			assert(bubble.spin <= SoapBubbles.MAX_AIR_SPIN)
			assert(bubble.trail_head == Vector2.ZERO and bubble.trail_tail == Vector2.ZERO)
	assert(anchored.position.length() < free.position.length() * 0.2)
	assert(anchored.position.length() > 0.0)
	pass


func pointer_breaks_the_touched_rim_even_on_an_old_film_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1200, 1000)
	effect.spawning = true
	effect.rng.seed = 25
	var bubble := effect.add_bubble(Vector2(0.5, 0.5), 0.1, 0.1)
	bubble.strain = Vector2(0.035, 0.024)
	bubble.age = bubble.lifetime * 0.95
	var s := bubble.visible_strain(effect.bubble_time)
	var bottom := Vector2(-s.y, 1.0 + s.x) * 100.0
	var center := Vector2(500, 500)
	# A slow, two-pixel crossing is enough, even below the threshold for wind.
	effect.observe_pointer(center + 1.01 * bottom, 1.0 / 60.0)
	assert(bubble.pop < 0.0)
	effect.observe_pointer(center + 0.99 * bottom, 1.0 / 60.0)
	assert(bubble.pop == 0.0 and bubble.rupture != null)
	var burst := bubble.rupture
	assert(absf(burst.angle - PI * 0.5) < 0.001 and burst.projection == Vector2.RIGHT)
	assert(bubble.velocity == Vector2.ZERO)
	assert(burst.sites[0].z == 0.0)
	assert(undeformed_point(burst.sites[0], s).distance_to(Vector2.DOWN) < 0.001)
	for i in burst.sites.size() - 1:
		var site := burst.sites[i]
		var rim := undeformed_point(site, s)
		assert(absf(cos(PI * burst.progress(site.z)) - rim.y) < 0.001)
	effect.observe_pointer(center + bottom * 1.2, 0.02)
	effect.observe_pointer(center, 0.02)
	assert(bubble.rupture == burst)
	effect.free()
	pass


func top_spray(speed: float, depth: SoapBubbles.Depth, height: float = 1000.0) -> SoapBubbles.Rupture:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1.6, 1.0) * height
	effect.rng.seed = 742
	effect.spawning = true
	var bubble := effect.add_bubble(Vector2(0.8, 0.55), 0.09, 0.09)
	bubble.depth = depth
	bubble.age = bubble.lifetime * 0.3
	bubble.strain = -bubble.visible_strain(0.0)
	var point := Vector2(0.8, 0.46) * height
	var half_step := Vector2(speed, 1.2) * height / 60.0
	effect.observe_pointer(point - half_step, 1.0 / 30.0)
	effect.observe_pointer(point + half_step, 1.0 / 30.0)
	var burst := bubble.rupture
	effect.free()
	return burst


func oblique_swipe_carries_only_the_first_drops_test() -> void:
	var straight := top_spray(0.0, SoapBubbles.Depth.NEAR)
	for speed: float in [-2.4, 2.4]:
		var burst := top_spray(speed, SoapBubbles.Depth.NEAR)
		assert(burst.sites.size() == straight.sites.size() and burst.duration == straight.duration)
		var first := (burst.displacement(0, 0.12) - straight.displacement(0, 0.12)) * 90.0
		assert(first.x * signf(speed) > 4.0 and absf(first.y) < 0.01)
		for i in burst.sites.size():
			assert(burst.sites[i].distance_to(straight.sites[i]) < 0.00001)
			var shift := (burst.displacement(i, 0.4) - straight.displacement(i, 0.4)) * 90.0
			assert(shift.length() < 8.01)
			if burst.progress(burst.sites[i].z) >= 0.37:
				assert(shift.length() < 0.01)
	pass


func spray_carry_scales_with_size_speed_and_depth_test() -> void:
	for height: float in [360.0, 1000.0, 2160.0]:
		for depth: SoapBubbles.Depth in [SoapBubbles.Depth.FAR, SoapBubbles.Depth.NEAR]:
			var base := top_spray(0.0, depth, height).displacement(0, 0.4)
			var last := 0.0
			for speed: float in [0.08, 0.6, 1.2, 2.4]:
				var delta := top_spray(speed, depth, height).displacement(0, 0.4) - base
				var shift := delta.length() * 0.09 * height
				assert(shift < 0.01 if speed < 0.15 else shift > last)
				last = shift
			var limit: float = minf(0.135 * 0.09 * height, 8.0) * SoapBubbles.DEPTH_WIND[depth]
			assert(last <= limit + 0.01 and last > 0.9 * limit)
	pass


## Estimate the tangent from two points on the visible outline, including
## the asymmetric bridge between merging bubbles.
func spray_follows_deformed_and_joining_rims_test() -> void:
	var effect := SoapBubbles.new()
	var first := effect.add_bubble(Vector2(0.6, 0.5), 0.1, 0.1)
	for joining in [false, true]:
		if joining:
			var second := effect.add_bubble(Vector2(0.75, 0.5), 0.055, 0.055)
			effect.merge_pair(first, second)
			first.fusion.progress = 0.32
		first.strain = Vector2(0.05, 0.04)
		var shape := first.to_film_space(0.0).affine_inverse()
		for angle: float in [0.7, 1.16, 2.0]:
			var points := PackedVector2Array()
			for offset: float in [-0.001, 0.0, 0.001]:
				var direction := Vector2.from_angle(angle + offset)
				var rim := first.fusion.rim_at(direction, 0.0) if joining else direction
				points.append(first.position + shape * rim)
			var tangent := (points[2] - points[0]).normalized()
			first.velocity = tangent * 0.2
			var carry := first.spray_carry(points[1], tangent * 2.0, 0.0, 1000.0)
			assert(carry.normalized().dot(tangent) > 0.9999)
			assert(first.spray_carry(points[1], tangent.orthogonal(), 0.0, 1000.0).is_zero_approx())
	effect.free()
	pass


func pointer_crosses_small_bubbles_between_frames_test() -> void:
	for steps: int in [1, 6, 24, 60]:
		var effect := SoapBubbles.new()
		effect.spawning = true
		effect.size = Vector2(1200, 1000)
		var a := effect.add_bubble(Vector2(0.405, 0.5), 0.035, 0.035)
		var b := effect.add_bubble(Vector2(0.603, 0.5), 0.042, 0.042)
		var miss := effect.add_bubble(Vector2(0.5, 0.58), 0.05, 0.05)
		var dt := 0.08 / steps
		for i in range(steps + 1):
			effect.observe_pointer(Vector2(300.0 + 400.0 * i / steps, 500), dt)
		assert(a.pop == 0.0 and b.pop == 0.0 and miss.pop < 0.0)
		assert(cos(a.rupture.angle) < -0.99 and cos(b.rupture.angle) < -0.99)
		assert(miss.wake.length_squared() > 0.0)
		effect.free()
	pass


func pointer_pops_frontmost_and_respects_focus_and_tools_test() -> void:
	var effect := SoapBubbles.new()
	effect.spawning = true
	effect.size = Vector2(1200, 1000)
	var front := effect.add_bubble(Vector2(0.5, 0.5), 0.08, 0.08)
	var back := effect.add_bubble(front.position, 0.08, 0.08)
	front.depth = SoapBubbles.Depth.NEAR
	back.depth = SoapBubbles.Depth.FAR
	# Tiny differences in film phase must not expose a second clickable rim.
	front.noise_seed = 0.25
	back.noise_seed = 0.75
	var left := Vector2(310, 500)
	var center := Vector2(500, 500)
	effect.observe_pointer(left, 0.02)
	effect.observe_pointer(Vector2.INF, 0.02)
	effect.observe_pointer(center, 0.02)
	effect.observe_pointer(center, 0.02)
	assert(front.pop < 0.0 and back.pop < 0.0)
	effect.observe_pointer(left, 0.2)
	effect.observe_pointer(center, 0.02)
	assert(front.pop < 0.0 and back.pop < 0.0)
	effect.observe_pointer(left, 0.02)
	effect.observe_pointer(center, 0.02)
	assert(front.pop == 0.0 and back.pop < 0.0)
	back.key = "running"
	effect.step_bubbles(0.25)
	effect.step_bubbles(0.25)
	effect.observe_pointer(left, 0.02)
	effect.observe_pointer(center, 0.02)
	assert(back.pop < 0.0 and effect.find_bubble("running") == back)
	effect.free()
	pass


func pointer_hits_outer_lobe_of_joining_bubbles_test() -> void:
	var effect := SoapBubbles.new()
	effect.spawning = true
	effect.size = Vector2(1200, 1000)
	var a := effect.add_bubble(Vector2(0.4, 0.5), 0.09, 0.09)
	var b := effect.add_bubble(Vector2(0.575, 0.5), 0.09, 0.09)
	effect.merge_pair(a, b)
	effect.observe_pointer(Vector2(750, 500), 0.02)
	effect.observe_pointer(Vector2(640, 500), 0.02)
	assert(a.pop == 0.0 and cos(a.rupture.angle) > 0.99)
	effect.free()
	pass


func short_pointer_stroke_reaches_a_small_joining_lobe_test() -> void:
	var effect := SoapBubbles.new()
	effect.spawning = true
	effect.size = Vector2(1200, 1000)
	effect.rng.seed = 93
	var large := effect.add_bubble(Vector2(0.4, 0.5), 0.12, 0.12)
	var small := effect.add_bubble(Vector2(0.597, 0.5), 0.079, 0.079)
	effect.merge_pair(large, small)
	# The smaller lobe still stretches past the final bubble's wind radius.
	effect.observe_pointer(Vector2(680, 500), 0.02)
	effect.observe_pointer(Vector2(672, 500), 0.02)
	assert(large.pop == 0.0)
	var tip := large.rupture.sites[0]
	var strike := (large.position + Vector2(tip.x, tip.y) * large.radius) * effect.size.y
	assert(strike.distance_to(Vector2(676, 500)) < 1.0)
	effect.free()
	pass


func quick_pointer_sweep_finds_larger_lobe_in_an_uneven_merge_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1200, 1000)
	effect.spawning = true
	effect.rng.seed = 82
	var large := effect.add_bubble(Vector2(0.5, 0.5), 0.12, 0.12)
	var small := effect.add_bubble(Vector2(0.658, 0.5), 0.04, 0.04)
	effect.merge_pair(large, small)
	# Both endpoints lie outside. The first hit is on the 120 px lobe,
	# far from the small one that sets the tightest distance bound.
	effect.observe_pointer(Vector2(252, 440), 0.02)
	effect.observe_pointer(Vector2(680, 440), 0.02)
	assert(large.pop == 0.0)
	var tip := large.rupture.sites[0]
	var strike := (large.position + Vector2(tip.x, tip.y) * large.radius) * effect.size.y
	assert(strike.distance_to(Vector2(396, 440)) < 1.0)
	effect.free()
	pass


func pointer_follows_the_rounded_end_of_a_closing_bridge_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1200, 1000)
	effect.spawning = true
	effect.rng.seed = 84
	for phase: float in [0.5, 0.67, 0.86]:
		effect.bubbles.clear()
		effect.reset_pointer()
		var a := effect.add_bubble(Vector2(0.5, 0.5), 0.12, 0.12)
		var b := effect.add_bubble(Vector2(0.658, 0.5), 0.04, 0.04)
		effect.merge_pair(a, b)
		a.fusion.progress = phase
		# Once the lobes round off, their common outline can extend beyond
		# both original circles. The first bead must stay on the stroke.
		effect.observe_pointer(Vector2(720, 520), 0.02)
		effect.observe_pointer(Vector2(570, 520), 0.02)
		assert(a.pop == 0.0)
		var tip := a.rupture.sites[0]
		var strike := (a.position + Vector2(tip.x, tip.y) * a.radius) * effect.size.y
		assert(tip.z == 0.0 and absf(strike.y - 520.0) < 0.2)
	effect.free()
	pass


func refill_after_pointer_pop_stops_at_run_end_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1600, 1000)
	effect.rng.seed = 27
	effect.on_agent_start(1)
	var bubble := effect.bubbles[0]
	bubble.position = Vector2(0.5, 0.15)
	effect.observe_pointer(Vector2(350, 150), 0.02)
	effect.observe_pointer(Vector2(500, 150), 0.02)
	assert(bubble.pop == 0.0)
	for _i in 30:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(effect.bubbles.size() == SoapBubbles.START_BUBBLES - 1)
	for _i in 72:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(effect.bubbles.size() == SoapBubbles.START_BUBBLES)
	var replacement := effect.bubbles.back() as SoapBubbles.Bubble
	assert(replacement.velocity.y < 0.0 and replacement.target_radius <= SoapBubbles.SMALL_RADIUS_MAX)
	while effect.bubbles.size() < SoapBubbles.MAX_BUBBLES:
		effect.spawn_rising(0.08)
	await effect.on_agent_end(1, "")
	for _i in 108:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(effect.bubbles.is_empty() and effect.spawn_budget == 0.0)
	effect.free()
	pass


## Tool films still experience the same air movement, so use one as a
## control for the extra capillary response without duplicating the wind math.
func brush_sample(gap: float, tool: bool, speed: float = 2.0, depth: SoapBubbles.Depth = SoapBubbles.Depth.NEAR) -> SoapBubbles.Bubble:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1600, 1000)
	effect.rng.seed = 742
	effect.spawning = true
	var bubble := effect.add_bubble(Vector2(0.8, 0.55), 0.118, 0.118)
	bubble.strain = -bubble.visible_strain(0.0)
	bubble.depth = depth
	bubble.key = "tool" if tool else ""
	var midpoint := Vector2(800, 432 - gap)
	var offset := Vector2.RIGHT * speed * 25.0
	effect.observe_pointer(midpoint - offset, 0.05)
	effect.observe_pointer(midpoint + offset, 0.05)
	effect.free()
	return bubble


func near_miss_only_ripples_the_film_test() -> void:
	var free := brush_sample(4.0, false)
	var tool := brush_sample(4.0, true)
	assert(free.pop < 0.0 and tool.pop < 0.0 and free.wake == tool.wake and free.spin == tool.spin)
	assert(free.velocity == Vector2.ZERO and free.draft == Vector2.ZERO)
	assert(free.wave_sin_speed.x > tool.wave_sin_speed.x + 0.06)
	var peak := 0.0
	for i in 210:
		free.relax(1.0 / 60.0)
		tool.relax(1.0 / 60.0)
		peak = maxf(peak, free.strain.distance_to(tool.strain) * 118.0)
	assert(peak > 0.5 and peak < 1.25 and not free.waves_active)
	for gap in [0.0, -1.0]:
		assert(brush_sample(gap, false).pop == 0.0)
	pass


func brush_ignores_slow_distant_and_background_passes_test() -> void:
	assert(brush_sample(3.0, false, 0.25).strain_speed == brush_sample(3.0, true, 0.25).strain_speed)
	assert(brush_sample(14.0, false).strain_speed == brush_sample(14.0, true).strain_speed)
	var far := SoapBubbles.Depth.FAR
	assert(brush_sample(2.0, false, 2.0, far).strain_speed == brush_sample(2.0, true, 2.0, far).strain_speed)
	pass


func graze_is_local_and_rearms_per_film_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1600, 1000)
	effect.spawning = true
	var left := effect.add_bubble(Vector2(0.62, 0.52), 0.07, 0.07)
	var right := effect.add_bubble(Vector2(0.82, 0.52), 0.07, 0.07)
	var hidden := effect.add_bubble(right.position, right.radius, right.radius)
	hidden.depth = SoapBubbles.Depth.FAR
	var start := Vector2(520, 447)
	var end := Vector2(920, 447)
	effect.observe_pointer(start, 0.09)
	effect.observe_pointer(end, 0.09)
	assert(left.graze_after > 0.0 and right.graze_after == left.graze_after)
	assert(hidden.graze_after == 0.0)
	var rearm := left.graze_after
	effect.bubble_time = 0.05
	effect.observe_pointer(start, 0.09)
	assert(left.graze_after == rearm and right.graze_after == rearm)
	effect.bubble_time = rearm + 0.01
	effect.observe_pointer(end, 0.09)
	assert(left.graze_after > rearm and right.graze_after == left.graze_after)
	# A foreground film hides the closest point on the left rim only.
	var cover := effect.add_bubble(Vector2(0.62, 0.447), 0.04, 0.04)
	cover.key = "tool"
	cover.depth = left.depth
	rearm = left.graze_after
	effect.bubble_time = rearm + 0.01
	effect.observe_pointer(start, 0.09)
	assert(left.graze_after == rearm and right.graze_after > rearm and cover.graze_after == 0.0)
	effect.free()
	pass


func pointer_sweep_is_local_and_decays_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1200, 1000)
	effect.spawning = true
	var above := effect.add_bubble(Vector2(0.5, 0.44), 0.05, 0.05)
	var below := effect.add_bubble(Vector2(0.5, 0.56), 0.05, 0.05)
	var far := effect.add_bubble(Vector2(0.5, 0.9), 0.05, 0.05)
	var popping := effect.add_bubble(Vector2(0.5, 0.5), 0.05, 0.05)
	popping.pop = 0.2
	effect.observe_pointer(Vector2(300, 500), 0.05)
	effect.observe_pointer(Vector2(700, 500), 0.05)
	assert(above.wake.x > 0.0 and below.wake.x > 0.0)
	assert(above.wake.y < 0.0 and below.wake.y > 0.0)
	assert(above.spin < 0.0 and is_equal_approx(above.spin, -below.spin))
	assert(far.wake == Vector2.ZERO and popping.wake == Vector2.ZERO)
	assert(above.waves_active and below.waves_active)
	assert(not far.waves_active and not popping.waves_active)
	for _index in 8:
		effect.step_bubbles(0.25)
	assert(above.wake.length() < 0.0001)
	effect.free()
	pass


func pointer_precision_and_reentry_are_quiet_test() -> void:
	var effect := SoapBubbles.new()
	effect.size = Vector2(1200, 1000)
	effect.spawning = true
	var bubble := effect.add_bubble(Vector2(0.5, 0.5), 0.09, 0.09)
	for x in range(450, 551):
		effect.observe_pointer(Vector2(x, 500), 1.0 / 60.0)
	effect.observe_pointer(Vector2.INF, 0.016)
	effect.observe_pointer(Vector2(320, 500), 0.016)
	effect.observe_pointer(Vector2(680, 500), 0.4)
	effect.observe_pointer(Vector2(500, 500), 0.016)
	effect.observe_pointer(Vector2(1000, 500), 0.016)
	assert(bubble.pop < 0.0)
	assert(bubble.wake == Vector2.ZERO and bubble.strain_speed == Vector2.ZERO)
	assert(bubble.spin == 0.0 and bubble.film_axis == Vector2.RIGHT)
	assert(not bubble.waves_active)
	effect.free()
	pass


## Exercise the real GUI route beneath a visible, populated effect.
func overlay_preserves_click_scroll_and_drag_test() -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i(640, 400)
	var button := Button.new()
	button.toggle_mode = true
	button.size = Vector2(240, 180)
	stage.add_child(button)
	var slider := HSlider.new()
	slider.position = Vector2(40, 240)
	slider.size = Vector2(400, 40)
	stage.add_child(slider)
	var field := LineEdit.new()
	field.text = "Selecting text beneath bubbles"
	field.position = Vector2(40, 310)
	field.size = Vector2(480, 52)
	stage.add_child(field)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.bubbles[0].position = Vector2(0.25, 0.25)
	effect.bubbles[1].position = Vector2(0.925, 0.65)
	effect.bubbles[2].position = Vector2(0.28, 0.83)
	effect.on_turn_start(1)
	stage.notify_mouse_entered()
	await tree.process_frame
	assert(effect.bubbles[0].waves_active)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	send_motion(stage, Vector2(100, 100))
	send_button(stage, Vector2(100, 100), MOUSE_BUTTON_LEFT, true)
	send_button(stage, Vector2(100, 100), MOUSE_BUTTON_LEFT, false)
	assert(button.button_pressed)
	send_motion(stage, Vector2(60, 260))
	send_button(stage, Vector2(60, 260), MOUSE_BUTTON_LEFT, true)
	send_motion(stage, Vector2(370, 260), MOUSE_BUTTON_MASK_LEFT)
	send_button(stage, Vector2(370, 260), MOUSE_BUTTON_LEFT, false)
	assert(slider.value > 70.0)
	var before := slider.value
	send_button(stage, Vector2(370, 260), MOUSE_BUTTON_WHEEL_DOWN, true)
	send_button(stage, Vector2(370, 260), MOUSE_BUTTON_WHEEL_DOWN, false)
	assert(slider.value < before)
	send_motion(stage, Vector2(48, 332))
	send_button(stage, Vector2(48, 332), MOUSE_BUTTON_LEFT, true)
	send_motion(stage, Vector2(175, 332), MOUSE_BUTTON_MASK_LEFT)
	send_button(stage, Vector2(175, 332), MOUSE_BUTTON_LEFT, false)
	assert(field.has_selection() and field.has_focus())
	stage.free()
	pass


func send_motion(stage: SubViewport, point: Vector2, mask: MouseButtonMask = 0) -> void:
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	move.button_mask = mask
	stage.push_input(move, true)
	pass


func send_button(stage: SubViewport, point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = pressed
	stage.push_input(event, true)
	pass


func pointer_sweep_frame_rate_test() -> void:
	var results: Array[Vector2] = []
	for frames in [6, 24, 60]:
		var effect := SoapBubbles.new()
		effect.size = Vector2(1200, 1000)
		effect.spawning = true
		var bubble := effect.add_bubble(Vector2(0.5, 0.5), 0.08, 0.08)
		# Tool bubbles still feel the entire gust without being punctured.
		bubble.key = "running"
		var delta := 0.4 / float(frames)
		for i in range(frames + 1):
			effect.observe_pointer(Vector2(260.0 + 480.0 * i / frames, 500.0), delta)
		assert(is_zero_approx(bubble.spin) and bubble.pop < 0.0)
		results.append(bubble.wake)
		effect.free()
	assert(results[0].x > 0.05)
	assert(results[0].distance_to(results[1]) < 0.001)
	assert(results[0].distance_to(results[2]) < 0.001)
	pass


func film_drainage_and_tool_equilibrium_test() -> void:
	var bubble := SoapBubbles.Bubble.new()
	bubble.lifetime = 12.0
	var previous := bubble.drainage()
	assert(is_zero_approx(previous))
	for second in range(1, 13):
		bubble.age = second
		var current := bubble.drainage()
		assert(current > previous)
		previous = current
	bubble.age = 20.0
	assert(is_equal_approx(bubble.drainage(), 1.0))
	bubble.key = "active"
	var settled := bubble.drainage()
	assert(settled > 0.0 and settled < 1.0)
	bubble.age = 3600.0
	assert(absf(bubble.drainage() - settled) < 0.002)
	pass


func marangoni_opposes_drainage_and_squeeze_test() -> void:
	var bubble := SoapBubbles.Bubble.new()
	bubble.lifetime = 12.0
	for _i in 120:
		bubble.age += SoapBubbles.MAX_STEP
		bubble.advance_marangoni(SoapBubbles.MAX_STEP)
	assert(bubble.surfactant.y > 0.4 and bubble.return_flow.y < -0.4)
	assert(bubble.return_flow.x == 0.0)
	var original := bubble.return_flow
	bubble.squeeze(Vector2.RIGHT, 1.0)
	assert(bubble.surfactant.x > 0.0 and bubble.return_flow == original)
	for _i in 15:
		bubble.advance_marangoni(SoapBubbles.MAX_STEP)
	assert(bubble.return_flow.x < -0.1)
	bubble.age = 11.0
	for _i in 240:
		bubble.advance_marangoni(SoapBubbles.MAX_STEP)
	assert(absf(bubble.return_flow.x) < 0.001)
	assert(bubble.return_flow.y < 0.0 and bubble.return_flow.y > original.y * 0.5)
	pass


func marangoni_rotation_and_frame_rate_test() -> void:
	var reference := Vector2.ZERO
	for fps in [60, 120]:
		var bubble := SoapBubbles.Bubble.new()
		bubble.lifetime = 11.0
		bubble.pool_tilt = 0.15
		bubble.draft = Vector2(0.02, -0.01)
		for _i in fps * 3:
			bubble.age += 1.0 / fps
			bubble.advance_marangoni(1.0 / fps)
		assert(bubble.return_flow.x < 0.0 and bubble.return_flow.y < 0.0)
		if fps == 60:
			reference = bubble.return_uv
		else:
			assert(reference.distance_to(bubble.return_uv) < 0.004)
		var local := bubble.return_flow
		bubble.spin = 1.0
		bubble.advect_film(0.25)
		assert(bubble.return_flow.is_equal_approx(local.rotated(bubble.film_axis.angle())))
		assert(bubble.surfactant.dot(bubble.return_flow) < 0.0)
	pass


func tool_surface_recovers_after_repeated_impacts_test() -> void:
	var bubble := SoapBubbles.Bubble.new()
	bubble.key = "active"
	bubble.age = 3600.0
	for i in 600:
		if i < 300:
			bubble.squeeze(Vector2.LEFT, 1.8)
		bubble.advance_marangoni(SoapBubbles.MAX_STEP)
		assert(bubble.surfactant.length() <= 1.000001 and bubble.return_flow.length() <= 1.000001)
		assert(bubble.return_uv.is_finite())
	assert(absf(bubble.return_flow.x) < 0.001)
	assert(bubble.return_flow.y < -0.05 and bubble.return_flow.y > -0.3)
	pass


func pool_inertia_and_settling_test() -> void:
	var bubble := SoapBubbles.Bubble.new()
	bubble.velocity.x = 0.2
	bubble.settle_pool(SoapBubbles.MAX_STEP)
	assert(bubble.pool_tilt < 0.0)
	for _index in 180:
		bubble.settle_pool(SoapBubbles.MAX_STEP)
		assert(absf(bubble.pool_tilt) <= 0.2)
	assert(absf(bubble.pool_tilt) < 0.001)
	bubble.velocity.x = 0.0
	bubble.settle_pool(SoapBubbles.MAX_STEP)
	assert(bubble.pool_tilt > 0.0)
	pass


## A bright panel outside the bubble must reflect at its rim, while a two-pixel
## stroke crossing the highlight stays in place in both themes.
func environment_and_stroke_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(400, 240)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var background := ColorRect.new()
	background.size = stage.size
	stage.add_child(background)
	var panel := ColorRect.new()
	panel.position = Vector2(270, 0)
	panel.size = Vector2(130, 240)
	stage.add_child(panel)
	var stroke := ColorRect.new()
	stroke.position = Vector2(168, 58)
	stroke.size = Vector2(2, 124)
	stage.add_child(stroke)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.rng.seed = 89
	var test_film := effect.add_bubble(Vector2(200, 120) / 240.0, 56.0 / 240.0, 56.0 / 240.0)
	var tiny := effect.add_bubble(Vector2(80, 120) / 240.0, 0.05, 0.05)
	effect.apply_shader_state()
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		background.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color.BLACK if light else Color.WHITE
		panel.color = background.color
		await RenderingServer.frame_post_draw
		var before := stage.get_texture().get_image()
		panel.color = Color.RED
		await RenderingServer.frame_post_draw
		var after := stage.get_texture().get_image()
		var change := after.get_pixel(241, 120) - before.get_pixel(241, 120)
		assert(change.r - change.g > 0.04)
		for y in range(80, 161):
			var pixel := after.get_pixel(168, y)
			assert(absf(pixel.get_luminance() - stroke.color.r) < 0.06)
		# Hold position, strain, flow and lighting fixed. Only the surface moves.
		for bubble: SoapBubbles.Bubble in [test_film, tiny]:
			bubble.squeeze(Vector2.LEFT, 1.0)
			bubble.advance_waves(0.055)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var ringing := stage.get_texture().get_image()
		var changed := 0
		for y in range(80, 161):
			assert(absf(ringing.get_pixel(168, y).get_luminance() - stroke.color.r) < 0.06)
			for x in range(146, 164):
				var difference := ringing.get_pixel(x, y) - after.get_pixel(x, y)
				if maxf(absf(difference.r), maxf(absf(difference.g), absf(difference.b))) > 0.035:
					changed += 1
		assert(changed > 20)
		var center := ringing.get_pixel(200, 120) - after.get_pixel(200, 120)
		assert(maxf(absf(center.r), maxf(absf(center.g), absf(center.b))) < 0.004)
		# A 12-pixel radius cannot resolve the standing waves.
		var bounds := Rect2i(64, 104, 32, 32)
		assert(ringing.get_region(bounds).get_data() == after.get_region(bounds).get_data())
		test_film.advance_waves(2.0)
		tiny.advance_waves(2.0)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		assert(stage.get_texture().get_image().get_data() == after.get_data())
		# Isolate the countercurrent. Neither the clear centre nor the
		# unresolved film should change, even with an active gradient.
		for bubble: SoapBubbles.Bubble in [test_film, tiny]:
			for _i in 90:
				bubble.advance_marangoni(SoapBubbles.MAX_STEP)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var flowing := stage.get_texture().get_image()
		var clear := Rect2i(188, 108, 24, 24)
		assert(flowing.get_region(clear).get_data() == after.get_region(clear).get_data())
		assert(flowing.get_region(bounds).get_data() == after.get_region(bounds).get_data())
		changed = 0
		for y in range(80, 161):
			assert(absf(flowing.get_pixel(168, y).get_luminance() - stroke.color.r) < 0.06)
			for x in range(228, 254):
				var diff := flowing.get_pixel(x, y) - after.get_pixel(x, y)
				if maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) > 0.035:
					changed += 1
		assert(changed > 80)
		test_film.return_flow = Vector2.ZERO
		tiny.return_flow = Vector2.ZERO
		effect.apply_shader_state()
	# Stack three planes on the same stroke while the middle film is merging.
	effect.bubbles.clear()
	for layer in [SoapBubbles.Depth.NEAR, SoapBubbles.Depth.FAR]:
		var bubble := effect.add_bubble(Vector2(181, 120) / 240.0, 0.13, 0.13)
		bubble.depth = layer as SoapBubbles.Depth
		bubble.squeeze(Vector2.LEFT, 1.0)
		bubble.relax(SoapBubbles.MAX_STEP)
	var left := effect.add_bubble(Vector2(156, 120) / 240.0, 0.105, 0.105)
	var right := effect.add_bubble(Vector2(200, 120) / 240.0, 0.09, 0.09)
	left.return_flow = Vector2(-0.2, -0.5)
	right.return_flow = Vector2(0.3, -0.4)
	effect.merge_pair(left, right)
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		background.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color.BLACK if light else Color.WHITE
		for progress in [0.0, 0.35, 0.7, 0.99]:
			left.fusion.progress = progress
			effect.apply_shader_state()
			assert(effect.contact_counts[0] + effect.contact_counts[1] + effect.contact_counts[2] == 0)
			await RenderingServer.frame_post_draw
			var merged := stage.get_texture().get_image()
			for y in range(100, 140):
				assert(absf(merged.get_pixel(168, y).get_luminance() - stroke.color.r) < 0.06)
	stage.free()
	pass


## Freeze lighting and motion. Drain only the joint across the two poles.
## Keep a two-pixel stroke across the joint and another against the wall.
func contact_drainage_and_wall_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(400, 240)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var background := ColorRect.new()
	background.size = stage.size
	stage.add_child(background)
	var stroke := ColorRect.new()
	stroke.position = Vector2(0, 111)
	stroke.size = Vector2(400, 2)
	stage.add_child(stroke)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.rng.seed = 32
	var a := effect.add_bubble(Vector2(145, 120) / 240.0, 0.25, 0.25)
	var b := effect.add_bubble(Vector2(255, 120) / 240.0, 0.25, 0.25)
	effect.add_bubble(Vector2(37, 112) / 240.0, 40.0 / 240.0, 40.0 / 240.0)
	effect.separate_bubbles(0.0)
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		background.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color.BLACK if light else Color.WHITE
		var layer := a.contact_with(b)
		layer.depletion = 0.0
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var fresh := stage.get_texture().get_image()
		layer.advance(0.18, 0.25, 0.04, 0.0, 0.0, 0.5)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var drained := stage.get_texture().get_image()
		var direction := -1.0 if light else 1.0
		var liquid := 0.0
		for x in [199, 200]:
			var middle := fresh.get_pixel(x, 120) - drained.get_pixel(x, 120)
			var end := drained.get_pixel(x, 142) - fresh.get_pixel(x, 142)
			assert(middle.get_luminance() * direction > 0.05)
			liquid += end.get_luminance() * direction
		assert(liquid > 0.01)
		for x in 400:
			assert(absf(drained.get_pixel(x, 111).get_luminance() - stroke.color.r) < 0.06)
		var outside := Rect2i(0, 0, 180, 240)
		assert(fresh.get_region(outside).get_data() == drained.get_region(outside).get_data())
	stage.free()
	pass


## Half-covered horizontal strokes can match both the local mean and the
## mipmap. A specular highlight must not punch through these grey pixels.
func antialiased_stroke_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(200, 160)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var lines := Node2D.new()
	stage.add_child(lines)
	lines.draw.connect(func() -> void:
		for y in range(0, 160, 4):
			lines.draw_rect(Rect2(0, y, 200, 4), Color(0.5, 0.5, 0.5))
			lines.draw_rect(Rect2(0, y, 200, 1), Color.BLACK)
			lines.draw_rect(Rect2(0, y + 2, 200, 1), Color.WHITE)
	)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var bubble := effect.add_bubble(Vector2(0.625, 0.5), 0.375, 0.375)
	bubble.return_flow = Vector2(0.17, -0.8)
	effect.apply_shader_state()
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		await RenderingServer.frame_post_draw
		var image := stage.get_texture().get_image()
		for y in range(21, 140, 2):
			var reference := image.get_pixel(0, y)
			for x in range(40, 160):
				var diff := image.get_pixel(x, y) - reference
				assert(maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) < 0.035)
	stage.free()
	pass


## Check opposite tears in the last two slots, then reuse the batch for an
## interrupted merge. The shader must clear only the side that was touched.
func pointer_rupture_batch_and_merged_film_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(640, 360)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var background := ColorRect.new()
	background.size = stage.size
	stage.add_child(background)
	var stroke := ColorRect.new()
	stroke.position = Vector2(320, 279)
	stroke.size = Vector2(320, 2)
	stage.add_child(stroke)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.spawning = true
	effect.rng.seed = 97
	for i in SoapBubbles.MAX_BUBBLES:
		var center := Vector2(80 + 160 * (i % 4), 60 + 120 * floori(i / 4.0))
		effect.add_bubble(center / 360.0, 44.0 / 360.0, 44.0 / 360.0)
	effect.observe_pointer(Vector2(325, 300), 0.02)
	effect.observe_pointer(Vector2(400, 300), 0.02)
	effect.reset_pointer()
	effect.observe_pointer(Vector2(635, 300), 0.02)
	effect.observe_pointer(Vector2(560, 300), 0.02)
	for index in [10, 11]:
		var bubble := effect.bubbles[index]
		assert(bubble.rupture != null)
		bubble.pop = bubble.rupture.arrival(0.0)
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		background.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color.BLACK if light else Color.WHITE
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var frame := stage.get_texture().get_image()
		for x in [364, 596]:
			assert(frame.get_pixel(x, 300) == background.color)
		for x in [436, 524]:
			assert(absf(frame.get_pixel(x, 300).get_luminance() - background.color.r) > 0.04)
		for x in range(320, 640):
			assert(absf(frame.get_pixel(x, 279).get_luminance() - stroke.color.r) < 0.06)
	effect.bubbles.clear()
	effect.reset_pointer()
	var large := effect.add_bubble(Vector2(0.8, 0.4), 0.12, 0.12)
	var small := effect.add_bubble(Vector2(0.958, 0.4), 0.04, 0.04)
	effect.merge_pair(large, small)
	large.fusion.progress = 0.67
	effect.observe_pointer(Vector2(380, 152), 0.02)
	effect.observe_pointer(Vector2(315, 152), 0.02)
	assert(large.rupture != null)
	large.pop = large.rupture.arrival(0.0)
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var merged := stage.get_texture().get_image()
	assert(merged.get_pixel(325, 152) == background.color)
	assert(absf(merged.get_pixel(255, 136).get_luminance() - background.color.r) > 0.04)
	stage.free()
	pass


## Intersect a real spray-only droplet with a two-pixel stroke. The capture
## must also follow the drop after the film has stopped drawing.
func rupture_and_droplet_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(480, 300)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var background := ColorRect.new()
	background.size = stage.size
	stage.add_child(background)
	var stroke := ColorRect.new()
	stroke.size = Vector2(2, 32)
	stage.add_child(stroke)
	# Closely spaced crossbars put ink at all four diagonal taps of a simple
	# edge detector. The gaps inside the glyph still need protection.
	for y in [14, 18]:
		var bar := ColorRect.new()
		bar.position = Vector2(-3, y)
		bar.size = Vector2(8, 1)
		stroke.add_child(bar)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var center := Vector2(240, 150) / 300.0
	var bubble := effect.add_bubble(center, 0.17, 0.17)
	bubble.age = bubble.lifetime
	bubble.noise_seed = 0.5
	bubble.depth = SoapBubbles.Depth.NEAR
	effect.start_pop(bubble)
	var burst := bubble.rupture
	var index := burst.sites.size() - 1
	var site := burst.sites[index]
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		background.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color.BLACK if light else Color.WHITE
		for bar: ColorRect in stroke.get_children():
			bar.color = stroke.color
		stroke.hide()
		bubble.position = center
		bubble.pop = burst.arrival(0.0)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var opening := stage.get_texture().get_image()
		assert(effect.spray.copy_mode == BackBufferCopy.COPY_MODE_DISABLED)
		assert(opening.get_pixel(240, 106) == background.color)
		assert(absf(opening.get_pixel(240, 198).get_luminance() - background.color.r) > 0.04)
		bubble.pop = 0.56
		var offset := Vector2(site.x, site.y) + burst.displacement(index, (bubble.pop - site.z) / SoapBubbles.POP_PER_SECOND)
		var pixel := Vector2i(328 if light else 154, 211)
		bubble.position = (Vector2(pixel) + Vector2.ONE * 0.5) / 300.0 - offset * bubble.radius
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		assert(not effect.films.visible and effect.spray.copy_mode == BackBufferCopy.COPY_MODE_RECT)
		assert(effect.spray.rect.has_point(Vector2(pixel)) and effect.spray.rect.size.x < stage.size.x)
		var drop := stage.get_texture().get_image().get_pixelv(pixel)
		assert(absf(drop.get_luminance() - background.color.r) > 0.04)
		stroke.position = Vector2(pixel) - Vector2(1, 16)
		stroke.show()
		await RenderingServer.frame_post_draw
		var protected := stage.get_texture().get_image()
		for y in range(pixel.y - 2, pixel.y + 3):
			assert(protected.get_pixel(pixel.x, y) == stroke.color)
		# The last detached bead can outlive the spray and move far from
		# its source. Its screen copy must move with it and protect the ink.
		bubble.pop = 0.99
		effect.bubbles.clear()
		var falling := SoapBubbles.Drip.new(bubble)
		falling.center = (Vector2(pixel) + Vector2.ONE * 0.5) / 300.0
		falling.radius = 4.0 / 300.0
		falling.opacity = 0.85
		falling.release()
		effect.drip = falling
		stroke.hide()
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		assert(effect.bead.is_visible_in_tree())
		assert(effect.spray.rect.has_point(Vector2(pixel)) and effect.spray.rect.size.x < 30.0)
		var lens := stage.get_texture().get_image().get_pixelv(pixel)
		assert(absf(lens.get_luminance() - background.color.r) > 0.04)
		stroke.show()
		await RenderingServer.frame_post_draw
		var through_bead := stage.get_texture().get_image()
		for y in range(pixel.y - 2, pixel.y + 3):
			assert(through_bead.get_pixel(pixel.x, y) == stroke.color)
		effect.drip = null
		# Aim an early, sideways-moving droplet at the same fine strokes.
		var touched := effect.add_bubble(center, 0.17, 0.17)
		touched.depth = SoapBubbles.Depth.NEAR
		touched.noise_seed = 0.5
		touched.strain = -touched.visible_strain(0.0)
		effect.spawning = true
		effect.reset_pointer()
		effect.observe_pointer(Vector2(228, 93), 1.0 / 30.0)
		effect.observe_pointer(Vector2(252, 105), 1.0 / 30.0)
		touched.pop = 0.50
		var first := touched.rupture.sites[0]
		offset = Vector2(first.x, first.y) + touched.rupture.displacement(0, touched.pop / SoapBubbles.POP_PER_SECOND)
		touched.position = (Vector2(pixel) + Vector2.ONE * 0.5) / 300.0 - offset * touched.radius
		stroke.hide()
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		assert(effect.spray.rect.has_point(Vector2(pixel)))
		assert(absf(stage.get_texture().get_image().get_pixelv(pixel).get_luminance() - background.color.r) > 0.02)
		stroke.show()
		await RenderingServer.frame_post_draw
		assert(stage.get_texture().get_image().get_pixelv(pixel) == stroke.color)
		effect.bubbles.clear()
		effect.bubbles.append(bubble)
	stage.free()
	pass


## A captured bead still uses the spray's stroke protection while it
## shrinks. Check that the mask is actually hiding a visible highlight.
func absorbed_spray_preserves_strokes_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.size = Vector2i(1600, 1000)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var background := ColorRect.new()
	background.size = stage.size
	stage.add_child(background)
	var stroke := ColorRect.new()
	stroke.size = Vector2(2, 24)
	stage.add_child(stroke)
	var effect := SoapBubbles.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	spray_pair(effect)
	effect.start_pop(effect.bubbles[0], 0.0)
	effect.step_bubbles(0.064)
	var contact := effect.spray_contacts[0]
	var wet := contact.bead_at(effect.bubble_time, effect.size.y)
	# The lower rim remains visible even against a white background.
	var pixel := Vector2i(wet.x, wet.y) + Vector2i.DOWN
	stroke.position = Vector2(pixel) - Vector2(1, 12)
	for light in [false, true]:
		effect.film.set_shader_parameter("light_mode", light)
		background.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color.BLACK if light else Color.WHITE
		stroke.hide()
		effect.spray_contacts.clear()
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var bare := stage.get_texture().get_image().get_pixelv(pixel)
		effect.spray_contacts.append(contact)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var bead := stage.get_texture().get_image().get_pixelv(pixel)
		assert(absf(bead.get_luminance() - bare.get_luminance()) > 0.02)
		stroke.show()
		await RenderingServer.frame_post_draw
		var protected := stage.get_texture().get_image().get_pixelv(pixel)
		assert(absf(protected.get_luminance() - stroke.color.r) < 0.02)
	stage.free()
	pass


func depth_planes_cross_without_contact_or_burst_test() -> void:
	var effect := SoapBubbles.new()
	effect.spawning = true
	var near := effect.add_bubble(Vector2(0.4, 0.5), 0.1, 0.1)
	var far := effect.add_bubble(Vector2(0.46, 0.5), 0.1, 0.1)
	near.depth = SoapBubbles.Depth.NEAR
	far.depth = SoapBubbles.Depth.FAR
	near.age = 1.0
	far.age = 1.0
	for _frame in 20:
		effect.separate_bubbles()
	assert(effect.bubbles.size() == 2)
	assert(near.position.is_equal_approx(Vector2(0.4, 0.5)))
	assert(far.position.is_equal_approx(Vector2(0.46, 0.5)))
	effect.start_pop(near)
	assert(far.velocity == Vector2.ZERO and far.strain_speed == Vector2.ZERO)
	assert(not far.waves_active)
	effect.free()
	pass


func gentle_merge_preserves_volume_and_velocity_test() -> void:
	var effect := SoapBubbles.new()
	effect.spawning = true
	effect.rng.seed = 691
	var small := effect.add_bubble(Vector2(0.48, 0.5), 0.08, 0.08)
	var large := effect.add_bubble(Vector2(0.65, 0.5), 0.10, 0.10)
	small.age = 2.0
	large.age = 4.0
	small.velocity = Vector2(0.03, -0.04)
	large.velocity = Vector2(-0.02, -0.05)
	large.draft = Vector2(0.01, -0.02)
	small.draft = Vector2(-0.01, 0.0)
	small.return_flow = Vector2(0.15, -0.60)
	large.return_flow = Vector2(-0.19, -0.27)
	var total := small.volume() + large.volume()
	var weight := small.volume() / total
	var center := large.position.lerp(small.position, weight)
	var velocity := large.velocity.lerp(small.velocity, weight)
	var travel := large.travel_velocity().lerp(small.travel_velocity(), weight)
	var flow := large.return_flow.lerp(small.return_flow, 64.0 / 164.0)
	large.squeeze(Vector2.UP, 1.0)
	effect.merge_pair(large, small)
	assert(not large.waves_active)
	assert(effect.bubbles.size() == 1 and effect.bubbles[0] == large)
	assert(absf(large.volume() - total) < 0.0000001)
	assert(large.position.is_equal_approx(center))
	assert(large.velocity.is_equal_approx(velocity))
	assert(large.travel_velocity().is_equal_approx(travel))
	assert(large.return_flow.is_equal_approx(flow))
	assert(large.fusion != null and not large.can_merge())
	assert(large.radius == large.target_radius and large.radius <= SoapBubbles.MERGE_RADIUS_LIMIT)
	effect.step_bubbles(0.25)
	effect.step_bubbles(0.25)
	assert(large.fusion == null and not large.can_merge())
	assert(large.waves_active and large.wave_cos.length_squared() > 0.0)
	for _frame in 5:
		effect.step_bubbles(0.25)
	assert(large.can_merge())
	effect.free()
	pass


func equal_merge_cancels_asymmetric_waves_test() -> void:
	var effect := SoapBubbles.new()
	var a := effect.add_bubble(Vector2(0.5, 0.5), 0.08, 0.08)
	var b := effect.add_bubble(Vector2(0.65, 0.5), 0.08, 0.08)
	effect.merge_pair(a, b)
	a.squeeze(Vector2.UP, 1.0)
	assert(not a.waves_active)
	effect.advance_fusion(a, SoapBubbles.MERGE_DURATION)
	a.relax(SoapBubbles.MAX_STEP)
	assert(is_zero_approx(a.wave_cos.x) and is_zero_approx(a.wave_cos.z))
	assert(a.wave_cos.y > 0.0 and a.wave_cos.w > 0.0)
	assert(a.wave_sin == Vector4.ZERO)
	effect.free()
	pass


func contact_film_drains_slower_as_it_thins_and_refills_under_shear_test() -> void:
	var wet := SoapBubbles.ContactFilm.new()
	var pressed := SoapBubbles.ContactFilm.new()
	var sliding := SoapBubbles.ContactFilm.new()
	var small := SoapBubbles.ContactFilm.new()
	for _frame in 4:
		wet.advance(SoapBubbles.MAX_STEP, 0.1, 0.0006, 0.0, 0.0, 0.3)
		pressed.advance(SoapBubbles.MAX_STEP, 0.1, 0.004, 0.0, 0.0, 0.3)
		sliding.advance(SoapBubbles.MAX_STEP, 0.1, 0.004, 0.0, 0.06, 0.3)
		small.advance(SoapBubbles.MAX_STEP, 0.06, 0.0024, 0.0, 0.0, 0.3)
	var middle := pressed.thickness()
	assert(small.thickness() < middle and middle < wet.thickness() and middle < sliding.thickness())
	pressed.advance(4.0 * SoapBubbles.MAX_STEP, 0.1, 0.004, 0.0, 0.0, 0.3)
	var thinnest := pressed.thickness()
	assert(thinnest < middle and middle - thinnest < 1.0 - middle)
	pressed.advance(0.12, 0.1, 0.004, 0.0, 0.08, 0.3)
	var refilled := pressed.thickness()
	assert(refilled > thinnest and refilled < 1.0)
	pressed.advance(0.1, 0.1, 0.0001, -0.05, 0.0, 0.3)
	assert(pressed.thickness() > refilled and pressed.thickness() < 1.0)
	var split := SoapBubbles.ContactFilm.new()
	for _i in 8:
		split.advance(0.5 * SoapBubbles.MAX_STEP, 0.1, 0.004, 0.0, 0.06, 0.3)
	assert(is_equal_approx(split.thickness(), sliding.thickness()))
	pass


func independent_contacts_reset_on_release_pop_and_eviction_test() -> void:
	var effect := SoapBubbles.new()
	var a := effect.add_bubble(Vector2(0.5, 0.5), 0.1, 0.1)
	var b := effect.add_bubble(Vector2(0.698, 0.5), 0.1, 0.1)
	for _frame in 6:
		effect.separate_bubbles()
		a.velocity = Vector2.ZERO
		b.velocity = Vector2.ZERO
	var c := effect.add_bubble(Vector2(0.5, 0.698), 0.1, 0.1)
	effect.separate_bubbles()
	var ab := a.contact_with(b)
	var ac := a.contact_with(c)
	assert(ab == b.contact_with(a) and ac == c.contact_with(a))
	assert(ab != ac and ab.thickness() < ac.thickness())
	c.position.y = 0.78
	effect.separate_bubbles()
	assert(a.contact_with(c) == null and c.interfaces.is_empty() and a.contact_with(b) == ab)
	c.position.y = 0.698
	effect.separate_bubbles()
	assert(a.contact_with(c) != ac)
	effect.start_pop(c)
	assert(c.interfaces.is_empty() and a.interfaces.size() == 1)
	for _i in SoapBubbles.MAX_BUBBLES - 1:
		effect.add_bubble(Vector2(1.2, 0.5), 0.07, 0.07)
	assert(not effect.bubbles.has(a) and effect.bubbles.has(b))
	assert(b.interfaces.is_empty() and a.interfaces.is_empty())
	effect.free()
	pass


## With the same normal approach a glancing pass replenishes the film,
## even when both speeds stay below the hard-impact exclusion.
func glancing_film_survives_while_held_contact_joins_test() -> void:
	for fps in [30, 60, 120, 240]:
		for glancing in [true, false]:
			var effect := SoapBubbles.new()
			effect.rng.seed = 40
			effect.spawning = true
			var a := effect.add_bubble(Vector2(0.77, 0.55), 0.114, 0.114)
			var b := effect.add_bubble(Vector2(0.995, 0.55), 0.089, 0.089)
			a.age = 3.0
			b.age = 4.0
			a.velocity = Vector2(0.04, 0.015 if glancing else 0.0)
			b.velocity = -a.velocity
			var contact_frames := 0
			for _i in fps:
				effect.step_bubbles(1.0 / fps)
				var layer := a.contact_with(b)
				if layer != null:
					assert(not layer.rebound_only)
					contact_frames += 1
			assert(a.interfaces.is_empty() and b.interfaces.is_empty())
			assert(effect.bubbles.size() == (2 if glancing else 1))
			if glancing:
				assert(contact_frames > 0.2 * fps and a.position.distance_to(b.position) > a.radius + b.radius)
			effect.free()
	pass


func sustained_contact_required_for_merge_test() -> void:
	var effect := SoapBubbles.new()
	effect.spawning = true
	effect.rng.seed = 40
	var a := effect.add_bubble(Vector2(0.77, 0.55), 0.114, 0.114)
	var b := effect.add_bubble(Vector2(0.995, 0.55), 0.089, 0.089)
	a.velocity.x = 0.04
	b.velocity.x = -0.04
	a.age = 3.0
	b.age = 4.0
	for _frame in 21:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	var layer := a.contact_with(b)
	assert(effect.bubbles.size() == 2 and layer != null)
	assert(layer.thickness() < 1.0 and layer.thickness() > SoapBubbles.ContactFilm.CRITICAL)
	for _frame in 10:
		effect.step_bubbles(SoapBubbles.MAX_STEP)
	assert(effect.bubbles.size() == 1 and a.fusion != null)
	await effect.on_agent_end(1, "")
	effect.step_bubbles(0.25)
	effect.step_bubbles(0.25)
	assert(effect.bubbles.is_empty())
	effect.free()
	pass


func merge_exclusions_test() -> void:
	for scenario in ["tool", "fast", "oversize", "inflating", "ending", "separated"]:
		var effect := SoapBubbles.new()
		effect.spawning = true
		var radius := 0.12 if scenario == "oversize" else 0.085
		var a := effect.add_bubble(Vector2(0.4, 0.5), radius, radius)
		var b := effect.add_bubble(Vector2(0.4 + radius * 1.99, 0.5), radius, radius)
		a.age = 1.0
		b.age = 1.0
		match scenario:
			"tool":
				b.key = "pending"
			"fast":
				a.velocity.x = 0.2
			"inflating":
				a.target_radius = 0.105
			"ending":
				await effect.on_agent_end(1, "")
		for frame in 60:
			if scenario == "separated" and frame % 4 == 0:
				b.position.x += 0.3
				effect.separate_bubbles()
				b.position.x -= 0.3
			effect.separate_bubbles()
			a.velocity = Vector2.ZERO
			b.velocity = Vector2.ZERO
		assert(effect.bubbles.size() == 2, scenario)
		if scenario == "fast":
			var layer := a.contact_with(b)
			assert(layer.rebound_only and layer.thickness() < SoapBubbles.ContactFilm.CRITICAL)
			b.position.x += 0.1
			effect.separate_bubbles()
			b.position.x -= 0.1
			effect.separate_bubbles()
			assert(not a.contact_with(b).rebound_only)
		effect.free()
	pass
