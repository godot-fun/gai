class_name VisualTool
extends RefCounted

## Material Symbols icon drawn for a tool pod, shared by visuals that show a tool's glyph.
## Returns an empty string when the tool has no dedicated icon and the caller falls back to a text glyph.


static func icon_path(tool_name: String) -> String:
	match tool_name:
		ComputerTool.NAME:
			return Icons.MDI_COMPUTER
		ReadTool.NAME:
			return Icons.MDI_FILE_OPEN
		EditTool.NAME:
			return Icons.MDI_EDIT
		WriteTool.NAME:
			return Icons.MDI_FILE_SAVE
		DeleteTool.NAME:
			return Icons.MDI_DELETE
		BashTool.NAME, BashProcessTool.NAME:
			return Icons.MDI_TERMINAL
		WebSearchTool.NAME, WebFetchTool.NAME:
			return Icons.MDI_PUBLIC
		BrowserActTool.NAME, BrowserObserveTool.NAME, BrowserOpenTool.NAME:
			return Icons.MDI_LANGUAGE
		ReadImageTool.NAME:
			return Icons.MDI_IMAGE
		GrepTool.NAME, GlobTool.NAME:
			return Icons.MDI_MANAGE_SEARCH
		ListDirTool.NAME:
			return Icons.MDI_FOLDER_OPEN
	return ""
