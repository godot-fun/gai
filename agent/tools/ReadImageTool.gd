class_name ReadImageTool
extends AgentTool

## Reads an image file and returns it to the model as an inline image message.

const NAME := "read_image"
const ARG_PATH := "path"


func _init() -> void:
	name = NAME
	description = "Read a PNG/JPEG/WebP/GIF file and return the image itself. Large images are downscaled automatically; do not install image libraries or create thumbnails to inspect an image."
	pass


# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	return ToolParameters.Parameters.new().string_prop(ARG_PATH, "Path to the image file, resolved by the filesystem backend.", true)


func async_execute(_session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	var path_result := resolve_image_path(str(args.get(ARG_PATH, "")))
	if path_result.is_error:
		return path_result
	var path := path_result.content

	# Huge images decode and re-encode for seconds; the worker pool keeps the UI responsive.
	var image_message := await UserChatMessage.async_from_image_path(StringUtils.EMPTY, path)
	if StringUtils.is_blank(image_message.first_image_data_url()):
		var details := AgentToolResult.ui_image_details(NAME, StringUtils.EMPTY, path, "image encoding failed")
		return AgentToolResult.error("error: image could not be encoded for the API", details)
	var result := AgentToolResult.ok(StringUtils.format("Image read successfully: {}", path), path_result.details)
	result.deferred_messages.append(image_message)
	return result
# AgentTool-Interface-Implement-End


func resolve_image_path(raw_path: String) -> AgentToolResult:
	if StringUtils.is_blank(raw_path):
		var details := AgentToolResult.ui_image_details(NAME, StringUtils.EMPTY, StringUtils.EMPTY, "path is required")
		return AgentToolResult.error("error: path is required", details)
	var path := Workspace.resolve_workspace_path(raw_path)
	if not SandboxPolicy.check_path_access(path):
		var details := AgentToolResult.ui_image_details(NAME, StringUtils.EMPTY, path, "path outside workspace")
		return AgentToolResult.error(StringUtils.format("error: sandbox denied path outside workspace: {}", path), details)
	if not FileAccess.file_exists(path):
		var details := AgentToolResult.ui_image_details(NAME, StringUtils.EMPTY, path, "image not found")
		return AgentToolResult.error(StringUtils.format("error: image not found: {}", path), details)
	if StringUtils.is_blank(ImageHelper.get_image_format(path, StringUtils.EMPTY)):
		var details := AgentToolResult.ui_image_details(NAME, StringUtils.EMPTY, path, "unsupported image format")
		return AgentToolResult.error(StringUtils.format("error: unsupported image format: {}", path), details)
	return AgentToolResult.ok(path, AgentToolResult.ui_image_details(NAME, StringUtils.EMPTY, path))
