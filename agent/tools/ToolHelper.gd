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
	return (
		tool_name == WebSearchTool.NAME
		or tool_name == WebFetchTool.NAME
		or tool_name == BrowserOpenTool.NAME
		or tool_name == BrowserObserveTool.NAME
		or tool_name == BrowserActTool.NAME
	)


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
		BrowserOpenTool.NAME:
			body = str(args.get(BrowserOpenTool.ARG_URL, ""))
		BrowserObserveTool.NAME:
			body = str(args.get(BrowserObserveTool.ARG_MODE, BrowserObserveTool.MODE_ELEMENTS))
		ComputerTool.NAME:
			body = computer_action_summary(args.get(ComputerTool.ARG_ACTIONS))
		BrowserActTool.NAME:
			body = browser_action_summary(args.get(BrowserActTool.ARG_STEPS))
		_:
			for key: Variant in args.keys():
				var value := str(args[key])
				if StringUtils.is_not_blank(value):
					body = value
					break
	return body


## Show positional arguments in schema order, with optional keys last.
static func computer_action_summary(actions: Variant) -> String:
	if actions is not Array:
		return ""
	var lines := PackedStringArray()
	for step: Variant in actions:
		if step is not Dictionary:
			continue
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		if action != null and action.validate().is_empty():
			lines.append(str(action).replace("\r", "\\r").replace("\n", "\\n"))
	return "\n".join(lines)


## Show the first requested action without exposing typed text or file paths.
static func browser_action_summary(steps: Variant) -> String:
	if steps is not Array or steps.is_empty() or steps[0] is not Dictionary:
		return ""
	var step: Dictionary = steps[0]
	if step.get("action") is not String:
		return ""
	var action: String = step.action.strip_edges()
	for field in ["ref", "key", "value"]:
		if step.get(field) is String and StringUtils.is_not_blank(step[field]):
			return action + " " + step[field].strip_edges()
	return action
