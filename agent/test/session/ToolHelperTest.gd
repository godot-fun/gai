extends RefCounted

## Unit coverage for tool categories used by chat-bubble dispatch.


static func bash_tools_are_bash_tools_test() -> void:
	assert(ToolHelper.is_bash_tool(BashTool.NAME))
	assert(ToolHelper.is_bash_tool(BashProcessTool.NAME))
	assert(not ToolHelper.is_bash_tool(ReadTool.NAME))
	pass


static func explorer_tool_classification_test() -> void:
	assert(ToolHelper.is_explorer_tool(GlobTool.NAME))
	assert(ToolHelper.is_explorer_tool(GrepTool.NAME))
	assert(ToolHelper.is_explorer_tool(ListDirTool.NAME))
	assert(not ToolHelper.is_explorer_tool(ReadTool.NAME))
	assert(not ToolHelper.is_explorer_tool(WebSearchTool.NAME))
	pass


static func file_tool_classification_test() -> void:
	for tool: String in [ReadTool.NAME, ReadImageTool.NAME, WriteTool.NAME, EditTool.NAME, DeleteTool.NAME]:
		assert(ToolHelper.is_file_tool(tool))
	assert(not ToolHelper.is_file_tool(ListDirTool.NAME))
	pass


static func web_tool_classification_test() -> void:
	assert(ToolHelper.is_web_tool(BrowserTool.NAME))
	assert(ToolHelper.is_web_tool(WebSearchTool.NAME))
	assert(ToolHelper.is_web_tool(WebFetchTool.NAME))
	assert(not ToolHelper.is_web_tool(ReadTool.NAME))
	assert(not ToolHelper.is_web_tool(ComputerTool.NAME))
	pass


static func fallback_summary_uses_first_non_blank_argument_test() -> void:
	assert(ToolHelper.get_tool_call_summary("custom", {"a": "  ", "b": 42, "c": "last"}) == "42")
	assert(ToolHelper.get_tool_call_summary("custom", {"a": "", "b": "  "}).is_empty())
	assert(ToolHelper.get_tool_call_summary("custom", {}).is_empty())
	assert(ToolHelper.get_tool_call_summary(BrowserTool.NAME, {"text": "secret"}).is_empty())
	pass


static func browser_summary_test() -> void:
	var args: Dictionary[String, Variant] = {"actions": [
		{"action": "open", "url": "https://alice:secret@Example.org:1234/path?token=secret"},
		{"action": "click", "ref": "e3"}, {"action": "type", "ref": "e4", "text": "secret"},
		{"action": "press", "key": "Enter"}, {"action": "scroll", "direction": "down"},
		{"action": "drag", "ref": "e8", "toRef": "e15"},
		{"action": "upload", "selector": "#input", "files": ["C:/private.txt"]},
		{"action": "dialog", "value": "accept", "text": "secret"}, {"action": "elements"}
	]}
	var summary := ToolHelper.get_tool_call_summary(BrowserTool.NAME, args)
	assert(summary == "open(example.org) › click(e3) › type(e4) › press(Enter) › scroll(down) › drag(e8 → e15) › upload › dialog(accept) › elements")
	args.actions = [
		{"action": "scroll", "ref": "e3", "direction": "down"}, {"action": "scroll", "ref": " ", "direction": "up"},
		{"action": "drag", "ref": "e8"}, {"action": "drag", "toRef": "e15"}
	]
	assert(ToolHelper.get_tool_call_summary(BrowserTool.NAME, args) == "scroll(e3) › scroll(up) › drag(e8) › drag")
	for raw: Variant in [null, "click", [], [null, {}, {"action": 1}]]:
		args.actions = raw
		assert(ToolHelper.get_tool_call_summary(BrowserTool.NAME, args).is_empty())
	pass


## Bash already runs in the workspace root, so the summary drops a leading `cd ... &&`.
static func workspace_cd_prefix_is_hidden_in_summary_test() -> void:
	var prefixed: Dictionary[String, Variant] = {BashTool.ARG_COMMAND: "cd /c/github/gai && git status --porcelain && git log --oneline -5"}
	assert(ToolHelper.get_tool_call_summary(BashTool.NAME, prefixed) == "git status --porcelain && git log --oneline -5")
	var plain: Dictionary[String, Variant] = {BashTool.ARG_COMMAND: "git status --porcelain"}
	assert(ToolHelper.get_tool_call_summary(BashTool.NAME, plain) == "git status --porcelain")
	var no_separator: Dictionary[String, Variant] = {BashTool.ARG_COMMAND: "cd /tmp"}
	assert(ToolHelper.get_tool_call_summary(BashTool.NAME, no_separator) == "cd /tmp")
	pass


static func join_action_summaries_skips_empty_strings_test() -> void:
	assert(ToolHelper.join_action_summaries(BrowserTool.NAME, ["", "elements", "", "markdown", ""]) == "elements › markdown")
	assert(ToolHelper.join_action_summaries(ComputerTool.NAME, ["wait", "", "screenshot_window"]) == "wait → screenshot_window")
	assert(ToolHelper.join_action_summaries(BrowserTool.NAME, ["", "elements"]) == "elements")
	assert(ToolHelper.join_action_summaries(ComputerTool.NAME, ["wait", ""]) == "wait")
	assert(ToolHelper.join_action_summaries(BrowserTool.NAME, ["", ""]).is_empty())
	assert(ToolHelper.join_action_summaries(ComputerTool.NAME, []).is_empty())
	pass


static func computer_observation_summary_test() -> void:
	assert(ToolHelper.computer_action_summary([{"action":"screenshot_window"}]) == "screenshot_window(0)")
	assert(ToolHelper.computer_action_summary([{"action":"screenshot_window","window":0}]) == "screenshot_window(0)")
	assert(ToolHelper.computer_action_summary([{"action":"wait"}, {"action":"screenshot_window","window":123}]) == "wait → screenshot_window(123)")
	assert(ToolHelper.computer_action_summary([{"action":"screenshot_monitor"}]) == "screenshot_monitor(-1)")
	assert(ToolHelper.computer_action_summary([{"action":"screenshot_monitor","screen":-1}]) == "screenshot_monitor(-1)")
	assert(ToolHelper.computer_action_summary([{"action":"list_apps"}]) == "list_apps")
	assert(ToolHelper.computer_action_summary([{"action":"list_apps","query":""}]) == "list_apps")
	assert(ToolHelper.computer_action_summary([{"action":"list_apps","query":"Note"}]) == "list_apps(Note)")
	assert(ToolHelper.computer_action_summary([{"action":"list_windows"}]) == "list_windows")
	pass


static func computer_summary_test() -> void:
	var args: Dictionary[String, Variant] = {"actions":[
		{"action":"click","x":1,"y":2,"mouse":"left"}, {"action":"type","text":"hello\nworld"},
		{"action":"click","x":3,"y":4}, {"action":"screenshot_window"}
	]}
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "click(1, 2, left) → type(hello\\nworld) → click(3, 4, left) → screenshot_window(0)")
	args.actions = [
		{"action":"open_app","app":"Notepad"}, {"action":"wait"}, {"action":"click","x":1,"y":2,"keys":["CTRL","SHIFT"]},
		{"action":"scroll","x":1,"y":2,"scroll_y":3}, {"action":"drag","x":1,"y":2,"to_x":3,"to_y":4}
	]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "open_app(Notepad) → wait → click(1, 2, left, CTRL, SHIFT) → scroll(1, 2, 0, 3) → drag(1, 2 → 3, 4)")
	args.actions = [{"action":"keypress","keys":["CTRL","L"]}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "keypress(CTRL, L)")
	args.actions = [{"action":"drag","x":1,"y":2,"to_x":3,"to_y":4,"keys":["SHIFT"]}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "drag(1, 2 → 3, 4, SHIFT)")
	args.actions = [
		{"action":"click","keys":["CTRL"],"mouse":"right","y":2,"x":1},
		{"action":"scroll","keys":["ALT"],"scroll_y":-4,"scroll_x":3,"y":2,"x":1},
		{"action":"move","y":6,"x":5}, {"action":"double_click","y":8,"x":7}
	]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "click(1, 2, right, CTRL) → scroll(1, 2, 3, -4, ALT) → move(5, 6) → double_click(7, 8)")
	args.actions = [null, {}, {"action":"unknown"}, {"action":"wait"}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "wait")
	args.actions = [{"action":"click","y":2}, {"action":"unknown"}, {"action":"wait"}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "wait")
	pass
