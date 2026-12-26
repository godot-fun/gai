class_name BrowserResult
extends RefCounted

## Shared response from the browser endpoints.

var ok: bool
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


## Keep the error, dialog and screenshot path visible when a long page is truncated.
func describe() -> String:
	var sections := PackedStringArray()
	if StringUtils.is_not_blank(error):
		sections.append("error: " + error)
	if not url.is_empty() or error.is_empty():
		sections.append(StringUtils.format("url: {}\ntitle: {}", url, title))
	if dialog != null and StringUtils.is_not_blank(dialog.type):
		sections.append(describe_dialog())
	if StringUtils.is_not_blank(screenshotPath):
		sections.append(StringUtils.format("screenshot: {} (use read_image to view it)", screenshotPath))
	elif StringUtils.is_not_blank(screenshotError):
		sections.append("screenshot failed: " + screenshotError)
	if StringUtils.is_not_blank(snapshot):
		sections.append(snapshot)
	if StringUtils.is_not_blank(markdown):
		sections.append("markdown:\n" + markdown)
	return StringUtils.truncate("\n\n".join(sections).strip_edges(), AgentTool.MAX_OUTPUT, AgentTool.TRUNCATED_SUFFIX)


## The dialog the page is blocked on: the answer is a step of its own, so the line says what it takes.
func describe_dialog() -> String:
	return StringUtils.format("dialog: {} \"{}\" is open; answer it with a dialog step (value accept or dismiss, prompt text in \"text\")", dialog.type, dialog.message)
