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


static func image_tool_is_a_file_tool_test() -> void:
	assert(ToolHelper.is_file_tool(ReadImageTool.NAME))
	assert(ToolHelper.is_image_file_tool(ReadImageTool.NAME))
	assert(not ToolHelper.is_image_file_tool(ReadTool.NAME))
	pass


## The browser tools drive the page the web tools already own, so they share the web bubble.
static func browser_tool_classification_test() -> void:
	assert(ToolHelper.is_web_tool(BrowserOpenTool.NAME))
	assert(ToolHelper.is_web_tool(BrowserObserveTool.NAME))
	assert(ToolHelper.is_web_tool(BrowserActTool.NAME))
	assert(not ToolHelper.is_web_tool(ReadTool.NAME))
	var args: Dictionary[String, Variant] = {"steps": [{"action": "click", "ref": "e3"}, {"action": "reload"}]}
	assert(ToolHelper.get_tool_call_summary(BrowserActTool.NAME, args) == "click e3")
	var open_args: Dictionary[String, Variant] = {"url": "https://example.com"}
	assert(ToolHelper.get_tool_call_summary(BrowserOpenTool.NAME, open_args) == "https://example.com")
	var goto_args: Dictionary[String, Variant] = {"steps": [{"action": "goto", "url": "https://a.b"}]}
	assert(ToolHelper.get_tool_call_summary(BrowserActTool.NAME, goto_args) == "goto")
	var broken_args: Dictionary[String, Variant] = {"steps": "click"}
	assert(StringUtils.is_blank(ToolHelper.get_tool_call_summary(BrowserActTool.NAME, broken_args)))
	var empty_args: Dictionary[String, Variant] = {"steps": []}
	assert(StringUtils.is_blank(ToolHelper.get_tool_call_summary(BrowserActTool.NAME, empty_args)))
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


static func computer_summary_test() -> void:
	var args: Dictionary[String, Variant] = {"actions":[{"action":"screenshot_window"}]}
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "screenshot_window")
	args.actions = [
		{"action":"click","x":1,"y":2,"mouse":"left"}, {"action":"type","text":"hello\nworld"},
		{"action":"click","x":3,"y":4,"mouse":"left"}, {"action":"screenshot_window"}
	]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "click(1, 2)\ntype(hello\\nworld)\nclick(3, 4)\nscreenshot_window")
	args.actions = [{"action":"keypress","keys":["CTRL","L"]}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "keypress(CTRL, L)")
	args.actions = [{"action":"drag","x":1,"y":2,"to_x":3,"to_y":4,"keys":["SHIFT"]}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "drag(1, 2 → 3, 4, SHIFT)")
	args.actions = [
		{"action":"click","keys":["CTRL"],"mouse":"right","y":2,"x":1},
		{"action":"scroll","keys":["ALT"],"scroll_y":-4,"scroll_x":3,"y":2,"x":1},
		{"action":"move","y":6,"x":5}, {"action":"double_click","y":8,"x":7}
	]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "click(1, 2, right, CTRL)\nscroll(1, 2, 3, -4, ALT)\nmove(5, 6)\ndouble_click(7, 8)")
	args.actions = [null, {}, {"action":"unknown"}, {"action":"wait"}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "wait")
	args.actions = [{"action":"click","y":2}, {"action":"unknown"}, {"action":"wait"}]
	assert(ToolHelper.get_tool_call_summary(ComputerTool.NAME, args) == "wait")
	assert(ToolHelper.is_computer_tool(ComputerTool.NAME))
	assert(not ToolHelper.is_computer_tool(BrowserActTool.NAME))
	assert(not ToolHelper.is_web_tool(ComputerTool.NAME))
	pass
