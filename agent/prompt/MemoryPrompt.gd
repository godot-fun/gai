class_name MemoryPrompt
extends RefCounted

## Memory prompt — loads the app's `MEMORY.md` once and caches its text.
##
## Memory belongs to the app dir, not to the opened workspace: only the app dir ships `MEMORY.md` and
## `.memory/`, so a workspace switch never changes it. The index is appended to a session last, after the
## skill index, and identified by [SystemChatMessage] text so it can be removed without disturbing other
## messages. [method reload_memory_context] re-reads the file, so a new session picks up an edit without
## restarting the app. Also owns the update prompt the maintenance agent runs on.


const MEMORY_PATH := "MEMORY.md"
## Folder of the memory files themselves, beside the index.
const MEMORY_SUBDIR := ".memory"

static var memory_context: String = ""


static func _static_init() -> void:
	reload_memory_context()
	pass


## Absolute `MEMORY.md` path in the app dir.
static func get_memory_path() -> String:
	return Workspace.get_app_dir().path_join(MEMORY_PATH)


static func reload_memory_context() -> String:
	memory_context = ""
	var path := get_memory_path()
	if FileAccess.file_exists(path):
		memory_context = FileUtils.read_file_to_string(path)
	return memory_context


static func get_memory_context() -> String:
	return memory_context

static func has_memory_context() -> bool:
	return StringUtils.is_not_blank(memory_context)


# ---------------------------------------------------------------------------
# Maintenance
# ---------------------------------------------------------------------------

const MEMORY_PREFIX := "Previous compacted context:"

## Template of the update prompt; the memory folder and index are filled in per run.
const MEMORY_UPDATE_PROMPT := """Update the durable memory under `{}` with information from this conversation that is worth keeping.

Work immediately without explaining or planning:
1. Read `{}`.
2. If nothing is worth retaining, return `Done` without reading other files.
3. Otherwise, read only the directly relevant memory files and update them in place with the fewest tool calls.

Rewrite `focus.md` completely when the active task changes, and keep it short. Replace a standing fact or rule in `user.md`, `relationships.md`, or `goals.md` when a new statement supersedes it. Append to `experiences.md` without rewriting older entries; when a lesson becomes a standing rule, move the rule into `user.md` and leave a pointer. Do not store transcripts, secrets, or project implementation notes. Never create memory files beyond those listed in the index, and never edit outside `{}`. Return only `Done`."""


## The update prompt for one maintenance run, with the app's memory paths filled in.
static func build_memory_update_prompt() -> String:
	var dir := Workspace.get_app_dir().path_join(MEMORY_SUBDIR)
	return StringUtils.format(MEMORY_UPDATE_PROMPT, dir, get_memory_path(), dir)


## Labels a prior summary so the memory-maintenance agent treats it as compacted history.
static func build_memory_context(summary: String) -> String:
	return MEMORY_PREFIX + FileUtils.NEWLINE_LF + summary
