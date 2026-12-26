class_name BrowserObserveTool
extends BrowserTool

## Reads the current page in the agent session without changing it, in one of three views. Paired with [BrowserActTool]:
## observe to see what is there, act to change it.

const NAME := "browser_observe"
const ARG_MODE := "mode"
const MODE_ELEMENTS := "elements"
const MODE_MARKDOWN := "markdown"
const MODE_SCREENSHOT := "screenshot"
const OBSERVE_MODES: Array[String] = [MODE_ELEMENTS, MODE_MARKDOWN, MODE_SCREENSHOT]


func _init() -> void:
	name = NAME
	description = """
		Read the current page without changing it. Every mode saves a screenshot and returns its path for preview.
		elements (default) lists actionable elements as indented YAML with role, name, state, field value and a [ref=e12] handle for browser_act. Static text is omitted.
		markdown returns the readable page text, including articles, documentation and result lists.
		screenshot returns only the visible page image. Use read_image when layout, images or canvas matter.
	""".dedent().strip_edges()
	pass

# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	var params := ToolParameters.Parameters.new()
	params.enum_prop(ARG_MODE, OBSERVE_MODES, "View of the page (default elements)", false)
	return params


func async_execute(session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	var raw_mode := str(args.get(ARG_MODE, StringUtils.EMPTY))
	var mode := normalize_mode(raw_mode)
	if StringUtils.is_blank(mode):
		return AgentToolResult.error(StringUtils.format("error: mode:[{}] is not supported allowed:[{}]", raw_mode, ", ".join(OBSERVE_MODES)))
	# Every view also captures the visible page, so UI bubbles always carry a preview.
	var response := await WebServer.async_browser_observe(session.id, mode, create_screenshot_path(), cancel_scope)
	return to_result(NAME, response, cancel_scope)
# AgentTool-Interface-Implement-End


## Validates `browser_observe`'s mode. A blank mode means the default; an unsupported one returns
## an empty string so the caller can report it with the raw value.
static func normalize_mode(raw_mode: String) -> String:
	var mode := raw_mode.strip_edges().to_lower()
	if StringUtils.is_blank(mode):
		return MODE_ELEMENTS
	return mode if OBSERVE_MODES.has(mode) else StringUtils.EMPTY
