class_name MemoryManager
extends RefCounted

## The app's durable memory: the Markdown files under the app dir's `.memory/`, plus the maintenance run
## that curates them during compaction.
##
## The folder is the only list. Any `.md` file in it is memory, its front matter supplies the index row, and
## its own text says how to edit it — so adding, renaming, or dropping a file is a file operation and
## nothing else in the app has to name it. A fresh install has no folder at all: the class initializer
## writes the blank files of [MemoryTemplate] once, and [MemoryPrompt] renders whatever is there.
##
## The dedicated message copy of a maintenance run keeps that agent's prompt, tool calls, tool results, and
## final confirmation out of the summary request and persisted chat history.

const MEMORY_DIR := ".memory"


static func _static_init() -> void:
	# Off the main thread: a first launch may be writing to a slow disk, and nothing needs the folder this
	# instant. Idempotent, so a failed or repeated run costs a directory listing.
	ExecutorHelper.execute(ensure_memory_files)
	pass


# ---------------------------------------------------------------------------
# Memory files
# ---------------------------------------------------------------------------

## Absolute folder of the memory files — in the app dir, never in the open workspace, so a workspace
## switch never changes it.
static func get_memory_dir() -> String:
	return Workspace.get_app_dir().path_join(MEMORY_DIR)


## Writes the blank files a fresh install starts from. A folder that already holds one is left completely
## alone, so a file the user deleted stays deleted instead of coming back on the next launch.
## [param folder] defaults to the app's memory folder, so a test can point the same write at its own.
static func ensure_memory_files(folder: String = "") -> void:
	var dir := folder if StringUtils.is_not_blank(folder) else get_memory_dir()
	if not get_summaries(dir).is_empty():
		return
	DirAccess.make_dir_recursive_absolute(dir)
	for file_name: String in MemoryTemplate.FILE_ORDER:
		var path := dir.path_join(file_name)
		if FileAccess.file_exists(path):
			continue
		var write_error := FileUtils.write_string_to_file(path, MemoryTemplate.FILES[file_name])
		if write_error != OK:
			Log.error("memory file write failed path:[{}] error:[{}]", path, error_string(write_error))
	pass


## Every memory file on disk in index order; empty when the folder is missing or has no Markdown file,
## which is also what keeps the memory context out of a session. [param folder] defaults to the app's memory
## folder, so a test can point the same scan at its own.
##
## [constant MemoryTemplate.FILES] is the order — the files every turn leans on first, the situational ones
## after — so the scan walks the templates instead of sorting what the folder happened to list. A file the
## templates do not name follows them, alphabetically.
static func get_summaries(folder: String = "") -> Array[MemorySummary]:
	var dir := folder if StringUtils.is_not_blank(folder) else get_memory_dir()
	var paths: Dictionary[String, String] = {}
	for path: String in FileUtils.get_all_files_in_folder(dir):
		# Memory is Markdown; anything else dropped into the folder is ignored.
		if path.get_extension().to_lower() == "md":
			paths[path.get_file()] = path
	var file_names: Array[String] = []
	for file_name: String in MemoryTemplate.FILE_ORDER:
		file_names.append(file_name)
	var added: Array[String] = []
	for file_name: String in paths:
		if not MemoryTemplate.FILES.has(file_name):
			added.append(file_name)
	added.sort()
	file_names.append_array(added)
	var summaries: Array[MemorySummary] = []
	for file_name: String in file_names:
		var summary := load_summary(paths.get(file_name, StringUtils.EMPTY))
		if summary != null:
			summaries.append(summary)
	return summaries


## One file's summary read from disk: front matter is what the index shows, and a file without it is still
## memory, named after itself. Null when the file is gone or the name is unusable.
static func load_summary(path: String) -> MemorySummary:
	if not FileAccess.file_exists(path):
		return null
	var text := FileUtils.read_file_to_string(path)
	var name := MarkdownFrontMatter.read_value(text, "name")
	if name.is_empty():
		name = path.get_file().get_basename().strip_edges()
	if name.is_empty():
		return null
	return MemorySummary.new(name, MarkdownFrontMatter.read_value(text, "description"), path)


# ---------------------------------------------------------------------------
# Maintenance
# ---------------------------------------------------------------------------

static func update_memory(session_id: int) -> void:
	# No memory file means an empty index and tools that only accept indexed names, so the request could
	# neither read nor write anything; a session started without the memory context is not curated, and
	# an empty transcript gives the request nothing to record either.
	if get_summaries().is_empty():
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	if not ContextInjectionManager.has_context_kind(session, ChatEntry.KIND_MEMORY):
		return
	var memory_messages := collect_memory_messages(session.messages)
	if memory_messages.is_empty():
		return
	var client := ModelSetting.get_client()
	# Memory maintenance is housekeeping: like compaction it runs at the cheapest reasoning level rather
	# than the user's session setting, so it stays fast beside the summary request.
	client.reasoning_effort = ModelSetting.REASONING_EFFORT_LOW
	client.cancel_scope = CancelScope.new()
	memory_messages.append(ChatMessage.user(MemoryPrompt.build_memory_update_prompt()))
	await MemoryAgent.run(session, client, memory_messages)
	pass


## Builds the memory-maintenance transcript from user messages and visible model replies only.
## Previous summaries are retained because they represent conversation removed by an earlier
## compaction. System context, model thinking, tool calls, and tool results are discarded.
static func collect_memory_messages(messages: Array[ChatMessage]) -> Array[ChatMessage]:
	var transcript: Array[ChatMessage] = []
	for message: ChatMessage in messages:
		# A current summary is the only wrapped user-role message, so a non-blank extraction is the match.
		var summary := CompactionPrompt.extract_summary((message as UserChatMessage).plain_text()) if message is UserChatMessage else StringUtils.EMPTY
		if StringUtils.is_not_blank(summary):
			transcript.append(ChatMessage.user(MemoryPrompt.build_previous_context(summary)))
		elif ChatHelper.is_user_turn(message):
			var user := message as UserChatMessage
			var user_text := StringUtils.EMPTY
			for part: ChatUserPart in user.parts:
				if part is UserTextPart:
					user_text += (part as UserTextPart).text
			if StringUtils.is_not_blank(user_text):
				transcript.append(ChatMessage.user(user_text.strip_edges()))
		elif message is AssistantChatMessage:
			var assistant_text := (message as AssistantChatMessage).text
			if StringUtils.is_not_blank(assistant_text):
				transcript.append(ChatMessage.assistant(assistant_text.strip_edges()))
	return transcript
