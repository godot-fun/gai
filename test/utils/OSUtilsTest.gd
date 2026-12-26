static func OSUtils_is_windows_test() -> void:
	assert(OSUtils.is_windows() == (OS.get_name().strip_edges().to_lower() == "windows"))
	pass


static func OSUtils_is_mac_test() -> void:
	assert(OSUtils.is_mac() == (OS.get_name().strip_edges().to_lower() == "macos"))
	pass


static func OSUtils_is_linux_test() -> void:
	assert(OSUtils.is_linux() == (OS.get_name().strip_edges().to_lower() == "linux"))
	pass


static func OSUtils_is_release_test() -> void:
	assert(OSUtils.is_release() == (not OS.is_debug_build()))
	pass


static func OSUtils_is_headless_test() -> void:
	assert(OSUtils.is_headless() == (DisplayServer.get_name() == "headless"))
	pass


static func OSUtils_get_physical_memory_bytes_test() -> void:
	assert(OSUtils.get_physical_memory_bytes() == int(OS.get_memory_info().get("physical", 0)))
	assert(OSUtils.get_physical_memory_bytes() >= 0)
	pass


## The folder is either a usable one under the user profile or nothing at all — never a path relative
## to the working directory, which an unset environment variable would otherwise produce.
static func OSUtils_get_app_data_dir_test() -> void:
	var dir := OSUtils.get_app_data_dir()
	if StringUtils.is_blank(dir):
		# No user profile in this environment: there is nothing left to check.
		return
	assert(dir.is_absolute_path())
	assert(not dir.contains("\\"))
	# Named after the project, the way `user://` names it, and sub paths hang off it.
	var app_name := str(ProjectSettings.get_setting("application/config/name", "gai"))
	assert(dir.get_file() == FileUtils.sanitize_filename(app_name))
	assert(OSUtils.get_app_data_dir("record.json") == dir.path_join("record.json"))
	pass


static func OSUtils_is_china_test() -> void:
	assert(typeof(OSUtils.is_china()) == TYPE_BOOL)
	pass


static func OSUtils_godot_version_test() -> void:
	assert(StringUtils.is_not_blank(OSUtils.godot_version()))
	pass


static func OSUtils_build_shell_argv_test() -> void:
	var argv := OSUtils.build_shell_argv("echo hello")
	if OSUtils.is_windows():
		assert(argv == PackedStringArray(["cmd.exe", "/c", "chcp 65001 >nul && echo hello"]))
	else:
		assert(argv == PackedStringArray(["/bin/sh", "-c", "echo hello"]))
	pass


static func OSUtils_split_command_line_test() -> void:
	assert(OSUtils.split_command_line("git add -A") == PackedStringArray(["git", "add", "-A"]))
	assert(OSUtils.split_command_line("  git   add -A  ") == PackedStringArray(["git", "add", "-A"]))
	assert(OSUtils.split_command_line("git\tadd\t-A") == PackedStringArray(["git", "add", "-A"]))
	assert(OSUtils.split_command_line("") == PackedStringArray())
	assert(OSUtils.split_command_line("   ") == PackedStringArray())
	pass


static func OSUtils_split_command_line_quotes_test() -> void:
	var argv := OSUtils.split_command_line("git --git-dir \"C:/has space/.gai/checkpoints\" add -A")
	assert(argv == PackedStringArray(["git", "--git-dir", "C:/has space/.gai/checkpoints", "add", "-A"]))
	assert(OSUtils.split_command_line("type \"C:/中文 目录/fixture.txt\"") == PackedStringArray(["type", "C:/中文 目录/fixture.txt"]))
	assert(OSUtils.split_command_line("git commit -m 'two words'") == PackedStringArray(["git", "commit", "-m", "two words"]))
	assert(OSUtils.split_command_line("git log \"a'b\"") == PackedStringArray(["git", "log", "a'b"]))
	# Quotes only group arguments; an empty quoted argument is dropped.
	assert(OSUtils.split_command_line("git log \"\"") == PackedStringArray(["git", "log"]))
	pass


static func OSUtils_parse_cmdline_arg_value_test() -> void:
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(), "--data-dir") == "")
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(["--path", "."]), "--data-dir") == "")
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(["--data-dir", "D:/gai"]), "--data-dir") == "D:/gai")
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(["--data-dir=D:/gai"]), "--data-dir") == "D:/gai")
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(["--data-dir", " D:/gai "]), "--data-dir") == "D:/gai")
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(["--data-dir"]), "--data-dir") == "")
	assert(OSUtils.parse_cmdline_arg_value(PackedStringArray(["--data-dir", "D:/gai"]), "") == "")
	pass


static func OSUtils_get_cmdline_arg_value_test() -> void:
	# The runner passes no --gai-unused-flag, so an unused flag resolves to empty.
	assert(OSUtils.get_cmdline_arg_value("--gai-unused-flag") == "")
	pass


static func OSUtils_split_command_line_execute_test() -> void:
	var command := "cmd.exe /c echo OSUtilsSplitHello" if OSUtils.is_windows() else "/bin/sh -c 'echo OSUtilsSplitHello'"
	var result := await OSUtils.async_execute(OSUtils.split_command_line(command), false)
	assert(result.exit_code == 0)
	assert(result.output.build_string().contains("OSUtilsSplitHello"))
	pass


static func OSUtils_empty_argv_test() -> void:
	var result := await OSUtils.async_execute(PackedStringArray(), false)
	assert(result.exit_code == -1)
	assert(result.output.is_empty())
	pass


static func OSUtils_execute_test() -> void:
	var result := OSUtils.execute(echo_argv("OSUtilsSyncHello"), false)
	assert(result.exit_code == 0)
	assert(result.output.build_string().contains("OSUtilsSyncHello"))
	pass


static func OSUtils_echo_test() -> void:
	var result := await OSUtils.async_execute(echo_argv("OSUtilsTestHello"), false)
	assert(result.exit_code == 0)
	assert(result.output.build_string().contains("OSUtilsTestHello"))
	pass


static func OSUtils_background_process_test() -> void:
	var pid := OSUtils.execute_background(echo_argv("OSUtilsBackgroundHello"))
	assert(pid > 0)
	var deadline := Time.get_ticks_msec() + 5000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		await ThreadUtils.async_sleep(50)
	await ThreadUtils.async_sleep(100)
	assert(not OS.is_process_running(pid))
	pass


static func OSUtils_chinese_async_output_test() -> void:
	var result := await OSUtils.async_execute(OSUtils.build_shell_argv(utf8_fixture_command()), false)
	assert(result.exit_code == 0)
	var output := result.output.build_string()
	assert(output.contains("OSUtils中文测试"))
	pass


static func OSUtils_chinese_folder_path_test() -> void:
	var root := ProjectSettings.globalize_path("user://OSUtils_中文目录_" + str(TimeUtils.now()) + "_" + str(randi()))
	var file_path := root.path_join("fixture.txt")
	assert(DirAccess.make_dir_recursive_absolute(root) == OK)
	assert(FileUtils.write_string_to_file(file_path, "OSUtilsChinesePathHello") == OK)
	var result := await OSUtils.async_execute(chinese_path_argv(file_path), false)
	var removed := FileUtils.delete_file_or_directory(root)
	assert(result.exit_code == 0)
	assert(removed == OK)
	pass


static func OSUtils_multiline_output_test() -> void:
	var result := await OSUtils.async_execute(multiline_argv(), false)
	assert(result.exit_code == 0)
	var text := FileUtils.normalize_line_endings_to_lf(result.output.build_string())
	var lines := text.split("\n", false)
	assert(lines.size() >= 3)
	assert(text.contains("OSUtilsLine1"))
	assert(text.contains("OSUtilsLine2"))
	assert(text.contains("OSUtilsLine3"))
	pass


static func OSUtils_command_not_found_test() -> void:
	var result := await OSUtils.async_execute(command_not_found_argv(), false)
	assert(result.exit_code != 0)
	pass


static func OSUtils_timeout_test() -> void:
	var start := Time.get_ticks_msec()
	var result := await OSUtils.async_execute(sleep_argv(15), false, 500)
	assert(result.exit_code == OSUtils.EXIT_CODE_TIMEOUT)
	assert(result.output.build_string().contains("[timeout]"))
	assert(Time.get_ticks_msec() - start < 10000)
	pass


static func OSUtils_timeout_not_reached_test() -> void:
	var result := await OSUtils.async_execute(echo_argv("OSUtilsTimeoutHello"), false, 10000)
	assert(result.exit_code == 0)
	var output := result.output.build_string()
	assert(output.contains("OSUtilsTimeoutHello"))
	assert(not output.contains("[timeout]"))
	pass


static func OSUtils_kill_process_no_process_test() -> void:
	# An unknown pid is a no-op, so the OS.kill error code path is not reached.
	assert(OSUtils.kill_process(-1, 0) == OK)
	assert(OSUtils.kill_process(0, 0) == OK)
	assert(OSUtils.kill_process(0) == OK)
	pass


static func OSUtils_cancel_scope_stops_its_process_test() -> void:
	var scope := CancelScope.new()
	var state := {"finished": false, "exit_code": 0}
	gdf.callable_deferred(func() -> void:
		var result := await OSUtils.async_execute(sleep_argv(15), false, TimeUtils.MILLIS_PER_HOUR, scope)
		state.exit_code = result.exit_code
		state.finished = true
	)
	await ThreadUtils.async_sleep(500)
	assert(not state.finished)
	scope.cancel()
	var deadline := Time.get_ticks_msec() + 5000
	while not state.finished and Time.get_ticks_msec() < deadline:
		await ThreadUtils.async_sleep(50)
	assert(state.finished)
	assert(state.exit_code != 0)
	pass


static func OSUtils_cancel_scope_leaves_other_process_test() -> void:
	# Cancelling an unrelated scope must not touch a process registered in another scope — this is
	# Cancellation must remain scoped to the process registered with that CancelScope.
	var scope_a := CancelScope.new()
	var scope_b := CancelScope.new()
	var state := {"finished": false}
	gdf.callable_deferred(func() -> void:
		await OSUtils.async_execute(sleep_argv(15), false, TimeUtils.MILLIS_PER_HOUR, scope_a)
		state.finished = true
	)
	await ThreadUtils.async_sleep(500)
	assert(not state.finished)
	scope_b.cancel()
	await ThreadUtils.async_sleep(800)
	assert(not state.finished)
	scope_a.cancel()
	var deadline := Time.get_ticks_msec() + 5000
	while not state.finished and Time.get_ticks_msec() < deadline:
		await ThreadUtils.async_sleep(50)
	assert(state.finished)
	pass


static func utf8_fixture_command() -> String:
	if OSUtils.is_windows():
		return r"type test\asset\Utf8OutputFixture.txt"
	return "cat test/asset/Utf8OutputFixture.txt"


static func command_not_found_argv() -> PackedStringArray:
	if OSUtils.is_windows():
		return PackedStringArray(["cmd", "/c", "__godot_osutils_missing_executable__"])
	return PackedStringArray(["sh", "-c", "__godot_osutils_missing_executable__"])


static func chinese_path_argv(file_path: String) -> PackedStringArray:
	if OSUtils.is_windows():
		var escaped_path := file_path.replace("'", "''")
		var script := "$content = Get-Content -LiteralPath '" + escaped_path + "' -Raw; if ($content -ceq 'OSUtilsChinesePathHello') { exit 0 } else { exit 1 }"
		return PackedStringArray(["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", script])
	return PackedStringArray(["grep", "-F", "OSUtilsChinesePathHello", file_path])


static func multiline_argv() -> PackedStringArray:
	if OSUtils.is_windows():
		return PackedStringArray(["cmd", "/c", "echo OSUtilsLine1& echo OSUtilsLine2& echo OSUtilsLine3"])
	return PackedStringArray(["sh", "-c", "echo OSUtilsLine1; echo OSUtilsLine2; echo OSUtilsLine3"])


static func echo_argv(text: String) -> PackedStringArray:
	if OSUtils.is_windows():
		return PackedStringArray(["cmd", "/c", "echo " + text])
	return PackedStringArray(["sh", "-c", "echo " + text])


static func sleep_argv(seconds: int) -> PackedStringArray:
	if OSUtils.is_windows():
		return PackedStringArray(["cmd", "/c", "ping -n " + str(seconds + 1) + " 127.0.0.1 > nul"])
	return PackedStringArray(["sleep", str(seconds)])
