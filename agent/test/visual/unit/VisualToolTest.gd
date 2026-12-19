extends RefCounted


## Tool pods map each built-in tool to its Material Symbols icon; unknown tools fall back to text.
func icon_path_test() -> void:
	assert(VisualTool.icon_path(ReadTool.NAME) == Icons.MDI_FILE_OPEN)
	assert(VisualTool.icon_path(WriteTool.NAME) == Icons.MDI_FILE_SAVE)
	assert(VisualTool.icon_path(BashProcessTool.NAME) == Icons.MDI_TERMINAL)
	assert(VisualTool.icon_path(BrowserOpenTool.NAME) == Icons.MDI_LANGUAGE)
	assert(VisualTool.icon_path(ListDirTool.NAME) == Icons.MDI_FOLDER_OPEN)
	assert(VisualTool.icon_path("mcp_custom") == "")
	assert(FileAccess.file_exists(VisualTool.icon_path(ReadTool.NAME)))
	pass
