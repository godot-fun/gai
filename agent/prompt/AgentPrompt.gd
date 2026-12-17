class_name AgentPrompt
extends RefCounted

## Read the current workspace instructions when injecting a session.
const AGENTS_PATH := "AGENTS.md"


static func get_agent_context() -> String:
	var path := Workspace.resolve_workspace_path(AGENTS_PATH)
	return FileUtils.read_file_to_string(path) if FileAccess.file_exists(path) else StringUtils.EMPTY
