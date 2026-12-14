extends RefCounted

## Image tool entries: the reads of one tool round share one entry — and so one bubble — while a failed read
## keeps an entry of its own.

static func body_holds_one_path_per_line_test() -> void:
	var entry := create_image_entry("a.png")
	assert(entry.get_image_paths().size() == 1)
	assert(entry.append_image_path("b.png"))
	# Reading the same file twice in one round does not grow the entry.
	assert(not entry.append_image_path("b.png"))
	assert(not entry.append_image_path(StringUtils.EMPTY))
	var paths := entry.get_image_paths()
	assert(paths.size() == 2)
	assert(paths[0] == "a.png")
	assert(paths[1] == "b.png")
	assert(entry.body == "a.png" + FileUtils.NEWLINE_LF + "b.png")
	pass


static func merged_entry_survives_a_save_round_trip_test() -> void:
	var entry := create_image_entry("a.png")
	entry.append_image_path("b.png")
	var restored: ChatEntry = JsonUtils.json_to_object(JsonUtils.object_to_json(entry), ChatEntry)
	assert(restored != null)
	var paths := restored.get_image_paths()
	assert(paths.size() == 2)
	assert(paths[1] == "b.png")
	pass


static func tool_round_images_share_one_entry_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, image_result("a.png"))
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, image_result("b.png"))
	assert(session.chat_entries.size() == 1)
	var entry: ChatEntry = session.chat_entries[0]
	assert(entry.kind == ChatEntry.KIND_FILE_IMAGE_TOOL)
	assert(entry.title == ReadImageTool.NAME)
	var paths := entry.get_image_paths()
	assert(paths.size() == 2)
	assert(paths[1] == "b.png")
	AgentSessionStore.delete_session(session.id)
	pass


static func another_entry_ends_the_round_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, image_result("a.png"))
	AgentSessionManager.add_chat_entry(session.id, ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "done")
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, image_result("b.png"))
	assert(session.chat_entries.size() == 3)
	assert(session.chat_entries[2].get_image_paths().size() == 1)
	AgentSessionStore.delete_session(session.id)
	pass


## Reads that failed the same way are still one round, one bubble — the parallel reads of a sandbox denial.
static func same_failure_still_shares_one_entry_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, failed_result("outside-1.png"))
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, failed_result("outside-2.png"))
	assert(session.chat_entries.size() == 1)
	var entry: ChatEntry = session.chat_entries[0]
	assert(entry.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "") == "path outside workspace")
	assert(entry.get_image_paths().size() == 2)
	AgentSessionStore.delete_session(session.id)
	pass


## A success and a failure keep apart, so the error badge never covers images that were read fine.
static func different_outcome_keeps_its_own_entry_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, image_result("a.png"))
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, failed_result("broken.png"))
	assert(session.chat_entries.size() == 2)
	var failed: ChatEntry = session.chat_entries[1]
	assert(failed.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "") == "path outside workspace")
	RuntimeManager.add_image_chat_entry(session.id, ReadImageTool.NAME, image_result("b.png"))
	assert(session.chat_entries.size() == 3)
	AgentSessionStore.delete_session(session.id)
	pass


static func create_image_entry(image_path: String) -> ChatEntry:
	var details := AgentToolResult.ui_file_details(image_path)
	return ChatEntry.new(ChatEntry.KIND_FILE_IMAGE_TOOL, ReadImageTool.NAME, image_path, details)


static func image_result(image_path: String) -> AgentToolResult:
	return AgentToolResult.ok(StringUtils.format("Image read successfully: {}", image_path), AgentToolResult.ui_file_details(image_path))


static func failed_result(image_path: String) -> AgentToolResult:
	return AgentToolResult.error("error: sandbox denied path outside workspace", AgentToolResult.ui_file_details(image_path, "path outside workspace"))
