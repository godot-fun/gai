extends RefCounted

const Flow := TransformerController.Flow
const Path := TransformerController.Flight.FlightPath
const Space := TransformerController.Drawing.ChatSpace


static func landing_commits_the_existing_batch_only_once_test() -> void:
	var flow := Flow.new()
	flow.start(19, "Bright")
	flow.next_turn(19)
	flow.receive(19, "moon", OpenAiClient.STREAM_KIND_CONTENT)
	flow.begin_tool(19, "call", "read_file")
	flow.advance_signals(3.0)
	flow.return_to_chat()
	flow.return_to_chat()
	assert(flow.clock == 3.0 and flow.session == 19 and flow.turn == 1)
	assert(flow.returned and flow.decoding == 0.0 and flow.opening > Flow.LAYER_END)
	assert(flow.tools[0].age == 3.0 and flow.tools[0].resolved < 0.0)
	assert(flow.pending.is_empty() and flow.selected.is_empty())
	assert(flow.sequence.emitted == 1 and flow.sequence.pieces == ["Bright", "moon"])
	flow.receive(19, "light", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.9)
	assert(flow.selected == "moonlight" and flow.continuation)
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.sequence.emitted == 1 and flow.sequence.pieces == ["Bright", "moonlight"])
	flow.end_tool(19, "call", false)
	flow.next_turn(19)
	flow.receive(19, "again", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.1)
	assert(flow.answer == "again" and flow.selected == "again" and not flow.continuation)
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.sequence.pieces == ["Bright", "moonlight", "again"])
	assert(flow.tools[0] == null)
	pass


static func still_waiting_after_the_return_keeps_changing_test() -> void:
	var flow := Flow.new()
	flow.start(33, "海上生明月")
	flow.return_to_chat()
	var stages := [false, false, false]
	var clock := flow.current
	for i in 1800:
		flow.advance(0.05)
		assert(flow.current > clock and flow.closing < 0.0)
		clock = flow.current
		if flow.revisit > 0.94:
			stages[0] = true
		elif flow.aperture > 0.92:
			stages[1] = true
		elif flow.aperture < 0.08:
			stages[2] = true
	assert(stages == [true, true, true])
	assert(flow.sequence.emitted == 0 and flow.selected.is_empty() and flow.answer.is_empty())
	flow.begin_tool(33, "book", "read_file")
	for i in 80:
		flow.advance(0.05)
	assert(flow.aperture > 0.98 and flow.revisit < 0.21)
	flow.end_tool(33, "book", true)
	flow.advance(0.3)
	assert(flow.tool_motion[0].w == 1.0)
	flow.receive(33, "天", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.1)
	assert(flow.selected == "天")
	pass


static func long_tools_remain_connected_through_multiple_cycles_test() -> void:
	var flow := Flow.new()
	flow.start(29, "海上生明月")
	flow.begin_tool(29, "image", "draw")
	flow.advance_signals(14.0)
	flow.return_to_chat()
	var waves := 0
	var expanded := false
	for i in 1200:
		flow.advance(0.05)
		assert(flow.tool_motion[0].x > 0.99 and flow.tool_motion[0].z < 0.0)
		if i < 103:
			assert(flow.aperture > 0.99 and flow.revisit < 0.2)
		if flow.revisit > 0.89 and not expanded:
			expanded = true
			waves += 1
		elif flow.revisit < 0.19:
			expanded = false
	assert(waves >= 3 and flow.tools[0].age >= 73.9)
	flow.end_tool(29, "image", false)
	flow.advance(0.9)
	assert(flow.revisit < 0.31 and flow.tool_motion[0].z > 0.0)
	flow.advance(0.3)
	assert(flow.tools[0] == null and flow.closing < 0.0)
	pass


static func no_visible_reply_leaves_the_camera_as_light_test() -> void:
	var path := Path.new()
	path.advance(12.0)
	assert(path.time == Path.WAIT)
	for i in 58:
		path.advance(0.1)
	assert(path.time > Path.WAIT)
	path.receive("迟")
	assert(path.result.is_empty())
	var flow := Flow.new()
	flow.start(5, "月")
	flow.receive(5, "迟", OpenAiClient.STREAM_KIND_CONTENT)
	flow.return_to_chat(false)
	assert(flow.sequence.emitted == 0)
	flow.advance(0.9)
	assert(flow.selected == "迟")
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.sequence.emitted == 1)
	pass


static func a_tool_only_return_keeps_the_same_spark_until_a_late_reply_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(808, "月")
	effect.set_visual_visible(true, false)
	effect.on_tool_execution_start(808, "paper", "read_file", {})
	var camera := effect.flight
	for i in 1500:
		camera.path.advance(1.0 / 60.0)
		if camera.path.time >= Path.HOME:
			break
	camera.render(effect.flow)
	assert(camera.path.time >= Path.HOME and not camera.anchored and camera.path.result.is_empty())
	var gate: Vector4 = camera.threshold.get_shader_parameter("gate")
	assert(gate.z > 0.0)
	var light := camera.hero * camera.target_size
	effect.return_to_chat()
	var view := effect.drawing
	var origin: Vector2 = view.overlay.get_shader_parameter("source")
	var uv := origin / TransformerController.Drawing.SIZE
	assert((view.framed_area.position + view.framed_area.size * uv).is_equal_approx(light))
	effect.flow.advance(45.0)
	assert(effect.flow.tools[0].age >= 45.0 and effect.flow.sequence.emitted == 0)
	assert(effect.flow.selected.is_empty() and effect.flow.closing < 0.0)
	effect.on_tool_execution_end(808, "paper", "read_file", AgentToolResult.ok(""))
	effect.on_message_update(808, "光", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.016)
	assert(effect.flight == null and view.imprint.word == "光")
	await effect.on_agent_end(808, "cancel")
	effect.queue_free()
	await tree.process_frame
	pass


static func the_chat_stays_alive_until_session_stop_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(730, "海上生明月，")
	effect.set_visual_visible(true, false)
	var first := effect.flow
	var camera := effect.flight
	effect.on_message_update(730, "天", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_complete(730, null)
	effect.on_tool_execution_start(730, "first", "read_file", {})
	camera.path.advance(Path.HOME)
	effect._process(0.016)
	assert(effect.flight == null and not camera.active and effect.flow == first)
	assert(effect.is_processing() and not effect.is_processing_input())
	assert(first.returned and first.sequence.pieces[-1] == "天")
	var view := effect.drawing
	assert(view.active_flow == first and view.rings.visible_instance_count > 0)
	assert(view.sheet.mouse_filter == Control.MOUSE_FILTER_IGNORE and view.stage.gui_disable_input)
	assert(view.stage.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	await tree.process_frame
	await tree.process_frame
	assert(not is_instance_valid(camera))
	assert(first.tools[0] != null and first.closing < 0.0)
	effect.on_tool_execution_end(730, "first", "read_file", AgentToolResult.ok(""))
	effect.on_turn_start(730)
	effect.on_message_update(730, "hidden", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_update(731, "foreign", OpenAiClient.STREAM_KIND_CONTENT)
	first.advance(0.86)
	view.expose(first)
	assert(first.answer.is_empty() and view.imprint.word.is_empty())
	effect.on_message_update(730, "涯共此时", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.01)
	assert(first.selected == "涯共此时" and view.imprint.word == "涯共此时")
	effect.on_agent_end(730, "")
	assert(first.closing >= 0.0)
	first.advance(1.0)
	await tree.process_frame
	await tree.process_frame
	assert(not effect.is_processing() and effect.flow == null and view.active_flow == null)
	assert(view.stage.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(view.imprint.word.is_empty() and effect.transcript == null)
	effect.queue_free()
	await tree.process_frame
	pass


static func already_stopped_runs_do_not_open_a_second_act_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(707, "月")
	effect.set_visual_visible(true, false)
	effect.on_message_update(707, "天", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_agent_end(707, "")
	effect.flight.path.advance(60.0)
	effect._process(0.016)
	await tree.process_frame
	assert(effect.flight == null and effect.flow == null and not effect.is_processing())
	assert(effect.drawing == null or not effect.drawing.sheet.visible)
	effect.queue_free()
	await tree.process_frame
	pass


static func restarting_during_the_last_spark_retires_the_old_sheet_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(711, "旧会话")
	effect.set_visual_visible(true, false)
	effect.return_to_chat()
	effect.on_message_update(711, "旧回复", OpenAiClient.STREAM_KIND_CONTENT)
	effect.flow.advance(2.0)
	effect.drawing.expose(effect.flow)
	effect.on_agent_end(711, "")
	var old := effect.flow
	assert(old.closing >= 0.0)
	effect.begin_flight(712, "新会话")
	assert(not effect.drawing.sheet.visible and effect.drawing.imprint.word.is_empty())
	await tree.process_frame
	await tree.process_frame
	assert(effect.is_processing() and effect.flow != old and effect.flow.session == 712)
	assert(effect.flow.answer.is_empty() and effect.flight != null)
	effect.return_to_chat()
	var active_flow := effect.flow
	AgentEvents.events.session_selected.emit(713, 712)
	assert(effect.flow == active_flow and effect.is_processing())
	effect.on_session_detached(712)
	assert(effect.flow == null and not effect.drawing.sheet.visible)
	effect.queue_free()
	await tree.process_frame
	pass


static func composing_space_prefers_text_free_areas_test() -> void:
	var rows: Array[Rect2] = []
	assert(Space.choose(rows, Space.HOME) == Space.HOME)
	for i in 24:
		rows.append(Rect2(0, i / 24.0, 0.57, 1.0 / 24.0))
	var shifted := Space.choose(rows, Space.HOME)
	assert(shifted.x > 0.14 and shifted.z < 1.0)
	var camera := Space.new()
	camera.shot = shifted
	var center := Vector2(0.5 + shifted.x, 0.5 + shifted.y)
	assert(camera.unproject(center).is_equal_approx(Vector2(0.5, 0.5)))
	assert(camera.unproject(center + Vector2(0.25, -0.12) * shifted.z).is_equal_approx(Vector2(0.75, 0.38)))
	var full: Array[Rect2] = [Rect2(0, 0, 1, 1)]
	assert(Space.choose(full, shifted) == Space.HOME)
	pass


static func a_full_page_recedes_beside_the_composer_then_expands_test() -> void:
	var frame := Rect2(210, 45, 960, 540)
	var room := Rect2(1056, 585, 152, 96)
	var pose := Space.inset(frame, room)
	assert(pose.z > 0.0 and pose.z < 0.33)
	var center := frame.get_center() + Vector2(pose.x, pose.y) * frame.size
	assert(center.is_equal_approx(room.get_center()))
	assert(room.encloses(Rect2(center - frame.size * pose.z * 0.5, frame.size * pose.z)))
	assert(Space.inset(frame, Rect2()) == Vector3.ZERO)
	var rows: Array[Rect2] = []
	for line in 25:
		rows.append(Rect2(0, line * 0.04, 1, 0.039))
	assert(Space.choose(rows, Space.HOME, pose) == pose)
	assert(Space.choose(rows, pose, pose) == pose)
	rows.clear()
	assert(Space.choose(rows, pose, pose) == Space.HOME)
	pass


static func scrolling_finds_the_visible_page_even_in_a_long_history_test() -> void:
	var messages := VBoxContainer.new()
	for i in 90:
		var card := Control.new()
		messages.add_child(card)
		card.position.y = 88.0 * i
	var above := Space.visible_end(messages, -90.0)
	var boundary := Space.visible_end(messages, 88.0 * 7)
	var between := Space.visible_end(messages, 88.0 * 7 + 1)
	var last := Space.visible_end(messages, 9000.0)
	messages.free()
	assert(above == 0 and boundary == 7 and between == 8 and last == 90)
	pass


static func background_sessions_retain_motion_without_foreign_text_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	var first := 9637002
	var second := 9637003
	assert(not RuntimeManager.is_running(first) and not RuntimeManager.is_running(second))
	RuntimeManager.get_or_create_runtime(first)
	RuntimeManager.get_or_create_runtime(second)
	effect.begin_flight(first, "前一个问题")
	effect.set_visual_visible(true, false)
	effect.on_message_update(first, "前一个回答", OpenAiClient.STREAM_KIND_CONTENT)
	effect.resume_chat(0)
	assert(effect.flight == null and effect.flow.returned and effect.flow.session == 0)
	effect.on_message_update(first, "其他会话", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_tool_execution_start(first, "same_id", "private_file", {})
	effect._process(0.06)
	assert(effect.flow.answer.is_empty() and effect.flow.pending.is_empty())
	assert(effect.flow.tools[0].label != "Private File")
	assert(effect.is_processing() and effect.drawing.imprint.word.is_empty())
	RuntimeManager.remove_runtime(first)
	effect.on_session_detached(first)
	assert(effect.flow.tools[0] == null and effect.is_processing())
	effect.resume_chat(second)
	assert(effect.flight == null and effect.flow.returned and effect.flow.session == second)
	effect.on_message_update(second, "本次回答", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.flow.answer == "本次回答")
	RuntimeManager.remove_runtime(second)
	await effect.on_agent_end(second, "cancelled")
	assert(effect.flow == null and not effect.is_processing())
	assert(not effect.drawing.sheet.visible and effect.drawing.active_flow == null)
	assert(effect.drawing.stage.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.queue_free()
	await tree.process_frame
	pass
