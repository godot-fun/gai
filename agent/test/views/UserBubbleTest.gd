extends Object


func copy_button_precedes_revert_test() -> void:
	var details: Dictionary[String, String] = {}
	details[ChatEntry.DETAIL_CHECKPOINT] = "0".repeat(40)
	var entry := ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "copy this message", details)
	var bubble := UserBubble.new()
	bubble.apply(1, entry)

	var copy_button := bubble.find_child("CopyButton", true, false) as Button
	var revert_button := bubble.find_child("RevertButton", true, false) as Button
	assert(copy_button != null)
	assert(revert_button != null)
	assert(copy_button.get_index() < revert_button.get_index())
	await (Engine.get_main_loop() as SceneTree).process_frame
	bubble.free()
	pass


## Messages and document previews share one renderer, including after a streamed fence closes.
func message_markdown_stream_test() -> void:
	var previous := AgentSetting.get_markdown_enabled()
	AgentSetting.set_markdown_enabled(true)
	var question := ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "# Example\nShow some code.")
	var reply := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "# Example\n~~~gdscript\npri")
	var user := UserBubble.new()
	var agent := AgentBubble.new()
	user.apply(1, question)
	agent.apply(1, reply)
	await (Engine.get_main_loop() as SceneTree).process_frame
	var editor := CommonEditor.new()
	editor.set_document(question.body, "md")
	assert(user.markdown_label.text == editor.markdown_label.text)
	var body := agent.markdown_label
	assert(body.code_blocks == ["pri"])
	reply.body += "nt(42)\n~~~"
	agent.refresh(reply)
	editor.set_document(reply.body, "md")
	assert(body.get_parsed_text() == editor.markdown_label.get_parsed_text())
	assert(body.backgrounds.keys() == editor.markdown_label.backgrounds.keys())
	for paragraph: int in body.backgrounds:
		var panel := body.backgrounds[paragraph]
		var preview := editor.markdown_label.backgrounds[paragraph]
		assert(panel.bg_color == preview.bg_color)
		assert(panel.expand_margin_top == preview.expand_margin_top and panel.expand_margin_bottom == preview.expand_margin_bottom)
	assert(agent.markdown_label == body and body.code_blocks == ["print(42)"])
	AgentSetting.set_markdown_enabled(false)
	agent.refresh(reply)
	user.refresh(question)
	assert(body.text == reply.body and not body.background_layer.visible)
	assert(user.markdown_label.text == question.body)
	AgentSetting.set_markdown_enabled(previous)
	editor.free()
	user.free()
	agent.free()
	pass


func border_follows_message_size_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var bubble := UserBubble.new()
	var entry := ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "short")
	bubble.apply(1, entry)
	tree.root.add_child(bubble)
	bubble.size = Vector2(800, 0)
	await tree.process_frame
	var border := bubble.find_child("MovingAccentBorder", true, false) as MovingAccentBorder
	var initial_height := bubble.size.y
	assert(border.get_global_rect() == bubble.get_global_rect().grow(Margin.ma_1))
	entry.body = "A longer message that wraps across lines. ".repeat(20)
	bubble.refresh(entry)
	bubble.size = Vector2(480, 0)
	await tree.process_frame
	await tree.process_frame
	assert(bubble.size.y > initial_height)
	assert(border.get_global_rect() == bubble.get_global_rect().grow(Margin.ma_1))
	assert(border.border_material.get_shader_parameter("rect_size") == border.size)
	bubble.free()
	pass
