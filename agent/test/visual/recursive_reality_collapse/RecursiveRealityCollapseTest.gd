extends RefCounted

const Mirrors := RecursiveRealityCollapse.MirrorStack


static func visual_type_is_registered_test() -> void:
	var effect := Visuals.create(Visuals.Type.RECURSIVE_REALITY_COLLAPSE)
	assert(effect is RecursiveRealityCollapse)
	effect.free()
	pass


static func text_echo_waits_for_phrase_or_length_test() -> void:
	assert(not RecursiveRealityCollapse.should_emit_echo("short", 0.0))
	assert(RecursiveRealityCollapse.should_emit_echo("A complete phrase.", 0.0))
	assert(RecursiveRealityCollapse.should_emit_echo("这是一个完整的递归现实句子。", 0.0))
	assert(not RecursiveRealityCollapse.should_emit_echo("A complete phrase.", 0.1))
	assert(RecursiveRealityCollapse.should_emit_echo("x".repeat(RecursiveRealityCollapse.ECHO_MAX_CHARACTERS), 0.0))
	assert(RecursiveRealityCollapse.sentence_end("Open the door. Next") == "Open the door.".length())
	assert(RecursiveRealityCollapse.sentence_end("Scale by 0.74 each") == "Scale by 0.74 each".length())
	pass


static func echo_origin_stays_near_screen_center_test() -> void:
	var viewport_size := Vector2(1200.0, 800.0)
	var origin := RecursiveRealityCollapse.echo_origin(6.0, viewport_size, 2.0, 1.0)
	assert(origin.distance_to(viewport_size * 0.5) < 100.0)
	pass


func depth_spring_opens_and_collapse_returns_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.target_depth = 4.0
	for _index in range(30):
		effect.step_reality(1.0 / 60.0)
	assert(effect.depth > 2.0)
	effect.begin_collapse(1.0)
	for _index in range(90):
		effect.step_reality(1.0 / 60.0)
	assert(effect.depth < 0.05)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.reality_material != null)
	assert(effect.reality_material.shader != null)
	effect.queue_free()
	await scene_tree.process_frame
	pass


static func transform_rows_recover_the_live_screen_test() -> void:
	var stack := Mirrors.new()
	var source := Vector2(0.76, -0.82)
	for extent: Vector2 in [Vector2(390, 844), Vector2(1440, 900), Vector2(3440, 1440)]:
		for angle: float in [0.0, 1.0, 7.6, 17.3, 63.0]:
			stack.configure(extent, RecursiveRealityCollapse.MAX_DEPTH, angle, 1.0, 0.0, Vector2.ZERO)
			assert(stack.count > 8 and stack.count <= Mirrors.COUNT)
			for i in stack.count:
				for corner: Vector3 in Mirrors.CORNERS:
					assert(Rect2(Vector2.ZERO, extent).has_point(stack.project(i, Vector2(corner.x, corner.y))))
				# Use exactly the three packed rows read by the fragment shader.
				var p := stack.project(i, source) - stack.focus
				var ray := Vector4(p.x, p.y, 1.0, 0.0)
				var row := Mirrors.STRIDE * i
				var sample := Vector2(ray.dot(stack.planes[row]), ray.dot(stack.planes[row + 1]))
				var w := ray.dot(stack.planes[row + 2])
				assert(w > 0.0 and (sample / w).distance_to(source) < 0.0001)
	pass


static func feeding_the_next_pane_keeps_the_previous_pose_test() -> void:
	var stack := Mirrors.new()
	var extent := Vector2(1440, 900)
	var corner := Vector2(-1.0, 1.0)
	stack.configure(extent, 9.0, 1.0, 0.5, 0.0, Vector2.ZERO)
	var crossing := 1.0 / stack.travel
	stack.configure(extent, 9.0, crossing - 0.00001, 0.5, 0.0, Vector2.ZERO)
	var near := stack.project(0, corner)
	var far := stack.project(6, corner)
	stack.configure(extent, 9.0, crossing + 0.00001, 0.5, 0.0, Vector2.ZERO)
	assert(near.distance_to(stack.project(1, corner)) < 0.02)
	assert(far.distance_to(stack.project(7, corner)) < 0.02)
	pass


static func parallax_moves_near_panes_but_keeps_the_focus_still_test() -> void:
	var extent := Vector2(1920, 1080)
	var stack := Mirrors.new()
	stack.configure(extent, 11.0, 2.0, 1.0, 0.0, Vector2.ZERO)
	var focus := stack.focus
	var near := stack.project(1, Vector2.ZERO)
	var far := stack.project(9, Vector2.ZERO)
	for eye: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN]:
		stack.configure(extent, 11.0, 2.0, 1.0, 0.0, Vector2.ZERO, eye)
		assert(stack.focus == focus)
		var shift := near.distance_to(stack.project(1, Vector2.ZERO))
		assert(shift > 1.0 and shift < extent.y * 0.03)
		assert(far.distance_to(stack.project(9, Vector2.ZERO)) < shift * 0.1)
	pass


func motion_survives_dropped_frames_and_fast_displays_test() -> void:
	var slow := RecursiveRealityCollapse.new()
	var fast := RecursiveRealityCollapse.new()
	slow.on_agent_start(1)
	fast.on_agent_start(1)
	for i in 12:
		slow.step_reality(1.0 / 24.0)
		for j in 6:
			fast.step_reality(1.0 / 144.0)
		assert(is_equal_approx(slow.depth, fast.depth))
		assert(absf(slow.phase - fast.phase) < 0.005)
	slow.step_reality(0.50)
	assert(absf(slow.depth - slow.target_depth) < 0.01)
	slow.begin_collapse(1.0)
	slow.step_reality(RecursiveRealityCollapse.COLLAPSE_SECONDS)
	assert(slow.depth == 0.0 and not slow.closing)
	slow.free()
	fast.free()
	pass


func long_streams_keep_separate_bounded_phrases_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.on_agent_start(12)
	effect.echo_cooldown = 1.0
	effect.on_message_update(12, "思考", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.pending.is_empty())
	effect.on_message_update(12, "第一条", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(27, "字".repeat(30000) + "\n结尾", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pending[12] == "第一条")
	var phrase := RecursiveRealityCollapse.trim_echo_text(effect.pending[27])
	assert(effect.pending[27].length() <= RecursiveRealityCollapse.ECHO_MAX_CHARACTERS + 1)
	assert(phrase.begins_with("…") and phrase.ends_with(" 结尾"))
	effect.on_session_detached(12)
	assert(effect.pending.size() == 1 and effect.pending.has(27))
	effect.on_message_complete(27, null)
	assert(effect.pending.is_empty() and effect.target_depth > 0.0 and not effect.closing)
	effect.free()
	pass


func parallel_tools_keep_their_own_light_and_return_wave_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "same", "read", {})
	effect.on_tool_execution_start(2, "same", "read", {})
	effect.on_tool_execution_start(2, "next", "grep", {})
	effect.on_session_detached(1)
	assert(effect.tools.size() == 1 and effect.tools[2].size() == 2)
	effect.step_reality(0.40)
	var arrival := effect.wave_time
	effect.on_tool_execution_end(2, "next", "grep", AgentToolResult.ok("done"))
	assert(effect.returning and is_equal_approx(1.0 - effect.wave_time, arrival))
	for i in 180:
		effect.step_reality(1.0 / 60.0)
	assert(effect.tool_light > 0.99 and effect.energy > 0.5)
	effect.on_tool_execution_end(2, "same", "read", AgentToolResult.error("failed"))
	assert(effect.fault > 0.0 and effect.tools.is_empty() and not effect.closing)
	effect.step_reality(2.0)
	assert(effect.tool_light < 0.01 and effect.fault == 0.0)
	effect.free()
	pass


func viewport_reuses_the_surface_and_clears_on_stop_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1440, 900))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.RECURSIVE_REALITY_COLLAPSE) as RecursiveRealityCollapse
	assert(effect != null and not effect.is_processing())
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.step_reality(0.6)
	effect.apply_shader_state()
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE and effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.snapshot.visible and effect.snapshot.get_index() < effect.screen_rect.get_index())
	assert(effect.reality_material.get_shader_parameter("plane_count") == effect.stack.count)
	var previous := effect.phase
	var surface := effect.screen_rect
	view.size = Vector2i(768, 1060)
	assert(effect.size == Vector2(view.size) and surface.size == effect.size)
	assert(effect.screen_rect == surface and effect.phase == previous)
	assert(effect.reality_material.get_shader_parameter("extent") == effect.size)
	effect.reality_material.set_shader_parameter("paper", Color.MAGENTA)
	effect.on_theme_changed()
	assert(effect.reality_material.get_shader_parameter("paper") == Colors.app_background)
	for i in 12:
		effect.on_tool_execution_start(1, str(i), "read", {})
	assert(effect.text_echoes.size() == RecursiveRealityCollapse.MAX_TEXT_ECHOES)
	effect.on_session_detached(1)
	assert(effect.tools.is_empty() and effect.text_echoes.is_empty())
	effect.on_message_update(2, "这是一条新的回复。接下来", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.text_echoes.size() == 1 and effect.text_echoes[0].text == "这是一条新的回复。")
	assert(effect.pending[2] == "接下来")
	await effect.on_agent_end(2, "Stop.")
	assert(not effect.is_processing() and not effect.snapshot.visible and not effect.screen_rect.visible)
	assert(not effect.splinters.visible and effect.pending.is_empty() and effect.text_echoes.is_empty())
	view.free()
	pass


func hidden_replay_forgets_the_previous_wave_and_all_stop_markers_cancel_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 800))
	var effect := RecursiveRealityCollapse.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		effect.on_agent_start(1)
		effect.set_visual_visible(true, false)
		effect.step_reality(0.3)
		effect.on_tool_execution_end(1, "read", "read", AgentToolResult.error("fault"))
		assert(effect.returning and effect.wave_time > 0.0)
		effect.set_visual_visible(false, false)
		effect.on_agent_start(2)
		effect.set_visual_visible(true, false)
		assert(not effect.returning and effect.wave_time == 0.0 and effect.phase == 0.0 and effect.fault == 0.0)
		effect.step_reality(0.5)
		var frame := Engine.get_process_frames()
		await effect.on_agent_end(2, marker)
		assert(Engine.get_process_frames() == frame and not effect.is_processing())
		assert(not effect.closing and effect.depth == 0.0 and effect.target_depth == 0.0)
	view.free()
	pass


func restarting_during_collapse_keeps_the_pose_and_drops_old_content_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 800))
	var effect := RecursiveRealityCollapse.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.step_reality(0.8)
	effect.on_message_update(1, "这段文字将在重启时消失。", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.text_echoes.size() == 1)
	effect.begin_collapse(1.0)
	effect.step_reality(0.48)
	effect.apply_shader_state()
	var radius := effect.stack.radius
	var phase := effect.phase
	effect.on_agent_start(2)
	assert(not effect.closing and effect.phase == phase and effect.text_echoes.is_empty())
	assert(is_equal_approx(effect.stack.radius, radius))
	effect.step_reality(0.5)
	effect.apply_shader_state()
	assert(effect.stack.radius > radius and effect.closure == 0.0)
	# A suspended layer must not hold VisualLayer's completion coroutine.
	effect.set_process(false)
	await effect.on_agent_end(2, "")
	assert(not effect.closing and effect.depth == 0.0 and not effect.snapshot.visible)
	view.free()
	pass
