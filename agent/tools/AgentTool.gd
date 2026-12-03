class_name AgentTool
extends RefCounted

## Base runtime tool. Each implementation exposes a chat `tools[]` schema via [method get_schema] and [method async_execute].

const MAX_OUTPUT := 32_000
const MAX_FILE_RESULTS := 512
const MAX_FILE_BYTES := FileUtils.BYTES_PER_KB * 128
const ARG_PARSE_ERROR := "__agent_tool_parse_error"
const TRUNCATED_SUFFIX := "... (truncated)"


var name: String = ""
var description: String = ""


func get_schema() -> ToolDef:
	var def := FunctionToolDef.new()
	def.function.name = name
	def.function.description = description
	def.function.parameters = get_parameters()
	return def


func get_parameters() -> ToolParameters.Parameters:
	return ToolParameters.Parameters.new()


## [param session] is runtime context, not a model-supplied tool argument. Tools that do not need session isolation may ignore it.
func async_execute(_session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	return AgentToolResult.error("not implemented")


func parse_args(raw: String) -> Dictionary[String, Variant]:
	var args: Dictionary[String, Variant] = {}
	if StringUtils.is_blank(raw):
		return args
	var json := JSON.new()
	var parse_error := json.parse(raw.strip_edges())
	if parse_error != OK:
		args[ARG_PARSE_ERROR] = StringUtils.format("invalid tool arguments JSON: {}", json.get_error_message())
		return args
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		args[ARG_PARSE_ERROR] = "tool arguments must be a JSON object"
		return args
	args.assign(data)
	return args
