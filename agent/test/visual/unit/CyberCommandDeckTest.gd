extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.CYBER_COMMAND_DECK)
	assert(effect != null)
	effect.free()
	pass


func concurrent_tool_pods_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.visible = true
	effect.on_tool_execution_start(1, "read-1", "read", {"path": "res://a.gd"})
	effect.on_tool_execution_start(1, "write-1", "write", {"path": "res://b.gd"})
	assert(effect.pods.size() == 2)
	assert(effect.active_pod_count() == 2)
	effect._process(CyberCommandDeck.CONNECT_SECONDS)
	assert(effect.pods[0].state == CyberCommandDeck.PodState.EXECUTING)
	assert(effect.pods[1].state == CyberCommandDeck.PodState.EXECUTING)
	effect.on_tool_execution_end(1, "read-1", "read", AgentToolResult.ok("done"))
	assert(effect.pods[0].state == CyberCommandDeck.PodState.EXECUTING)
	effect._process(CyberCommandDeck.MIN_EXECUTION_SECONDS)
	assert(effect.pods[0].state == CyberCommandDeck.PodState.COMPLETE)
	assert(effect.active_pod_count() == 1)
	effect.free()
	pass


func completion_sequence_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.on_agent_start(7)
	assert(effect.phase == CyberCommandDeck.DeckPhase.ACTIVE)
	effect.on_agent_end(7, "")
	assert(effect.phase == CyberCommandDeck.DeckPhase.ACTIVE)
	effect.free()
	pass


func radar_angle_stays_continuous_across_phase_changes_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.visible = true
	effect.phase = CyberCommandDeck.DeckPhase.REASONING
	effect._process(0.1)
	var reasoning_angle := effect.radar_angle
	effect.phase = CyberCommandDeck.DeckPhase.RESPONDING
	effect._process(0.1)
	assert(is_equal_approx(reasoning_angle, 0.15))
	assert(is_equal_approx(effect.radar_angle, reasoning_angle + 0.055))
	effect.free()
	pass


func palette_follows_accent_theme_color_test() -> void:
	var original_theme := ThemeColor.current_theme
	var original: Color = ThemeColor.theme_color
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.theme_color = Color(0.2, 0.45, 1.0)
	ThemeColor.refresh_derived_colors()
	assert(CyberCommandDeck.neon_cyan() == ThemeColor.accent_theme_color())
	assert(CyberCommandDeck.neon_blue() != CyberCommandDeck.neon_cyan())
	assert(CyberCommandDeck.neon_magenta() != CyberCommandDeck.neon_cyan())
	assert(CyberCommandDeck.pod_color(CyberCommandDeck.PodState.EXECUTING) == ThemeColor.accent_theme_color())
	assert(CyberCommandDeck.pod_color(CyberCommandDeck.PodState.CONNECTING) == CyberCommandDeck.neon_magenta())
	assert(is_equal_approx(VisualColor.stroke(Color.WHITE, 0.1).a, 0.1))
	ThemeColor.theme_color = Color(1.0, 0.35, 0.05)
	ThemeColor.refresh_derived_colors()
	assert(CyberCommandDeck.neon_cyan() == ThemeColor.accent_theme_color())
	assert(CyberCommandDeck.pod_color(CyberCommandDeck.PodState.EXECUTING) == ThemeColor.accent_theme_color())
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	ThemeColor.refresh_derived_colors()
	var light_cyan := CyberCommandDeck.neon_cyan()
	assert(light_cyan != ThemeColor.accent_theme_color())
	assert(light_cyan.v < ThemeColor.accent_theme_color().v)
	assert(CyberCommandDeck.neon_blue() != light_cyan)
	assert(CyberCommandDeck.neon_magenta() != light_cyan)
	assert(CyberCommandDeck.pod_color(CyberCommandDeck.PodState.EXECUTING) == light_cyan)
	assert(VisualColor.stroke(Color.WHITE, 0.1).a > 0.1)
	ThemeColor.current_theme = original_theme
	ThemeColor.theme_color = original
	ThemeColor.refresh_derived_colors()
	pass


func radar_envelope_stable_when_pods_added_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.size = Vector2(1280.0, 720.0)
	var center := effect.size * 0.5
	var empty_radius := effect.radar_radius(center)
	effect.on_tool_execution_start(1, "read-1", "read", {})
	assert(is_equal_approx(effect.radar_radius(center), empty_radius))
	for index in range(CyberCommandDeck.MAX_PODS):
		effect.on_tool_execution_start(1, "fill-%d" % index, "write", {})
	assert(is_equal_approx(effect.radar_radius(center), empty_radius))
	effect.free()
	pass


func tool_pod_caches_title_and_glyph_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.on_tool_execution_start(1, "read-1", "read_file", {})
	assert(effect.pods[0].title == ToolVisualDisplay.upper_name("read_file"))
	assert(effect.pods[0].glyph == ToolVisualDisplay.glyph("read_file"))
	effect.on_tool_execution_start(1, "write-1", "write_file", {})
	assert(effect.pods[1].title == ToolVisualDisplay.upper_name("write_file"))
	assert(effect.pods[1].glyph == ToolVisualDisplay.glyph("write_file"))
	effect.free()
	pass


func shared_geometry_helpers_test() -> void:
	var path := PackedVector2Array([Vector2.ZERO, Vector2(10.0, 0.0), Vector2(10.0, 10.0), Vector2(0.0, 10.0)])
	assert(CyberCommandDeck.polyline_point(path, 0.0) == Vector2.ZERO)
	assert(CyberCommandDeck.polyline_point(path, 1.0) == Vector2(10.0, 10.0))
	var panel := CyberCommandDeck.closed_cut_panel(Rect2(0.0, 0.0, 100.0, 80.0))
	assert(panel.size() == 7)
	assert(panel[0] == panel[panel.size() - 1])
	assert(CyberCommandDeck.cut_panel_points(Rect2(0.0, 0.0, 100.0, 80.0)).size() == 6)
	var hex := VisualEffect.polygon_points(Vector2.ZERO, 10.0, 6, 0.0)
	assert(hex.size() == 6)
	pass


func full_deck_replaces_head_without_reflow_test() -> void:
	var effect := CyberCommandDeck.new()
	for index in range(CyberCommandDeck.MAX_PODS):
		effect.on_tool_execution_start(1, "call-%d" % index, "read", {})
	var stable_second: CyberCommandDeck.ToolPod = effect.pods[1]
	var stable_last: CyberCommandDeck.ToolPod = effect.pods[CyberCommandDeck.MAX_PODS - 1]
	effect.on_tool_execution_start(1, "replacement", "write", {})
	assert(effect.pods.size() == CyberCommandDeck.MAX_PODS)
	assert(effect.pods[0].id == "replacement")
	assert(effect.pods[0].slot == 0)
	assert(effect.pods[1] == stable_second)
	assert(effect.pods[CyberCommandDeck.MAX_PODS - 1] == stable_last)
	assert(not effect.pod_by_id.has("call-0"))
	assert(effect.pod_by_id.has("replacement"))
	effect.on_tool_execution_start(1, "replacement-2", "edit", {})
	assert(effect.pods.size() == CyberCommandDeck.MAX_PODS)
	assert(effect.pods[0].id == "replacement")
	assert(effect.pods[1].id == "replacement-2")
	assert(effect.pods[1].slot == 1)
	assert(not effect.pod_by_id.has("call-1"))
	for index in range(2, CyberCommandDeck.MAX_PODS):
		assert(effect.pods[index].id == "call-%d" % index)
	effect.free()
	pass


func sockets_fit_the_window_test() -> void:
	var deck := CyberCommandDeck.new()
	for window: Vector2 in [Vector2(280, 220), Vector2(320, 600), Vector2(420, 780), Vector2(630, 580), Vector2(960, 540), Vector2(1440, 900), Vector2(2560, 1080)]:
		deck.size = window
		var bounds := Rect2(Vector2.ZERO, window)
		var center := window * 0.5
		var radius := deck.radar_radius(center)
		assert(deck.layout.center == center.round())
		assert(bounds.encloses(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)))
		for i in CyberCommandDeck.MAX_PODS:
			var rect := deck.pod_rect(i, center)
			assert(bounds.encloses(rect))
			assert(not rect.has_point(deck.layout.center))
			for other in i:
				assert(not rect.intersects(deck.pod_rect(other, center)))
			var path := deck.layout.paths[i]
			assert(is_equal_approx(deck.layout.center.distance_to(path[0]), radius))
			assert(rect.grow(0.01).has_point(path[-1]))
			assert(rect.position + deck.layout.contacts[i] == path[-1])
			assert(deck.layout.travel[i].size() == path.size())
			for vertex in path:
				assert(bounds.has_point(vertex))
	deck.free()
	pass


func session_results_are_independent_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.on_tool_execution_start(1, "call-0", "read", {})
	effect.on_tool_execution_start(1, "call-0", "read", {})
	effect.on_tool_execution_start(2, "call-0", "edit", {})
	assert(effect.pods.size() == 2)
	effect._process(0.12)
	effect.on_tool_execution_end(2, "call-0", "edit", AgentToolResult.error("error"))
	effect.on_tool_execution_end(2, "call-0", "edit", AgentToolResult.ok("stale"))
	effect._process(CyberCommandDeck.CONNECT_SECONDS + CyberCommandDeck.MIN_EXECUTION_SECONDS)
	assert(effect.pods[0].state == CyberCommandDeck.PodState.EXECUTING)
	assert(effect.pods[1].state == CyberCommandDeck.PodState.FAILED)
	assert(is_equal_approx(effect.pods[1].duration, 0.12))
	effect.on_session_detached(1)
	effect._process(0.01)
	assert(effect.pods[0].state == CyberCommandDeck.PodState.STOPPED)
	assert(effect.active_pod_count() == 0)
	assert(not effect.all_pods_finished_holding())
	effect._process(CyberCommandDeck.COMPLETE_HOLD_SECONDS)
	assert(effect.all_pods_finished_holding())
	effect.free()
	pass


func long_title_refits_after_resize_test() -> void:
	var name := "mcp__demo__lookup_documentation"
	var pod := CyberCommandDeck.ToolPod.new(1, "id", name, 0)
	var font := Fonts.code()
	var px := Typography.label_medium
	var clipped := pod.fitted_title(font, px, 78)
	assert(clipped.ends_with("…"))
	assert(font.get_string_size(clipped, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= 78)
	assert(pod.fitted_title(font, px, 900) == ToolVisualDisplay.upper_name(name))
	pass


func interrupted_outro_does_not_hide_a_new_run_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 600)
	var deck := CyberCommandDeck.new()
	stage.add_child(deck)
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deck.set_process(false)
	deck.set_visual_visible(true, false)
	deck.on_agent_start(1)
	deck.on_tool_execution_start(1, "a", "read", {})
	deck.on_agent_end(1, "")
	deck.on_agent_start(2)
	await tree.process_frame
	assert(deck.phase == CyberCommandDeck.DeckPhase.ACTIVE)
	assert(deck.pods.is_empty() and deck.pod_by_id.is_empty())
	deck.on_agent_end(2, "error")
	deck._process(0.60)
	assert(deck.outcome == CyberCommandDeck.PodState.FAILED)
	assert(deck.phase == CyberCommandDeck.DeckPhase.ENDING and deck.collapse > 0.0)
	deck.on_agent_start(3)
	deck.on_turn_start(3)
	deck._process(1.0)
	await tree.process_frame
	assert(deck.visible and deck.phase == CyberCommandDeck.DeckPhase.ACTIVE)
	assert(deck.collapse == 0.0 and deck.scan_wave < 0.0 and deck.turn_index == 1)
	assert(deck.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(deck.projection.globe.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(deck.projection.field.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	stage.free()
	pass


func repeated_call_id_reuses_its_panel_test() -> void:
	var deck := CyberCommandDeck.new()
	deck.on_turn_start(1)
	deck.on_tool_execution_start(1, "call", "read", {})
	deck.on_tool_execution_end(1, "call", "read", AgentToolResult.ok("ok"))
	deck.on_turn_start(1)
	deck.on_tool_execution_start(1, "call", "write", {})
	deck.on_tool_execution_end(1, "call", "read", AgentToolResult.error("late"))
	assert(deck.pods.size() == 1 and deck.pods[0].name == "write")
	assert(deck.pods[0].pending_state == CyberCommandDeck.PodState.NONE)
	deck.on_tool_execution_end(1, "call", "write", AgentToolResult.ok("ok"))
	assert(deck.pods[0].pending_state == CyberCommandDeck.PodState.COMPLETE)
	deck.free()
	pass


func packet_speed_through_bends_test() -> void:
	var path := PackedVector2Array([Vector2.ZERO, Vector2(10, 0), Vector2(10, 60), Vector2(40, 60)])
	var travel := PackedFloat32Array([0, 10, 70, 100])
	assert(CyberCommandDeck.polyline_point(path, 0.1, travel) == path[1])
	assert(CyberCommandDeck.polyline_point(path, 0.5, travel) == Vector2(10, 40))
	assert(CyberCommandDeck.polyline_point(path, 0.8, travel) == Vector2(20, 60))
	assert(CyberCommandDeck.polyline_point(path, 1.0, travel) == path[-1])
	pass


func input_reaches_chat_without_dimming_the_globe_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var stage := SubViewport.new()
	stage.size = Vector2i(800, 600)
	var button := Button.new()
	button.toggle_mode = true
	button.size = Vector2(stage.size)
	stage.add_child(button)
	var deck := CyberCommandDeck.new()
	stage.add_child(deck)
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	deck.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	deck.set_process(false)
	deck.on_agent_start(1)
	deck.set_visual_visible(true, false)
	deck._process(1.0)
	await tree.process_frame
	var center := deck.layout.center
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = center
	click.pressed = true
	var release := click.duplicate() as InputEventMouseButton
	release.pressed = false
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_DOWN
	scroll.position = center
	scroll.pressed = true
	var pan := InputEventPanGesture.new()
	pan.position = center
	pan.delta = Vector2.DOWN
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	for event: InputEvent in [click, release, scroll, pan, key]:
		var previous := deck.spin
		stage.push_input(event, true)
		deck._process(0.2)
		assert(deck.is_visible_in_tree() and deck.spin != previous)
		assert(deck.modulate.a == 1.0 and deck.self_modulate.a == 1.0)
		assert(deck.projection.is_visible_in_tree() and deck.projection.modulate.a == 1.0)
	assert(button.button_pressed)
	stage.free()
	pass


func end_marker_matches_agent_outcome_test() -> void:
	var effect := CyberCommandDeck.new()
	for message: String in ["Stop.", "Stop..", "Stop..."]:
		effect.on_agent_start(1)
		effect.on_agent_end(1, message)
		assert(effect.outcome == CyberCommandDeck.PodState.STOPPED)
	effect.on_agent_start(2)
	effect.on_agent_end(2, "error")
	assert(effect.outcome == CyberCommandDeck.PodState.FAILED)
	effect.on_agent_start(3)
	effect.on_agent_end(3, "")
	assert(effect.outcome == CyberCommandDeck.PodState.COMPLETE)
	effect.free()
	pass


func globe_activity_responds_to_messages_and_tools_test() -> void:
	var effect := CyberCommandDeck.new()
	effect.on_agent_start(1)
	effect._process(2.5)
	var idle := effect.activity
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.phase == CyberCommandDeck.DeckPhase.ACTIVE)
	assert(effect.activity == idle)
	effect.on_turn_start(1)
	assert(effect.activity == 1.0)
	effect._process(2.5)
	assert(effect.activity == idle)
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	var strength := effect.activity
	effect.on_message_update(1, "b", OpenAiClient.STREAM_KIND_CONTENT)
	assert(strength > idle and effect.activity > strength)
	effect._process(2.5)
	assert(effect.activity == idle)
	effect.on_tool_execution_start(1, "id", "read", {})
	assert(effect.activity == 1.0)
	effect._process(0.2)
	assert(effect.activity < 1.0)
	effect.on_tool_execution_end(1, "id", "read", AgentToolResult.ok("ok"))
	assert(effect.activity == 1.0)
	effect.on_agent_start(2)
	assert(effect.turn_index == 0 and effect.pods.is_empty())
	effect.free()
	pass


func stream_coalesces_chunks_and_reverses_direction_test() -> void:
	const Stream := CyberCommandDeck.DeckProjection.DeckStream
	var stream := Stream.new()
	stream.push(0.0, 0, false)
	assert(stream.samples.count(Vector4.ZERO) == Stream.CAPACITY)
	stream.push(0.0, 1, true)
	var first := stream.head
	var sample := stream.samples[first]
	assert(sample.z < 0.0)
	stream.push(0.04, 36, true)
	assert(stream.head == first and stream.samples[first].y > sample.y)
	stream.push(0.05, 2, false)
	assert(stream.head != first and stream.samples[stream.head].z > 0.0)
	for i in 64:
		stream.push(1.0 + i * 0.25, 8000, false)
	assert(stream.samples.size() == Stream.CAPACITY)
	for point in stream.samples:
		assert(point.y == 1.0 and point.z > 0.0)
	stream.reset()
	assert(stream.samples.count(Vector4.ZERO) == Stream.CAPACITY)
	assert(not stream.visible and stream.intensity == 0.0)
	stream.free()
	pass


func results_dock_after_hold_and_reopen_for_new_tools_test() -> void:
	var deck := CyberCommandDeck.new()
	deck.on_agent_start(1)
	deck.on_tool_execution_start(1, "a", "read", {})
	deck.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
	deck._process(CyberCommandDeck.CONNECT_SECONDS + CyberCommandDeck.MIN_EXECUTION_SECONDS)
	deck.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	deck._process(CyberCommandDeck.COMPLETE_HOLD_SECONDS - 0.05)
	assert(deck.docking == 0.0)
	deck._process(0.36)
	assert(deck.docking > 0.0 and deck.docking < 1.0)
	deck.on_tool_execution_start(1, "b", "edit", {})
	deck._process(0.5)
	assert(deck.docking == 0.0)
	deck.on_tool_execution_end(1, "b", "edit", AgentToolResult.error("error"))
	deck._process(CyberCommandDeck.MIN_EXECUTION_SECONDS)
	deck._process(CyberCommandDeck.COMPLETE_HOLD_SECONDS + 0.01)
	deck.on_turn_end(1)
	deck._process(CyberCommandDeck.DOCK_SECONDS)
	assert(deck.dock_progress(deck.pods[0]) == 1.0 and deck.dock_progress(deck.pods[1]) == 1.0)
	assert(deck.pods[1].state == CyberCommandDeck.PodState.FAILED)
	deck.on_agent_start(2)
	assert(deck.docking == 0.0)
	deck.free()
	pass


func projection_fixture() -> CyberCommandDeck:
	var deck := CyberCommandDeck.new()
	deck.size = Vector2(1440, 900)
	deck.projection = CyberCommandDeck.DeckProjection.new()
	deck.add_child(deck.projection)
	deck.on_agent_start(1)
	deck.on_turn_start(1)
	deck.set_visual_visible(true, false)
	return deck


func globe_routes_and_dust_share_camera_test() -> void:
	var deck := projection_fixture()
	var lens := deck.projection
	assert(lens.dust.multimesh == lens.stream.multimesh)
	assert(lens.dust.material != lens.stream.material)
	deck._process(2.0)
	lens.project(deck)
	var fixed_radius := deck.layout.radius
	var socket := deck.layout.paths[0][0]
	var light: Vector3 = lens.globe.material.get_shader_parameter(&"key_light")
	var eye: float = lens.globe.material.get_shader_parameter(&"eye")
	var radius: float = lens.globe.material.get_shader_parameter(&"radius_px")
	assert(light.is_normalized() and eye > 1.0 and radius > fixed_radius)
	for paint: ShaderMaterial in [lens.dust.material, lens.routes.material, lens.stream.material]:
		assert(paint.get_shader_parameter(&"eye") == eye)
		assert(paint.get_shader_parameter(&"radius_px") == radius)
		assert(paint.get_shader_parameter(&"key_light") == light)
	deck.on_tool_execution_start(1, "a", "read", {})
	deck._process(0.2)
	lens.project(deck)
	var midway: float = lens.globe.material.get_shader_parameter(&"radius_px")
	assert(fixed_radius < midway and midway < radius)
	deck._process(1.0)
	lens.project(deck)
	assert(lens.globe.material.get_shader_parameter(&"radius_px") == fixed_radius)
	assert(deck.layout.paths[0][0] == socket and deck.layout.radius == fixed_radius)
	deck.free()
	pass


func overlapping_echoes_stay_on_their_own_socket_test() -> void:
	var deck := projection_fixture()
	var lens := deck.projection
	deck.on_tool_execution_start(1, "a", "read", {})
	deck.on_tool_execution_start(1, "b", "write", {})
	deck.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
	deck._process(CyberCommandDeck.CONNECT_SECONDS + CyberCommandDeck.MIN_EXECUTION_SECONDS)
	deck._process(0.45)
	deck.on_tool_execution_end(1, "b", "write", AgentToolResult.error("failed"))
	deck._process(0.01)
	deck._process(CyberCommandDeck.RETURN_SECONDS + 0.08)
	lens.project(deck)
	var wave := lens.returns[1]
	assert(lens.returns[0].w == 1.0 and wave.w == -1.0)
	assert(lens.returns[0].z > wave.z and wave.z > 0.0)
	assert(Vector2(wave.x, wave.y).is_equal_approx(Vector2.from_angle(deck.layout.bearings[1])))
	deck._process(0.5)
	lens.project(deck)
	assert(lens.returns[0] == Vector4.ZERO)
	assert(lens.returns[1].x == wave.x and lens.returns[1].y == wave.y)
	assert(lens.returns[1].z > wave.z and lens.returns[1].w == wave.w)
	for paint: ShaderMaterial in [lens.globe.material, lens.dust.material]:
		assert(paint.get_shader_parameter(&"wavefronts") == lens.returns)
	deck.on_agent_start(2)
	lens.project(deck)
	assert(lens.focus == 0.0 and lens.returns.count(Vector4.ZERO) == CyberCommandDeck.MAX_PODS)
	assert(lens.dust.material.get_shader_parameter(&"wave_limit") == 0)
	deck.free()
	pass


func flyby_preserves_instrument_layout_test() -> void:
	var deck := projection_fixture()
	var lens := deck.projection
	deck.on_tool_execution_start(1, "a", "edit", {})
	deck._process(0.42)
	var panel := deck.layout.rects[0]
	lens.orbit_frame = Rect2(220.0, 135.0, 900.0, 900.0)
	lens.project(deck)
	assert(lens.position == lens.orbit_frame.get_center())
	assert(lens.globe.material.get_shader_parameter(&"radius_px") == 450.0)
	assert(not lens.panels.visible and not lens.stream.visible)
	lens.orbit_frame = Rect2()
	lens.project(deck)
	assert(lens.position == deck.layout.center and deck.layout.rects[0] == panel)
	assert(lens.panels.visible and lens.stream.visible)
	assert(lens.panels.multimesh.visible_instance_count == 1)
	deck.free()
	pass
