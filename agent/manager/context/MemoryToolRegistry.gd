class_name MemoryToolRegistry
extends RefCounted

## Minimal capability set for memory maintenance. Tools accept only an existing memory filename; the
## model never supplies a workspace path and cannot use this registry to create or touch another file.

const ARG_FILE := "file"
const ARG_CONTENT := "content"

static var tools: Dictionary[String, AgentTool] = {}
## Loading WebServer can initialize this registry before FunctionToolDef is ready.
## Build schemas on first use, after the tool scripts have finished loading.
static var schemas: Array[ToolDef] = []:
	get:
		if schemas.is_empty():
			for tool: AgentTool in tools.values():
				schemas.append(tool.get_schema())
		return schemas


static func _static_init() -> void:
	for tool: AgentTool in [MemoryReadTool.new(), MemoryWriteTool.new()]:
		tools[tool.name] = tool
	pass


## Resolves only a basename already present in the live memory index. Rejecting separators and requiring
## an indexed file makes traversal, absolute paths, subdirectories, and arbitrary file creation impossible.
static func resolve_file(file_name: String) -> String:
	var candidate := file_name.strip_edges()
	if StringUtils.is_blank(candidate) or candidate != candidate.get_file() or candidate.get_extension().to_lower() != "md":
		return StringUtils.EMPTY
	for summary: MemorySummary in MemoryManager.get_summaries():
		if summary.path.get_file() == candidate:
			return summary.path
	return StringUtils.EMPTY


class MemoryReadTool extends AgentTool:
	const NAME := "memory_read"

	func _init() -> void:
		name = NAME
		description = "Read one existing durable-memory Markdown file by filename."
		pass

	func get_parameters() -> ToolParameters.Parameters:
		return ToolParameters.Parameters.new().string_prop(ARG_FILE, "Filename listed under Memory Files, such as focus.md", true)

	func async_execute(_session: AgentSession, args: Dictionary[String, Variant], _cancel_scope: CancelScope) -> AgentToolResult:
		var path := MemoryToolRegistry.resolve_file(str(args.get(ARG_FILE, "")))
		if StringUtils.is_blank(path):
			return AgentToolResult.error("error: unknown or invalid memory filename")
		return AgentToolResult.ok(StringUtils.truncate(FileUtils.read_file_to_string(path), MAX_OUTPUT, TRUNCATED_SUFFIX), AgentToolResult.ui_file_details(path))


class MemoryWriteTool extends AgentTool:
	const NAME := "memory_write"

	func _init() -> void:
		name = NAME
		description = "Overwrite one existing durable-memory Markdown file by filename."
		pass

	func get_parameters() -> ToolParameters.Parameters:
		var params := ToolParameters.Parameters.new()
		params.string_prop(ARG_FILE, "Filename listed under Memory Files, such as focus.md", true)
		params.string_prop(ARG_CONTENT, "Complete UTF-8 Markdown content, including the existing front matter", true)
		return params

	func async_execute(_session: AgentSession, args: Dictionary[String, Variant], _cancel_scope: CancelScope) -> AgentToolResult:
		var path := MemoryToolRegistry.resolve_file(str(args.get(ARG_FILE, "")))
		if StringUtils.is_blank(path):
			return AgentToolResult.error("error: unknown or invalid memory filename")
		var content := str(args.get(ARG_CONTENT, ""))
		var previous_content := FileUtils.read_file_to_string(path)
		var write_error := FileUtils.write_string_to_file(path, content)
		if write_error != OK:
			return AgentToolResult.error(StringUtils.format("error: failed to write memory file: {} ({})", path, error_string(write_error)))
		return AgentToolResult.ok(
			StringUtils.format("wrote {} bytes to {}", content.length(), path),
			AgentToolResult.ui_file_change_details(FileUtils.count_lines(content), FileUtils.count_lines(previous_content), path)
		)
