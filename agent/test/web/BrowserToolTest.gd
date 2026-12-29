## Offline browser tool and response tests.
func browser_schema_test() -> void:
	var definition: FunctionToolDef = BrowserTool.new().get_schema()
	var tool := definition.function
	var schema := tool.parameters
	assert(tool.name == "browser" and AgentToolRegistry.tools[tool.name] is BrowserTool)
	assert(schema.properties.keys() == ["actions"] and schema.required == ["actions"])
	for action: String in ["elements", "markdown", "screenshot", "open", "back", "forward", "reload", "click", "hover", "hold", "drag", "scroll", "type", "press", "select", "upload", "dialog"]:
		assert(tool.description.contains("\n" + action + "("))
		assert(tool.description.contains('"action": "' + action + '"'))
	assert(tool.description.contains("toRef") and tool.description.contains("toSelector"))
	pass


func browser_result_uses_tool_name_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "https://example.com/"
	var result := await BrowserTool.new().to_result(response, CancelScope.new())
	assert(result.details[ChatEntry.DETAIL_TITLE] == "browser")
	assert(not result.details.has(ChatEntry.DETAIL_IMAGE_PATHS))
	assert(result.content == response.describe() and result.deferred_messages.is_empty())
	pass


func browser_summary_is_ui_only_test() -> void:
	var response: BrowserResult = JsonUtils.json_to_object('{"ok":true,"summary":"click(Search)\\ntype(Search, Godot Engine)","completedActions":2}', BrowserResult)
	for success: bool in [true, false]:
		response.ok = success
		var result := await BrowserTool.new().to_result(response, CancelScope.new())
		assert(result.is_error != success)
		assert(result.details[ChatEntry.DETAIL_SUMMARY] == "click(Search)\ntype(Search, Godot Engine)")
		assert(not result.content.contains("Godot Engine"))
		assert(not result.details[ChatEntry.DETAIL_BODY].contains("Godot Engine"))
	pass


func browser_explicit_screenshot_test() -> void:
	var path := BrowserTool.create_screenshot_path()
	var image := Image.create(64, 32, false, Image.FORMAT_RGB8)
	image.fill(Color.CORNFLOWER_BLUE)
	assert(FileUtils.write_byte_array_to_file(path, image.save_webp_to_buffer()) == OK)
	var tool := BrowserTool.new()
	var response := BrowserResult.new()
	response.ok = true
	response.screenshotPath = path
	response.completedActions = 2
	for observation: String in ["", "elements", "markdown", "screenshot"]:
		response.observation = observation
		var result := await tool.to_result(response, CancelScope.new())
		assert(not result.is_error)
		assert(result.details[ChatEntry.DETAIL_IMAGE_PATHS] == path)
		assert(not result.content.contains(path))
		if observation == "screenshot":
			assert(result.deferred_messages.size() == 1)
			var message := result.deferred_messages[0] as UserChatMessage
			assert(message.first_image_data_url().begins_with("data:image/webp;base64,"))
		else:
			assert(result.deferred_messages.is_empty())
	response.ok = false
	assert((await tool.to_result(response, CancelScope.new())).deferred_messages.is_empty())
	DirAccess.remove_absolute(path)
	pass


func browser_cancelled_before_request_test() -> void:
	var scope := CancelScope.new()
	scope.cancel()
	var args: Dictionary[String, Variant] = {"actions": [{"action": "open", "url": "https://example.com/"}]}
	var result := await BrowserTool.new().async_execute(AgentSession.new(1), args, scope)
	assert(result.is_error and result.content.contains("cancelled") and result.deferred_messages.is_empty())
	pass


func browser_bad_request_test() -> void:
	var response := HttpResponse.new()
	response.code = HTTPClient.RESPONSE_BAD_REQUEST
	response.body = JSON.stringify({"error": {"code": "INVALID_REQUEST", "message": "Step 2 (press): needs a non-empty key"}}).to_utf8_buffer()
	var result := BrowserResult.request_error(response)
	assert(not result.ok)
	assert(result.describe() == "error: Step 2 (press): needs a non-empty key")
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


func describe_reports_screenshot_failure_once_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.screenshotError = "target closed"
	assert(response.describe().contains("screenshot failed: target closed"))
	response.ok = false
	response.error = "screenshot failed: target closed"
	assert(response.describe().count("target closed") == 1)
	pass


func long_page_keeps_progress_and_dialog_test() -> void:
	var response := BrowserResult.new()
	response.url = "https://example.com/docs"
	response.markdown = "x".repeat(AgentTool.MAX_OUTPUT)
	response.completedActions = 2
	response.dialog.type = "confirm"
	response.dialog.message = "Continue?"
	var text := response.describe()
	assert(text.begins_with("Completed 2 actions"))
	assert(text.contains("Continue?"))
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


## The wire contract with `POST /browser/execute`, checked without a running server.
func browser_wire_format_test() -> void:
	var body := "{\"ok\":false,\"completedActions\":1,\"failedAction\":2,\"observation\":\"\",\"url\":\"https://example.com/\",\"title\":\"Example\",\"error\":\"click failed: ref e9 is stale\",\"snapshot\":\"\",\"markdown\":\"\",\"screenshotPath\":\"C:/cache/action.webp\",\"screenshotError\":\"\"}"
	var response: BrowserResult = JsonUtils.json_to_object(body, BrowserResult)
	assert(response != null)
	assert(not response.ok and response.completedActions == 1 and response.failedAction == 2)
	assert(response.observation.is_empty() and response.describe().begins_with("Step 2 (1 action completed): click failed"))
	assert(response.url == "https://example.com/")
	assert(response.title == "Example")
	assert(response.error.contains("stale"))
	assert(StringUtils.is_blank(response.snapshot))
	assert(response.screenshotPath == "C:/cache/action.webp")
	pass


func observation_wire_format_test() -> void:
	var response: BrowserResult = JsonUtils.json_to_object('{"ok":true,"completedActions":2,"failedAction":0,"observation":"elements","dialog":null}', BrowserResult)
	assert(response.ok and response.observation == "elements" and response.dialog == null)
	assert(response.describe().begins_with("Completed 2 actions"))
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
	response.error = "a confirm dialog is open: answer it with a dialog action first"
	var dialog := BrowserDialog.new()
	dialog.type = "confirm"
	dialog.message = "Are you sure?"
	response.dialog = dialog
	var text := response.describe()
	assert(text.begins_with("error: a confirm dialog is open"))
	assert(text.contains("dialog: confirm \"Are you sure?\" is open; answer it with a dialog action (value accept or dismiss, prompt text in \"text\")"))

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
