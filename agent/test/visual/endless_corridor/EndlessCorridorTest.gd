extends RefCounted


static func factory_creates_corridor_test() -> void:
	var effect := Visuals.create(Visuals.Type.ENDLESS_CORRIDOR)
	assert(effect is EndlessCorridor)
	effect.free()
	pass


func streams_are_bounded_and_decay_independently_test() -> void:
	var effect := EndlessCorridor.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.writing == 0.0)
	effect.on_message_update(1, "推理", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.thought > 0.0 and effect.writing == 0.0)
	var initial := effect.thought
	for i in 100:
		effect.on_message_update(1, "abc".repeat(250), OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.writing > 0.9 and effect.writing <= 1.0 and effect.thought == initial)
	for frame in 600:
		effect.advance(1.0 / 60.0)
	assert(effect.writing < 0.001 and effect.thought < 0.001)
	assert(is_equal_approx(effect.speed, EndlessCorridor.CRUISE))
	effect.free()
	pass


func concurrent_sessions_keep_their_own_tools_test() -> void:
	var effect := EndlessCorridor.new()
	effect.on_tool_execution_start(1, "shared", "read", {})
	effect.on_tool_execution_start(2, "shared", "edit", {})
	effect.on_tool_execution_start(2, "shared", "edit", {})
	effect.on_tool_execution_start(2, "scan", "grep", {})
	assert(effect.calls.size() == 2 and effect.calls[2].size() == 2)
	effect.advance(0.5)
	assert(effect.activity.z > 0.75)
	effect.on_session_detached(1)
	assert(effect.calls.size() == 1 and effect.calls[2].has("shared"))
	effect.on_tool_execution_end(2, "scan", "grep", AgentToolResult.error("failed"))
	assert(effect.failed and effect.calls[2].size() == 1)
	effect.advance(0.2)
	assert(effect.activity.z > 0.9)
	effect.on_tool_execution_end(2, "shared", "edit", AgentToolResult.ok("ok"))
	assert(not effect.failed and effect.calls.is_empty())
	effect.advance(1.5)
	assert(effect.activity.z < 0.01)
	effect.free()
	pass


func repeating_bays_do_not_reset_the_water_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := EndlessCorridor.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.travel = EndlessCorridor.Arcade.SPAN - 0.01
	effect.distance_along = effect.travel
	var before := effect.distance_along
	effect.advance(0.08)
	assert(effect.travel >= 0.0 and effect.travel < 0.08)
	assert(effect.distance_along > before)
	assert(is_equal_approx(effect.distance_along - effect.travel, EndlessCorridor.Arcade.SPAN))
	# At a fixed instant, wrapping the gallery leaves the boat's exact
	# camera-space transform intact and no end slab enters the frustum.
	effect.travel = EndlessCorridor.Arcade.SPAN
	effect.sync_view()
	var pose := effect.camera.transform.affine_inverse() * effect.boat.transform
	effect.travel = 0.0
	effect.sync_view()
	assert(pose == effect.camera.transform.affine_inverse() * effect.boat.transform)
	assert(effect.camera.far < (EndlessCorridor.BAYS - 1.5) * EndlessCorridor.Arcade.SPAN)
	viewport.free()
	pass


func sample_course(fps: int) -> PackedFloat64Array:
	var effect := EndlessCorridor.new()
	effect.on_agent_start(1)
	var samples := PackedFloat64Array()
	for second in 12:
		if second < 4:
			effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
		elif second == 4:
			effect.on_tool_execution_start(1, "read", "read", {})
		elif second == 6:
			effect.on_tool_execution_end(1, "read", "read", AgentToolResult.ok("ok"))
		elif second < 10:
			effect.on_message_update(1, "A paper boat.", OpenAiClient.STREAM_KIND_CONTENT)
		for frame in fps:
			effect.advance(1.0 / fps)
		samples.append_array(PackedFloat64Array([effect.distance_along, effect.speed, effect.drift, effect.activity.x, effect.activity.y]))
	effect.free()
	return samples


func course_agrees_across_frame_rates_test() -> void:
	var reference := sample_course(60)
	for fps in [30, 144]:
		var course := sample_course(fps)
		for index in course.size():
			assert(absf(reference[index] - course[index]) < 0.001, str(fps, " Hz sample ", index))
	pass


func stop_is_quiet_and_an_error_has_a_distinct_finish_test() -> void:
	var effect := EndlessCorridor.new()
	effect.on_agent_start(1)
	effect.advance(0.6)
	effect.on_tool_execution_start(1, "test", "read", {})
	effect.on_agent_end(1, "Stop..")
	var stop_duration := effect.fade_out_seconds()
	assert(effect.calls.is_empty() and effect.stopping and not effect.failed)
	effect.on_agent_start(2)
	effect.on_agent_end(2, "Timeout")
	assert(not effect.stopping and effect.failed)
	assert(effect.fade_out_seconds() > stop_duration)
	effect.free()
	pass


func pod_alternates_across_long_runs_test() -> void:
	var effect := EndlessCorridor.new()
	effect.on_agent_start(1)
	effect.advance(6.3)
	var crossing := effect.passage
	assert(crossing > 0.0 and not effect.westward)
	for lap in 4:
		for tick in roundi(EndlessCorridor.SkyWhale.INTERVAL * 30.0):
			effect.advance(1.0 / 30.0)
		assert(is_equal_approx(effect.passage, crossing))
		assert(effect.westward == (lap % 2 == 0))
	effect.free()
	pass


func pod_leaves_the_sky_and_can_be_called_back_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := EndlessCorridor.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	var rest := effect.sparks.visible_instance_count
	assert(not effect.whales.visible)
	effect.advance(4.8)
	effect.sync_view()
	var east := effect.whales.leader.origin
	assert(effect.whales.visible and east.x < 0.0 and east.z < 0.0)
	assert(effect.sparks.visible_instance_count == rest + EndlessCorridor.WAKE)
	effect.advance(EndlessCorridor.SkyWhale.CROSSING - effect.passage + 0.1)
	effect.sync_view()
	assert(effect.passage < 0.0 and effect.westward and not effect.whales.visible)
	assert(effect.sparks.visible_instance_count == rest)
	effect.touch_scene(effect.horizon - EndlessCorridor.ECLIPSE * effect.focal)
	assert(is_zero_approx(effect.passage))
	effect.advance(4.1)
	effect.sync_view()
	assert(effect.whales.leader.origin.is_equal_approx(Basis.FLIP_X * east))
	effect.touch_scene(effect.horizon - EndlessCorridor.ECLIPSE * effect.focal)
	assert(is_equal_approx(effect.passage, 4.1) and effect.sea.age == 0.0 and effect.sea.westward)
	viewport.free()
	pass


func start_gallery(viewport: SubViewport) -> EndlessCorridor:
	var effect := EndlessCorridor.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	return effect


func automatic_dive_hands_rendering_between_cameras_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(3840, 2160))
	var effect := start_gallery(viewport)
	var sea := effect.sea
	assert(sea.gui_disable_input and sea.own_world_3d and sea.pod.mesh == effect.whales.multimesh.mesh)
	assert(sea.render_target_update_mode == SubViewport.UPDATE_DISABLED and sea.size == Vector2i(2, 2))
	assert(effect.water.get_shader_parameter("ocean") == sea.get_texture())
	effect.advance(EndlessCorridor.DIVE_AT - effect.passage + 0.4)
	effect.sync_view()
	assert(is_equal_approx(sea.age, 0.4) and not sea.westward)
	assert(sea.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(sea.size.x * sea.size.y <= EndlessCorridor.DeepSea.PIXELS)
	assert(effect.hall.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.advance(3.8)
	effect.sync_view()
	assert(effect.hall.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.letter.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.water.get_shader_parameter("tide").y == 1.0)
	# Verify the pose supplied to the renderer even on a headless run.
	var head := sea.whale_pose(2.0, false)
	assert(head.origin.z < 0.0 and head.basis.x.normalized().z > 0.7)
	effect.advance(2.4)
	var flank := sea.whale_pose(2.0, false)
	assert(flank.origin.z > head.origin.z and flank.basis.x.normalized().x > 0.94)
	effect.advance(EndlessCorridor.DeepSea.DRIFT - sea.age + 0.55)
	effect.sync_view()
	assert(sea.rise > 0.0 and effect.hall.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.advance(EndlessCorridor.DeepSea.RETURN)
	effect.sync_view()
	assert(sea.age < 0.0 and sea.size == Vector2i(2, 2))
	assert(sea.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.letter.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	viewport.free()
	pass


func partial_gate_closes_without_a_cut_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := start_gallery(viewport)
	effect.toggle_dive()
	effect.advance(1.5)
	effect.sync_view()
	var open: Vector3 = effect.water.get_shader_parameter("tide")
	effect.on_agent_end(1, "")
	effect.sync_view()
	assert(open.y > 0.1 and open.y < 1.0 and effect.water.get_shader_parameter("tide") == open)
	effect.advance(effect.surfacing * 0.5)
	effect.sync_view()
	var closing: Vector3 = effect.water.get_shader_parameter("tide")
	assert(closing.y < open.y and closing.y > 0.0 and closing.z == 0.0)
	assert(effect.flight == 0.0 and effect.boat.lift == 0.0)
	effect.advance(effect.surfacing * 0.5 + 0.1)
	effect.sync_view()
	assert(effect.sea.age < 0.0 and is_equal_approx(effect.flight, 0.1 / EndlessCorridor.FLIGHT_SECONDS))
	viewport.free()
	pass


func clicks_follow_the_opening_and_the_waterline_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var effect := start_gallery(viewport)
	effect.toggle_dive()
	effect.advance(1.0)
	effect.sync_view()
	var gate: Vector4 = effect.water.get_shader_parameter("gate")
	assert(gate.w > 1.0)
	var pool := Vector2(0.53, 0.83)
	effect.touch_scene(pool)
	assert(effect.splash.z == 0.0 and effect.sea.visitor.z == 1.0)
	var centre := effect.horizon + Vector2(gate.x / effect.aspect, -gate.y) * effect.focal
	effect.touch_scene(centre + Vector2(0.01, 0.0))
	assert(effect.sea.visitor.is_equal_approx(Vector3(0.5 + 0.01 * gate.w, 0.5, 0.0)))
	viewport.size = Vector2i(480, 840)
	gate = effect.water.get_shader_parameter("gate")
	var edge := Vector2(gate.x + 0.95 * gate.z, gate.y)
	effect.touch_scene(effect.horizon + edge * Vector2(effect.focal / effect.aspect, -effect.focal))
	assert(effect.sea.visitor.x > 0.8 and effect.sea.visitor.x < 1.0)
	effect.advance(EndlessCorridor.DeepSea.DRIFT - effect.sea.age + EndlessCorridor.DeepSea.RETURN * 0.7)
	effect.sync_view()
	assert(is_equal_approx(effect.splash.z, EndlessCorridor.RIPPLE_SECONDS))
	effect.touch_scene(pool)
	assert(effect.splash.z == 0.0 and effect.sea.visitor.z == 1.0)
	effect.touch_scene(Vector2(0.53, 0.99))
	assert(effect.sea.visitor.is_equal_approx(Vector3(0.53, 0.99, 0.0)))
	viewport.free()
	pass


func touching_the_pod_and_hiding_release_the_viewport_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(530, 860))
	var effect := start_gallery(viewport)
	effect.toggle_dive()
	effect.advance(5.1)
	effect.sync_view()
	var pool := effect.splash
	var point := Vector2(0.38, 0.85)
	effect.touch_scene(point)
	assert(effect.sea.visitor == Vector3(point.x, point.y, 0.0))
	assert(effect.splash == pool)
	effect.advance(2.0)
	effect.sync_view()
	assert(effect.sea.visitor.z == 1.0 and effect.sea.size == viewport.size)
	effect.on_agent_end(1, "Stop.")
	assert(effect.surfacing == 0.0 and not effect.sea.returning and effect.fade_out_seconds() < 0.3)
	effect.set_visual_visible(false, true)
	effect.fade_tween.custom_step(0.4)
	assert(not effect.visible and effect.sea.size == Vector2i(2, 2))
	assert(effect.sea.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(effect.sea.age < 0.0 and not effect.crossed and not effect.finishing)
	viewport.free()
	pass


func queued_run_can_interrupt_a_submerged_finish_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := start_gallery(viewport)
	effect.toggle_dive()
	effect.advance(6.0)
	effect.on_agent_end(1, "")
	effect.set_visual_visible(false, true)
	assert(is_equal_approx(effect.fade_out_seconds(), EndlessCorridor.FLIGHT_SECONDS + effect.surfacing))
	effect.advance(0.28)
	effect.fade_tween.custom_step(0.28)
	assert(effect.flight == 0.0 and effect.modulate.a == 1.0)
	var stage := effect.sea.rise
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(stage > 0.0 and effect.sea.rise == stage)
	effect.advance(2.0)
	effect.sync_view()
	assert(effect.visible and not effect.finishing and effect.sea.age < 0.0)
	assert(effect.flight == 0.0 and effect.boat.lift == 0.0)
	effect.advance(2.0)
	assert(effect.sea.age < 0.0, "A manually triggered dive already covered this crossing")
	viewport.free()
	pass


func dives_alternate_and_keep_time_across_frame_rates_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	for fps: int in [24, 60, 144]:
		var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
		var effect := start_gallery(viewport)
		for second in 71:
			for tick in fps:
				effect.advance(1.0 / fps)
			if second in [14, 42, 70]:
				effect.sync_view()
				assert(is_equal_approx(effect.sea.age, 15.0 - 0.7 - EndlessCorridor.DIVE_AT))
				assert(effect.sea.westward == (second == 42))
			elif second in [22, 50]:
				assert(effect.sea.age < 0.0)
		effect.on_agent_end(1, "")
		for tick in fps:
			effect.advance(1.0 / fps)
		assert(is_equal_approx(effect.flight * EndlessCorridor.FLIGHT_SECONDS, 1.0 - effect.surfacing))
		viewport.free()
	pass


func session_end_keeps_the_lit_arch_in_motion_test() -> void:
	var effect := EndlessCorridor.new()
	effect.on_agent_start(1)
	effect.advance(2.0)
	effect.on_message_complete(1, null)
	effect.advance(26.0 / 60.0)
	var phase := effect.wave
	effect.on_agent_end(1, "")
	assert(phase > 0.2 and effect.wave == phase)
	effect.advance(1.0 / 60.0)
	assert(effect.wave > phase)
	effect.free()
	pass


func only_a_successful_run_sends_the_letter_test() -> void:
	var effect := EndlessCorridor.new()
	effect.on_agent_start(1)
	effect.on_message_complete(1, null)
	effect.advance(0.5)
	assert(effect.flight == 0.0)
	for result: String in ["Stop.", "Stop..", "Stop...", "Timeout"]:
		effect.on_agent_start(1)
		effect.on_tool_execution_end(1, "read", "read", AgentToolResult.error("failed"))
		effect.on_agent_end(1, result)
		effect.advance(effect.fade_out_seconds())
		assert(effect.flight == 0.0 and effect.stopping != effect.failed)
	effect.on_agent_start(2)
	effect.on_agent_end(2, "")
	for tick in 144:
		effect.advance(EndlessCorridor.FLIGHT_SECONDS / 144.0)
	assert(is_equal_approx(effect.flight, 1.0))
	effect.on_agent_start(3)
	assert(effect.flight == 0.0 and not effect.finishing)
	effect.free()
	pass


func crane_tracks_the_eclipse_from_different_viewpoints_test() -> void:
	var boat := EndlessCorridor.PaperBoat.new()
	for eye: Vector2 in [Vector2(-1.0, 2.3), Vector2(0.0, 1.64), Vector2(1.0, 1.35)]:
		var course := boat.sail(17.1, 0.43, 1.0, eye, EndlessCorridor.ECLIPSE)
		var ray := (Vector2(course.x, boat.lift) - eye) / course.y
		assert(ray.is_equal_approx(EndlessCorridor.ECLIPSE))
	boat.free()
	pass


func an_interrupted_crane_returns_to_the_pool_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := EndlessCorridor.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.advance(3.2)
	effect.sync_view()
	effect.on_agent_end(1, "")
	effect.set_visual_visible(false, true)
	for tick in 48:
		effect.advance(1.0 / 60.0)
		effect.sync_view()
	effect.fade_tween.custom_step(0.8)
	var flight := effect.flight
	assert(flight > 0.3 and effect.boat.lift > 0.75 and effect.modulate.a > 0.9)
	assert(effect.splash.z < EndlessCorridor.RIPPLE_SECONDS)
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(effect.flight == flight and not effect.finishing)
	effect.advance(0.1)
	assert(effect.flight > 0.0 and effect.flight < flight)
	effect.advance(0.65)
	effect.sync_view()
	assert(effect.flight == 0.0 and effect.boat.lift == 0.0 and effect.visible)
	viewport.free()
	pass


func mounting_resizing_and_hiding_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var layer := VisualLayer.new()
	viewport.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.ENDLESS_CORRIDOR) as EndlessCorridor
	assert(effect != null and not effect.visible and not effect.is_processing())
	assert(effect.hall.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	assert(effect.is_processing() and effect.hall.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE and effect.surface.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.hall.gui_disable_input and effect.hall.own_world_3d)
	assert(effect.letter.gui_disable_input and effect.letter.own_world_3d)
	assert(effect.letter.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.water.get_shader_parameter("letter") == effect.letter.get_texture())
	assert(effect.hall.size == viewport.size and effect.surface.size == effect.size)
	assert(effect.water.get_shader_parameter("gallery") == effect.hall.get_texture())
	effect.advance(0.5)
	var before := effect.travel
	viewport.size = Vector2i(3840, 2160)
	await tree.process_frame
	assert(effect.travel >= before and effect.surface.size == Vector2(viewport.size))
	assert(effect.hall.size.x * effect.hall.size.y <= EndlessCorridor.PIXEL_BUDGET)
	assert(effect.letter.size.x <= 768 and effect.letter.size.y == 2 * effect.letter.size.x)
	viewport.size = Vector2i(600, 900)
	await tree.process_frame
	assert(effect.hall.size == viewport.size)
	effect.on_agent_end(1, "")
	effect.set_visual_visible(false, true)
	effect.fade_tween.custom_step(0.4)
	before = effect.travel
	var opacity := effect.modulate.a
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(effect.travel == before and effect.visible and not effect.finishing)
	assert(opacity < 1.0 and is_equal_approx(effect.modulate.a, opacity))
	effect.fade_tween.custom_step(effect.fade_in_seconds())
	assert(is_equal_approx(effect.modulate.a, 1.0))
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing() and effect.hall.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.hall.size == Vector2i(2, 2))
	assert(effect.letter.size == Vector2i(2, 2) and effect.letter.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	viewport.free()
	pass


func ripple_stays_in_world_space_and_input_passes_through_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 720))
	var button := Button.new()
	viewport.add_child(button)
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.toggle_mode = true
	var effect := EndlessCorridor.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.touch_scene(Vector2(0.5, 0.05))
	effect.touch_scene(Vector2(0.02, 0.77))
	assert(is_equal_approx(effect.splash.z, EndlessCorridor.RIPPLE_SECONDS))
	var click := InputEventMouseButton.new()
	click.position = Vector2(0.53, 0.85) * effect.size
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	viewport.push_input(click, true)
	click.pressed = false
	viewport.push_input(click, true)
	assert(button.button_pressed and effect.splash.z == 0.0)
	var origin := effect.distance_along + effect.splash.y
	effect.advance(0.15)
	assert(is_equal_approx(origin, effect.distance_along + effect.splash.y))
	effect.advance(EndlessCorridor.RIPPLE_SECONDS)
	assert(is_equal_approx(effect.splash.z, EndlessCorridor.RIPPLE_SECONDS))
	viewport.free()
	pass


## Exercise the event path through VisualLayer. A late packet from a
## detached session must not light up the other session's unfinished call.
func overlapping_runs_share_the_gallery_until_the_last_stop_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 640))
	var layer := VisualLayer.new()
	viewport.add_child(layer)
	var previous := Setting.configFile
	Setting.configFile = ConfigFile.new()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.ENDLESS_CORRIDOR)
	var events := AgentEvents.events
	var first := -83701
	var second := -83702
	var args: Dictionary[String, Variant] = {}
	RuntimeManager.get_or_create_runtime(first)
	events.agent_start.emit(first)
	var effect := layer.current_effect as EndlessCorridor
	effect.fade_tween.custom_step(effect.fade_in_seconds() + 0.01)
	events.message_update.emit(first, "hello", OpenAiClient.STREAM_KIND_REASONING)
	events.tool_execution_start.emit(first, "shared", ReadTool.NAME, args)
	RuntimeManager.get_or_create_runtime(second)
	events.agent_start.emit(second)
	Setting.configFile = previous
	events.tool_execution_start.emit(second, "shared", ReadTool.NAME, args)
	assert(effect == layer.current_effect and effect.thought > 0.0 and effect.calls.size() == 2)
	RuntimeManager.remove_runtime(first)
	events.session_stop.emit(first, "Stop.")
	events.tool_execution_end.emit(first, "shared", ReadTool.NAME, AgentToolResult.error("late"))
	assert(not effect.finishing and not effect.failed and effect.calls.size() == 1 and effect.calls.has(second))
	events.tool_execution_end.emit(second, "shared", ReadTool.NAME, AgentToolResult.ok("ok"))
	events.message_update.emit(second, "reply", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.calls.is_empty() and effect.writing > 0.0)
	RuntimeManager.remove_runtime(second)
	events.session_stop.emit(second, "")
	assert(effect.finishing and effect.visible)
	effect.fade_tween.custom_step(effect.fade_out_seconds() + 0.01)
	assert(not effect.visible and not effect.is_processing_input())
	viewport.free()
	pass
