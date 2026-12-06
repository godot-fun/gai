class_name ChatInputFileCompletion
extends ChatInputCompletionProvider

## `@path` file references for the composer list.
##
## An `@` that opens a word starts a mention (`@agent/views`, `@SKILL.md`) and the rows come from the
## workspace index ([method async_refresh_index] walks it on a worker), minus the folders
## [member GitIgnore.ignore_rules] hides. A folder row ends in `/` and drills into the next level, while
## the row of the folder the token already names and every file row close the mention with a Markdown link
## ([method MarkdownHelper.format_path_as_markdown]) — the shape drops and clipboard paths produce too, so
## bubbles and the agent see one shape no matter how the path got in.

const MENTION := "@"
const DIRECTORY_SUFFIX := "/"
const DISPLAY_SEPARATOR := "  ·  "
## Rows handed to one list; the popup scrolls through [constant ChatInputCompletion.POPUP_ROWS] at a time.
const MAX_OPTIONS: int = 200
## Scan cap, so a stray huge folder costs one bounded walk on the first `@` instead of a freeze.
const MAX_ENTRIES: int = 20000
## Characters that end a mention. ASCII `:` stays out so a `@C:/...` drive letter survives; whitespace
## is handled by code point and every bracket, quote and CJK punctuation closes the token.
const TOKEN_BREAKS := ",;!?()[]{}<>\"'，。；：！？、（）【】「」《》“”‘’"

## One path a mention can name: a folder ([member path] keeps its trailing `/`) or a file, both
## relative to the indexed root. [member name] is the last path segment, so the row text can start with
## it and the popup's end ellipsis never eats the part that tells two same-named files apart.
class MentionPath extends RefCounted:
	var path: String = ""
	var name: String = ""
	var dir: bool = false

	func _init(entry_path: String = "", entry_dir: bool = false) -> void:
		path = entry_path
		dir = entry_dir
		name = entry_path.trim_suffix(ChatInputFileCompletion.DIRECTORY_SUFFIX).get_file()
		pass

	## Folders keep the trailing `/`, which is what makes an accepted row drill into them rather than
	## close the mention with a link.
	static func folder(entry_path: String) -> MentionPath:
		return MentionPath.new(entry_path, true)

	static func file(entry_path: String) -> MentionPath:
		return MentionPath.new(entry_path, false)


var entries: Array[MentionPath] = []
## Workspace [member entries] were built for, and what tells [method async_refresh_index] the index is
## current: a different [method Workspace.get_workspace_dir] means the rows are stale, and the same one re-walks
## only when [method RateLimitUtils.limit_second_30] lets it. Set together with [member entries], so the
## pair never mixes two workspaces.
var indexed_workspace: String = ""


func is_active() -> bool:
	var line: String = input_field.get_line(input_field.get_caret_line())
	return mention_start(line.substr(0, input_field.get_caret_column())) >= 0


func build_options() -> Array[ChatInputCompletionProvider.CompletionRow]:
	var options: Array[ChatInputCompletionProvider.CompletionRow] = []
	var prefix: String = input_field.get_line(input_field.get_caret_line()).substr(0, input_field.get_caret_column())
	var mention_at: int = mention_start(prefix)
	var query_text: String = prefix.substr(mention_at + MENTION.length()) if mention_at >= 0 else StringUtils.EMPTY
	var matches: Array[MentionPath] = matching_entries(entries, query_text, MAX_OPTIONS)
	for entry: MentionPath in matches:
		options.append(ChatInputCompletionProvider.CompletionRow.new(
			build_display_text(entry), build_insert_text(entry, query_text)))
	return options


## The whole `@token` is replaced. Child folders keep the mention open (`@agent/` drills into the next
## level), while an accepted folder or file row closes it: both leave a Markdown link plus a blank.
func token_span() -> Vector2i:
	var line: String = input_field.get_line(input_field.get_caret_line())
	var caret_column: int = input_field.get_caret_column()
	var start: int = mention_start(line.substr(0, caret_column))
	if start < 0:
		return Vector2i(-1, -1)
	return Vector2i(start, token_end(line, caret_column))


## Column where the `@` of the mention under the caret sits, or -1 when the caret is not in one.
## The token must be one unbroken run for the caret (`@agent/views`), and its `@` either opens that run or
## follows a CJK character — Chinese is typed without a blank before a reference. An ASCII word keeps
## its `@` for itself, so `mail@example.com` stays text, while `请看@agent/` still opens the list.
static func mention_start(prefix: String) -> int:
	var start: int = prefix.length()
	while start > 0 and not is_token_break(prefix.unicode_at(start - 1)):
		start -= 1
	var token := prefix.substr(start)
	var mention_at := token.rfind(MENTION)
	if mention_at < 0:
		return -1
	if mention_at > 0 and token.unicode_at(mention_at - 1) < 128:
		return -1
	return start + mention_at


## Column after the last mention character, used on accept so a caret parked in the middle of
## `@agent|/ui` still leaves a single clean reference behind.
static func token_end(line: String, caret_column: int) -> int:
	var end: int = caret_column
	while end < line.length() and not is_token_break(line.unicode_at(end)):
		end += 1
	return end


static func is_token_break(code: int) -> bool:
	if code <= 32:
		return true
	return TOKEN_BREAKS.contains(String.chr(code))


## Prefix matches first, then rows whose name starts with the query, then anything containing it — the
## same widening order as [method ChatInputSkillCompletion.matching_summaries]. The row the query already
## spells leads, so a fully typed path can still be accepted. Inside a bucket the shallowest path wins, so
## `@not` offers `notes.md` before `docs/notes.md`. Comparisons fold case without building a lower-cased
## copy of the row: the index is rescanned on every keystroke.
static func matching_entries(entries: Array[MentionPath], query_text: String, limit: int = MAX_OPTIONS) -> Array[MentionPath]:
	var needle := normalized_query(query_text)
	if needle.is_empty():
		# Browsing, not searching: the alphabetical index head is the top of the tree.
		return entries.slice(0, limit)
	var name_needle := needle.substr(needle.rfind("/") + 1)
	var exact_match: MentionPath = null
	var prefix_matches: Array[MentionPath] = []
	var name_matches: Array[MentionPath] = []
	var loose_matches: Array[MentionPath] = []
	for entry: MentionPath in entries:
		var found_at := entry.path.findn(needle)
		if found_at == 0 and entry.path.length() == needle.length():
			exact_match = entry
		elif found_at == 0:
			prefix_matches.append(entry)
		elif not name_needle.is_empty() and entry.name.findn(name_needle) == 0:
			name_matches.append(entry)
		elif found_at > 0:
			loose_matches.append(entry)
	var matches: Array[MentionPath] = []
	# The entry the token already names leads the list, so it stays reachable after being typed out or
	# drilled into — otherwise a folder could only ever be descended through, never used as a reference.
	if exact_match != null and limit > 0:
		matches.append(exact_match)
	for bucket: Array[MentionPath] in [prefix_matches, name_matches, loose_matches]:
		bucket.sort_custom(entry_order_before)
		for entry: MentionPath in bucket:
			if matches.size() >= limit:
				return matches
			matches.append(entry)
	return matches


## Query text in the spelling the index uses: trimmed, forward slashes, lower case.
static func normalized_query(query_text: String) -> String:
	return query_text.strip_edges().replace("\\", "/").to_lower()


## File name first so the popup's end ellipsis never eats it, folder second for orientation.
static func build_display_text(entry: MentionPath) -> String:
	var suffix := DIRECTORY_SUFFIX if entry.dir else StringUtils.EMPTY
	var parent := entry.path.trim_suffix(DIRECTORY_SUFFIX).get_base_dir()
	if parent.is_empty() or parent == ".":
		return entry.name + suffix
	return StringUtils.format("{}{}{}{}", entry.name, suffix, DISPLAY_SEPARATOR, parent + DIRECTORY_SUFFIX)


## The `@token` replacement for one row: a child folder row stays live (`@agent/`) so accepting it drills
## into the next level, while the folder the token already names and a file close the mention with the
## Markdown link the drop and clipboard paths produce — that folder row is the only way to keep a folder
## itself (`[browser/](<...>)`) in the message instead of one of its files. The row knows whether it is a
## folder from the index, so the formatter never has to read the disk here.
func build_insert_text(entry: MentionPath, query_text: String) -> String:
	if entry.dir and entry.path.nocasecmp_to(normalized_query(query_text)) != 0:
		return MENTION + entry.path
	var path_kind := MarkdownHelper.PathKind.DIRECTORY if entry.dir else MarkdownHelper.PathKind.FILE
	return MarkdownHelper.format_path_as_markdown(indexed_workspace.path_join(entry.path), path_kind) + " "


## Shallowest first, then alphabetical: a root file beats the same name nested in a folder.
static func entry_order_before(left: MentionPath, right: MentionPath) -> bool:
	if left.path.length() != right.path.length():
		return left.path.length() < right.path.length()
	return left.path < right.path


## Workspace-relative [member entries]. [method GlobUtils.glob] runs on a worker
## ([method ExecutorHelper.async_execute_pooled]); matching stays on the main thread. The rows are built
## aside and swapped in together with [member indexed_workspace], so a refresh never leaves an empty list — or
## a path pair from two different workspaces — behind while the walk is in flight.
func async_refresh_index() -> void:
	if RateLimitUtils.limit_second_30() and indexed_workspace == Workspace.get_workspace_dir():
		return
	var workspace := Workspace.get_workspace_dir()
	if workspace.is_empty():
		entries = []
		indexed_workspace = workspace
		return
	var skip_rules := GitIgnore.ignore_rules.duplicate()
	var paths: Array[String] = await ExecutorHelper.async_execute_pooled(func() -> Array[String]:
		return GlobUtils.glob(workspace, StringUtils.EMPTY, true, 0, skip_rules, true, MAX_ENTRIES)
	)
	if Workspace.get_workspace_dir() != workspace:
		return
	var workspace_prefix := workspace.replace("\\", "/")
	workspace_prefix = workspace_prefix if workspace_prefix.ends_with(DIRECTORY_SUFFIX) else workspace_prefix + DIRECTORY_SUFFIX
	var rows: Array[MentionPath] = []
	for path: String in paths:
		var relative := path.replace("\\", "/").substr(workspace_prefix.length())
		rows.append(MentionPath.folder(relative) if relative.ends_with(DIRECTORY_SUFFIX) else MentionPath.file(relative))
	entries = rows
	indexed_workspace = workspace
	pass
