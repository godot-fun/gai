extends RefCounted

## FileBubble / WebToolBubble link buttons keep their rect on the drawn text, so hover, tooltip, and click
## never land on the empty rest of the row, while a text too long for the row trims with an ellipsis.


static func short_file_path_button_covers_only_its_text_test() -> void:
	var host := add_host()
	var button := FileBubble.create_file_path_button("a/short.txt")
	host.add_child(button)
	await settle(host)
	assert(is_equal_approx(button.size.x, text_width(button) + horizontal_padding(button)))
	assert(button.size.x < host.size.x - 100.0)
	host.free()
	pass


## A path too long for the row still takes the whole row width, so the ellipsis appears as before.
static func long_file_path_button_fills_the_row_test() -> void:
	var host := add_host()
	var button := FileBubble.create_file_path_button("C:/github/gai/" + "/".repeat(200) + "long_file_name.txt")
	host.add_child(button)
	await settle(host)
	assert(is_equal_approx(button.size.x, host.size.x))
	host.free()
	pass


static func browser_actions_show_chevrons_test() -> void:
	var host := add_host()
	var args: Dictionary[String, Variant] = {"actions": [
		{"action": "open", "url": "https://the-internet.herokuapp.com/"},
		{"action": "click", "selector": "button"},
		{"action": "markdown"}
	]}
	var summary := ToolHelper.get_tool_call_summary(BrowserTool.NAME, args)
	var entry := ChatEntry.new(ChatEntry.KIND_WEB_TOOL, BrowserTool.NAME, summary)
	var bubble := ChatBubbleFactory.append(host, 1, entry) as WebToolBubble
	var edit := bubble.find_children("*", "LineEdit", true, false)[0] as LineEdit
	assert(entry.body == "open(the-internet.herokuapp.com) › click › markdown")
	assert(edit.text == entry.body)
	assert(edit.tooltip_text == entry.body)
	host.free()
	pass


static func short_url_button_covers_only_its_text_test() -> void:
	var host := add_host()
	var button := WebToolBubble.create_url_button("https://a.cn")
	host.add_child(button)
	await settle(host)
	assert(is_equal_approx(button.size.x, text_width(button) + horizontal_padding(button)))
	assert(button.size.x < host.size.x - 100.0)
	host.free()
	pass


static func add_host() -> Control:
	var host := VBoxContainer.new()
	host.custom_minimum_size.x = 600.0
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	host.size = Vector2(600.0, 0.0)
	return host


static func text_width(button: LinkButton) -> float:
	return button.get_theme_font(&"font").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		button.get_theme_font_size(&"font_size")).x


static func horizontal_padding(button: LinkButton) -> float:
	var box := button.get_theme_stylebox(&"normal")
	return maxf(box.get_margin(SIDE_LEFT), 0.0) + maxf(box.get_margin(SIDE_RIGHT), 0.0)


static func settle(host: Control) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame
	host.size = Vector2(600.0, 0.0)
	await tree.process_frame
	pass
