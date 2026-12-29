class_name ToolHelper
extends Object

## Effective id of [param tool_call]. Providers that omit ids make the agent answer with the
## function name, so history sanitizing has to apply the same fallback.
static func resolve_tool_call_id(tool_call: ToolCall) -> String:
	if tool_call == null:
		return StringUtils.EMPTY
	return tool_call.id if StringUtils.is_not_blank(tool_call.id) else tool_call.function.name


static func is_file_tool(tool_name: String) -> bool:
	return tool_name in [ReadTool.NAME, ReadImageTool.NAME, WriteTool.NAME, EditTool.NAME, DeleteTool.NAME]


static func is_explorer_tool(tool_name: String) -> bool:
	return tool_name in [GlobTool.NAME, GrepTool.NAME, ListDirTool.NAME]


static func is_bash_tool(tool_name: String) -> bool:
	return tool_name in [BashTool.NAME, BashProcessTool.NAME]


static func is_web_tool(tool_name: String) -> bool:
	return tool_name in [WebSearchTool.NAME, WebFetchTool.NAME, BrowserTool.NAME]


static func get_tool_call_summary(tool_name: String, args: Dictionary[String, Variant]) -> String:
	match tool_name:
		GrepTool.NAME:
			return str(args.get(GrepTool.ARG_PATTERN, ""))
		GlobTool.NAME:
			return str(args.get(GlobTool.ARG_PATTERN, ""))
		ListDirTool.NAME:
			return str(args.get(ListDirTool.ARG_PATH, ""))
		BashTool.NAME:
			# Bash already runs in the workspace root, so a leading `cd ... &&` is only noise here.
			var command := str(args.get(BashTool.ARG_COMMAND, ""))
			var tail := StringUtils.substring_after(command, "&&")
			return tail.strip_edges() if command.strip_edges().begins_with("cd") and StringUtils.is_not_blank(tail) else command
		BashProcessTool.NAME:
			return str(args.get(BashProcessTool.ARG_ACTION, "")) + " " + str(args.get(BashProcessTool.ARG_PROCESS_ID, ""))
		WebSearchTool.NAME:
			return str(args.get(WebSearchTool.ARG_QUERY, ""))
		WebFetchTool.NAME:
			return str(args.get(WebFetchTool.ARG_URL, ""))
		BrowserTool.NAME:
			return browser_action_summary(args.get(BrowserTool.ARG_ACTIONS))
		ComputerTool.NAME:
			return computer_action_summary(args.get(ComputerTool.ARG_ACTIONS))
	for key: String in args:
		var value := str(args[key])
		if StringUtils.is_not_blank(value):
			return value
	return StringUtils.EMPTY


## Use the same separator within one call and across consecutive calls.
static func join_action_summaries(tool_name: String, summaries: Array[String]) -> String:
	var separator := " → " if tool_name == ComputerTool.NAME else " › "
	return separator.join(summaries.filter(StringUtils.is_not_empty))


## Show positional arguments in schema order, with optional keys last.
static func computer_action_summary(actions: Variant) -> String:
	if actions is not Array:
		return ""
	var lines: Array[String] = []
	for step: Variant in actions:
		if step is not Dictionary:
			continue
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		if action != null and action.validate().is_empty():
			lines.append(str(action).replace("\r", "\\r").replace("\n", "\\n"))
	return join_action_summaries(ComputerTool.NAME, lines)


static func browser_display_field(item: Dictionary, key: String) -> String:
	var value: Variant = item.get(key)
	return value.strip_edges() if value is String else ""


## Display only. Never include form text, selectors, file paths or URL credentials in a call summary.
static func browser_action_summary(actions: Variant) -> String:
	if actions is not Array:
		return ""
	var lines: Array[String] = []
	for item: Variant in actions:
		if item is not Dictionary:
			continue
		var action := browser_display_field(item, "action")
		if action.is_empty():
			continue
		var label := browser_display_field(item, "ref")
		match action:
			"open":
				label = HttpUtils.get_host_from_url(browser_display_field(item, "url"))
			"press":
				label = browser_display_field(item, "key")
			"scroll":
				if label.is_empty():
					label = browser_display_field(item, "direction")
			"drag":
				var dest := browser_display_field(item, "toRef")
				if not label.is_empty() and not dest.is_empty():
					label += " → " + dest
			"dialog":
				label = browser_display_field(item, "value")
		var line := action if label.is_empty() else StringUtils.format("{}({})", action, label)
		lines.append(line.replace("\r", "\\r").replace("\n", "\\n"))
	return join_action_summaries(BrowserTool.NAME, lines)
