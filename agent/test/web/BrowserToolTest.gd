## Offline browser tool and response tests.
func browser_act_describes_drag_test() -> void:
	var schema: FunctionToolDef = BrowserActTool.new().get_schema()
	assert(schema.function.description.contains("\"action\":\"drag\""))
	assert(schema.function.description.contains("toRef") and schema.function.description.contains("toSelector"))
	pass


func browser_action_examples_test() -> void:
	var steps: Array = JSON.parse_string(BrowserActTool.STEP_EXAMPLES)
	assert(not steps.is_empty())
	var payload: Dictionary = JSON.parse_string(JsonUtils.object_to_json({"steps": steps}))
	assert(payload.steps == steps)
	pass


func browser_result_uses_tool_name_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "https://example.com/"
	for tool: BrowserTool in [BrowserOpenTool.new(), BrowserObserveTool.new(), BrowserActTool.new()]:
		var result := tool.to_result(response, CancelScope.new())
		assert(result.details[ChatEntry.DETAIL_TITLE] == tool.name)
		assert(result.content == response.describe())
	pass


func browser_bad_request_test() -> void:
	var response := HttpResponse.new()
	response.code = HTTPClient.RESPONSE_BAD_REQUEST
	response.body = JSON.stringify({"error": {"code": "INVALID_REQUEST", "message": "steps[1] press needs a non-empty key"}}).to_utf8_buffer()
	var result := BrowserResult.request_error(response)
	assert(not result.ok)
	assert(result.describe() == "error: steps[1] press needs a non-empty key")
	pass


func describe_puts_the_failure_first_test() -> void:
	var response := BrowserResult.new()
	response.ok = false
	response.url = "https://example.com/"
	response.title = "Example"
	response.error = "click failed: ref e9 is stale"
	response.snapshot = "- link \"Learn more\" [e0]"
	var text := response.describe()
	assert(text.begins_with("error: click failed: ref e9 is stale"))
	assert(text.contains("url: https://example.com/"))
	assert(text.contains("title: Example"))
	assert(text.contains("[e0]"))
	assert(not text.contains("screenshot"))
	pass


func describe_reports_the_screenshot_path_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "https://example.com/"
	response.title = "Example"
	response.snapshot = "- link \"Learn more\" [e0]"
	response.screenshotPath = "C:/cache/browser_1.webp"
	assert(response.describe().contains("screenshot: C:/cache/browser_1.webp"))
	response.screenshotPath = StringUtils.EMPTY
	response.screenshotError = "target closed"
	assert(response.describe().contains("screenshot failed: target closed"))
	pass


func long_page_keeps_screenshot_path_test() -> void:
	var response := BrowserResult.new()
	response.url = "https://example.com/docs"
	response.markdown = "x".repeat(AgentTool.MAX_OUTPUT)
	response.screenshotPath = "C:/cache/docs.webp"
	var text := response.describe()
	assert(text.contains("screenshot: C:/cache/docs.webp"))
	assert(text.contains("markdown:"))
	assert(text.length() <= AgentTool.MAX_OUTPUT)
	assert(text.ends_with(AgentTool.TRUNCATED_SUFFIX))
	pass


func describe_without_a_snapshot_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "about:blank"
	response.title = StringUtils.EMPTY
	assert(response.describe() == "url: about:blank\ntitle:")
	pass


## The wire contract with `POST /browser/action`, checked without a running server.
func browser_wire_format_test() -> void:
	var body := "{\"ok\":false,\"url\":\"https://example.com/\",\"title\":\"Example\",\"error\":\"click failed: ref e9 is stale\",\"snapshot\":\"\",\"markdown\":\"\",\"screenshotPath\":\"C:/cache/action.webp\",\"screenshotError\":\"\"}"
	var response: BrowserResult = JsonUtils.json_to_object(body, BrowserResult)
	assert(response != null)
	assert(not response.ok)
	assert(response.url == "https://example.com/")
	assert(response.title == "Example")
	assert(response.error.contains("stale"))
	assert(StringUtils.is_blank(response.snapshot))
	assert(response.screenshotPath == "C:/cache/action.webp")
	pass


## `browser_observe` asks for one view at a time; the element tree is the default.
func observe_mode_selects_one_view_test() -> void:
	assert(BrowserObserveTool.normalize_mode(StringUtils.EMPTY) == BrowserObserveTool.MODE_ELEMENTS)
	assert(BrowserObserveTool.normalize_mode("MARKDOWN") == BrowserObserveTool.MODE_MARKDOWN)
	assert(BrowserObserveTool.normalize_mode(" screenshot ") == BrowserObserveTool.MODE_SCREENSHOT)
	assert(StringUtils.is_blank(BrowserObserveTool.normalize_mode("dom")))
	pass


func describe_labels_the_markdown_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "https://example.com/docs"
	response.title = "Docs"
	response.markdown = "# Title\n\nbody text"
	var text := response.describe()
	assert(text.contains("url: https://example.com/docs"))
	assert(text.contains("markdown:\n# Title"))
	assert(not text.contains("(page has no readable"))
	pass


func describe_reports_the_open_dialog_test() -> void:
	var response := BrowserResult.new()
	response.ok = false
	response.url = "https://example.com/"
	response.title = StringUtils.EMPTY
	response.error = "a confirm dialog is open: answer it with a dialog step first"
	var dialog := BrowserDialog.new()
	dialog.type = "confirm"
	dialog.message = "Are you sure?"
	response.dialog = dialog
	var text := response.describe()
	assert(text.begins_with("error: a confirm dialog is open"))
	assert(text.contains("dialog: confirm \"Are you sure?\" is open; answer it with a dialog step (value accept or dismiss, prompt text in \"text\")"))

	# A page that takes input carries no dialog line at all.
	response.error = StringUtils.EMPTY
	response.dialog = null
	assert(not response.describe().contains("dialog:"))
	pass


## The wire contract for the dialog fields, checked without a running server.
func dialog_wire_format_test() -> void:
	var body := "{\"ok\":true,\"url\":\"https://example.com/\",\"title\":\"\",\"error\":\"\",\"snapshot\":\"\",\"markdown\":\"\",\"dialog\":{\"type\":\"prompt\",\"message\":\"Your name?\"},\"screenshotPath\":\"\",\"screenshotError\":\"\"}"
	var response: BrowserResult = JsonUtils.json_to_object(body, BrowserResult)
	assert(response != null)
	assert(response.dialog != null)
	assert(response.dialog.type == "prompt")
	assert(response.dialog.message == "Your name?")

	# A page without a dialog reports null, not a missing field.
	var plain := "{\"ok\":true,\"url\":\"about:blank\",\"title\":\"\",\"error\":\"\",\"snapshot\":\"\",\"markdown\":\"\",\"dialog\":null,\"screenshotPath\":\"\",\"screenshotError\":\"\"}"
	assert((JsonUtils.json_to_object(plain, BrowserResult) as BrowserResult).dialog == null)
	pass
