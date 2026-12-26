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


## Model-facing text: the failure first, then page metadata and whichever observation was requested.
func describe() -> String:
	if not error.is_empty() and url.is_empty():
		return "error: " + error
	var build := StringBuilder.new()
	if StringUtils.is_not_blank(error):
		build.append_line("error: " + error)
		build.append_line()
	build.append_line(StringUtils.format("url: {}", url))
	build.append_line(StringUtils.format("title: {}", title))
	# A missing dialog field leaves the blank instance behind, which is not a dialog.
	if dialog != null and StringUtils.is_not_blank(dialog.type):
		build.append_line()
		build.append_line(describe_dialog())
	if StringUtils.is_not_blank(snapshot):
		build.append_line()
		build.append(snapshot)
	if StringUtils.is_not_blank(markdown):
		build.append_line()
		build.append_line("markdown:")
		build.append(markdown)
	if StringUtils.is_not_blank(screenshotPath):
		build.append_line(FileUtils.NEWLINE_LF + StringUtils.format("screenshot: {} (use read_image to view it)", screenshotPath))
	elif StringUtils.is_not_blank(screenshotError):
		build.append_line(FileUtils.NEWLINE_LF + "screenshot failed: " + screenshotError)
	return StringUtils.truncate(build.build_string().strip_edges(), AgentTool.MAX_OUTPUT, AgentTool.TRUNCATED_SUFFIX)


## The dialog the page is blocked on: the answer is a step of its own, so the line says what it takes.
func describe_dialog() -> String:
	return StringUtils.format("dialog: {} \"{}\" is open; answer it with a dialog step (value accept or dismiss, prompt text in \"text\")", dialog.type, dialog.message)
