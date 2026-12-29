class_name ToolHelper
extends Object

const BROWSER_SEPARATOR := " › "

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
			# Log only action names until the browser can identify sensitive fields.
			var actions: Variant = args.get(BrowserTool.ARG_ACTIONS)
			var names: Array[String] = []
			if actions is Array:
				for step: Variant in actions:
					if step is Dictionary and step.get("action") is String:
						var action: String = step.action.strip_edges()
						if action.is_valid_ascii_identifier():
							names.append(action)
			return join_action_summaries(tool_name, names)
		ComputerTool.NAME:
			return computer_action_summary(args.get(ComputerTool.ARG_ACTIONS))
	for key: String in args:
		var value := str(args[key])
		if StringUtils.is_not_blank(value):
			return value
	return StringUtils.EMPTY


## Use the same separator within one call and across consecutive calls.
static func join_action_summaries(tool_name: String, summaries: Array[String]) -> String:
	var separator := " → " if tool_name == ComputerTool.NAME else BROWSER_SEPARATOR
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
