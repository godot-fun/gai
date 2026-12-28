extends RefCounted

## Only retain the parts of a tool call that belong on the overlay. It is
## shared across chats, so never copy the arguments, query or response body.
const PREFIX := ToolVisualDisplay.TOOL_PREFIX

## Match only known presentation messages. Unknown errors keep the generic
## failure state and never expose a tool's diagnostic or the user's input.
const FILE_ERRORS := {
	"file not found": "missing", "directory not found": "missing", "image not found": "missing",
	"path outside workspace": "outside", "file path outside workspace": "outside",
	"path is required": "path_required", "unsupported image format": "image_format",
	"old string not found": "no_match", "old_string is not unique": "multiple",
}

var action_key := ""
var action := ""
var subject := ""
var subject_key := ""
var quantity := 0
var problem_key := ""
var added := ""
var removed := ""
var file_tool := false
var heading := Line.new()
var detail := Line.new()


## Cache both fits across animation frames. In the second row a suffix
## such as ".gdshader" distinguishes files with the same long stem.
class Line extends RefCounted:
	var source := ""
	var display := ""
	var width := -1
	var size := 0
	var font: Font
	var tail := false
	var extension := 0

	func fit(text: String, face: Font, px: int, limit: int, keep_tail: bool = false) -> String:
		if width == limit and size == px and source == text and font == face and tail == keep_tail:
			return display
		width = limit
		size = px
		source = text
		font = face
		tail = keep_tail
		extension = mini(12, text.length() - text.rfind(".")) if tail and text.rfind(".") > 0 else 0
		display = text
		if measure(text) <= limit:
			return display
		display = ""
		if measure("…") > limit:
			return display
		var lo := 0
		var hi := text.length() - 1
		while lo < hi:
			var mid := (lo + hi + 1) / 2
			if measure(shorten(mid)) <= limit:
				lo = mid
			else:
				hi = mid - 1
		display = shorten(lo)
		return display

	func measure(value: String) -> float:
		return font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

	func shorten(length: int) -> String:
		var suffix := 0
		if tail:
			# Keep at least two leading characters and favor the entire
			# extension, even when CJK glyphs take two columns.
			var preserve := mini(extension, maxi(0, length - 2))
			suffix = maxi(preserve, mini(10, roundi(length * 0.40)))
		return source.left(length - suffix).strip_edges() + "…" + (source.right(suffix) if suffix > 0 else "")


func _init(name: String, args: Dictionary[String, Variant]) -> void:
	action_key = PREFIX + name
	match name:
		ReadTool.NAME, ReadImageTool.NAME, EditTool.NAME, WriteTool.NAME, DeleteTool.NAME, ListDirTool.NAME:
			file_tool = true
			subject = leaf(argument(args, ReadTool.ARG_PATH))
			if name == ListDirTool.NAME and subject.is_empty():
				subject_key = PREFIX + "workspace"
		GrepTool.NAME, GlobTool.NAME:
			var filter := GrepTool.ARG_GLOB if name == GrepTool.NAME else GlobTool.ARG_PATTERN
			subject = leaf(argument(args, filter))
			if subject.is_empty():
				subject = leaf(argument(args, GrepTool.ARG_PATH))
			if subject.is_empty():
				subject_key = PREFIX + "workspace"
		BashTool.NAME:
			subject = program(argument(args, BashTool.ARG_COMMAND))
		BashProcessTool.NAME:
			var op := argument(args, BashProcessTool.ARG_ACTION)
			if op in [BashProcessTool.ACTION_KILL, BashProcessTool.ACTION_POLL]:
				subject_key = PREFIX + op
		WebSearchTool.NAME:
			var count := NumberUtils.parse_int(args.get(WebSearchTool.ARG_MAX_RESULTS), WebSearchTool.DEFAULT_MAX_RESULTS)
			quantity = clampi(count, 1, WebSearchTool.MAX_RESULTS_CAP)
			subject_key = PREFIX + "limit"
		WebFetchTool.NAME, BrowserOpenTool.NAME:
			subject = hostname(argument(args, WebFetchTool.ARG_URL))
		BrowserObserveTool.NAME:
			var mode := BrowserObserveTool.normalize_mode(argument(args, BrowserObserveTool.ARG_MODE))
			if mode == BrowserObserveTool.MODE_MARKDOWN:
				subject = "Markdown"
			elif not mode.is_empty():
				subject_key = PREFIX + mode
		BrowserActTool.NAME, ComputerTool.NAME:
			var steps: Variant = args.get(ComputerTool.ARG_ACTIONS if ToolHelper.is_computer_tool(name) else BrowserActTool.ARG_STEPS)
			if steps is Array and not steps.is_empty():
				quantity = steps.size()
				subject_key = PREFIX + "steps"
		_:
			action_key = ""
			var parts := single_line(name).split("__", false, 2)
			if name.begins_with("mcp__") and parts.size() == 3:
				action = ToolVisualDisplay.fallback_title(parts[2])
				subject = "MCP  /  " + parts[1]
	pass


func accept_result(result: AgentToolResult) -> void:
	if not file_tool:
		return
	var path := leaf(result.details.get(ChatEntry.DETAIL_FILE_PATH, ""))
	if subject.is_empty() and subject_key.is_empty() and not path.is_empty():
		subject = path
	if result.is_error:
		var message: String = result.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "")
		if FILE_ERRORS.has(message):
			problem_key = PREFIX + FILE_ERRORS[message]
	else:
		added = line_count(result.details.get(ChatEntry.DETAIL_FILE_LINES_ADDED, ""), "+")
		removed = line_count(result.details.get(ChatEntry.DETAIL_FILE_LINES_REMOVED, ""), "−")
	pass


func label(fallback: String) -> String:
	if action_key.is_empty():
		return action if not action.is_empty() else fallback
	var value := I18n.t(action_key)
	return fallback if value == action_key else value


func context() -> String:
	if subject_key.is_empty():
		return subject
	var value := I18n.t(subject_key)
	if value == subject_key:
		return ""
	return StringUtils.format(value, quantity) if quantity > 0 else value


static func line_count(value: String, sign_text: String) -> String:
	var n := NumberUtils.parse_int(value, 0)
	return sign_text + str(n) if n > 0 else ""


static func argument(args: Dictionary[String, Variant], key: String) -> String:
	var value: Variant = args.get(key)
	return value.strip_edges() if value is String else ""


## Ignore control characters and directional overrides in untrusted names.
## Bound the shaping work even if a provider hands us a very long label.
static func single_line(value: String) -> String:
	if value.length() > 512:
		value = value.left(256) + "…" + value.right(255)
	for i in value.length():
		var c := value.unicode_at(i)
		if c < 32 or (c >= 127 and c <= 159) or (c >= 0x2028 and c <= 0x202e) or (c >= 0x2066 and c <= 0x2069):
			return ""
	return value.strip_edges()


static func leaf(path: String) -> String:
	if path.contains("://") and not (path.begins_with("res://") or path.begins_with("user://")):
		return ""
	var value := single_line(path.replace("\\", "/").rstrip("/").get_file())
	return "" if value in [".", ".."] or value.ends_with(":") else value


## A simple first token is enough. Do not try to resolve shell expressions,
## quoted paths, assignments or compound commands into displayable text.
static func program(command: String) -> String:
	var first := command.get_slice(" ", 0).replace("\\", "/")
	if first.length() > 512 or first.contains("//"):
		return ""
	if first.length() > 2 and first.substr(1, 2) == ":/":
		first = first.substr(2)
	for ch: String in first:
		if not "abcdefghijklmnopqrstuvwxyz0123456789._+-/".contains(ch.to_lower()):
			return ""
	var name := leaf(first)
	return "" if name.length() > 64 or name.begins_with("-") else name


static func hostname(url: String) -> String:
	if not HttpUtils.is_valid_http_url(url):
		return ""
	var authority := url.split("://", true, 1)[1].get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	if authority.contains("\\"):
		return ""
	var host := authority.substr(authority.rfind("@") + 1)
	if host.begins_with("[") and host.contains("]"):
		var ip := host.get_slice("]", 0).substr(1)
		return "[" + ip + "]" if ip.is_valid_ip_address() else ""
	host = host.get_slice(":", 0).trim_suffix(".").to_lower()
	if host.is_empty() or host.length() > 253:
		return ""
	for part in host.split("."):
		if part.is_empty() or not ("h" + part.replace("-", "_")).is_valid_unicode_identifier():
			return ""
	return host
