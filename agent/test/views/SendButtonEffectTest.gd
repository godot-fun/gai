extends RefCounted

# Seeds on opposite sides of the one roll at launch.
const FLOCK_SEED := 13
const MIST_SEED := 4

## An empty editor can stop a run, a draft queues another message, and the folded
## composer always shows the pilot during a run or compaction.
func composer_actions_test() -> void:
	assert(AgentChatInput.send_mode(false, false, false, false) == SendButtonEffect.Mode.IDLE)
	assert(AgentChatInput.send_mode(true, true, false, false) == SendButtonEffect.Mode.READY)
	assert(AgentChatInput.send_mode(false, false, true, false) == SendButtonEffect.Mode.RUNNING)
	assert(AgentChatInput.send_mode(true, false, true, false) == SendButtonEffect.Mode.STOP)
	assert(AgentChatInput.send_mode(true, true, true, false) == SendButtonEffect.Mode.READY)
	assert(AgentChatInput.send_mode(false, false, true, true) == SendButtonEffect.Mode.RUNNING)
	assert(AgentChatInput.send_mode(false, false, false, true) == SendButtonEffect.Mode.RUNNING)
	assert(AgentChatInput.send_mode(true, false, true, true) == SendButtonEffect.Mode.IDLE)
	assert(AgentChatInput.send_mode(true, true, true, true) == SendButtonEffect.Mode.READY)
	pass


func make_effect() -> SendButtonEffect:
	var button := Button.new()
	button.size = ControlSize.square(ControlSize.md)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(button)
	var effect := SendButtonEffect.new()
	effect.setup(button)
	effect.apply_theme()
	return effect


## Give the flight real room above and to the right even on a 64 px headless root.
func make_flight_effect() -> SendButtonEffect:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 480)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(viewport)
	var effect := make_effect()
	var button := effect.get_parent() as Button
	button.reparent(viewport)
	button.position = Vector2(84.0, 385.0)
	return effect


func button_resize_updates_geometry_test() -> void:
	var effect := make_effect()
	var button := effect.get_parent() as Button
	button.size = ControlSize.square(ControlSize.xl)
	assert(effect.size == button.size)
	assert(effect.paint.get_shader_parameter("button_size") == button.size)
	button.free()
	pass


func launch_survives_queue_refresh_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	assert(not effect.is_processing())
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.queue_badge.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.paint.get_shader_parameter("button_size") == effect.size)
	effect.launch()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.advance(0.1)
	var progress := effect.flight
	assert(progress > 0.0 and progress < 1.0)
	assert(effect.queue_badge.modulate.a == 0.0)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	assert(effect.flight == progress)
	# Queue feedback should stay quick even when the plane coasts for longer.
	effect.advance(0.75)
	assert(effect.queue_badge.modulate.a == 1.0 and effect.flight < 1.0)
	effect.advance(SendButtonEffect.FLIGHT_SECONDS)
	assert(effect.flight == 1.0 and effect.queue_badge.modulate.a == 1.0)
	assert(effect.pose == Vector3.UP)
	effect.get_parent().free()
	pass


func trail_holds_after_exit_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.launch()
	effect.advance(SendButtonEffect.FLY_OUT_SECONDS)
	assert(is_equal_approx(effect.paint.get_shader_parameter("travel"), 1.0))
	assert(is_zero_approx(effect.paint.get_shader_parameter("after_exit")))
	assert(is_zero_approx(effect.paint.get_shader_parameter("dissolve")))
	effect.advance(SendButtonEffect.TRAIL_HOLD_SECONDS)
	assert(is_equal_approx(effect.paint.get_shader_parameter("after_exit"), SendButtonEffect.TRAIL_HOLD_SECONDS))
	assert(is_zero_approx(effect.paint.get_shader_parameter("dissolve")))
	effect.advance(SendButtonEffect.TRAIL_FADE_SECONDS * 0.5)
	assert(is_equal_approx(effect.paint.get_shader_parameter("travel"), 1.0))
	assert(is_equal_approx(effect.paint.get_shader_parameter("dissolve"), 0.5))
	assert(effect.is_processing_input())
	# A second message can take off while the first trail is fading.
	effect.launch()
	assert(effect.paint.get_shader_parameter("travel") == 0.0)
	assert(effect.paint.get_shader_parameter("after_exit") == 0.0)
	assert(effect.paint.get_shader_parameter("dissolve") == 0.0)
	assert(effect.paint.get_shader_parameter("flight_time") == 0.0 and not effect.is_processing_input())
	effect.advance(SendButtonEffect.FLIGHT_SECONDS)
	assert(is_equal_approx(effect.paint.get_shader_parameter("dissolve"), 1.0))
	assert(not effect.is_processing())
	effect.get_parent().free()
	pass


func flight_tracks_viewport_edge_test() -> void:
	# The headless root can be as small as 64×64.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(viewport)
	var effect := make_effect()
	var button := effect.get_parent() as Button
	button.reparent(viewport)
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.position = Vector2(viewport.size) - Vector2(260.0, 90.0)
	var hit_box := button.get_global_rect()
	effect.launch()
	var radius := effect.size.x * SendButtonEffect.DISC_RADIUS
	var bounds: Vector2 = effect.paint.get_shader_parameter("flight_bounds")
	var center := hit_box.get_center()
	assert((bounds * radius).is_equal_approx(Vector2(viewport.size.x - center.x, center.y)))
	assert(effect.paint.get_shader_parameter("launch_controls") == Vector4.ZERO)
	assert(button.get_global_rect() == hit_box)
	# A layout change mid-flight moves the exit without restarting the animation.
	viewport.size = Vector2i(850, 480)
	button.position.x = viewport.size.x - button.size.x
	effect.advance(0.1)
	var resized: Vector2 = effect.paint.get_shader_parameter("flight_bounds")
	assert(resized.y < bounds.y and resized.x < bounds.x)
	center = button.get_global_rect().get_center()
	assert((resized * radius).is_equal_approx(Vector2(viewport.size.x - center.x, center.y)))
	assert(effect.flight > 0.0 and effect.flight < 1.0)
	viewport.free()
	pass


func launch_locks_hover_direction_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.on_hover(true)
	var motion := InputEventMouseMotion.new()
	motion.position = effect.size * Vector2(0.75, 0.5)
	effect.on_pointer_input(motion)
	effect.advance(0.25)
	effect.launch()
	var launch: Vector4 = effect.paint.get_shader_parameter("launch_controls")
	assert(launch.is_equal_approx(Vector4(0.5, 0.0, 1.0, 0.0)))
	effect.on_hover(false)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.advance(0.25)
	assert(effect.hover == 0.0 and effect.pointer == Vector2.ZERO)
	assert(effect.paint.get_shader_parameter("launch_controls") == launch)
	effect.get_parent().free()
	pass


func early_stop_and_next_draft_keep_the_launched_pose_test() -> void:
	var effect := make_flight_effect()
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.on_hover(true)
	effect.advance(0.25)
	effect.paint.set_shader_parameter("press", 1.0)
	effect.launch()
	var controls: Vector4 = effect.paint.get_shader_parameter("launch_controls")
	assert(controls == Vector4(0.0, 0.0, 1.0, 1.0))
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.on_hover(false)
	effect.paint.set_shader_parameter("press", 0.0)
	effect.advance(0.1)
	effect.show_mode(SendButtonEffect.Mode.STOP, 1)
	effect.advance(SendButtonEffect.POSE_SECONDS)
	assert(effect.pose == Vector3.BACK and effect.paint.get_shader_parameter("launch_controls") == controls)
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.advance(SendButtonEffect.POSE_SECONDS)
	assert(effect.pose == Vector3.RIGHT and effect.paint.get_shader_parameter("travel") < 1.0)
	effect.launch()
	assert(effect.paint.get_shader_parameter("launch_controls") == Vector4.ZERO)
	effect.get_viewport().free()
	pass


func interrupted_transition_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.show_mode(SendButtonEffect.Mode.STOP, 1)
	effect.advance(SendButtonEffect.POSE_SECONDS * 0.5)
	var halfway := effect.pose
	assert(halfway.y > 0.0 and halfway.z > 0.0)
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	assert(effect.pose.is_equal_approx(halfway))
	effect.on_hover(true)
	effect.advance(0.05)
	effect.on_hover(false)
	effect.advance(1.0)
	assert(effect.pose == Vector3.RIGHT)
	assert(effect.flight == 1.0 and effect.hover == 0.0)
	assert(not effect.is_processing())
	effect.get_parent().free()
	pass


## Opening the editor restores the stop/draft controls while the mist fades.
func pilot_yields_during_dissolve_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.launch()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	var held := SendButtonEffect.FLY_OUT_SECONDS + SendButtonEffect.TRAIL_HOLD_SECONDS
	effect.advance(held + SendButtonEffect.TRAIL_FADE_SECONDS * 0.3)
	assert(effect.paint.get_shader_parameter("pose") == Vector3.UP)
	assert(is_equal_approx(effect.paint.get_shader_parameter("dissolve"), 0.3))
	effect.show_mode(SendButtonEffect.Mode.STOP, 1)
	effect.advance(SendButtonEffect.POSE_SECONDS)
	assert(effect.paint.get_shader_parameter("pose") == Vector3.BACK)
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.advance(SendButtonEffect.POSE_SECONDS)
	assert(effect.paint.get_shader_parameter("pose") == Vector3.RIGHT)
	assert(effect.paint.get_shader_parameter("dissolve") > 0.3 and effect.flight < 1.0)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 2)
	assert(effect.flight == 1.0)
	assert(is_equal_approx(effect.paint.get_shader_parameter("dissolve"), 1.0))
	effect.get_parent().free()
	pass


func pilot_reacts_only_to_current_reply_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.on_message_update(2, "other", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(1, "reasoning", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	effect.advance(0.1)
	assert(effect.speech == 0.0)
	effect.on_message_update(1, "hello", OpenAiClient.STREAM_KIND_CONTENT)
	effect.advance(0.1)
	assert(effect.speech > 0.0)
	effect.advance(1.0)
	assert(effect.speech == 0.0)
	effect.launch()
	effect.on_message_update(1, "again", OpenAiClient.STREAM_KIND_CONTENT)
	effect.advance(0.1)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 2)
	assert(effect.flight == 1.0 and effect.speech == 0.0)
	assert(effect.queue_badge.modulate.a == 1.0)
	effect.get_parent().free()
	pass


func pilot_activity_follows_current_run_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.begin_run()
	effect.on_tool_start(2)
	effect.on_message_update(2, "thought", OpenAiClient.STREAM_KIND_REASONING)
	effect.advance(0.3)
	assert(effect.activity == Vector3.ZERO)
	effect.on_message_update(1, "thought", OpenAiClient.STREAM_KIND_REASONING)
	effect.advance(0.3)
	assert(effect.activity == Vector3.RIGHT and effect.speech == 0.0)
	effect.on_tool_start(1)
	effect.on_tool_start(1)
	effect.on_tool_end(1)
	effect.advance(0.3)
	assert(effect.activity == Vector3.UP)
	effect.on_tool_end(1)
	effect.on_message_update(1, "text", OpenAiClient.STREAM_KIND_CONTENT)
	effect.advance(0.22)
	assert(effect.activity == Vector3.ZERO and effect.speech == 1.0)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 2)
	assert(effect.return_at_ms == 0 and effect.tool_count == 0 and effect.speech == 0.0)
	effect.get_parent().free()
	pass


func only_a_completed_long_run_returns_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
	effect.finish_run("", true)
	assert(effect.ending == SendButtonEffect.Ending.NONE)
	effect.begin_run()
	effect.finish_run("", true)
	assert(effect.ending == SendButtonEffect.Ending.CHEER)
	effect.advance(1.0)
	effect.begin_run()
	effect.return_at_ms = 1
	effect.finish_run("", false)
	assert(effect.ending == SendButtonEffect.Ending.NONE)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.begin_run()
	effect.return_at_ms = 1
	effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
	effect.finish_run("", true)
	effect.advance(0.5)
	assert(effect.ending == SendButtonEffect.Ending.RETURN and effect.mode == SendButtonEffect.Mode.IDLE)
	# Two seconds in, the plane should still be banking and a draft can interrupt it.
	effect.advance(1.5)
	assert(effect.paint.get_shader_parameter("home") < 1.0 and effect.is_processing())
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	assert(effect.ending == SendButtonEffect.Ending.NONE and effect.paint.get_shader_parameter("home") == 1.0)
	assert(effect.paint.get_shader_parameter("reaction") == Vector4.ZERO)
	effect.get_parent().free()
	pass


func return_stops_on_landing_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.begin_run()
	effect.return_at_ms = 1
	effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
	effect.finish_run("", true)
	effect.advance(SendButtonEffect.RETURN_SECONDS * 0.75)
	var face: Vector4 = effect.paint.get_shader_parameter("reaction")
	assert(face.x > 0.0 and face.x < 1.0 and face.y == 1.0)
	assert(effect.is_processing() and not effect.is_processing_input())
	effect.advance(SendButtonEffect.RETURN_SECONDS * 0.25)
	assert(effect.paint.get_shader_parameter("home") == 1.0)
	assert(effect.paint.get_shader_parameter("reaction") == Vector4.ZERO)
	assert(effect.mode == SendButtonEffect.Mode.IDLE and effect.flight == 1.0)
	assert(effect.ending == SendButtonEffect.Ending.NONE)
	assert(not effect.is_processing() and not effect.is_processing_input())
	effect.get_parent().free()
	pass


func return_yields_to_session_change_or_launch_test() -> void:
	var effect := make_effect()
	for id in [1, 2]:
		effect.show_mode(SendButtonEffect.Mode.IDLE, id)
		effect.begin_run()
		effect.return_at_ms = 1
		effect.finish_run("", true)
		effect.advance(SendButtonEffect.RETURN_SECONDS * 0.5)
		assert(is_equal_approx(effect.paint.get_shader_parameter("home"), 0.5))
		if id == 1:
			effect.show_mode(SendButtonEffect.Mode.IDLE, 2)
		else:
			effect.launch()
			assert(effect.flight == 0.0)
		assert(effect.paint.get_shader_parameter("home") == 1.0)
		assert(effect.paint.get_shader_parameter("reaction") == Vector4.ZERO)
		assert(effect.ending == SendButtonEffect.Ending.NONE)
	effect.get_parent().free()
	pass


func interrupted_runs_never_celebrate_test() -> void:
	var effect := make_effect()
	effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
	for reason in ["Stop.", "Stop..", "Stop...", "connection lost"]:
		effect.begin_run()
		effect.return_at_ms = 1
		effect.finish_run(reason, true)
		assert(effect.ending == (SendButtonEffect.Ending.BLINK if reason.begins_with("Stop") else SendButtonEffect.Ending.PUZZLED))
		effect.advance(2.0)
		assert(effect.ending == SendButtonEffect.Ending.NONE and not effect.is_processing())
	effect.begin_run()
	effect.return_at_ms = 1
	effect.show_mode(SendButtonEffect.Mode.IDLE, 2)
	effect.finish_run("", true)
	assert(effect.ending == SendButtonEffect.Ending.NONE)
	effect.get_parent().free()
	pass


func launch_with_pilot(effect: SendButtonEffect, seed_value: int = FLOCK_SEED) -> void:
	effect.show_mode(SendButtonEffect.Mode.READY, 1)
	effect.random.seed = seed_value
	effect.launch()
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	effect.begin_run()
	pass


func ink_uses_sidebar_palette_test() -> void:
	var effect := make_effect()
	assert(effect.paint.get_shader_parameter("mineral").is_equal_approx(SessionSidebarTheme.mineral()))
	assert(effect.paint.get_shader_parameter("light_theme") == ThemeColor.is_light_theme())
	effect.get_parent().free()
	pass


func flock_is_chosen_once_per_launch_test() -> void:
	var effect := make_flight_effect()
	launch_with_pilot(effect)
	assert(effect.paint.get_shader_parameter("show_birds"))
	var state := effect.random.state
	effect.advance(SendButtonEffect.FLY_OUT_SECONDS + SendButtonEffect.TRAIL_HOLD_SECONDS + 1.0)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 1)
	assert(effect.random.state == state)
	assert(effect.paint.get_shader_parameter("show_birds"))
	assert(effect.paint.get_shader_parameter("dissolve") > 0.0)
	launch_with_pilot(effect, MIST_SEED)
	assert(not effect.paint.get_shader_parameter("show_birds"))
	assert(effect.paint.get_shader_parameter("flight_time") == 0.0)
	assert(not effect.is_processing_input())
	effect.advance(4.0)
	assert(not effect.paint.get_shader_parameter("show_birds"))
	effect.get_viewport().free()
	pass


func flock_clears_on_session_change_test() -> void:
	var effect := make_flight_effect()
	launch_with_pilot(effect)
	effect.advance(4.0)
	assert(effect.paint.get_shader_parameter("show_birds") and effect.is_processing_input())
	effect.show_mode(SendButtonEffect.Mode.IDLE, 2)
	assert(not effect.paint.get_shader_parameter("show_birds"))
	assert(effect.flight == 1.0 and effect.paint.get_shader_parameter("dissolve") == 1.0)
	assert(not effect.is_processing() and not effect.is_processing_input())
	effect.get_viewport().free()
	pass


func transient_layout_keeps_the_visible_flight_bounds_test() -> void:
	var effect := make_flight_effect()
	launch_with_pilot(effect)
	effect.advance(4.0)
	var button := effect.get_parent() as Button
	var bounds := effect.flight_bounds
	var position := button.position
	button.position.x = effect.get_viewport_rect().end.x + button.size.x
	effect.advance(0.0)
	assert(effect.flight_bounds == bounds)
	assert(effect.paint.get_shader_parameter("show_birds"))
	button.position = position + Vector2.RIGHT * button.size.x
	effect.advance(0.1)
	assert(effect.flight_bounds.x < bounds.x and effect.flight_bounds.y == bounds.y)
	assert(effect.paint.get_shader_parameter("show_birds") and effect.flight < 1.0)
	effect.get_viewport().free()
	pass


func mist_and_flock_end_while_the_pilot_keeps_working_test() -> void:
	var effect := make_flight_effect()
	launch_with_pilot(effect)
	var layers := effect.get_child_count()
	effect.advance(SendButtonEffect.FLIGHT_SECONDS - 0.1)
	assert(effect.paint.get_shader_parameter("dissolve") < 1.0 and effect.is_processing_input())
	effect.advance(0.2)
	assert(effect.paint.get_shader_parameter("dissolve") == 1.0)
	assert(not effect.paint.get_shader_parameter("show_birds"))
	effect.advance(4.0)
	assert(effect.get_child_count() == layers)
	assert(is_equal_approx(effect.paint.get_shader_parameter("flight_time"), SendButtonEffect.FLIGHT_SECONDS))
	assert(effect.ending == SendButtonEffect.Ending.NONE and effect.mode == SendButtonEffect.Mode.RUNNING)
	assert(effect.is_processing() and not effect.is_processing_input())
	effect.get_viewport().free()
	pass


func successful_return_has_the_sky_to_itself_test() -> void:
	var effect := make_flight_effect()
	# Wall time can cross the long-run threshold before the animation catches up.
	for elapsed in [SendButtonEffect.FLIGHT_SECONDS + 0.1, 12.0, 15.0, 24.0]:
		launch_with_pilot(effect)
		effect.advance(elapsed)
		effect.return_at_ms = 1
		effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
		effect.finish_run("", true)
		assert(effect.mode == SendButtonEffect.Mode.IDLE and effect.return_at_ms == 0)
		assert(effect.ending == SendButtonEffect.Ending.RETURN and effect.ending_elapsed == 0.0)
		assert(not effect.paint.get_shader_parameter("show_birds") and effect.paint.get_shader_parameter("home") == 0.0)
		effect.advance(SendButtonEffect.RETURN_SECONDS * 0.5)
		assert(is_equal_approx(effect.paint.get_shader_parameter("home"), 0.5))
		assert(not effect.is_processing_input())
		effect.advance(SendButtonEffect.RETURN_SECONDS * 0.5)
		assert(effect.ending == SendButtonEffect.Ending.NONE and not effect.is_processing())
	effect.get_viewport().free()
	pass


func short_reply_settles_with_the_mist_test() -> void:
	var effect := make_flight_effect()
	for elapsed in [0.35, 3.0, 7.95, 10.95]:
		launch_with_pilot(effect)
		effect.advance(elapsed)
		effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
		effect.finish_run("", true)
		effect.advance(maxf(1.0, SendButtonEffect.FLIGHT_SECONDS - elapsed + 0.1))
		assert(effect.mode == SendButtonEffect.Mode.IDLE and effect.pose == Vector3.ZERO)
		assert(effect.flight == 1.0 and not effect.paint.get_shader_parameter("show_birds"))
		assert(effect.ending == SendButtonEffect.Ending.NONE and not effect.is_processing())
	effect.get_viewport().free()
	pass


func narrow_flight_skips_the_flock_even_after_resize_test() -> void:
	var effect := make_flight_effect()
	var button := effect.get_parent() as Button
	button.position.x = effect.get_viewport_rect().end.x - button.size.x
	launch_with_pilot(effect)
	assert(not effect.paint.get_shader_parameter("show_birds"))
	button.position.x = 84.0
	effect.advance(4.0)
	assert(effect.flight_bounds.x > SendButtonEffect.MIN_FLOCK_ROOM)
	assert(not effect.paint.get_shader_parameter("show_birds"))
	effect.advance(SendButtonEffect.FLIGHT_SECONDS)
	assert(not effect.is_processing_input())
	effect.return_at_ms = 1
	effect.show_mode(SendButtonEffect.Mode.IDLE, 1)
	effect.finish_run("", true)
	assert(effect.ending == SendButtonEffect.Ending.RETURN)
	effect.get_viewport().free()
	pass


func pointer_stirs_only_the_mist_test() -> void:
	var effect := make_effect()
	effect.launch()
	assert(not effect.is_processing_input())
	effect.set_flight(0.5)
	assert(effect.is_processing_input())
	var center := effect.size * 0.5
	effect.update_wind(center, 0.1)
	assert(effect.mist_velocity == Vector2.ZERO)
	effect.update_wind(center + Vector2(100, -200), 0.1)
	assert(effect.mist_velocity.length() > 0.5 and effect.mist_velocity.length() <= 1.0)
	effect.update_wind(center + Vector2(100, -200), 0.5)
	assert(effect.mist_velocity.length() < 0.01)
	assert(effect.paint.get_shader_parameter("launch_controls") == Vector4.ZERO)
	effect.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(effect.paint.get_shader_parameter("stir") == Vector4.ZERO)
	assert(not effect.mist_cursor.is_finite() and not effect.mist_pointer.is_finite())
	effect.update_wind(center, 0.1)
	effect.update_wind(center + Vector2.UP * 100.0, 0.1)
	assert(effect.mist_velocity.length() > 0.5)
	effect.launch()
	assert(effect.paint.get_shader_parameter("stir") == Vector4.ZERO)
	assert(not effect.is_processing_input())
	assert(effect.mist_velocity == Vector2.ZERO and not effect.mist_pointer.is_finite())
	effect.set_flight(0.65)
	effect.show_mode(SendButtonEffect.Mode.RUNNING, 2)
	assert(not effect.is_processing_input())
	effect.get_parent().free()
	pass


func compaction_ring_fades_through_overlap_test() -> void:
	var chat := AgentChatInput.new()
	var rim := chat.get_compaction_offsets(false)
	var separate := Rect2(rim.position + Vector2.LEFT * ControlSize.xl * 2.0, rim.size)
	chat.compaction_start_offsets = rim
	chat.compaction_target_offsets = separate
	chat.apply_compaction_tween_step(0.0)
	assert(chat.compaction_button.self_modulate.a == 1.0)
	chat.apply_compaction_tween_step(0.2)
	assert(chat.compaction_button.self_modulate.a == 0.0)
	chat.apply_compaction_tween_step(1.0)
	assert(chat.compaction_button.self_modulate.a == 1.0)
	# Reverse mid-fade. The new tween starts at the current brightness.
	chat.apply_compaction_tween_step(Margin.ma_1 / (2.0 * ControlSize.xl))
	var alpha := chat.compaction_button.self_modulate.a
	assert(alpha > 0.0 and alpha < 1.0)
	chat.compaction_start_offsets = chat.compaction_offsets
	chat.compaction_target_offsets = rim
	chat.apply_compaction_tween_step(0.0)
	assert(is_equal_approx(chat.compaction_button.self_modulate.a, alpha))
	chat.layout_compaction_button()
	assert(chat.compaction_button.passive and chat.compaction_button.self_modulate.a == 1.0)
	chat.compaction_button.free()
	pass


func collapsed_compaction_ring_does_not_spin_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var ring := CompactionButton.new()
	tree.root.add_child(ring)
	ring.apply_compacting(true)
	assert(ring.spinner_tween != null)
	ring.set_passive(true)
	assert(ring.compacting and ring.spinner_tween == null)
	ring.set_passive(false)
	assert(ring.spinner_tween != null)
	ring.apply_compacting(false)
	assert(ring.spinner_tween == null)
	ring.free()
	pass
