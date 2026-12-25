extends RefCounted


static func bash_tools_are_bash_tools_test() -> void:
	assert(ToolHelper.is_bash_tool(BashTool.NAME))
	assert(ToolHelper.is_bash_tool(BashProcessTool.NAME))
	assert(not ToolHelper.is_bash_tool(ReadTool.NAME))
	pass


static func empty_proxy_exports_nothing_test() -> void:
	assert(BashProcessManager.build_proxy_exports(StringUtils.EMPTY) == StringUtils.EMPTY)
	assert(BashProcessManager.build_proxy_exports("   ") == StringUtils.EMPTY)
	# Only http(s) addresses reach this point; anything else runs without a proxy.
	assert(BashProcessManager.build_proxy_exports("socks5://127.0.0.1:7890") == StringUtils.EMPTY)
	assert(BashProcessManager.build_proxy_exports("http://127.0.0.1:1080/q'uote") == StringUtils.EMPTY)
	pass


static func proxy_exports_cover_every_env_key_test() -> void:
	var exports := BashProcessManager.build_proxy_exports(" http://127.0.0.1:10809 ")
	assert(exports.begins_with("export "))
	assert(exports.ends_with("; "))
	# Upper and lower case are both written: curl reads the lowercase pair, npm the uppercase one.
	for key: String in ProxyUtils.ENV_KEYS:
		assert(exports.contains(StringUtils.format("{}='http://127.0.0.1:10809'", key)))
	# Loopback must stay direct so local dev servers keep working inside bash commands.
	assert(exports.contains(StringUtils.format("NO_PROXY='{}'", BashProcessManager.NO_PROXY_HOSTS)))
	assert(exports.contains(StringUtils.format("no_proxy='{}'", BashProcessManager.NO_PROXY_HOSTS)))
	pass


static func bash_environment_honors_proxy_test() -> void:
	var original := NetworkSetting.get_proxy_address()
	NetworkSetting.save_proxy_address("http://127.0.0.1:65001")
	var process_id := BashProcessManager.start("printf %s \"$HTTPS_PROXY|$NO_PROXY\"")
	var result := await BashProcessManager.async_poll(process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.output.begins_with("http://127.0.0.1:65001|"))
	assert(result.output.contains("127.0.0.1"))
	NetworkSetting.save_proxy_address(original)
	pass


static func grep_skips_dependencies_test() -> void:
	var process_id := BashProcessManager.start("""
tmp=$(mktemp -d) || exit 1
cd "$tmp" || exit 1
trap 'rm -f "source file" .dependency/data; rmdir .dependency; cd ..; rmdir "$tmp"' EXIT
mkdir .dependency || exit 1
printf 'match source\\n' > "source file"
printf 'match dependency\\n' > .dependency/data
grep -rh 'match ' . | grep -v missing
grep match .dependency/data
command grep -rh dependency .
""")
	var result := await BashProcessManager.async_poll(process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.exit_code == 0)
	assert(result.output.strip_edges() == "match source\nmatch dependency\nmatch dependency")
	pass


## Caller exclusions accumulate with the defaults, even when repeated or combined with file globs.
static func grep_combines_exclusions_test() -> void:
	var process_id := BashProcessManager.start("""
tmp=$(mktemp -d) || exit 1
cd "$tmp" || exit 1
trap 'rm -f source.gd notes.txt .dependency/lib.gd "extra dir/test.gd"; rmdir .dependency "extra dir"; cd ..; rmdir "$tmp"' EXIT
mkdir .dependency "extra dir" || exit 1
printf 'match source\\n' > source.gd
printf 'match notes\\n' > notes.txt
printf 'match dependency\\n' > .dependency/lib.gd
printf 'match extra\\n' > "extra dir/test.gd"
grep -rh --exclude-dir=.dependency --exclude-dir="extra dir" --include='*.gd' match . || exit 1
grep -rh match --exclude-dir "extra dir" --include='*.gd' .
""")
	var result := await BashProcessManager.async_poll(process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.exit_code == 0)
	assert(result.output.strip_edges() == "match source\nmatch source")
	pass


static func poll_completed_process_test() -> void:
	var process_id := BashProcessManager.start("printf process-ok")
	assert(process_id.begins_with("p_"))
	assert(process_id.trim_prefix("p_").is_valid_int())
	var result := await BashProcessManager.async_poll(process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.exit_code == 0)
	assert(result.output == "process-ok")
	pass


static func poll_and_kill_running_process_test() -> void:
	var process_id := BashProcessManager.start("sleep 10")
	var running := await BashProcessManager.async_poll(process_id, 100)
	assert(running.status == BashProcessResult.STATUS_RUNNING)
	assert(BashProcessManager.kill(process_id))
	var killed := await BashProcessManager.async_poll(process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(killed.status == BashProcessResult.STATUS_EXITED)
	pass


static func unread_output_is_bounded_test() -> void:
	var command := "head -c 200000 /dev/zero | tr '\\0' x"
	var process_id := BashProcessManager.start(command)
	var result := await BashProcessManager.async_poll(process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.output.to_utf8_buffer().size() <= BashProcessManager.MAX_BUFFERED_OUTPUT_BYTES)
	pass


static func start_cleans_up_expired_finished_processes_test() -> void:
	var expired_process_id := BashProcessManager.start("printf expired")
	var deadline := Time.get_ticks_msec() + TimeUtils.MILLIS_PER_SECOND * 5
	while BashProcessManager.is_running(expired_process_id) and Time.get_ticks_msec() < deadline:
		await Engine.get_main_loop().process_frame
	var expired_process: BashProcess = BashProcessManager.processes.get(expired_process_id)
	assert(expired_process != null)
	expired_process.mutex.lock()
	expired_process.finish_time = Time.get_ticks_msec() - BashProcessManager.FINISH_TIMEOUT
	expired_process.mutex.unlock()

	var next_process_id := BashProcessManager.start("printf next")
	assert(not BashProcessManager.processes.has(expired_process_id))
	var result := await BashProcessManager.async_poll(next_process_id, TimeUtils.MILLIS_PER_SECOND * 5)
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.output == "next")
	pass


static func exited_tool_result_omits_process_metadata_test() -> void:
	var result := BashProcessResult.new(BashProcessResult.STATUS_EXITED, "p_1", 0, "done")
	var tool_result := BashProcessTool.build_result(result)
	assert(tool_result.content == "exit_code: 0\ndone")
	assert(not tool_result.content.contains("status:"))
	assert(not tool_result.content.contains("process_id:"))
	assert(not tool_result.is_error)
	pass


static func running_tool_result_includes_process_id_test() -> void:
	var result := BashProcessResult.new(BashProcessResult.STATUS_RUNNING, "p_2", OSUtils.EXIT_CODE_NOT_STARTED, "working")
	var tool_result := BashProcessTool.build_result(result)
	assert(tool_result.content == "process is still running\nprocess_id: p_2\nworking")
	assert(not tool_result.is_error)
	pass


static func wait_returns_once_process_exits_test() -> void:
	var process_id := BashProcessManager.start("printf done")
	var result := await BashProcessManager.async_wait(process_id, CancelScope.new())
	assert(result.status == BashProcessResult.STATUS_EXITED)
	assert(result.exit_code == 0)
	assert(result.output == "done")
	pass


static func wait_leaves_on_cancel_and_keeps_process_alive_test() -> void:
	var process_id := BashProcessManager.start("sleep 10")
	var scope := CancelScope.new()
	scope.cancel()
	var result := await BashProcessManager.async_wait(process_id, scope)
	assert(result.status == BashProcessResult.STATUS_RUNNING)
	# Cancelling only ends the wait loop: the process of an earlier run is not killed by this scope.
	assert(BashProcessManager.is_running(process_id))
	assert(BashProcessManager.kill(process_id))
	pass


static func wait_times_out_and_keeps_process_alive_test() -> void:
	assert(BashProcessManager.WAIT_TIMEOUT == TimeUtils.MILLIS_PER_MINUTE * 8)
	var process_id := BashProcessManager.start("sleep 10")
	var result := await BashProcessManager.async_wait(process_id, CancelScope.new(), 100)
	assert(result.status == BashProcessResult.STATUS_RUNNING)
	assert(BashProcessManager.is_running(process_id))
	assert(BashProcessManager.kill(process_id))
	pass


static func wait_action_blocks_until_process_exits_test() -> void:
	var process_id := BashProcessManager.start("sleep 0.3; printf waited")
	var tool := BashProcessTool.new()
	var result := await tool.async_execute(null, {
		BashProcessTool.ARG_PROCESS_ID: process_id,
		BashProcessTool.ARG_ACTION: BashProcessTool.ACTION_WAIT,
	}, CancelScope.new())
	assert(result.content == "exit_code: 0\nwaited")
	assert(not result.is_error)
	pass


static func bash_process_bubble_uses_compact_title_test() -> void:
	var entry := ChatEntry.new(ChatEntry.KIND_BASH_TOOL, BashProcessTool.NAME, "poll p_26")
	assert(BashToolBubble.compact_title(entry) == "bash_process  poll p_26")
	pass
