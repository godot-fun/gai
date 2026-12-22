class_name BrowserObserveTool
extends BrowserTool

## Reads the current page in the agent session without changing it, in one of three views. Paired with [BrowserActTool]:
## observe to see what is there, act to change it.

const NAME := "browser_observe"
const ARG_MODE := "mode"


func _init() -> void:
	name = NAME
	description = "Read this agent session's current page without changing it. mode=elements (default) returns the page's actionable elements as indented YAML lines under the landmarks that hold them: role, name, state, the value of a filled field, and a [ref=e12] handle for browser_act. Static text, headings and paragraphs are left out. mode=markdown returns the readable text of the live page as Markdown, which is the way to read an article, docs, or a result list. mode=screenshot returns only a screenshot of the visible page. Every mode also saves a screenshot and returns its path, which is also shown to the user; use read_image only when layout, images, or canvas matter."
	pass

# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	var params := ToolParameters.Parameters.new()
	params.enum_prop(ARG_MODE, BrowserStepHelper.OBSERVE_MODES, "View of the page (default elements)", false)
	return params


func async_execute(session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	# Tool arguments arrive untyped; narrow to the string this tool expects before validating it.
	var raw_mode := str(args.get(ARG_MODE, StringUtils.EMPTY))
	var mode := BrowserStepHelper.normalize_mode(raw_mode)
	if StringUtils.is_blank(mode):
		return AgentToolResult.error(StringUtils.format("error: mode:[{}] is not supported allowed:[{}]", raw_mode, ", ".join(BrowserStepHelper.OBSERVE_MODES)))
	# Every view also captures the visible page, so UI bubbles always carry a preview.
	var response := await WebServer.async_browser_observe(session.id, mode, create_screenshot_path(), cancel_scope)
	return to_result(NAME, response, cancel_scope)
# AgentTool-Interface-Implement-End
