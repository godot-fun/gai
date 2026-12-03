class_name ReadTool
extends AgentTool

const NAME := "read"
const ARG_PATH := "path"


func _init() -> void:
	name = NAME
	description = "Read a text file from the project workspace. Returns file contents or an error."
	pass

# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	return ToolParameters.Parameters.new().string_prop(ARG_PATH, "Absolute or project-relative file path", true)


func async_execute(_session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	var raw_path := str(args.get(ARG_PATH, ""))
	if StringUtils.is_blank(raw_path):
		return AgentToolResult.error("error: path is required", AgentToolResult.ui_file_details("", "path is required"))
	var path := Workspace.resolve_workspace_path(raw_path)
	if not SandboxPolicy.check_path_access(path):
		return AgentToolResult.error(StringUtils.format("error: sandbox denied path outside workspace: {}", path), AgentToolResult.ui_file_details(path, "path outside workspace"))
	if not FileAccess.file_exists(path):
		var error_message := StringUtils.format("error: file not found: {}", path)
		return AgentToolResult.error(error_message, AgentToolResult.ui_file_details(path, "file not found"))
	var content := FileUtils.read_file_to_string(path)
	return AgentToolResult.ok(StringUtils.truncate(content, MAX_OUTPUT, TRUNCATED_SUFFIX), AgentToolResult.ui_file_details(path))
# AgentTool-Interface-Implement-End
