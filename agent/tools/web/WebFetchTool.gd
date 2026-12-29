class_name WebFetchTool
extends AgentTool

## Fetch a URL through the local browser server, degrading to plain HTTP with a local text
## extraction (see [WebFallback]) when that server or its browser is unavailable.

const NAME := "web_fetch"
const ARG_URL := "url"
const ARG_MAX_CHARS := "max_chars"

const DEFAULT_MAX_CHARS := 80_000
const MAX_CHARS_CAP := 200_000


func _init() -> void:
	name = NAME
	description = "Fetch a web page by URL and return readable Markdown (for docs, API pages, or linked articles)."
	pass

# AgentTool-Interface-Implement-Start
func get_parameters() -> ToolParameters.Parameters:
	var params := ToolParameters.Parameters.new()
	params.string_prop(ARG_URL, "HTTP or HTTPS URL to fetch", true)
	params.integer_prop(ARG_MAX_CHARS, "Maximum characters to return (default 80000, max 200000)", false)
	return params


func async_execute(_session: AgentSession, args: Dictionary[String, Variant], cancel_scope: CancelScope) -> AgentToolResult:
	var url := str(args.get(ARG_URL, "")).strip_edges()
	if url.is_empty():
		return AgentToolResult.error("error: url is required")
	if not HttpUtils.is_valid_http_url(url):
		return AgentToolResult.error("error: url must be an absolute HTTP or HTTPS URL; local files are not supported")
	var max_chars := DEFAULT_MAX_CHARS
	if args.has(ARG_MAX_CHARS) and str(args.get(ARG_MAX_CHARS, "")).strip_edges().is_valid_int():
		max_chars = clampi(int(str(args.get(ARG_MAX_CHARS, "")).strip_edges()), 1_000, MAX_CHARS_CAP)
	var screenshot_path := FileUtils.globalize_writable_path(CacheManager.get_web_screenshot_cache_dir().path_join(StringUtils.format("fetch_{}.webp", IdUtils.uuid())))
	var response := await async_fetch(url, screenshot_path, cancel_scope)
	if response == null:
		if cancel_scope.cancelled:
			return AgentToolResult.error(StringUtils.format("error: fetch cancelled: {}", url))
		return AgentToolResult.error(StringUtils.format("error: fetch failed: {}", url))
	if StringUtils.is_blank(response.content):
		return AgentToolResult.error(StringUtils.format("error: empty response from {}", url))
	var text := StringUtils.truncate(response.content.strip_edges(), max_chars, FileUtils.NEWLINE_LF + TRUNCATED_SUFFIX)
	return AgentToolResult.ok(text, AgentToolResult.ui_image_details(NAME, text, response.screenshotPath))
# AgentTool-Interface-Implement-End


## Browser first; plain HTTP when the browser server is unavailable, so a dead browser still fetches.
## Returns null when both paths failed, or when the caller cancelled the run (no fallback request
## should start after a cancel).
static func async_fetch(url: String, screenshot_path: String, cancel_scope: CancelScope) -> WebServer.FetchResponse:
	var response := await WebServer.async_fetch(url, screenshot_path, cancel_scope)
	if response != null:
		if StringUtils.is_not_blank(response.screenshotError):
			Log.error("web fetch screenshot failed error:[{}]", response.screenshotError)
		return response
	if cancel_scope.cancelled:
		return null
	Log.info("web fetch degraded to HTTP fallback url:[{}]", url)
	var article := await WebFallback.async_fetch(url, cancel_scope)
	if article == null:
		Log.error("web fetch fallback failed url:[{}]", url)
		return null
	var fallback := WebServer.FetchResponse.new()
	fallback.url = url
	fallback.finalUrl = url
	fallback.title = article.title
	fallback.description = article.description
	fallback.content = article.content
	fallback.contentType = WebFallback.CONTENT_TYPE_TEXT
	fallback.wordCount = article.wordCount
	return fallback
