class_name ToolVisualDisplay
extends RefCounted

## Shared status and tool labels for visual effects. Glyphs and identifiers stay language independent.
const IDLE := "agent.visuals.status.idle"
const SYSTEM_ONLINE := "agent.visuals.status.system_online"
const RUNNING := "agent.visuals.status.running"
const AWAITING_TOKENS := "agent.visuals.status.awaiting_tokens"
const THINKING := "agent.visuals.status.thinking"
const RADAR_ANALYSIS := "agent.visuals.status.radar_analysis"
const RESPONDING := "agent.visuals.status.responding"
const TOOL_DISPATCH := "agent.visuals.status.tool_dispatch"
const CONNECTING := "agent.visuals.status.connecting"
const EXECUTING := "agent.visuals.status.executing"
const RETURNING := "agent.visuals.status.returning"
const SYNTHESIZING := "agent.visuals.status.synthesizing"
const RESULT_READY := "agent.visuals.status.result_ready"
const CLOSING := "agent.visuals.status.closing"
const CLEAN_SLATE := "agent.visuals.status.clean_slate"
const SUCCESS := "agent.visuals.status.ok"
const ERROR := "agent.visuals.status.error"
const COMPLETE := "agent.visuals.status.complete"
const FAILED := "agent.visuals.status.failed"
const STOPPED := "agent.visuals.status.stopped"
const TASK_COMPLETE := "agent.visuals.status.task_complete"
const TASK_FAILED := "agent.visuals.status.task_failed"
const MISSION_COMPLETE := "agent.visuals.status.mission_complete"

const PARALLEL_TOOLS := "agent.visuals.parallel_tools"
const TOOL := "agent.visuals.tool"

const TOOL_PREFIX := "agent.visuals.tools."
const BUILT_INS := [
	ReadTool.NAME, WriteTool.NAME, EditTool.NAME, DeleteTool.NAME, ReadImageTool.NAME,
	ListDirTool.NAME, GlobTool.NAME, GrepTool.NAME, BashTool.NAME, BashProcessTool.NAME,
	WebSearchTool.NAME, WebFetchTool.NAME, BrowserOpenTool.NAME, BrowserObserveTool.NAME, BrowserActTool.NAME, ComputerTool.NAME,
]


## Only action keys are tool names. A custom tool named "limit" must not
## pick up a parameter template from the same translation namespace.
static func localized_name(tool_name: String, fallback: String = "") -> String:
	if tool_name not in BUILT_INS:
		return fallback
	var key := TOOL_PREFIX + tool_name
	var label := I18n.t(key)
	return fallback if label == key else label


static func generic_name(empty_default: String = "") -> String:
	if not empty_default.is_empty():
		return empty_default
	var label := I18n.t(TOOL)
	# Standalone effect previews can run before a locale has been installed.
	return "TOOL" if label == TOOL else label


static func readable_name(tool_name: String) -> String:
	var words := tool_name.replace("_", " ").replace("-", " ").split(" ", false)
	return " ".join(words)


static func title_name(tool_name: String, empty_default: String = "") -> String:
	return localized_name(tool_name, fallback_title(tool_name, empty_default))


static func fallback_title(tool_name: String, empty_default: String = "") -> String:
	var readable := readable_name(tool_name)
	if readable.is_empty():
		return generic_name(empty_default)
	return readable.capitalize()


static func upper_name(tool_name: String, empty_default: String = "") -> String:
	var readable := readable_name(tool_name)
	if readable.is_empty():
		return generic_name(empty_default)
	return localized_name(tool_name, readable.to_upper())


static func gate_name(tool_name: String, max_length: int = 7, empty_default: String = "") -> String:
	var readable := readable_name(tool_name)
	if readable.is_empty():
		return generic_name(empty_default).left(max_length)
	var label := localized_name(tool_name)
	if label.is_empty():
		return readable.get_slice(" ", 0).left(max_length).to_upper()
	return label if label.length() <= max_length else label.get_slice(" ", 0).left(max_length)


static func glyph(tool_name: String) -> String:
	match tool_name:
		ReadTool.NAME:
			return "R"
		WriteTool.NAME:
			return "W"
		EditTool.NAME:
			return "E"
		BashTool.NAME:
			return ">_"
		BashProcessTool.NAME:
			return "BP"
		BrowserOpenTool.NAME:
			return "BO"
		BrowserObserveTool.NAME:
			return "BV"
		BrowserActTool.NAME:
			return "BA"
		ComputerTool.NAME:
			return "PC"
		ReadImageTool.NAME:
			return "IM"
		DeleteTool.NAME:
			return "X"
		GrepTool.NAME:
			return "?"
		GlobTool.NAME:
			return "*"
		ListDirTool.NAME:
			return "/"
		WebFetchTool.NAME:
			return "@"
		WebSearchTool.NAME:
			return "#"
		_:
			if tool_name.begins_with("mcp__"):
				return "MC"
			var readable := readable_name(tool_name)
			return "TO" if readable.is_empty() else readable.left(2).to_upper()


static func glyph_emoji(tool_name: String) -> String:
	match tool_name:
		BashProcessTool.NAME:
			return "⏳"
		BrowserOpenTool.NAME:
			return "🌍"
		BrowserObserveTool.NAME:
			return "👁️"
		BrowserActTool.NAME:
			return "🖱️"
		ComputerTool.NAME:
			return "🖥️"
		ReadTool.NAME:
			return "📚"
		WriteTool.NAME:
			return "🖊️"
		EditTool.NAME:
			return "✂️"
		BashTool.NAME:
			return "🐚"
		ReadImageTool.NAME:
			return "📸"
		DeleteTool.NAME:
			return "❌"
		GrepTool.NAME:
			return "🕵️"
		GlobTool.NAME:
			return "⭐"
		ListDirTool.NAME:
			return "📂"
		WebFetchTool.NAME:
			return "📡"
		WebSearchTool.NAME:
			return "🌐"
		_:
			if tool_name.begins_with("mcp__"):
				return "🔌"
			return "🤖"
