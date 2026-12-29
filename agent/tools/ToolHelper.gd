class_name ToolHelper
extends Object

## Effective id of [param tool_call]. Providers that omit ids make the agent answer with the
## function name, so history sanitizing has to apply the same fallback.
static func resolve_tool_call_id(tool_call: ToolCall) -> String:
	if tool_call == null:
		return StringUtils.EMPTY
	return tool_call.id if StringUtils.is_not_blank(tool_call.id) else tool_call.function.name


static func is_file_tool(tool_name: String) -> bool:
	return (
		tool_name == ReadTool.NAME
		or tool_name == ReadImageTool.NAME
		or tool_name == WriteTool.NAME
		or tool_name == EditTool.NAME
		or tool_name == DeleteTool.NAME
	)


static func is_image_file_tool(tool_name: String) -> bool:
	return tool_name == ReadImageTool.NAME


static func is_explorer_tool(tool_name: String) -> bool:
	return (
		tool_name == GlobTool.NAME
		or tool_name == GrepTool.NAME
		or tool_name == ListDirTool.NAME
	)


static func is_bash_tool(tool_name: String) -> bool:
	return tool_name == BashTool.NAME or tool_name == BashProcessTool.NAME


static func is_web_tool(tool_name: String) -> bool:
	return tool_name in [WebSearchTool.NAME, WebFetchTool.NAME, BrowserTool.NAME]


static func is_computer_tool(tool_name: String) -> bool:
	return tool_name == ComputerTool.NAME


static func get_tool_call_summary(tool_name: String, args: Dictionary[String, Variant]) -> String:
	var body := ""
	match tool_name:
		GrepTool.NAME:
			body = str(args.get(GrepTool.ARG_PATTERN, ""))
		GlobTool.NAME:
			body = str(args.get(GlobTool.ARG_PATTERN, ""))
		ListDirTool.NAME:
			body = str(args.get(ListDirTool.ARG_PATH, ""))
		BashTool.NAME:
			# Bash already runs in the workspace root, so a leading `cd ... &&` is only noise here.
			var command := str(args.get(BashTool.ARG_COMMAND, ""))
			var tail := StringUtils.substring_after(command, "&&")
			body = tail.strip_edges() if command.strip_edges().begins_with("cd") and StringUtils.is_not_blank(tail) else command
		BashProcessTool.NAME:
			body = str(args.get(BashProcessTool.ARG_ACTION, "")) + " " + str(args.get(BashProcessTool.ARG_PROCESS_ID, ""))
		WebSearchTool.NAME:
			body = str(args.get(WebSearchTool.ARG_QUERY, ""))
		WebFetchTool.NAME:
			body = str(args.get(WebFetchTool.ARG_URL, ""))
		BrowserTool.NAME:
			body = browser_action_summary(args.get(BrowserTool.ARG_ACTIONS))
		ComputerTool.NAME:
			body = computer_action_summary(args.get(ComputerTool.ARG_ACTIONS))
		_:
			for key: Variant in args.keys():
				var value := str(args[key])
				if StringUtils.is_not_blank(value):
					body = value
					break
	return body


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
		var label := ""
		var ref := browser_display_field(item, "ref")
		match action:
			"open":
				label = HttpUtils.get_host_from_url(browser_display_field(item, "url"))
			"press":
				label = browser_display_field(item, "key")
			"scroll":
				label = browser_display_field(item, "direction") if ref.is_empty() else ref
			"drag":
				var dest := browser_display_field(item, "toRef")
				label = ref + " → " + dest if not ref.is_empty() and not dest.is_empty() else ref
			"dialog":
				label = browser_display_field(item, "value")
			_:
				label = ref
		var line := action if label.is_empty() else StringUtils.format("{}({})", action, label)
		lines.append(line.replace("\r", "\\r").replace("\n", "\\n"))
	return join_action_summaries(BrowserTool.NAME, lines)
