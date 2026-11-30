class_name MemoryPrompt
extends RefCounted

## Memory prompt — one global index whose work-related entries are labelled by workspace.
##
## Memory belongs to the app dir, not to the opened workspace: the folder is scanned there, and each row
## links the absolute file because agent tool paths resolve against the workspace. The index is appended to
## a session last, after the skill index, and identified by [SystemChatMessage] text so it can be removed
## without disturbing other messages. [method reload_memory_context] rebuilds it, so a new session sees an
## added, edited, or dropped file without restarting the app. Also owns the update prompt the maintenance
## agent runs on.

static var memory_context: String = ""


static func _static_init() -> void:
	reload_memory_context()
	pass


static func reload_memory_context() -> String:
	memory_context = build_memory_context()
	return memory_context


static func get_memory_context() -> String:
	return memory_context

static func has_memory_context() -> bool:
	return StringUtils.is_not_blank(memory_context)


# ---------------------------------------------------------------------------
# Index
# ---------------------------------------------------------------------------

## Rules of the folder itself, kept here rather than in a memory file: they describe the protocol every
## file follows, so no file has to repeat them or keep them up to date.
const MEMORY_RULES := """## Rules
1. Read the files a task needs, and always `user` and the current workspace's section in `focus` when resuming work.
2. Treat stored memory as context, not unquestionable truth; verify it when accuracy matters.
3. Keep durable facts and standing rules — never conversation transcripts, and never passwords, access tokens, private keys, or other secrets.
4. Every project, task, file, implementation, and repository entry must name its workspace. Read and update only the current workspace's focus; never treat another workspace's section as current.
5. Every entry carries `Updated` (YYYY-MM-DD), `Source`, and `Confidence` (Confirmed / Inferred / Unverified).
6. Every file is Markdown with `---` front matter: `name` labels it and `description` says what it holds and when to read it."""


## The live index plus the workspace label used to select work-related entries.
static func build_memory_context() -> String:
	var index := build_index(MemoryManager.get_summaries(), MemoryManager.get_memory_dir())
	if StringUtils.is_blank(index):
		return index
	return index + FileUtils.NEWLINE_LF + FileUtils.NEWLINE_LF + "Current workspace: " + Workspace.get_workspace_dir()


## Renders the index from summaries alone — no disk reads, so a test can feed its own rows. Each row links
## its own file and the heading links the folder, so a session can open either. Empty when the folder holds
## no file, which keeps the memory context out of that session.
static func build_index(summaries: Array[MemorySummary], memory_dir: String) -> String:
	if summaries.is_empty():
		return StringUtils.EMPTY
	var builder := StringBuilder.new()
	builder.append_line("# Memory")
	builder.append_line()
	builder.append_line(StringUtils.format(
		"Durable memory of this agent: one Markdown file per topic under `{}`. It belongs to the app dir — the "
		+ "folder the app runs from — never to the open workspace, so every row links the absolute file: read "
		+ "and edit those paths as they are, and let each file's own text decide how it is written.",
		memory_dir
	))
	builder.append_line()
	# The heading is the folder itself, like the skill index's section headings: the trailing separator makes
	# the renderer show a folder and hand a click to the file manager instead of an editor tab.
	var folder := memory_dir if memory_dir.ends_with("/") else memory_dir + "/"
	builder.append_line(StringUtils.format("## [Memory Files](<{}>)", folder))
	builder.append_line()
	for summary: MemorySummary in summaries:
		var line := StringUtils.format("- [{}](<{}>)", summary.name, summary.path)
		if StringUtils.is_not_blank(summary.description):
			line = StringUtils.format("{} — {}", line, summary.description)
		builder.append_line(line)
	builder.append_line()
	builder.append_line(MEMORY_RULES)
	return builder.build_string().strip_edges()


# ---------------------------------------------------------------------------
# Maintenance
# ---------------------------------------------------------------------------

const PREVIOUS_CONTEXT_PREFIX := "Previous compacted context:"

## Template of the update prompt; the workspace and memory index go in per run, so the maintenance agent
## starts from the same rules and the same list a normal session sees.
const MEMORY_UPDATE_PROMPT := """Update durable memory with information from this conversation that is worth keeping.

Current workspace: {}

{}

Work immediately without explaining or planning:
1. Read only the files this conversation touches.
2. If nothing is worth retaining, return `Done` without reading any file.
3. Otherwise, use `memory_read` and `memory_write` with the filename shown in the index. Label project-specific information with the current workspace and update only that workspace's section in `focus.md`.
4. Update with the fewest tool calls, replace what is outdated instead of appending to it, keep front matter and file instructions intact, then return only `Done`."""


## The update prompt for one maintenance run, with the workspace and memory index filled in.
static func build_memory_update_prompt() -> String:
	return build_update_prompt(build_index(MemoryManager.get_summaries(), MemoryManager.get_memory_dir()), Workspace.get_workspace_dir())


## The update prompt from an explicit index and workspace, so a test can feed its own instead of the live ones.
static func build_update_prompt(index: String, workspace: String) -> String:
	return StringUtils.format(MEMORY_UPDATE_PROMPT, workspace, index)


## Labels a prior summary so the memory-maintenance agent treats it as compacted history.
static func build_previous_context(summary: String) -> String:
	return PREVIOUS_CONTEXT_PREFIX + FileUtils.NEWLINE_LF + summary
