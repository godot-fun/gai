extends RefCounted

## Expanded composer seats the context ring in the actions row, so a wider effort label
## pushes the ring left without any extra layout signal.


func make_composer() -> AgentChatInput:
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
	var chat := AgentChatInput.new()
	chat.setup(input_bar, input_wrap, input_inner, input_field, send_button)
	return chat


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
	var row := ChatInputQueueRow.new()
	row.setup("pending", "", false)
	chat.queue_rows.add_child(row)
	chat.compaction_button.usage_ratio = 0.85
	chat.on_ui_theme_changed()
	assert(chat.input_field.text == "draft @file")
	assert(chat.input_field.get_selected_text() == "aft")
	assert(chat.chat_completion.options == [option])
	assert(row.get_parent() == chat.queue_rows and row.action_button.icon != null)
	assert(chat.compaction_button.usage_color == Colors.warning)
	chat.on_locale_changed()
	assert(chat.input_field.text == "draft @file")
	assert(chat.chat_completion.options == [option])
	chat.input_bar.free()
	pass
