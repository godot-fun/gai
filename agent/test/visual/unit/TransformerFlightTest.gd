extends RefCounted

const World := TransformerController.Flight
const Path := World.FlightPath
const Anchors := World.ChatAnchors


static func dolly_is_continuous_at_every_join_test() -> void:
	for key: Vector3 in Path.DOLLY:
		var at := Path.travel(key.x)
		var before := Path.travel(key.x - 0.0001)
		var after := Path.travel(key.x + 0.0001)
		assert(absf(at.x - key.y) < 0.0001 and absf(at.y - key.z) < 0.0001)
		assert(absf(after.x - before.x) < 0.007 and absf(after.y - before.y) < 0.009)
	var route := Path.new()
	var last := -8.0
	for i in 1537:
		route.time = float(i) / 60.0
		route.motion = route.time
		route.steer(Vector2.RIGHT)
		assert(route.pose.is_finite() and is_equal_approx(route.pose.basis.determinant(), 1.0))
		assert(route.distance >= last and route.velocity >= -0.0001)
		assert(route.fov > 35.0 and route.fov < 100.0)
		last = route.distance
	assert(is_equal_approx(route.distance, 292.0))
	pass


static func traveller_waits_for_the_first_public_piece_test() -> void:
	assert(Path.pick("海上生明月，", true) == "月")
	assert(Path.pick("A bright moon rises over the sea,", true) == "sea")
	var route := Path.new()
	route.film = true
	route.advance(90.0)
	route.steer(Vector2.ZERO)
	var initial := route.pose
	route.receive(" \t\n")
	route.receive("**")
	route.advance(2.0)
	route.steer(Vector2.ZERO)
	assert(route.result.is_empty() and route.time == Path.WAIT)
	assert(route.motion > Path.WAIT and route.pose.origin != initial.origin)
	assert(route.velocity < 0.001)
	route.receive("  **天涯**")
	route.receive("共此时")
	route.advance(0.1)
	assert(route.result == "天" and route.time > Path.WAIT)
	route.advance(10.0)
	assert(route.time == Path.END)
	pass


static func fast_reply_visits_all_six_spaces_before_release_test() -> void:
	var route := Path.new()
	route.receive("answer")
	route.winding_down = true
	var chapter := 0
	for i in 240:
		route.advance(route.frame_delta(1.0 / 30.0))
		assert(route.chapter() in [chapter, chapter + 1])
		chapter = route.chapter()
	assert(chapter == 5 and route.time == Path.END)
	var silent := Path.new()
	silent.advance(30.0)
	assert(silent.time == Path.WAIT)
	silent.winding_down = true
	for i in 90:
		silent.advance(1.0 / 30.0)
	assert(silent.result.is_empty() and silent.time == Path.END)
	pass


static func text_position_tracks_wrapping_scale_and_scroll_clipping_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var canvas := Control.new()
	canvas.size = Vector2(800, 600)
	var clip := Control.new()
	clip.size = Vector2(250, 175)
	clip.position = Vector2(122, 84)
	clip.scale = Vector2(1.25, 1.25)
	clip.clip_contents = true
	canvas.add_child(clip)
	var label := RichTextLabel.new()
	label.add_theme_font_override("normal_font", Fonts.regular())
	label.add_theme_font_size_override("normal_font_size", 26)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.scroll_active = false
	label.size = Vector2(177, 400)
	label.text = "海上生明月，天涯共此时。\n月"
	clip.add_child(label)
	tree.root.add_child.call_deferred(canvas)
	await tree.process_frame
	await tree.process_frame
	var raw := label.get_parsed_text()
	var first := Anchors.measure(label, raw, raw.find("月"), 1)
	var last := Anchors.measure(label, raw, raw.rfind("月"), 1)
	assert(label.get_line_count() > 2 and last.x < first.x and last.y > first.y)
	var uv := Anchors.project(canvas, label, first)
	assert(is_equal_approx(uv.z, 1.25 * 26.0 / canvas.size.y))
	assert(is_equal_approx(uv.x, (clip.position.x + 1.25 * first.x) / canvas.size.x))
	label.position.y = -first.y - 1.0
	assert(Anchors.project(canvas, label, first) == Vector3.ZERO)
	assert(Anchors.project(canvas, label, last).z > 0.0)
	canvas.queue_free()
	await tree.process_frame
	pass


static func perspective_view_follows_the_word_and_freezes_its_wake_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(16, "海上生明月，", null, true)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var camera := effect.flight
	var route := camera.path
	assert(effect.drawing == null and camera.stage.own_world_3d)
	assert(camera.stage.gui_disable_input and camera.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(route.source == "月" and effect.flow.sequence.query == 4)
	assert(effect.flow.sequence.attention[5] == Vector4.ZERO)
	effect.on_message_update(16, "private", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_update(17, "foreign", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_session_detached(17)
	assert(route.result.is_empty() and camera.active and camera.imprint.word == "月")
	camera.frame(Vector2(1280, 720))
	route.advance(9.0)
	for i in 21:
		route.advance(1.0 / 60.0)
		camera.render(effect.flow)
	var wake := camera.wake.duplicate()
	assert(wake[0].distance_to(wake[-1]) > 0.5)
	var pos := camera.camera.unproject_position(wake[0]) / Vector2(camera.stage.size)
	assert(pos.distance_to(camera.hero) < 0.001)
	camera.render(effect.flow)
	assert(camera.wake == wake)
	effect.on_message_update(16, "天涯", OpenAiClient.STREAM_KIND_CONTENT)
	assert(camera.imprint.word == "月")
	route.advance(10.0)
	camera.render(effect.flow)
	assert(camera.imprint.word == "天")
	route.advance(10.0)
	camera.render(effect.flow)
	assert(camera.hero.is_equal_approx(Vector2(camera.destination.x, camera.destination.y)))
	await effect.on_agent_end(16, "")
	assert(effect.flight == null and route.source.is_empty() and route.result.is_empty())
	effect.queue_free()
	await tree.process_frame
	pass


static func first_click_skips_opening_in_live_and_preview_modes_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	for film: bool in [false, true]:
		effect.begin_flight(20, "开场", null, film)
		effect.set_visual_visible(true, true)
		var click := InputEventMouseButton.new()
		click.position = tree.root.get_visible_rect().get_center()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		tree.root.push_input(click)
		assert(effect.flight == null and effect.flow.returned and effect.drawing.sheet.visible)
		click.pressed = false
		tree.root.push_input(click)
	effect.queue_free()
	await tree.process_frame
	pass


static func cancelling_or_restarting_a_camera_does_not_cross_sessions_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(22, "第一条")
	effect.set_visual_visible(true, false)
	effect.on_message_update(22, "旧", OpenAiClient.STREAM_KIND_CONTENT)
	var previous := effect.flight
	effect.on_agent_end(22, "")
	assert(previous.path.winding_down)
	effect.begin_flight(23, "第二条")
	assert(not previous.active and previous.imprint.pieces.is_empty())
	await tree.process_frame
	await tree.process_frame
	assert(not is_instance_valid(previous))
	assert(effect.flow.session == 23 and effect.flight.path.result.is_empty())
	var active_flight := effect.flight
	AgentEvents.events.session_selected.emit(24, 23)
	assert(effect.flight == active_flight and effect.flow.session == 23)
	effect.on_session_detached(23)
	assert(effect.flight == null and effect.flow == null and not effect.is_processing_input())
	effect.begin_flight(24, "第三条")
	effect.on_session_detached(24)
	assert(effect.flight == null and not effect.is_processing())
	effect.begin_flight(25, "第四条")
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	effect._input(key)
	assert(effect.flight != null and not effect.flow.returned)
	var button := InputEventMouseButton.new()
	button.pressed = true
	button.button_index = MOUSE_BUTTON_WHEEL_UP
	effect._input(button)
	assert(effect.flight != null and not effect.flow.returned)
	button.button_index = MOUSE_BUTTON_LEFT
	effect._input(button)
	assert(effect.flow.returned and effect.flight == null and effect.is_processing())
	assert(not effect.is_processing_input())
	await effect.on_agent_end(25, "cancel")
	assert(effect.flow == null)
	effect.on_message_update(25, "late", OpenAiClient.STREAM_KIND_CONTENT)
	await effect.on_agent_end(25, "")
	assert(effect.flow == null)
	effect.queue_free()
	await tree.process_frame
	pass


static func departure_follows_the_last_visible_line_of_a_long_prompt_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	effect.size = Vector2(960, 600)
	var clip := Control.new()
	clip.size = Vector2(650, 415)
	clip.clip_contents = true
	effect.add_child(clip)
	var messages := VBoxContainer.new()
	messages.size.x = clip.size.x
	clip.add_child(messages)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	var prompt := "请看看这一段文字，再继续往下写一些古诗。\n" + "江畔何人初见月，江月何年初照人？\n".repeat(60) + "现在请你接着写：海上生明月，"
	ChatBubbleFactory.append(messages, 0, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, prompt))
	for i in 4:
		await tree.process_frame
	messages.position.y = clip.size.y - messages.size.y
	assert(messages.position.y < -clip.size.y)
	effect.begin_flight(10, prompt, messages, true)
	effect.set_process(false)
	assert(effect.flight.anchored and effect.flight.path.source == "月")
	assert(effect.flight.origin.y > 0.45)
	assert("".join(effect.flow.sequence.pieces) == "现在请你接着写：海上生明月，")
	effect.dismiss()
	effect.queue_free()
	await tree.process_frame
	pass


static func landing_selects_a_visible_piece_of_this_reply_only_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var canvas := Control.new()
	canvas.size = Vector2(960, 600)
	var clip := Control.new()
	clip.size = Vector2(650, 415)
	clip.clip_contents = true
	canvas.add_child(clip)
	var messages := VBoxContainer.new()
	messages.size.x = clip.size.x
	clip.add_child(messages)
	tree.root.add_child.call_deferred(canvas)
	await tree.process_frame
	var anchors := Anchors.new()
	anchors.bind(messages)
	ChatBubbleFactory.append(messages, 0, ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "旧回复"))
	ChatBubbleFactory.append(messages, 0, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "海上生明月，"))
	await tree.process_frame
	await tree.process_frame
	assert(anchors.locate(canvas, "月", false).z > 0.0)
	assert(anchors.locate(canvas, "旧", true) == Vector3.ZERO)
	var poem := "天涯共此时。\n" + "江畔何人初见月。\n".repeat(36) + "春来江水绿如蓝。"
	ChatBubbleFactory.append(messages, 0, ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, poem))
	for i in 4:
		await tree.process_frame
	assert(anchors.choose_result(canvas, "天", poem.right(32)) == "天")
	messages.position.y = clip.size.y - messages.size.y
	assert(anchors.locate(canvas, "天", true) == Vector3.ZERO)
	assert(anchors.choose_result(canvas, "天", poem.right(32)) == "蓝")
	messages.hide()
	assert(anchors.locate(canvas, "蓝", true) == Vector3.ZERO)
	anchors.bind(null)
	canvas.queue_free()
	await tree.process_frame
	pass


static func clicking_during_a_delayed_reply_keeps_the_chat_active_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.begin_flight(31, "长时间等待")
	effect.set_visual_visible(true, false)
	var camera := effect.flight
	assert(camera.skip_hint == null)
	camera.path.advance(30.0)
	camera.render(effect.flow)
	assert(camera.path.time == Path.WAIT and camera.skip_hint.modulate.a > 0.0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	effect._input(click)
	assert(not camera.active and effect.flight == null)
	assert(effect.is_processing() and not effect.is_processing_input())
	assert(effect.drawing.sheet.visible and effect.flow.returned)
	effect.on_message_update(31, "迟来的回答", OpenAiClient.STREAM_KIND_CONTENT)
	effect.flow.advance(1.0)
	effect.drawing.expose(effect.flow)
	assert(effect.flow.answer == "迟来的回答")
	assert(effect.drawing.imprint.word == "来的回答")
	effect.dismiss()
	effect.queue_free()
	await tree.process_frame
	pass
