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
