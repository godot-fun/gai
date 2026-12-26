## Offline tests for [BrowserStepHelper]: step validation, JSON coercion, and reply rendering.
## No browser and no server needed.

## Load FunctionToolDef before BrowserStepHelper pulls in the tool registries.
func browser_act_describes_drag_test() -> void:
	var schema: FunctionToolDef = BrowserActTool.new().get_schema()
	assert(schema.function.description.contains("\"action\":\"drag\""))
	assert(schema.function.description.contains("toRef") and schema.function.description.contains("toSelector"))
	pass


func normalize_steps_accepts_a_batch_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([
		{"action": "click", "ref": "e3"},
		{"action": "type", "ref": "e4", "text": "hello", "unexpected": "dropped"},
	])
	assert(batch.is_valid())
	assert(batch.steps.size() == 2)
	assert(batch.steps[0].action == BrowserStep.ACTION_CLICK)
	assert(batch.steps[0].ref == "e3")
	assert(batch.steps[1].text == "hello")
	assert(StringUtils.is_blank(batch.steps[1].selector))
	pass


func normalize_steps_accepts_a_selector_instead_of_a_ref_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([{"action": "click", "selector": "#submit"}])
	assert(batch.is_valid())
	assert(batch.steps[0].selector == "#submit")
	assert(StringUtils.is_blank(batch.steps[0].ref))
	pass


func hold_step_test() -> void:
	var steps := [{"action": "hold", "ref": "e3"}, {"action": "hold", "selector": "#button"}]
	var batch := BrowserStepHelper.normalize_steps(steps)
	assert(batch.is_valid())
	assert(JSON.parse_string(JsonUtils.object_to_json(batch.steps)) == steps)
	assert(not BrowserStepHelper.normalize_steps([{"action": "hold"}]).is_valid())
	pass


func drag_step_test() -> void:
	var steps := [
		{"action": "drag", "ref": "e3", "toRef": "e4"},
		{"action": "drag", "selector": "#card", "toSelector": "#bin"},
	]
	var batch := BrowserStepHelper.normalize_steps(steps)
	assert(batch.is_valid())
	assert(JSON.parse_string(JsonUtils.object_to_json(batch.steps)) == steps)
	assert(BrowserStepHelper.normalize_steps([{"action": "drag", "toRef": "e4"}]).error.contains("ref"))
	assert(BrowserStepHelper.normalize_steps([{"action": "drag", "ref": "e3", "toSelector": " "}]).error.contains("toRef"))
	pass


## `scroll` always moves one viewport, so only the direction survives: an unknown field and a
## stray distance from an older caller are dropped instead of being forwarded.
func normalize_steps_coerces_direction_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([
		{"action": "scroll", "direction": "UP"},
		{"action": "scroll", "amount": "-400"},
	])
	assert(batch.is_valid())
	assert(batch.steps[0].direction == BrowserStep.DIRECTION_UP)
	assert(StringUtils.is_blank(batch.steps[1].direction))
	assert(not batch.steps[1].to_dict().has("amount"))
	pass


func normalize_steps_rejects_a_malformed_batch_test() -> void:
	# A non-array is rejected by BrowserActTool before it reaches here, which is untyped tool args.
	assert(StringUtils.is_not_blank(BrowserStepHelper.normalize_steps([]).error))
	assert(StringUtils.is_not_blank(BrowserStepHelper.normalize_steps(["click"]).error))
	pass


func normalize_steps_accepts_all_examples_in_one_batch_test() -> void:
	var examples: Array = JSON.parse_string(BrowserActTool.STEP_EXAMPLES)
	var batch := BrowserStepHelper.normalize_steps(examples)
	assert(batch.is_valid())
	assert(batch.steps.size() == examples.size())
	for action in BrowserStep.ACTIONS:
		assert(batch.steps.any(func(step: BrowserStep) -> bool: return step.action == action))
	pass


func optional_targets_test() -> void:
	assert(BrowserStepHelper.read_step({"action": "press", "ref": "e3"}).ref == "e3")
	assert(BrowserStepHelper.read_step({"action": "scroll", "selector": "#list"}).selector == "#list")
	assert(BrowserStepHelper.read_step({"action": "reload", "ref": "e3"}).ref.is_empty())
	pass


func normalize_steps_rejects_an_unknown_action_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([{"action": "evaluate", "text": "alert(1)"}])
	assert(not batch.is_valid())
	assert(batch.error.contains("evaluate"))
	assert(batch.steps.is_empty())
	pass


func normalize_steps_reports_the_missing_field_test() -> void:
	assert(BrowserStepHelper.normalize_steps([{"action": "type", "ref": "e1"}]).error.contains("text"))
	assert(BrowserStepHelper.normalize_steps([{"action": "press"}]).error.contains("key"))
	assert(BrowserStepHelper.normalize_steps([{"action": "select", "ref": "e1"}]).error.contains("value"))
	assert(BrowserStepHelper.normalize_steps([{"action": "click"}]).error.contains("ref"))
	assert(BrowserStepHelper.normalize_steps([{"action": "scroll", "direction": "left"}]).error.contains("direction"))
	assert(BrowserStepHelper.normalize_steps([{"action": "scroll"}]).is_valid())
	pass


func step_payload_only_carries_the_fields_that_are_set_test() -> void:
	var click := BrowserStep.create(BrowserStep.ACTION_CLICK)
	click.ref = "e3"
	var data := click.to_dict()
	assert(data.size() == 2)
	assert(data["action"] == BrowserStep.ACTION_CLICK)
	assert(data["ref"] == "e3")
	assert(not data.has("text"))

	var scroll := BrowserStep.create(BrowserStep.ACTION_SCROLL)
	scroll.direction = BrowserStep.DIRECTION_UP
	assert(scroll.to_dict().size() == 2)
	assert(scroll.to_dict()["direction"] == BrowserStep.DIRECTION_UP)
	assert(StringUtils.is_blank(BrowserStep.create(BrowserStep.ACTION_RELOAD).to_dict().get("ref", "")))
	pass


func describe_puts_the_failure_first_test() -> void:
	var response := BrowserResult.new()
	response.ok = false
	response.url = "https://example.com/"
	response.title = "Example"
	response.error = "click failed: ref e9 is stale"
	response.snapshot = "- link \"Learn more\" [e0]"
	var text := BrowserStepHelper.describe(response)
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
	assert(BrowserStepHelper.describe(response).contains("screenshot: C:/cache/browser_1.webp"))
	response.screenshotPath = StringUtils.EMPTY
	response.screenshotError = "target closed"
	assert(BrowserStepHelper.describe(response).contains("screenshot failed: target closed"))
	pass


func describe_without_a_snapshot_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "about:blank"
	response.title = StringUtils.EMPTY
	assert(BrowserStepHelper.describe(response) == "url: about:blank\ntitle:")
	pass


## The wire contract with `POST /browser/action`, checked without a running server.
func browser_wire_format_test() -> void:
	var click := BrowserStep.create(BrowserStep.ACTION_CLICK)
	click.ref = "e3"
	var steps: Array[BrowserStep] = [click]
	var payload: Dictionary = JSON.parse_string(JsonUtils.object_to_json({"steps": steps, "screenshotPath": "C:/cache/action.webp"}))
	assert(payload.screenshotPath == "C:/cache/action.webp")
	assert(payload.steps.size() == 1)
	assert(payload.steps[0].action == "click")
	assert(payload.steps[0].ref == "e3")
	assert(not payload.steps[0].has("text"))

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


## `wait` is gone: the server settles the document, so a blind sleep only wastes wall-clock time.
## `back`, `forward`, and `reload` stay because synthetic keys never reach the browser chrome.
func wait_step_is_rejected_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([{"action": "wait", "milliseconds": 500}])
	assert(not batch.is_valid())
	assert(batch.error.contains("wait"))
	assert(BrowserStepHelper.normalize_steps([{"action": "back"}]).is_valid())
	assert(BrowserStepHelper.normalize_steps([{"action": "forward"}]).is_valid())
	assert(BrowserStepHelper.normalize_steps([{"action": "reload"}]).is_valid())
	pass


## `browser_observe` asks for one view at a time; the element tree is the default.
func observe_mode_selects_one_view_test() -> void:
	assert(BrowserStepHelper.normalize_mode(StringUtils.EMPTY) == BrowserStepHelper.MODE_ELEMENTS)
	assert(BrowserStepHelper.normalize_mode("MARKDOWN") == BrowserStepHelper.MODE_MARKDOWN)
	assert(BrowserStepHelper.normalize_mode(" screenshot ") == BrowserStepHelper.MODE_SCREENSHOT)
	assert(StringUtils.is_blank(BrowserStepHelper.normalize_mode("dom")))
	pass


func describe_labels_the_markdown_test() -> void:
	var response := BrowserResult.new()
	response.ok = true
	response.url = "https://example.com/docs"
	response.title = "Docs"
	response.markdown = "# Title\n\nbody text"
	var text := BrowserStepHelper.describe(response)
	assert(text.contains("url: https://example.com/docs"))
	assert(text.contains("markdown:\n# Title"))
	assert(not text.contains("(page has no readable"))
	pass


## A model can send `null` or a number for an optional field; both must read as "not set" rather
## than as the literal text "<null>", which used to pass validation and fail at the server.
func normalize_steps_treats_null_as_absent_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([{"action": "click", "ref": null, "text": null}])
	assert(not batch.is_valid())
	assert(batch.error.contains("ref"))
	assert(not batch.error.contains("<null>"))
	var number_batch := BrowserStepHelper.normalize_steps([{"action": "type", "ref": "e1", "text": 42}])
	assert(number_batch.is_valid())
	assert(number_batch.steps[0].text == "42")
	pass


## The action decides which fields exist: applying a field to a step that has no use for it must not
## forward it to the server.
func read_step_keeps_only_the_fields_of_its_action_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([
		{"action": "click", "ref": "e3", "text": "not used by click", "value": "nor this"},
		{"action": "type", "ref": "e4", "text": "hello"},
	])
	assert(batch.is_valid())
	assert(batch.steps[0].to_dict().size() == 2)
	assert(not batch.steps[0].to_dict().has("text"))
	assert(not batch.steps[0].to_dict().has("value"))
	assert(batch.steps[1].text == "hello")
	pass

## One `dialog` step answers the dialog with its `value`: accept or dismiss, plus the prompt text.
## It needs no target, because the page opens the dialog, not an element.
func dialog_step_answers_with_its_value_test() -> void:
	var batch := BrowserStepHelper.normalize_steps([{"action": "dialog", "value": "ACCEPT", "text": "GAI42"}])
	assert(batch.is_valid())
	assert(batch.steps[0].action == BrowserStep.ACTION_DIALOG)
	assert(batch.steps[0].value == BrowserStep.ANSWER_ACCEPT)
	assert(batch.steps[0].text == "GAI42")
	assert(batch.steps[0].to_dict() == {"action": "dialog", "value": "accept", "text": "GAI42"})

	var dismissed := BrowserStepHelper.normalize_steps([{"action": "dialog", "value": "dismiss"}])
	assert(dismissed.is_valid())
	assert(dismissed.steps[0].to_dict() == {"action": "dialog", "value": "dismiss"})

	# The answer is the one thing a dialog step cannot leave out.
	for raw: Dictionary in [{"action": "dialog"}, {"action": "dialog", "value": "ok"}]:
		var invalid := BrowserStepHelper.normalize_steps([raw])
		assert(not invalid.is_valid())
		assert(invalid.error.contains("value"))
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
	var text := BrowserStepHelper.describe(response)
	assert(text.begins_with("error: a confirm dialog is open"))
	assert(text.contains("dialog: confirm \"Are you sure?\" is open; answer it with a dialog step (value accept or dismiss, prompt text in \"text\")"))

	# A page that takes input carries no dialog line at all.
	response.error = StringUtils.EMPTY
	response.dialog = null
	assert(not BrowserStepHelper.describe(response).contains("dialog:"))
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


func upload_step_test() -> void:
	var files := ["C:/media/视频.mp4", "C:/media/cover image.png"]
	var step := {"action": "upload", "ref": "e5", "files": files}
	var batch := BrowserStepHelper.normalize_steps([step])
	assert(batch.is_valid())
	assert(batch.steps[0].to_dict() == step)
	assert(JSON.parse_string(batch.steps[0].serialize()) == step)
	assert(not BrowserStepHelper.normalize_steps([{"action": "upload", "files": files}]).is_valid())
	for invalid: Variant in [null, [], "file", ["relative.mp4"], ["res://video.mp4"], [files[0], 1]]:
		step.files = invalid
		assert(not BrowserStepHelper.normalize_steps([step]).is_valid())
	pass
