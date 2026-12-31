class_name ChatEntry
extends RefCounted

const KIND_SYSTEM := "system"
const KIND_SKILL := "skill"
const KIND_MEMORY := "memory"
const KIND_AGENT_PROMPT := "agent_prompt"
const KIND_USER := "user"
const KIND_AGENT := "agent"
const KIND_THINKING := "thinking"
const KIND_TOOL := "tool"
const KIND_BASH_TOOL := "bash_tool"
const KIND_WEB_TOOL := "web_tool"
const KIND_COMPUTER_TOOL := "computer_tool"
const KIND_FILE_TOOL := "file_tool"
const KIND_FILE_IMAGE_TOOL := "file_image_tool"
const KIND_EXPLORER_TOOL := "explorer_tool"
const KIND_GIT_DIFF := "git_diff"
const KIND_ASSET_DIFF := "asset_diff"
const KIND_RESULT := "result"
const KIND_WEB_RESULT := "web_result"
const KIND_COMPUTER_RESULT := "computer_result"
const KIND_ERROR := "error"
const KIND_COMPACTION := "compaction"

const TITLE_SYSTEM := "System"
const TITLE_SKILL := "Skills"
const TITLE_MEMORY := "Memory"
const TITLE_AGENT_PROMPT := "AGENTS.md"
const TITLE_USER := "You"
const TITLE_AGENT := "Agent"
const TITLE_THINKING := "Thinking"
const TITLE_RESULT := "Result"
const TITLE_GIT_DIFF := "Git Diff"
const TITLE_ASSET_DIFF := "Asset Changes"
const TITLE_ERROR := "Error"
const TITLE_COMPACTION := "Context Summary"

# ---------------------------------------------------------------------------
# [member details] — presentation-only keys, persisted with the entry
# ---------------------------------------------------------------------------

## Title and body of the original tool output; the entry keeps the same values in [member title] and
## [member body].
const DETAIL_TITLE := "title"
const DETAIL_BODY := "body"
const DETAIL_SUMMARY := "summary"
## Image reads and tool screenshots share one ordered list, one path per line.
const DETAIL_IMAGE_PATHS := "image_paths"

## File and image results: change counts, path, and the badge text shown when the tool failed.
const DETAIL_FILE_LINES_ADDED := "file_lines_added"
const DETAIL_FILE_LINES_REMOVED := "file_lines_removed"
const DETAIL_FILE_PATH := "file_path"
const DETAIL_FILE_MESSAGE := "file_message"

const DETAIL_CHECKPOINT := "checkpoint"
const DETAIL_GIT_DIFF_PATCH := "git_diff_patch"
const DETAIL_GIT_DIFF_REVERTED := "git_diff_reverted"

var kind: String = ""
var title: String = ""
var body: String = ""
var details: Dictionary[String, String] = {}


## Context entries are seeded into the LLM history (system, skills, memory, AGENTS.md, compaction summary) instead of a chat turn.
static func is_context_kind(entry_kind: String) -> bool:
	return entry_kind == KIND_SYSTEM or entry_kind == KIND_SKILL or entry_kind == KIND_MEMORY or entry_kind == KIND_AGENT_PROMPT or entry_kind == KIND_COMPACTION


func _init(_kind: String = "", _title: String = "", _body: String = "", _details: Dictionary[String, String] = {}) -> void:
	kind = _kind
	title = _title
	body = _body
	details = _details
	pass


func get_image_paths() -> PackedStringArray:
	var paths: String = details.get(DETAIL_IMAGE_PATHS, "")
	return paths.split(FileUtils.NEWLINE_LF, false)


## Compare complete paths so a filename that is a suffix of another is still kept.
func append_image_path(image_path: String) -> bool:
	if StringUtils.is_blank(image_path):
		return false
	var paths := get_image_paths()
	if paths.has(image_path):
		return false
	if paths.size() >= 12:
		paths = paths.slice(3)
	paths.append(image_path)
	details[DETAIL_IMAGE_PATHS] = FileUtils.NEWLINE_LF.join(paths)
	return true


## Append only presentation data. Each tool execution keeps its own model response.
func append_action_result(text: String, image_path: String) -> void:
	if not text.is_empty():
		body = text if body.is_empty() else body + "\n\n" + text
		details[DETAIL_BODY] = body
	append_image_path(image_path)
	pass


func open_full_view() -> void:
	var popup_title := title if not StringUtils.is_blank(title) else I18n.t("common.full_view")
	PopupWindow.show_window(popup_title, body)
	pass


# ---------------------------------------------------------------------------
# Deep clone
# ---------------------------------------------------------------------------

func deep_clone() -> ChatEntry:
	return ChatEntry.new(kind, title, body, details.duplicate())
