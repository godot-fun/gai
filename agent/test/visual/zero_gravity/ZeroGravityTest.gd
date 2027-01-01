static func visual_script_instantiates_test() -> void:
	var effect: Variant = ZeroGravity.new()
	assert(effect.get_script() == ZeroGravity)
	effect.free()
	pass


static func streamed_chunks_keep_pressure_restrained_test() -> void:
	var effect := ZeroGravity.new()
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.field_energy, 0.003))
	effect.field_energy = 0.0
	effect.on_message_update(1, "a".repeat(10), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.field_energy, 0.016))
	effect.field_energy = 0.0
	effect.on_message_update(1, "a".repeat(1000), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.field_energy, 0.042))
	effect.free()
	pass


static func field_center_stays_inside_effective_viewport_test() -> void:
	assert(ZeroGravity.clamp_field_center(Vector2(-1.0, 2.0)).is_equal_approx(Vector2(0.08, 0.90)))
	assert(ZeroGravity.clamp_field_center(Vector2(0.5, 0.5)).is_equal_approx(Vector2(0.5, 0.5)))
	pass


static func body_effect_covers_full_viewport_test() -> void:
	assert(ZeroGravity.body_effect_rect(Vector2(1920.0, 1080.0), 0.0).is_equal_approx(Vector4(0.0, 0.0, 1.0, 1.0)))
	assert(ZeroGravity.body_effect_rect(Vector2.ZERO, 48.0) == Vector4.ZERO)
	pass


static func semantic_mass_makes_thinking_light_and_tools_heavy_test() -> void:
	var thinking_mass: float = ZeroGravity.semantic_mass_for_path("ThinkingBubble.gd", 92.0)
	var agent_mass: float = ZeroGravity.semantic_mass_for_path("AgentBubble.gd", 92.0)
	var tool_mass: float = ZeroGravity.semantic_mass_for_path("ToolBubble.gd", 92.0)
	assert(thinking_mass < agent_mass)
	assert(tool_mass > agent_mass)
	assert(ZeroGravity.semantic_mass_for_path("AgentBubble.gd", 300.0) > agent_mass)
	pass


static func field_contact_is_strongest_near_center_test() -> void:
	assert(ZeroGravity.ellipse_contact(Vector2.ZERO, Vector2.ZERO, 100.0, 0.72) > 0.99)
	assert(ZeroGravity.ellipse_contact(Vector2(200.0, 0.0), Vector2.ZERO, 100.0, 0.72) < 0.01)
	pass


static func sidebar_uses_a_broad_vertical_field_test() -> void:
	assert(ZeroGravity.axis_contact(500.0, 500.0, 200.0) > 0.99)
	assert(ZeroGravity.axis_contact(900.0, 500.0, 200.0) < 0.01)
	pass


static func sidebar_reevaluation_runs_only_during_active_motion_test() -> void:
	var interval: float = ZeroGravity.SIDEBAR_REEVALUATE_SECONDS
	assert(not ZeroGravity.should_reevaluate_sidebar(0.0, 0.0, interval * 2.0))
	assert(not ZeroGravity.should_reevaluate_sidebar(1.0, 1.0, interval * 0.5))
	assert(ZeroGravity.should_reevaluate_sidebar(0.2, 0.0, interval))
	assert(ZeroGravity.should_reevaluate_sidebar(0.0, 0.2, interval))
	pass


func retiring_sidebar_body_waits_until_it_has_settled_test() -> void:
	var effect: Variant = ZeroGravity.new()
	var control := Control.new()
	var body: Variant = ZeroGravity.FloatingBodyState.new(control, 1.0, 0.5, true, ZeroGravity.SIDEBAR_MOTION_SCALE)
	body.target_participation = 0.0
	body.participation = 0.5
	effect.bodies.append(body)
	effect.retire_settled_sidebar_bodies()
	assert(effect.bodies.size() == 1)
	body.participation = 0.0
	effect.retire_settled_sidebar_bodies()
	assert(effect.bodies.is_empty())
	control.free()
	effect.free()
	pass


func field_spring_arrives_and_heals_test() -> void:
	var effect: Variant = ZeroGravity.new()
	effect.field_energy = 1.0
	for _index in range(16):
		effect.step_field(1.0 / 60.0)
	assert(effect.field_strength > 0.0)
	assert(effect.field_energy < 1.0)
	effect.field_energy = 0.0
	for _index in range(220):
		effect.step_field(1.0 / 60.0)
	assert(effect.field_strength < 0.01)
	effect.free()
	pass


func inertial_momentum_outlives_force_test() -> void:
	var effect: Variant = ZeroGravity.new()
	effect.pulse(1.0)
	for _index in range(120):
		effect.step_field(1.0 / 60.0)
	assert(effect.drift_momentum > effect.field_energy)
	assert(effect.drift_momentum > 0.0)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect: Variant = ZeroGravity.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.zero_gravity_material != null)
	assert(effect.zero_gravity_material.shader != null)
	var control := Control.new()
	var body: Variant = ZeroGravity.FloatingBodyState.new(control, 1.0, 0.5)
	body.rect = Rect2(100.0, 120.0, 640.0, 96.0)
	body.offset = Vector2(24.0, -18.0)
	body.depth = 0.8
	effect.bodies.append(body)
	var far_body := ZeroGravity.FloatingBodyState.new(control, 1.0, 0.1)
	far_body.rect = Rect2(100, 230, 640, 96)
	far_body.depth = 0.12
	far_body.lift = 1.0
	far_body.tilt = Vector2(0.25, -0.36)
	effect.bodies.append(far_body)
	effect.size = Vector2(1920.0, 1080.0)
	effect.apply_shader_state()
	assert(effect.zero_gravity_material.get_shader_parameter("body_count") == 2)
	assert(effect.active_bodies[0] == far_body and effect.bodies[0] == body)
	var packed_rects: PackedVector4Array = effect.zero_gravity_material.get_shader_parameter("body_rects")
	var packed_motions: PackedVector4Array = effect.zero_gravity_material.get_shader_parameter("body_motions")
	var packed_poses: PackedVector4Array = effect.zero_gravity_material.get_shader_parameter("body_poses")
	assert(packed_rects.size() == ZeroGravity.MAX_BODY_COUNT)
	assert(packed_motions.size() == ZeroGravity.MAX_BODY_COUNT)
	assert(packed_poses.size() == ZeroGravity.MAX_BODY_COUNT)
	assert(packed_poses[0].is_equal_approx(Vector4(0.25, -0.36, 0.12, 1.0)))
	control.free()
	effect.queue_free()
	await scene_tree.process_frame
	pass


func mount_effect(view: SubViewport) -> ZeroGravity:
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.ZERO_GRAVITY) as ZeroGravity
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	return effect


func blank_viewport_stays_clear_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := mount_effect(view)
	for frame in 10:
		effect._process(0.1)
	assert(effect.bodies.is_empty() and not effect.plates.visible)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	view.free()
	pass


func preview_buttons_float_without_changing_layout_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var row := HFlowContainer.new()
	row.size = Vector2(920, 200)
	row.position = Vector2(10, 180)
	view.add_child(row)
	for index in 6:
		var button := Button.new()
		button.custom_minimum_size = Vector2(180, 40)
		row.add_child(button)
	await tree.process_frame
	var first := row.get_child(0) as Button
	var layout := first.get_global_rect()
	var effect := mount_effect(view)
	assert(effect.bodies.size() == 6)
	for frame in 100:
		effect._process(0.1)
	assert(effect.active_bodies.size() == 6 and effect.plates.visible)
	assert(effect.bodies[0].lift > 0.1 and effect.field_energy == 0.0)
	assert(first.get_global_rect() == layout and first.rotation == 0.0)
	var phase := effect.motion_phase
	view.size = Vector2i(540, 960)
	effect._process(0.1)
	assert(effect.motion_phase > phase)
	assert(effect.active_bodies.size() < 6)
	first.hide()
	effect._process(0.1)
	assert(not effect.active_bodies.has(effect.find_body_for_control(first)))
	view.free()
	pass


func tool_bursts_keep_plate_motion_bounded_test() -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(960, 540)
	var control := Control.new()
	var body := ZeroGravity.FloatingBodyState.new(control, 0.64, 0.95)
	body.rect = Rect2(120, 160, 720, 120)
	effect.bodies.append(body)
	effect.elapsed = 1.0
	for frame in 100:
		effect.on_tool_execution_start(1, "a", "read", {})
		effect.step_field(1.0 / 60.0)
		effect.step_bodies(1.0 / 60.0)
		assert(body.lift <= 1.0 and absf(body.rotation) <= PI)
		assert(absf(body.angular_velocity) <= 255.0 / body.rect.size.x + 0.0001)
		assert(body.depth >= 0.0 and body.depth <= 1.0)
		assert(body.velocity.is_finite() and body.center.is_finite())
		if body.lift > 0.15:
			assert(effect.arena.grow(0.01).encloses(Rect2(body.center - body.extent, body.extent * 2.0)))
	assert(effect.reaction_impulse.length() <= ZeroGravity.MAX_IMPULSE + 0.01)
	assert(body.lift > 0.1)
	control.free()
	effect.free()
	pass


func moving_plates_follow_scroll_and_exclude_composer_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var scroll := Control.new()
	scroll.position = Vector2(200, 56)
	scroll.size = Vector2(760, 484)
	view.add_child(scroll)
	var list := Control.new()
	list.name = "ChatListsContainer"
	scroll.add_child(list)
	var bubble := AgentBubble.new()
	bubble.position = Vector2(10, 300)
	bubble.size = Vector2(720, 160)
	list.add_child(bubble)
	var bar := Control.new()
	bar.name = "InputBar"
	bar.position.y = 440.0
	view.add_child(bar)
	var wrap := Control.new()
	wrap.name = "InputWrap"
	wrap.position.y = -35.0
	bar.add_child(wrap)
	var effect := mount_effect(view)
	assert(effect.bodies.size() == 1)
	var body := effect.bodies[0]
	assert(body.rect.end.y == 405.0)
	list.position.y = -380.0
	effect._process(1.0 / 60.0)
	assert(body.rect.position.y == 56.0 and body.rect.size.y == 80.0)
	for frame in 10:
		effect._process(0.1)
	assert(not effect.plates.visible)
	list.position.y = -180
	effect._process(0.1)
	assert(effect.plates.visible and effect.active_bodies.has(body))
	var motion := InputEventMouseMotion.new()
	motion.position = body.rect.get_center()
	motion.relative = Vector2(8, 6)
	view.push_input(motion, true)
	effect._process(0.12)
	assert(body.clearance == 0.0 and not effect.plates.visible)
	list.hide()
	effect._process(0.01)
	assert(not body.rect.has_area())
	bubble.free()
	effect._process(0.01)
	assert(not effect.plates.visible)
	view.free()
	pass


func visual_layer_landing_restart_and_stop_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := mount_effect(view)
	var layer := effect.get_parent() as VisualLayer
	for frame in 10:
		effect._process(0.1)
	layer.on_session_stop(-301, "")
	effect._process(0.12)
	assert(layer.finishing and effect.lift < 1.0 and effect.lift > 0.8)
	var phase := effect.motion_phase
	layer.on_agent_start(-302)
	await tree.process_frame
	assert(effect.running and not layer.finishing and effect.motion_phase >= phase)
	await layer.on_session_stop(-302, "Stop.")
	assert(effect.lift == 0.0 and not effect.plates.visible)
	assert(effect.bodies.is_empty())
	effect.fade_tween.custom_step(1.0)
	assert(not effect.visible)
	view.free()
	pass


func low_frame_rate_tracks_realtime_and_lands_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := mount_effect(view)
	for frame in 60:
		effect._process(1.0 / 60.0)
	var phase := effect.motion_phase
	var center := effect.field_center
	effect.reset_zero_gravity()
	effect.on_agent_start(2)
	for frame in 10:
		effect._process(0.1)
	assert(is_equal_approx(effect.motion_phase, phase))
	assert(effect.field_center.is_equal_approx(center))
	effect.on_agent_end(2, "")
	for frame in ceili(ZeroGravity.LANDING_SECONDS * 10.0):
		effect._process(0.1)
	await tree.process_frame
	assert(not effect.running and effect.landing_time == 0.0)
	assert(effect.lift == 0.0 and not effect.plates.visible)
	view.free()
	pass


func free_flight_has_no_layout_tether_test() -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(1280, 720)
	var control := Control.new()
	var body := ZeroGravity.FloatingBodyState.new(control, 1.0, 0.5)
	body.rect = Rect2(80, 330, 120, 60)
	body.launched = true
	body.age = 2.0
	body.center = body.rect.get_center()
	body.velocity = Vector2(200, 0)
	body.angular_velocity = 1.0
	effect.bodies.append(body)
	for frame in 240:
		effect.step_bodies(1.0 / 120.0)
	assert(body.offset.distance_to(Vector2(400, 0)) < 0.1)
	assert(absf(body.rotation - 2.0) < 0.001)
	assert(body.velocity.is_equal_approx(Vector2(200, 0)))
	control.free()
	effect.free()
	pass


func two_plates_exchange_momentum_test() -> void:
	var a := ZeroGravity.PlatePhysics.Body.new()
	var b := ZeroGravity.PlatePhysics.Body.new()
	a.center = Vector2(100, 100)
	b.center = Vector2(202, 100)
	a.velocity = Vector2(180, 0)
	b.velocity = Vector2(-90, 0)
	b.mass = 2.0
	a.update_shape(Vector2(100, 40))
	b.update_shape(Vector2(100, 40))
	assert(ZeroGravity.PlatePhysics.collide(a, b))
	assert(a.velocity.x < 0.0 and b.velocity.x > 0.0)
	assert((a.velocity * a.mass + b.velocity * b.mass).length() < 0.01)
	assert(a.angular_velocity == 0.0 and b.angular_velocity == 0.0)
	assert(b.center.x - a.center.x >= 104.0 - 0.001)
	assert(not ZeroGravity.PlatePhysics.collide(a, b))
	pass


func glancing_hit_spins_and_rotated_near_miss_passes_test() -> void:
	var a := ZeroGravity.PlatePhysics.Body.new()
	var b := ZeroGravity.PlatePhysics.Body.new()
	a.center = Vector2(100, 100)
	b.center = Vector2(200, 124)
	a.velocity = Vector2(180, 0)
	a.update_shape(Vector2(100, 40))
	b.update_shape(Vector2(100, 40))
	assert(ZeroGravity.PlatePhysics.collide(a, b))
	assert(absf(a.angular_velocity) > 0.1 and absf(b.angular_velocity) > 0.1)
	a.rotation = PI / 4.0
	b.rotation = a.rotation
	a.update_shape(Vector2(140, 20))
	b.update_shape(Vector2(140, 20))
	b.center = a.center + a.axis_y * 30.0
	a.velocity = a.axis_y * 100.0
	b.velocity = -a.velocity
	assert(not ZeroGravity.PlatePhysics.collide(a, b))
	assert(a.velocity.is_equal_approx(a.axis_y * 100.0))
	pass


func tilted_corner_bounces_off_wall_test() -> void:
	var plate := ZeroGravity.PlatePhysics.Body.new()
	plate.center = Vector2(25, 160)
	plate.rotation = 0.55
	plate.velocity = Vector2(-150, 25)
	plate.update_shape(Vector2(130, 36))
	plate.confine(Rect2(0, 0, 480, 320))
	assert(plate.center.x >= plate.extent.x - 0.01)
	assert(plate.velocity.x > 0.0 and absf(plate.angular_velocity) > 0.1)
	assert(plate.velocity.y == 25.0)
	pass


func return_preserves_initial_motion_and_tracks_live_slot_test() -> void:
	var effect := ZeroGravity.new()
	var control := Control.new()
	var body := ZeroGravity.FloatingBodyState.new(control, 1.0, 0.5)
	body.rect = Rect2(100, 150, 140, 50)
	body.launched = true
	body.lift = 1.0
	body.center = Vector2(680, 440)
	body.rotation = 2.2
	body.velocity = Vector2(140, 90)
	body.angular_velocity = 0.8
	effect.bodies.append(body)
	effect.lift = 1.0
	effect.on_agent_end(1, "")
	effect.step_landing(0.001)
	assert(body.center.x > 680.0 and body.rotation > 2.2)
	body.rect.position = Vector2(420, 250)
	effect.step_landing(ZeroGravity.LANDING_SECONDS)
	assert(body.center.is_equal_approx(body.rect.get_center()))
	assert(body.offset.is_zero_approx() and body.velocity.is_zero_approx())
	assert(is_zero_approx(body.rotation) and is_zero_approx(body.angular_velocity))
	assert(is_equal_approx(body.flight_scale, 1.0))
	control.free()
	effect.free()
	pass


func shared_arena_deflects_a_sidebar_row_and_message_test() -> void:
	check_shared_contact(Rect2(580, 280, 680, 100), true)
	check_shared_contact(Rect2(260, 280, 1000, 100), false)
	pass


func check_shared_contact(message_rect: Rect2, crosses_first: bool) -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(1280, 720)
	effect.chat_clip = Rect2(240, 48, 1040, 572)
	effect.sidebar_clip = Rect2(0, 100, 240, 520)
	var row := Control.new()
	var message := Control.new()
	var a := ZeroGravity.FloatingBodyState.new(row, 0.8, 0.35, true)
	var b := ZeroGravity.FloatingBodyState.new(message, 1.5, 0.75)
	a.rect = Rect2(8, 300, 224, 40)
	b.rect = message_rect
	a.velocity = Vector2(240, 0)
	b.velocity = Vector2(-180, 0)
	for body: ZeroGravity.FloatingBodyState in [a, b]:
		body.launched = true
		body.age = 1.0
		body.center = body.rect.get_center()
		effect.bodies.append(body)
	var crossed := false
	var hit := false
	for frame in 180:
		effect.step_bodies(1.0 / 120.0)
		crossed = crossed or a.center.x > 240.0
		if a.impact > 0.0 and b.impact > 0.0:
			hit = true
			break
	assert(hit and crossed == crosses_first)
	assert(a.velocity.x < 0.0 and b.velocity.x > -180.0)
	if crosses_first:
		assert(a.offset.length() > 120.0 and b.offset.length() > 100.0)
	else:
		assert(a.offset.length() > 0.0 and b.offset.length() > 0.0)
	row.free()
	message.free()
	effect.free()
	pass


func return_keeps_rotating_corners_inside_the_view_test() -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(960, 540)
	effect.lift = 1.0
	var button := Button.new()
	var body := ZeroGravity.FloatingBodyState.new(button, 1.0, 0.55)
	body.rect = Rect2(720, 72, 200, 40)
	body.center = Vector2(110, 30)
	body.velocity = Vector2(-180, -120)
	body.rotation = -0.15
	body.angular_velocity = -2.0
	body.launched = true
	body.flight_scale = 0.67
	body.lift = 1.0
	effect.bodies.append(body)
	effect.on_agent_end(1, "")
	for frame in ceili(ZeroGravity.LANDING_SECONDS * 120.0):
		effect.step_landing(1.0 / 120.0)
		var extent := body.face_extent
		assert(effect.arena.grow(0.01).encloses(Rect2(body.center - extent, extent * 2.0)))
	assert(body.offset.is_zero_approx() and is_zero_approx(body.lift))
	button.free()
	effect.free()
	pass


func separated_depths_pass_or_meet_without_sideways_jump_test() -> void:
	var a := ZeroGravity.PlatePhysics.Body.new()
	var b := ZeroGravity.PlatePhysics.Body.new()
	a.center = Vector2(200, 140)
	b.center = Vector2(220, 140)
	a.velocity = Vector2(50, 0)
	b.velocity = Vector2(-40, 0)
	a.mass = 2.0
	a.update_shape(Vector2(240, 72))
	b.update_shape(Vector2(240, 72))
	a.depth = 0.14
	b.depth = 0.86
	assert(not ZeroGravity.PlatePhysics.collide(a, b))
	a.depth = 0.4
	b.depth = a.depth + ZeroGravity.PlatePhysics.DEPTH_GAP - 0.002
	a.depth_velocity = 0.05
	b.depth_velocity = -0.1
	assert(ZeroGravity.PlatePhysics.collide(a, b))
	assert(a.center == Vector2(200, 140) and b.center == Vector2(220, 140))
	assert(a.velocity == Vector2(50, 0) and b.velocity == Vector2(-40, 0))
	assert(is_equal_approx(b.depth - a.depth, ZeroGravity.PlatePhysics.DEPTH_GAP))
	assert(a.depth_velocity < 0.0 and b.depth_velocity > 0.0)
	assert(is_zero_approx(a.mass * a.depth_velocity + b.mass * b.depth_velocity))
	pass


func slow_free_body_has_no_speed_floor_test() -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(1280, 720)
	var control := Control.new()
	var body := ZeroGravity.FloatingBodyState.new(control, 1.0, 0.31)
	body.rect = Rect2(410, 310, 160, 50)
	body.launched = true
	body.age = 2.0
	body.center = body.rect.get_center()
	body.velocity = Vector2(4, -3)
	effect.bodies.append(body)
	for frame in 240:
		effect.step_bodies(ZeroGravity.STEP_SECONDS)
	assert(body.velocity == Vector2(4, -3))
	assert(body.offset.distance_to(Vector2(8, -6)) < 0.02)
	control.free()
	effect.free()
	pass


func release_is_staggered_and_large_messages_turn_slowly_test() -> void:
	var control := Control.new()
	var row := ZeroGravity.FloatingBodyState.new(control, 0.64, 0.55, true)
	var message := ZeroGravity.FloatingBodyState.new(control, 1.42, 0.55)
	row.rect = Rect2(8, 160, 220, 44)
	message.rect = Rect2(260, 160, 1000, 112)
	assert(row.release_delay(0.5) + 0.4 < message.release_delay(0.5))
	row.launch(0, 100.0)
	message.launch(1, 100.0)
	assert(row.velocity.length() > message.velocity.length())
	assert(absf(message.angular_velocity) <= deg_to_rad(10.0))
	assert(absf(row.angular_velocity) > absf(message.angular_velocity))
	assert(not is_equal_approx(row.depth, message.depth))
	control.free()
	pass


func perspective_tracks_depth_and_wide_turns_fit_test() -> void:
	var control := Control.new()
	var body := ZeroGravity.FloatingBodyState.new(control, 1.10, 0.23)
	var area := Rect2(0, 48, 1280, 572)
	body.rect = Rect2(260, 72, 1000, 112)
	body.lift = 1.0
	body.depth = 0.10
	body.update_projection(area)
	var far_width := body.face_extent.x
	body.depth = 0.90
	body.update_projection(area)
	assert(body.face_extent.x > 1.28 * far_width)
	assert(body.face_extent.x * 2.0 > 750.0)
	assert(body.projection_offset.length() > 1.0)
	for degree in range(0, 360, 5):
		body.rotation = deg_to_rad(degree)
		body.tumble_time += 0.08
		body.update_projection(area)
		assert(body.extent.x * 2.0 <= area.size.x and body.extent.y * 2.0 <= area.size.y)
	body.lift = 0.0
	body.rotation = 0.0
	body.update_projection(area)
	assert(body.tilt.is_zero_approx() and body.projection_offset.is_zero_approx())
	assert((body.face_extent * 2.0).is_equal_approx(body.rect.size))
	control.free()
	pass


func far_flights_take_longer_and_can_resume_mid_return_test() -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(1280, 720)
	effect.lift = 1.0
	effect.elapsed = 5.0
	var control := Control.new()
	var near := ZeroGravity.FloatingBodyState.new(control, 0.8, 0.5, true)
	var far := ZeroGravity.FloatingBodyState.new(control, 0.8, 0.5, true)
	for body: ZeroGravity.FloatingBodyState in [near, far]:
		body.rect = Rect2(12, 180, 160, 40)
		body.launch(0, 90.0)
		body.lift = 1.0
		body.age = 4.0
		effect.bodies.append(body)
	near.center = Vector2(140, 360)
	far.center = Vector2(1170, 400)
	effect.on_agent_end(1, "")
	assert(far.return_delay < near.return_delay and far.return_end > near.return_end)
	effect.step_landing(ZeroGravity.LANDING_SECONDS * 0.65)
	var position := far.center
	var tilt := far.tilt
	var scale := far.flight_scale
	effect.on_agent_start(2)
	effect.step_bodies(ZeroGravity.STEP_SECONDS)
	assert(effect.running and effect.landing_time == 0.0)
	assert(far.center.distance_to(position) < 3.0)
	assert(far.center.x < position.x)
	effect.on_agent_end(2, "Stop.")
	assert(effect.landing_duration >= ZeroGravity.STOP_SECONDS and effect.landing_duration < ZeroGravity.LANDING_SECONDS)
	assert(far.tilt.distance_to(tilt) < 0.02 and absf(far.flight_scale - scale) < 0.02)
	control.free()
	effect.free()
	pass


func live_sidebar_restores_scenery_and_suspends_backdrop_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var sidebar := preload("res://agent/views/sidebar/AgentSessionSidebar.tscn").instantiate() as AgentSessionSidebar
	sidebar.size = Vector2(320, 540)
	view.add_child(sidebar)
	sidebar.setup()
	sidebar.append_row(-991, "Demo", false)
	var row := sidebar.session_rows[-991]
	row.set_title("Demo")
	row.set_selected(true)
	await tree.process_frame
	await tree.process_frame
	var slot := row.get_global_rect()
	var effect := mount_effect(view)
	for frame in 25:
		effect._process(0.1)
	assert(effect.active_bodies.size() == 1)
	assert(effect.active_bodies[0].control == row and row.get_global_rect() == slot)
	assert(effect.snapshot.visible and effect.backdrop != null)
	assert(effect.scenery.material == sidebar.landscape.material)
	assert(effect.backdrop.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	sidebar.show_scenery(false)
	effect._process(0.1)
	assert(effect.backdrop.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	sidebar.show_scenery(true)
	effect._process(0.1)
	assert(effect.backdrop.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	effect.reset_zero_gravity()
	assert(not effect.snapshot.visible and not effect.plates.visible)
	assert(effect.backdrop.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	view.free()
	pass


func stop_duration_gives_a_distant_plate_time_to_return_test() -> void:
	var effect := ZeroGravity.new()
	effect.size = Vector2(1280, 720)
	effect.lift = 1.0
	var control := Control.new()
	var body := ZeroGravity.FloatingBodyState.new(control, 0.7, 0.9, true)
	body.rect = Rect2(8, 80, 112, 34)
	body.launch(0, 80.0)
	body.lift = 1.0
	body.center = Vector2(1200, 560)
	effect.bodies.append(body)
	effect.on_agent_end(1, "Stop.")
	assert(is_equal_approx(effect.landing_duration, ZeroGravity.LONG_STOP_SECONDS))
	effect.step_landing(effect.landing_duration)
	assert(body.center.is_equal_approx(body.rect.get_center()))
	assert(body.flight_scale == 1.0 and is_zero_approx(body.rotation))
	control.free()
	effect.free()
	pass
