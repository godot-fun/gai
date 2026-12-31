extends RefCounted

## Consecutive image reads with the same outcome share a bubble when the incoming path is present.

static func image_details_hold_one_path_per_line_test() -> void:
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
	assert(entry.body.is_empty())
	assert(not entry.details.has(ChatEntry.DETAIL_FILE_PATH))
	assert(entry.details[ChatEntry.DETAIL_IMAGE_PATHS] == "a.png" + FileUtils.NEWLINE_LF + "b.png")
	pass


static func image_paths_drop_three_at_capacity_test() -> void:
	var entry := ChatEntry.new(ChatEntry.KIND_WEB_RESULT, BrowserTool.NAME)
	var paths := PackedStringArray()
	for index in 16:
		paths.append("%d.png" % index)
	for path in paths.slice(0, 12):
		entry.append_image_path(path)
	assert(not entry.append_image_path(paths[0]))
	assert(entry.get_image_paths().size() == 12)
	entry.append_image_path(paths[12])
	assert(entry.get_image_paths() == paths.slice(3, 13))
	for path in paths.slice(13):
		entry.append_image_path(path)
	assert(entry.get_image_paths() == paths.slice(6))
	pass


static func image_paths_are_independent_of_result_text_test() -> void:
	var entry := ChatEntry.new(ChatEntry.KIND_WEB_RESULT, BrowserTool.NAME, "a.png")
	assert(entry.get_image_paths().is_empty())
	assert(entry.append_image_path("folder/a.png"))
	assert(entry.append_image_path("a.png"))
	assert(not entry.append_image_path("   "))
	entry.append_action_result("next", "folder/a.png")
	assert(entry.get_image_paths() == PackedStringArray(["folder/a.png", "a.png"]))
	assert(entry.body == "a.png\n\nnext")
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


static func read_image_result_keeps_the_model_image_separate_test() -> void:
	var session := AgentSessionStore.create_session()
	var path := ProjectSettings.globalize_path("res://agent/asset/logo/platform/web/icon_192.png")
	var result := await ReadImageTool.new().async_execute(session, {ReadImageTool.ARG_PATH: path}, CancelScope.new())
	assert(not result.is_error and result.deferred_messages.size() == 1)
	var image := (result.deferred_messages[0] as UserChatMessage).first_image_data_url()
	RuntimeManager.on_tool_execution_end(session.id, "read", ReadImageTool.NAME, result)
	var entry := session.chat_entries[0]
	assert(entry.body.is_empty() and entry.get_image_paths() == PackedStringArray([path]))
	assert(not entry.details.has(ChatEntry.DETAIL_FILE_PATH))
	RuntimeManager.on_tool_execution_end(session.id, "next", ReadImageTool.NAME, image_result("next.png"))
	assert(entry.get_image_paths() == PackedStringArray([path, "next.png"]))
	assert(result.deferred_messages.size() == 1 and not image.is_empty())
	assert((result.deferred_messages[0] as UserChatMessage).first_image_data_url() == image)
	AgentSessionStore.delete_session(session.id)
	pass


static func tool_round_images_share_one_entry_test() -> void:
	var session := AgentSessionStore.create_session()
	var first := image_result("a.png")
	RuntimeManager.on_tool_execution_end(session.id, "1", ReadImageTool.NAME, first)
	RuntimeManager.on_tool_execution_end(session.id, "2", ReadImageTool.NAME, image_result("b.png"))
	RuntimeManager.on_tool_execution_end(session.id, "3", ReadImageTool.NAME, image_result("a.png"))
	assert(session.chat_entries.size() == 1)
	var entry: ChatEntry = session.chat_entries[0]
	assert(entry.kind == ChatEntry.KIND_FILE_IMAGE_TOOL)
	assert(entry.title == ReadImageTool.NAME)
	assert(entry.body.is_empty())
	assert(is_same(entry.details, first.details))
	assert(first.content == "Image read successfully: a.png")
	var paths := entry.get_image_paths()
	assert(paths.size() == 2)
	assert(paths[1] == "b.png")
	AgentSessionStore.delete_session(session.id)
	pass


static func another_entry_ends_the_round_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.on_tool_execution_end(session.id, "1", ReadImageTool.NAME, image_result("a.png"))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "done")
	RuntimeManager.on_tool_execution_end(session.id, "2", ReadImageTool.NAME, image_result("b.png"))
	assert(session.chat_entries.size() == 3)
	assert(session.chat_entries[2].get_image_paths().size() == 1)
	AgentSessionStore.delete_session(session.id)
	pass


## Reads that failed the same way are still one round, one bubble — the parallel reads of a sandbox denial.
static func same_failure_still_shares_one_entry_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.on_tool_execution_end(session.id, "1", ReadImageTool.NAME, failed_result("outside-1.png"))
	RuntimeManager.on_tool_execution_end(session.id, "2", ReadImageTool.NAME, failed_result("outside-2.png"))
	assert(session.chat_entries.size() == 1)
	var entry: ChatEntry = session.chat_entries[0]
	assert(entry.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "") == "path outside workspace")
	assert(entry.get_image_paths().size() == 2)
	AgentSessionStore.delete_session(session.id)
	pass


static func missing_image_paths_keep_separate_errors_test() -> void:
	var session := AgentSessionStore.create_session()
	var tool := ReadImageTool.new()
	for id: String in ["1", "2"]:
		RuntimeManager.on_tool_execution_end(session.id, id, ReadImageTool.NAME, tool.resolve_image_path(""))
	assert(session.chat_entries.size() == 2)
	for entry: ChatEntry in session.chat_entries:
		assert(entry.kind == ChatEntry.KIND_FILE_IMAGE_TOOL)
		assert(entry.get_image_paths().is_empty())
		assert(entry.details[ChatEntry.DETAIL_FILE_MESSAGE] == "path is required")
	AgentSessionStore.delete_session(session.id)
	pass


## A success and a failure keep apart, so the error badge never covers images that were read fine.
static func different_outcome_keeps_its_own_entry_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.on_tool_execution_end(session.id, "1", ReadImageTool.NAME, image_result("a.png"))
	RuntimeManager.on_tool_execution_end(session.id, "2", ReadImageTool.NAME, failed_result("broken.png"))
	assert(session.chat_entries.size() == 2)
	var failed: ChatEntry = session.chat_entries[1]
	assert(failed.details.get(ChatEntry.DETAIL_FILE_MESSAGE, "") == "path outside workspace")
	RuntimeManager.on_tool_execution_end(session.id, "3", ReadImageTool.NAME, image_result("b.png"))
	assert(session.chat_entries.size() == 3)
	AgentSessionStore.delete_session(session.id)
	pass


static func create_image_entry(image_path: String) -> ChatEntry:
	var details := AgentToolResult.ui_image_details(ReadImageTool.NAME, StringUtils.EMPTY, image_path)
	return ChatEntry.new(ChatEntry.KIND_FILE_IMAGE_TOOL, ReadImageTool.NAME, StringUtils.EMPTY, details)


static func image_result(image_path: String) -> AgentToolResult:
	var details := AgentToolResult.ui_image_details(ReadImageTool.NAME, StringUtils.EMPTY, image_path)
	return AgentToolResult.ok(StringUtils.format("Image read successfully: {}", image_path), details)


static func failed_result(image_path: String) -> AgentToolResult:
	var details := AgentToolResult.ui_image_details(ReadImageTool.NAME, StringUtils.EMPTY, image_path, "path outside workspace")
	return AgentToolResult.error("error: sandbox denied path outside workspace", details)


static func action_group_round_trip_test() -> void:
	for tool: String in [BrowserTool.NAME, ComputerTool.NAME]:
		var session := AgentSessionStore.create_session()
		RuntimeManager.get_or_create_runtime(session.id)
		var first := action_result(session, tool, "1", "first", "a.png")
		var call := session.chat_entries[0]
		var result := session.chat_entries[1]
		assert(call.kind == (ChatEntry.KIND_WEB_TOOL if tool == BrowserTool.NAME else ChatEntry.KIND_COMPUTER_TOOL))
		assert(result.kind == (ChatEntry.KIND_WEB_RESULT if tool == BrowserTool.NAME else ChatEntry.KIND_COMPUTER_RESULT))
		var snapshot := session.deep_clone()
		var summary := "elements" if tool == BrowserTool.NAME else "wait"
		var separator := " › " if tool == BrowserTool.NAME else " → "
		RuntimeManager.on_turn_start(session.id)
		action_result(session, tool, "2", "second", "")
		action_result(session, tool, "3", "third", "b.png")
		action_result(session, tool, "4", "fourth", "a.png")
		assert(session.chat_entries.size() == 2)
		assert(session.chat_entries[0] == call and session.chat_entries[1] == result)
		assert(call.body == separator.join([summary, summary, summary, summary]))
		assert(result.body == "first\n\nsecond\n\nthird\n\nfourth")
		assert(result.details[ChatEntry.DETAIL_BODY] == result.body)
		assert(is_same(result.details, first.details) and first.content == "first")
		assert(snapshot.chat_entries[1].details[ChatEntry.DETAIL_BODY] == "first")
		assert(snapshot.chat_entries[1].get_image_paths() == PackedStringArray(["a.png"]))
		assert(session.messages.is_empty())
		var restored := JsonUtils.json_to_object(JsonUtils.object_to_json(session.deep_clone()), AgentSession) as AgentSession
		assert(restored.chat_entries[1].get_image_paths() == PackedStringArray(["a.png", "b.png"]))
		assert(restored.chat_entries[1].body == result.body)
		RuntimeManager.remove_runtime(session.id)
		AgentSessionStore.sessions.put(session.id, restored)
		RuntimeManager.get_or_create_runtime(session.id)
		action_result(restored, tool, "5", "resumed", "c.png")
		assert(restored.chat_entries.size() == 2)
		assert(restored.chat_entries[0].body == call.body + separator + summary)
		assert(restored.chat_entries[1].body == result.body + "\n\nresumed")
		assert(restored.chat_entries[1].get_image_paths() == PackedStringArray(["a.png", "b.png", "c.png"]))
		RuntimeManager.remove_runtime(session.id)
		AgentSessionStore.delete_session(session.id)
	pass


static func computer_group_matches_single_call_summary_test() -> void:
	var session := AgentSessionStore.create_session()
	var actions := [{"action": "wait"}, {"action": "screenshot_window"}]
	for id: String in ["1", "2"]:
		RuntimeManager.on_tool_execution_start(session.id, id, ComputerTool.NAME, {"actions": actions})
		RuntimeManager.on_tool_execution_end(session.id, id, ComputerTool.NAME, AgentToolResult.ok(id))
	assert(session.chat_entries.size() == 2)
	assert(session.chat_entries[0].body == ToolHelper.computer_action_summary(actions + actions))
	AgentSessionStore.delete_session(session.id)
	pass


static func action_group_failure_and_retry_test() -> void:
	for tool: String in [BrowserTool.NAME, ComputerTool.NAME]:
		var session := AgentSessionStore.create_session()
		var first := action_result(session, tool, "1", "first", "a.png")
		var failure := action_result(session, tool, "2", "failed", "failed.png", true)
		action_result(session, tool, "3", "retry", "b.png")
		assert(session.chat_entries.size() == 2)
		var expected := "elements › elements › elements" if tool == BrowserTool.NAME else "wait → wait → wait"
		assert(session.chat_entries[0].body == expected)
		assert(session.chat_entries[1].body == "first\n\nfailed\n\nretry")
		assert(session.chat_entries[1].get_image_paths() == PackedStringArray(["a.png", "failed.png", "b.png"]))
		assert(not first.is_error and first.content == "first")
		assert(failure.is_error and failure.content == "failed")
		assert(not RuntimeManager.is_running(session.id))
		AgentSessionStore.delete_session(session.id)
	pass


static func action_group_across_thinking_test() -> void:
	for tool: String in [BrowserTool.NAME, ComputerTool.NAME]:
		var session := AgentSessionStore.create_session()
		action_result(session, tool, "1", "first", "a.png")
		var first := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "plan")
		action_result(session, tool, "2", "second", "b.png")
		var review := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "review")
		assert(review == first and first.body == "plan\n\nreview")
		AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "verify")
		assert(session.chat_entries.size() == 3)
		action_result(session, tool, "3", "third", "c.png")
		assert(session.chat_entries.size() == 3)
		var expected := "elements › elements › elements" if tool == BrowserTool.NAME else "wait → wait → wait"
		assert(session.chat_entries[0].body == expected)
		assert(session.chat_entries[1].body == "first\n\nsecond\n\nthird")
		assert(session.chat_entries[1].get_image_paths() == PackedStringArray(["a.png", "b.png", "c.png"]))
		assert(session.chat_entries[2] == first and first.body == "plan\n\nreview\n\nverify")
		var other_tool := ComputerTool.NAME if tool == BrowserTool.NAME else BrowserTool.NAME
		action_result(session, other_tool, "4", "other", "")
		var next := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "other plan")
		assert(session.chat_entries.size() == 6)
		assert(session.chat_entries[5] == next and next.body == "other plan")
		assert(first.body == "plan\n\nreview\n\nverify")
		AgentSessionStore.delete_session(session.id)
	pass


static func consecutive_thinking_merges_regardless_of_tool_test() -> void:
	var session := AgentSessionStore.create_session()
	var first := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "first")
	var second := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "second")
	assert(session.chat_entries.size() == 1)
	assert(first == second and first.body == "first\n\nsecond")
	action_result(session, WebFetchTool.NAME, "1", "fetch", "")
	var review := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "review")
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "verify")
	assert(review != first and review.body == "review\n\nverify")
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "reply")
	var next := AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "next")
	assert(next != review and next.body == "next")
	AgentSessionStore.delete_session(session.id)
	pass


static func action_group_boundaries_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.get_or_create_runtime(session.id)
	action_result(session, BrowserTool.NAME, "1", "first", "")
	action_result(session, WebFetchTool.NAME, "2", "fetch", "")
	action_result(session, BrowserTool.NAME, "3", "browser", "")
	action_result(session, ComputerTool.NAME, "4", "desktop", "")
	assert(session.chat_entries.size() == 8)
	for kind: String in [ChatEntry.KIND_USER, ChatEntry.KIND_AGENT]:
		var before := session.chat_entries.size()
		AgentSessionManager.add_chat_entry(session, kind, "break", "text")
		AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "plan")
		action_result(session, ComputerTool.NAME, "5", "desktop", "")
		assert(session.chat_entries.size() == before + 4)
	for tool: String in [WebSearchTool.NAME, WebFetchTool.NAME, BashTool.NAME]:
		var before := session.chat_entries.size()
		action_result(session, tool, "6", "one", "")
		action_result(session, tool, "7", "two", "")
		assert(session.chat_entries.size() == before + 4)
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.delete_session(session.id)
	pass


static func action_group_interleaved_sessions_test() -> void:
	var session := AgentSessionStore.create_session()
	var other := AgentSessionStore.create_session()
	RuntimeManager.get_or_create_runtime(session.id)
	RuntimeManager.get_or_create_runtime(other.id)
	action_result(session, BrowserTool.NAME, "1", "first", "")
	var args: Dictionary[String, Variant] = {"actions": [{"action": "elements"}]}
	RuntimeManager.on_tool_execution_start(session.id, "2", BrowserTool.NAME, args)
	action_result(other, BrowserTool.NAME, "2", "other", "")
	RuntimeManager.on_tool_execution_end(session.id, "2", BrowserTool.NAME, AgentToolResult.ok("second"))
	assert(session.chat_entries.size() == 2)
	assert(session.chat_entries[1].body == "first\n\nsecond")
	assert(other.chat_entries.size() == 2 and other.chat_entries[1].body == "other")
	RuntimeManager.on_tool_execution_start(other.id, "4", BrowserTool.NAME, args)
	RuntimeManager.request_stop(other.id)
	RuntimeManager.on_tool_execution_end(other.id, "4", BrowserTool.NAME, AgentToolResult.error("cancelled"))
	assert(other.chat_entries.size() == 2)
	assert(other.chat_entries[1].body == "other\n\ncancelled")
	for item: AgentSession in [session, other]:
		RuntimeManager.remove_runtime(item.id)
		AgentSessionStore.delete_session(item.id)
	pass


static func browser_summary_replaces_current_batch_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.get_or_create_runtime(session.id)
	var args: Dictionary[String, Variant] = {"actions": [{"action": "click", "ref": "e1"}, {"action": "screenshot"}]}
	RuntimeManager.on_tool_execution_start(session.id, "1", BrowserTool.NAME, args)
	assert(session.chat_entries.size() == 1 and session.chat_entries[0].body == "click › screenshot")
	var first := AgentToolResult.ok("first")
	first.details[ChatEntry.DETAIL_SUMMARY] = "click(搜索)\nscreenshot"
	RuntimeManager.on_tool_execution_end(session.id, "1", BrowserTool.NAME, first)
	assert(session.chat_entries.size() == 2)
	assert(session.chat_entries[1].body == "first")
	assert(not session.chat_entries[1].details.has(ChatEntry.DETAIL_SUMMARY))
	var call := session.chat_entries[0]
	assert(call.body == "click(搜索) › screenshot")
	RuntimeManager.on_tool_execution_start(session.id, "2", BrowserTool.NAME, args)
	assert(session.chat_entries.size() == 2 and call.body == "click(搜索) › screenshot › click › screenshot")
	var failure := AgentToolResult.error("failed")
	RuntimeManager.get_runtime(session.id).stop_requested = true
	failure.details[ChatEntry.DETAIL_SUMMARY] = "click(Next › Page)\nscreenshot(skipped)"
	RuntimeManager.on_tool_execution_end(session.id, "2", BrowserTool.NAME, failure)
	assert(call.body == "click(搜索) › screenshot › click(Next › Page) › screenshot(skipped)")
	assert(session.chat_entries.size() == 2 and session.chat_entries[1].body == "first\n\nfailed")
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.delete_session(session.id)
	pass


static func browser_without_server_summary_keeps_result_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.get_or_create_runtime(session.id)
	RuntimeManager.on_tool_execution_start(session.id, "1", BrowserTool.NAME, {"actions": [{"action": "click"}]})
	RuntimeManager.on_tool_execution_end(session.id, "1", BrowserTool.NAME, AgentToolResult.error("request failed"))
	assert(session.chat_entries[0].body == "click" and session.chat_entries[1].body == "request failed")
	RuntimeManager.on_tool_execution_start(session.id, "2", BrowserTool.NAME, {"actions": [{"action": "elements"}]})
	RuntimeManager.on_tool_execution_end(session.id, "2", BrowserTool.NAME, AgentToolResult.ok("legacy server"))
	assert(session.chat_entries[0].body == "click › elements")
	assert(session.chat_entries[1].body == "request failed\n\nlegacy server")
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.delete_session(session.id)
	pass


static func action_group_interrupted_during_execution_test() -> void:
	var session := AgentSessionStore.create_session()
	RuntimeManager.get_or_create_runtime(session.id)
	action_result(session, BrowserTool.NAME, "1", "first", "")
	RuntimeManager.on_tool_execution_start(session.id, "2", BrowserTool.NAME, {"actions": [{"action": "click", "ref": "e2"}]})
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "break")
	var second := AgentToolResult.ok("second")
	second.details[ChatEntry.DETAIL_SUMMARY] = "click(Go)"
	RuntimeManager.on_tool_execution_end(session.id, "2", BrowserTool.NAME, second)
	assert(session.chat_entries.size() == 4)
	assert(session.chat_entries[0].body == "elements › click" and session.chat_entries[1].body == "first")
	assert(session.chat_entries[2].body == "break")
	assert(session.chat_entries[3].body == "second")
	action_result(session, BrowserTool.NAME, "3", "third", "")
	assert(session.chat_entries.size() == 6)
	assert(session.chat_entries[4].body == "elements")
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.delete_session(session.id)
	pass


static func action_result(session: AgentSession, tool: String, call_id: String, text: String, path: String, failed: bool = false) -> AgentToolResult:
	var action := "elements" if tool == BrowserTool.NAME else "wait"
	var args: Dictionary[String, Variant] = {"actions": [{"action": action}]}
	var details := AgentToolResult.ui_image_details(tool, text, path)
	var result := AgentToolResult.error(text, details) if failed else AgentToolResult.ok(text, details)
	if tool == BrowserTool.NAME:
		result.details[ChatEntry.DETAIL_SUMMARY] = action
	RuntimeManager.on_tool_execution_start(session.id, call_id, tool, args)
	RuntimeManager.on_tool_execution_end(session.id, call_id, tool, result)
	return result
