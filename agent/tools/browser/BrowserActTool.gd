class_name BrowserActTool
extends BrowserTool

## Runs an ordered batch of steps against the current page in this agent session and returns a screenshot.

const NAME := "browser_act"

const STEP_EXAMPLES := """
[
{"action":"click","ref":"e3"},
{"action":"type","ref":"e4","text":"hello"},
{"action":"press","key":"Enter"},
{"action":"scroll","direction":"down"},
{"action":"select","ref":"e5","value":"x"},
{"action":"hover","ref":"e6"},
{"action":"hold","ref":"e6"},
{"action":"drag","ref":"e6","toRef":"e7"},
{"action":"upload","ref":"e7","files":["C:/videos/demo.mp4"]},
{"action":"back"},
{"action":"forward"},
{"action":"reload"},
{"action":"dialog","value":"accept","text":"GAI42"}
]
"""


func _init() -> void:
	name = NAME
	description = StringUtils.format("""
		Run steps in order on the current page and return a screenshot. Each line below shows one available action.
		{}

		Target elements by ref from browser_observe(mode=elements) or by selector. Refresh refs after page changes.
		hold presses the left mouse button for one second, then releases it.
		drag moves the source element to a target specified by toRef or toSelector.
		press sends a key or shortcut to the focused or specified element. Use back, forward and reload for navigation.
		scroll moves one screen up or down, or brings a target into view.
		upload takes absolute paths and targets a file input or chooser button. Files may transfer immediately.
		An open dialog blocks other actions and screenshots. Answer with accept or dismiss. Only prompts take text.
	""".dedent().strip_edges(), STEP_EXAMPLES.strip_edges())
	pass

# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	return ToolParameters.Parameters.new().array_prop(ARG_STEPS, "object", "One or more steps, each with an action and its fields", true)


func async_execute(session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	# Tool arguments arrive untyped; this is the one place that narrows them before validation.
	var raw_steps: Variant = args.get(ARG_STEPS, [])
	if typeof(raw_steps) != TYPE_ARRAY:
		return AgentToolResult.error(StringUtils.format("error: {} must be an array of step objects", ARG_STEPS))
	var batch := BrowserStepHelper.normalize_steps(raw_steps)
	if not batch.is_valid():
		return AgentToolResult.error(batch.error)
	var response := await WebServer.async_browser_action(session.id, batch.steps, create_screenshot_path(), cancel_scope)
	return to_result(NAME, response, cancel_scope)
# AgentTool-Interface-Implement-End
