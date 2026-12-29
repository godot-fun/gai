class_name BrowserResult
extends RefCounted

## Response from POST /browser/execute.

var ok: bool
## Display only. The model already has the actions in its tool call.
var summary: String
var completedActions: int
var failedAction: int
var observation: String
var url: String
var title: String
var error: String
var snapshot: String
## Readable Markdown of the live page; only a markdown observation fills it.
var markdown: String
## The dialog the page is blocked on; null while the page takes input. Constructed so the JSON
## deserializer can fill it from a nested object, which it only does for a field that already
## holds an instance.
var dialog: BrowserDialog = BrowserDialog.new()
var screenshotPath: String
var screenshotError: String


## HTTP 400 carries a nested error and no page metadata.
static func request_error(response: HttpResponse) -> BrowserResult:
	var result := BrowserResult.new()
	var body: Variant = JSON.parse_string(response.get_body_string())
	if body is Dictionary and body.get("error") is Dictionary:
		result.error = str(body.error.get("message", ""))
	if result.error.is_empty():
		result.error = response.get_error_string()
	return result


## Keep failures and dialogs ahead of long page text. Local preview paths belong in UI details.
func describe() -> String:
	var sections := PackedStringArray()
	var unit := "action" if completedActions == 1 else "actions"
	if failedAction > 0:
		sections.append(StringUtils.format("Step {} ({} {} completed): {}", failedAction, completedActions, unit, error))
	elif StringUtils.is_not_blank(error):
		sections.append("error: " + error)
	elif completedActions > 0:
		sections.append(StringUtils.format("Completed {} {}", completedActions, unit))
	if not url.is_empty() or error.is_empty():
		sections.append(StringUtils.format("url: {}\ntitle: {}", url, title))
	if dialog != null and StringUtils.is_not_blank(dialog.type):
		sections.append(describe_dialog())
	if StringUtils.is_not_blank(screenshotError) and not error.contains(screenshotError):
		sections.append("screenshot failed: " + screenshotError)
	if StringUtils.is_not_blank(snapshot):
		sections.append(snapshot)
	if StringUtils.is_not_blank(markdown):
		sections.append("markdown:\n" + markdown)
	return StringUtils.truncate("\n\n".join(sections).strip_edges(), AgentTool.MAX_OUTPUT, AgentTool.TRUNCATED_SUFFIX)


## The dialog the page is blocked on: the answer is an action of its own, so the line says what it takes.
func describe_dialog() -> String:
	return StringUtils.format("dialog: {} \"{}\" is open; answer it with a dialog action (value accept or dismiss, prompt text in \"text\")", dialog.type, dialog.message)
