extends RefCounted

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
