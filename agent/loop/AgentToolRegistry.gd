class_name AgentToolRegistry
extends RefCounted

## Maps tool names to [AgentTool] instances and builds chat API [ToolDef] schemas for the model.

static var tools: Dictionary[String, AgentTool] = {}
static var schemas: Array[ToolDef] = []

static func _static_init() -> void:
	reload_tools()
	AgentEvents.events.proxy_address_changed.connect(on_proxy_address_changed)
	AgentEvents.events.mcp_tools_changed.connect(on_mcp_tools_changed)
	AgentEvents.events.computer_tool_changed.connect(on_computer_tool_changed)
	pass


static func on_proxy_address_changed() -> void:
	reload_tools()
	pass


static func on_mcp_tools_changed() -> void:
	reload_tools()
	pass


static func on_computer_tool_changed() -> void:
	reload_tools()
	pass


static func reload_tools() -> void:
	tools.clear()
	schemas.clear()
	# core tools
	register(BashTool.new())
	register(BashProcessTool.new())
	register(ReadTool.new())
	register(WriteTool.new())
	register(EditTool.new())
	
	# image tools
	register(ReadImageTool.new())

	# enhance tools
	register(DeleteTool.new())
	register(GrepTool.new())
	register(GlobTool.new())
	register(ListDirTool.new())
	register(UpdateGoalTool.new())

	if OSUtils.is_windows() and AgentSetting.get_computer_tool_enabled():
		register(ComputerTool.new())

	# web tools
	register(WebFetchTool.new())
	register(WebSearchTool.new())
	register(BrowserOpenTool.new())
	register(BrowserObserveTool.new())
	register(BrowserActTool.new())
	
	# mcp tools
	for tool: McpTool in McpToolRegistry.tools:
		register(tool)
	pass


## The chat API requires unique tool names, so a duplicate is skipped instead of
## overwriting the name map while leaving a second schema behind (which makes the
## request invalid). First registration wins: builtin tools are registered before MCP ones.
static func register(tool: AgentTool) -> void:
	if StringUtils.is_blank(tool.name):
		Log.error("skip tool with blank name class:[{}]", tool.get_script().get_global_name())
		return
	var existing: AgentTool = tools.get(tool.name)
	if existing != null:
		Log.error("skip duplicate tool name:[{}] existing:[{}] duplicate:[{}]", tool.name, existing.get_script().get_global_name(), tool.get_script().get_global_name())
		return
	tools[tool.name] = tool
	schemas.append(tool.get_schema())
	pass


## Schemas sent for [param session]. update_goal is removed unless persistent mode is on.
static func get_session_schemas(session: AgentSession) -> Array[ToolDef]:
	var tool_schemas := schemas.duplicate()
	if session != null and session.is_goal_mode():
		return tool_schemas
	for index in tool_schemas.size():
		var schema: ToolDef = tool_schemas[index]
		if schema is FunctionToolDef and (schema as FunctionToolDef).function.name == UpdateGoalTool.NAME:
			tool_schemas.remove_at(index)
			break
	return tool_schemas
