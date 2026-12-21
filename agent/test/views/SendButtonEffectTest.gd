extends RefCounted

const Constellations := SendButtonEffect.Constellations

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
	# A second message can take off while the first trail is fading.
	effect.launch()
	assert(effect.paint.get_shader_parameter("travel") == 0.0)
	assert(effect.paint.get_shader_parameter("after_exit") == 0.0)
	assert(effect.paint.get_shader_parameter("dissolve") == 0.0)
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


## The star follows the running pose. Opening the editor must restore its own
## controls without waiting for the star or cancelling the rest of the trail.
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


func star_paths_fit_shader_and_reset_test() -> void:
	var today := {"month": 4, "day": 1, "hour": 12}
	assert(Constellations.select(0.55, today, 0) == Constellations.PLANE)
	assert(Constellations.select(0.25, today, 3) == Constellations.ROCKET)
	today.hour = 22
	assert(Constellations.select(0.55, today, 0) == Constellations.DIPPER)
	today.month = 1
	assert(Constellations.select(0.55, today, 0) == Constellations.HEART)
	var effect := make_effect()
	for path in [Constellations.PLANE, Constellations.ROCKET, Constellations.DIPPER, Constellations.WHALE, Constellations.HEART, Constellations.PILOT]:
		assert(path.size() <= Constellations.MAX_POINTS)
		for index in range(1, path.size()):
			assert(path[index] != path[index - 1])
		Constellations.apply(effect.paint, path)
		assert(effect.paint.get_shader_parameter("star_count") == path.size())
	Constellations.apply(effect.paint, [])
	assert(effect.paint.get_shader_parameter("star_count") == 0)
	effect.get_parent().free()
	pass


func pointer_stirs_only_the_dust_test() -> void:
	var effect := make_effect()
	effect.launch()
	assert(not effect.is_processing_input())
	effect.set_flight(0.5)
	assert(effect.is_processing_input())
	var center := effect.size * 0.5
	effect.update_stardust(center, 0.1)
	assert(effect.dust_velocity == Vector2.ZERO)
	effect.update_stardust(center + Vector2(100, -200), 0.1)
	assert(effect.dust_velocity.length() > 0.5 and effect.dust_velocity.length() <= 1.0)
	effect.update_stardust(center + Vector2(100, -200), 0.5)
	assert(effect.dust_velocity.length() < 0.01)
	assert(effect.paint.get_shader_parameter("launch_controls") == Vector4.ZERO)
	effect.launch()
	assert(not effect.is_processing_input())
	assert(effect.dust_velocity == Vector2.ZERO and not effect.dust_pointer.is_finite())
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
