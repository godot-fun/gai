extends RefCounted

## Expanded composer seats the context ring in the actions row, so a wider effort label
## pushes the ring left without any extra layout signal.


func expanded_effort_label_reflows_the_ring_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var input_bar := Control.new()
	input_bar.size = Vector2(960, 160)
	tree.root.add_child(input_bar)
	var input_wrap := PanelContainer.new()
	input_bar.add_child(input_wrap)
	var input_inner := Control.new()
	input_wrap.add_child(input_inner)
	var input_field := CodeEdit.new()
	input_field.layout_mode = 1
	input_field.set_anchors_preset(Control.PRESET_FULL_RECT)
	input_inner.add_child(input_field)
	var send_button := Button.new()
	send_button.custom_minimum_size = Vector2(ControlSize.md, ControlSize.md)
	input_inner.add_child(send_button)
	var chat := AgentChatInput.new()
	chat.setup(input_bar, input_wrap, input_inner, input_field, send_button)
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
