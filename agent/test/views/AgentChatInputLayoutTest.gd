extends RefCounted

## Exercise the production keyboard handler without dispatching a real message.
class TestComposer extends AgentChatInput:
	var send_count := 0

	func on_input_action_pressed() -> void:
		send_count += 1
		pass


func make_composer() -> TestComposer:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var input_bar := Control.new()
	input_bar.size = Vector2(960, 160)
	tree.root.add_child(input_bar)
	var input_wrap := PanelContainer.new()
	input_bar.add_child(input_wrap)
	var input_inner := Control.new()
	input_wrap.add_child(input_inner)
	var input_field := ChatInputEdit.new()
	input_field.layout_mode = 1
	input_field.set_anchors_preset(Control.PRESET_FULL_RECT)
	input_inner.add_child(input_field)
	var send_button := Button.new()
	send_button.custom_minimum_size = Vector2(ControlSize.md, ControlSize.md)
	input_inner.add_child(send_button)
	var chat := TestComposer.new()
	chat.setup(input_bar, input_wrap, input_inner, input_field, send_button)
	return chat


## Expanded composer seats the context ring in the actions row, so a wider effort label
## pushes the ring left without any extra layout signal.
func expanded_effort_label_reflows_the_ring_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var chat := await make_composer()
	var input_bar := chat.input_bar
	var input_wrap := chat.input_wrap
	chat.set_expanded(true, false)
	chat.model_selector.model_button.text = "deepseek-flash  ▾"
	chat.model_selector.reasoning_effort_button.text = "中  ▾"
	await tree.process_frame
	await tree.process_frame
	assert(chat.compaction_button.get_parent() == chat.actions_bar)
	assert(chat.moving_border.visible)
	assert(chat.moving_border.get_global_rect() == input_wrap.get_global_rect().grow(Margin.ma_1))
	input_bar.size.x += 120
	await tree.process_frame
	assert(chat.moving_border.get_global_rect() == input_wrap.get_global_rect().grow(Margin.ma_1))
	var short_ring_x := chat.compaction_button.global_position.x
	chat.model_selector.reasoning_effort_button.text = "持续 ∞  ▾"
	await tree.process_frame
	await tree.process_frame
	assert(chat.compaction_button.global_position.x < short_ring_x)
	chat.set_expanded(false, false)
	await tree.process_frame
	assert(chat.compaction_button.get_parent() == chat.input_inner)
	assert(chat.compaction_button.passive)
	assert(not chat.moving_border.visible)
	input_bar.free()
	pass


## A color change must not restore the saved draft or discard in-progress completion results.
func theme_change_preserves_composer_test() -> void:
	var chat := await make_composer()
	chat.set_expanded(true, false)
	chat.input_field.text = "draft @file"
	chat.input_field.select(0, 2, 0, 5)
	var option := ChatInputCompletionProvider.CompletionRow.new("file")
	chat.chat_completion.options.append(option)
	var session := AgentSession.new()
	session.pending_messages.append("pending")
	chat.queue_panel.refresh(session)
	var row := chat.queue_panel.rows.get_child(1) as ChatInputQueueRow
	chat.compaction_button.usage_ratio = 0.85
	chat.on_ui_theme_changed()
	assert(chat.input_field.text == "draft @file")
	assert(chat.input_field.get_selected_text() == "aft")
	assert(chat.chat_completion.options == [option])
	assert(row.get_parent() == chat.queue_panel.rows and row.action_button.icon != null)
	assert(chat.compaction_button.usage_color == Colors.warning)
	chat.on_locale_changed()
	assert(chat.input_field.text == "draft @file")
	assert(chat.chat_completion.options == [option])
	chat.input_bar.free()
	pass


## Showing, resizing or clearing pending rows must not change the history margin.
func queue_layout_and_height_notifications_test() -> void:
	var chat := await make_composer()
	chat.set_expanded(false, false)
	var heights: Array[float] = []
	var record := func(height: float) -> void: heights.append(height)
	AgentEvents.events.chat_input_height_changed.connect(record)
	var session := AgentSession.new()
	session.pending_messages.assign(["one", "two"])
	var panel := chat.queue_panel
	panel.refresh(session)
	chat.layout_bar()
	var collapsed_badge := chat.send_effect.queue_badge.visible and chat.send_effect.queue_badge.text == "2"
	var hidden := not panel.visible
	chat.set_expanded(true, false)
	var tween := panel.reveal_tween
	chat.layout_bar()
	var stable := tween != null and panel.reveal_tween == tween
	var wrap := chat.input_wrap.get_rect()
	var aligned := is_equal_approx(panel.position.x + panel.size.x, wrap.end.x)
	var above := is_equal_approx(panel.position.y + panel.size.y, wrap.position.y - Margin.ma_5)
	panel.refresh(null)
	chat.layout_bar()
	AgentEvents.events.chat_input_height_changed.disconnect(record)
	assert(collapsed_badge and hidden)
	assert(stable and aligned and above)
	assert(not panel.visible and panel.message_count() == 0)
	assert(heights.size() == 1 and is_equal_approx(heights[0], chat.get_chat_input_height()))
	chat.input_bar.free()
	pass


func reversing_fold_and_file_drop_test() -> void:
	var chat := await make_composer()
	chat.set_expanded(false, false)
	var highlighter := chat.input_field.syntax_highlighter
	chat.set_expanded(true, true)
	chat.layout_tween.custom_step(0.08)
	var midway := chat.compaction_layout.offsets
	var alpha := chat.compaction_button.self_modulate.a
	chat.set_expanded(false, true)
	assert(chat.compaction_layout.start_offsets == midway)
	assert(is_equal_approx(chat.compaction_button.self_modulate.a, alpha))
	chat.chat_input_attachment.prepare_drop.call()
	assert(chat.expanded and chat.layout_tween == null)
	assert(chat.compaction_button.get_parent() == chat.actions_bar)
	assert(not chat.compaction_button.passive)
	chat.restore_caret()
	chat.refresh_state(false, true)
	assert(chat.input_field.syntax_highlighter == highlighter)
	await (Engine.get_main_loop() as SceneTree).process_frame
	chat.input_bar.free()
	pass


func enter_key_routing_test() -> void:
	var chat := await make_composer()
	chat.set_expanded(true, false)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ENTER
	chat.input_field.text = "/aud"
	chat.restore_caret()
	chat.chat_completion.options.append(ChatInputCompletionProvider.CompletionRow.new("/audio", "/audio "))
	chat.input_field.update_code_completion_options(true)
	assert(chat.chat_completion.is_popup_open())
	chat.on_field_gui_input(key)
	assert(chat.send_count == 0)
	chat.chat_completion.cancel()
	chat.on_field_gui_input(key)
	assert(chat.send_count == 1)
	key.keycode = KEY_NONE
	key.physical_keycode = KEY_KP_ENTER
	key.echo = true
	chat.on_field_gui_input(key)
	assert(chat.send_count == 1)
	key.echo = false
	key.shift_pressed = true
	chat.on_field_gui_input(key)
	assert(chat.send_count == 1 and chat.input_field.get_line_count() == 2)
	await (Engine.get_main_loop() as SceneTree).process_frame
	chat.input_bar.free()
	pass


func collapsed_ring_follows_scale_test() -> void:
	var chat := await make_composer()
	chat.set_expanded(false, false)
	# Simulate stale measurements from the previous scale without changing global UI tokens.
	chat.send_button.custom_minimum_size = ControlSize.square(ControlSize.xl)
	chat.compaction_layout.apply_offsets(Rect2(-80, -80, 80, 80))
	chat.on_ui_theme_changed()
	await (Engine.get_main_loop() as SceneTree).process_frame
	var button := chat.send_button.get_global_rect()
	var ring := chat.compaction_button.get_global_rect()
	chat.input_bar.free()
	assert(button.size == ControlSize.square(ControlSize.md))
	assert(ring.get_center().distance_to(button.get_center()) <= 1.0)
	pass
