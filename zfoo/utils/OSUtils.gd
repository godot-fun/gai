class_name OSUtils
extends Object

## Subprocess execution. Sync `execute` uses OS.execute; async `async_execute`
## uses OS.execute_with_pipe on the shared worker thread pool and expects UTF-8 output.
## Concurrent async submissions may run in parallel; their start and completion order are not guaranteed.
## Output chunks append to ExecResult.output. Pass `log=false` to silence logs.
## `async_execute` accepts `timeout_millis`, defaulting to one hour; a process that exceeds it is
## killed, appends a `[timeout]` line to ExecResult.output and returns EXIT_CODE_TIMEOUT.
## `cancel_scope` optionally registers the running process for cancellation (see CancelScope).

const EXIT_CODE_NOT_STARTED: int = -1
const EXIT_CODE_TIMEOUT: int = -2

# ----------------------------------------------------------------------------------------------------------------------
# Execution result
class ExecResult:
	var exit_code: int = -1
	var output: StringBuilder = StringBuilder.new()


# ----------------------------------------------------------------------------------------------------------------------
# Public execution API
static func execute(argv: PackedStringArray, should_log: bool = true) -> ExecResult:
	var result := ExecResult.new()
	if argv.is_empty():
		return result

	if should_log:
		Log.info("execute command:{}", JSON.stringify(argv))

	var lines: Array = []
	result.exit_code = OS.execute(argv[0], argv.slice(1), lines, true)
	var builder := StringBuilder.new()
	for line in lines:
		builder.append(str(line))
	append_output(result, builder.build_joined(FileUtils.NEWLINE_LF))
	log_result(argv, result, should_log)
	return result


static func async_execute(argv: PackedStringArray, should_log: bool = true, timeout_millis: int = TimeUtils.MILLIS_PER_HOUR, cancel_scope: CancelScope = null) -> ExecResult:
	var result := ExecResult.new()
	if argv.is_empty():
		return result

	if should_log:
		Log.info("async_execute command:{}", JSON.stringify(argv))

	await ExecutorHelper.async_execute_pooled(run_process.bind(argv, result, timeout_millis, cancel_scope))
	log_result(argv, result, should_log)
	return result


## Starts a long-running process and returns its pid immediately. The shared worker pool continuously
## drains stdout and stderr, printing the captured output only when the process exits with an error.
static func execute_background(argv: PackedStringArray) -> int:
	if argv.is_empty():
		Log.error("failed to start background process: command is empty")
		return 0
	var process := OS.execute_with_pipe(argv[0], argv.slice(1), false)
	if process.is_empty():
		Log.error("failed to start background process command:{}", JSON.stringify(argv))
		return 0
	var pid: int = int(process.get("pid", 0))
	var stdio: FileAccess = process.get("stdio")
	var stderr_pipe: FileAccess = process.get("stderr")
	if pid <= 0:
		close_pipe(stdio)
		close_pipe(stderr_pipe)
		Log.error("failed to start background process command:{}", JSON.stringify(argv))
		return 0
	ExecutorHelper.execute_pooled(func() -> void:
		var result := ExecResult.new()
		var stdout_decoder := Utf8StreamDecoder.new()
		var stderr_decoder := Utf8StreamDecoder.new()
		while OS.is_process_running(pid):
			drain_pipe(result, stdio, false, stdout_decoder)
			drain_pipe(result, stderr_pipe, false, stderr_decoder)
			OS.delay_msec(16)
		drain_pipe(result, stdio, true, stdout_decoder)
		drain_pipe(result, stderr_pipe, true, stderr_decoder)
		close_pipe(stdio)
		close_pipe(stderr_pipe)
		result.exit_code = OS.get_process_exit_code(pid)
		if result.exit_code != 0:
			log_result(argv, result, true)
	)
	return pid


# ----------------------------------------------------------------------------------------------------------------------
# Process lifecycle and async worker
## Kills pid and returns the platform kill error code, logged when the kill fails; a finished or unknown pid is a no-op.
## wait_millis is the grace period for the process to exit, so the pipe tail can still be read after the kill;
## pass 0 when the caller must stay non-blocking. Returns FAILED when the process survives it.
static func kill_process(pid: int, wait_millis: int = 1000) -> int:
	if pid <= 0 or not OS.is_process_running(pid):
		return OK
	if is_windows():
		# OS.kill may leave descendants running, so taskkill handles the whole tree first.
		OS.execute("taskkill.exe", PackedStringArray(["/PID", str(pid), "/T", "/F"]), [], true)
		# The parent can exit while taskkill is walking its children.
		if not OS.is_process_running(pid):
			return OK
	var err := OS.kill(pid)
	if err != OK:
		if not OS.is_process_running(pid):
			return OK
		Log.error("kill process failed pid:[{}] err:[{}]", pid, err)
		return err
	if wait_millis <= 0:
		return OK
	var deadline := Time.get_ticks_msec() + wait_millis
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(16)
	if OS.is_process_running(pid):
		Log.error("kill process failed pid:[{}] err:[{}]", pid, FAILED)
		return FAILED
	return OK


static func run_process(argv: PackedStringArray, result: ExecResult, timeout_millis: int = TimeUtils.MILLIS_PER_HOUR, cancel_scope: CancelScope = null) -> void:
	var proc := OS.execute_with_pipe(argv[0], argv.slice(1), false)
	if proc.is_empty():
		result.exit_code = EXIT_CODE_NOT_STARTED
		return

	var pid: int = int(proc.get("pid", -1))
	# Registered from this worker thread; CancelScope.track is thread-safe.
	if cancel_scope != null:
		cancel_scope.track(func() -> void: kill_process(pid, 0))
	var stdio: FileAccess = proc.get("stdio")
	var stderr_pipe: FileAccess = proc.get("stderr")
	var stdout_decoder := Utf8StreamDecoder.new()
	var stderr_decoder := Utf8StreamDecoder.new()
	var deadline := Time.get_ticks_msec() + timeout_millis
	var timed_out := false

	while pid > 0 and OS.is_process_running(pid):
		drain_pipe(result, stdio, false, stdout_decoder)
		drain_pipe(result, stderr_pipe, false, stderr_decoder)
		if Time.get_ticks_msec() >= deadline:
			timed_out = true
			kill_process(pid)
			break
		OS.delay_msec(16)

	drain_pipe(result, stdio, true, stdout_decoder)
	drain_pipe(result, stderr_pipe, true, stderr_decoder)
	close_pipe(stdio)
	close_pipe(stderr_pipe)

	if timed_out:
		# Marks the timeout inside the captured output, on its own line when there is output already.
		var prefix := FileUtils.NEWLINE_LF if not result.output.is_empty() else StringUtils.EMPTY
		append_output(result, prefix + StringUtils.format("[timeout] process killed after {} ms", timeout_millis))
		result.exit_code = EXIT_CODE_TIMEOUT
	elif pid > 0:
		result.exit_code = OS.get_process_exit_code(pid)
	else:
		result.exit_code = EXIT_CODE_NOT_STARTED
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Pipe decoding and output collection
static func drain_pipe(result: ExecResult, pipe: FileAccess, final: bool, utf8_decoder: Utf8StreamDecoder) -> void:
	if pipe == null or not pipe.is_open():
		return

	while true:
		var chunk := pipe.get_buffer(4096)
		var err := pipe.get_error()
		if chunk.is_empty():
			if final or err != OK:
				break
			return

		append_output(result, utf8_decoder.push(chunk))
		if err != OK:
			break
	if final and utf8_decoder != null:
		append_output(result, utf8_decoder.flush())
	pass


static func append_output(result: ExecResult, text: String) -> void:
	if StringUtils.is_empty(text):
		return
	result.output.append(text)
	pass


static func close_pipe(pipe: FileAccess) -> void:
	if pipe != null and pipe.is_open():
		pipe.close()
	pass


# ----------------------------------------------------------------------------------------------------------------------
static func log_result(argv: PackedStringArray, result: ExecResult, should_log: bool) -> void:
	if not should_log or argv.is_empty():
		return
	var output := result.output.build_string()
	if not output.is_empty():
		Log.info("process output:[{}]", output)
	if result.exit_code == EXIT_CODE_TIMEOUT:
		Log.error("process timed out command:{}", JSON.stringify(argv))
		return
	if result.exit_code == 0:
		Log.info("process finished exit:[{}]", result.exit_code)
		return
	Log.error("process failed exit:[{}] command:{}", result.exit_code, JSON.stringify(argv))
	if result.exit_code < 0:
		Log.error("failed to start process; check runtime exists:[{}]", argv[0])
		return
	if output.is_empty():
		Log.error("no process output")
	pass

static func is_windows() -> bool:
	return OS.get_name().strip_edges().to_lower() == "windows"


static func is_mac() -> bool:
	return OS.get_name().strip_edges().to_lower() == "macos"


static func is_linux() -> bool:
	return OS.get_name().strip_edges().to_lower() == "linux"


static func is_release() -> bool:
	return OS.has_feature("release")


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Copy nonblank text verbatim, preserving leading and trailing whitespace.
static func copy_to_clipboard(text: String) -> void:
	if StringUtils.is_blank(text):
		return
	DisplayServer.clipboard_set(text)
	pass


## This app's data folder outside the app folder itself — `<user data root>/<project name>`, so state
## kept there survives moving or reinstalling the app. Named after the project the way `user://` names
## it, but anchored to the user profile: `%LOCALAPPDATA%` on Windows (deliberately never `APPDATA`,
## which a launcher may repoint at the app folder), `~/Library/Application Support` on macOS, and
## `$XDG_DATA_HOME` / `~/.local/share` elsewhere. Empty [param subdir] returns the folder.
## An empty result means the environment exposes no user profile — never a path relative to the
## working directory.
static func get_app_data_dir(subdir: String = "") -> String:
	var candidates: Array[String] = []
	if is_windows():
		var profile := OS.get_environment("USERPROFILE")
		candidates = [OS.get_environment("LOCALAPPDATA"), profile.path_join("AppData/Local")]
	elif is_mac():
		candidates = [OS.get_environment("HOME").path_join("Library/Application Support")]
	else:
		var home := OS.get_environment("HOME")
		candidates = [OS.get_environment("XDG_DATA_HOME"), home.path_join(".local/share")]
	var root := StringUtils.EMPTY
	for candidate: String in candidates:
		var candidate_path := FileUtils.normalize_path(candidate)
		if candidate_path.is_absolute_path():
			root = candidate_path
			break
	if root.is_empty():
		return StringUtils.EMPTY
	var app_name := str(ProjectSettings.get_setting("application/config/name", "gai"))
	var dir := root.path_join(FileUtils.sanitize_filename(app_name))
	var path := subdir.strip_edges()
	return dir if path.is_empty() else dir.path_join(path)


## Returns whether local system settings identify mainland China as the country or region.
static func is_china() -> bool:
	var raw_locale := OS.get_locale()
	if StringUtils.is_blank(raw_locale):
		for key in ["LC_ALL", "LC_MESSAGES", "LANG"]:
			raw_locale = OS.get_environment(key)
			if StringUtils.is_not_blank(raw_locale):
				break
	var locale := TranslationServer.standardize_locale(raw_locale.get_slice(".", 0))
	var parts := locale.split("_")
	if parts.has("CN"):
		return true
	for part in parts:
		if part.length() == 2 and part.to_upper() == part and part != "ZH":
			return false
	var time_zone := Time.get_time_zone_from_system()
	var time_zone_name := str(time_zone.get("name", "")).strip_edges().to_lower()
	if time_zone_name in ["asia/shanghai", "asia/chongqing", "asia/chungking", "asia/harbin", "asia/urumqi", "asia/beijing", "prc", "china standard time", "中国标准时间"]:
		return true
	return parts.has("zh") and int(time_zone.get("bias", 0)) == 8 * 60


static func godot_version() -> String:
	var version_info := Engine.get_version_info()
	var version_text := str(version_info.get("string", ""))
	if StringUtils.is_not_blank(version_text):
		return version_text
	return StringUtils.format("{}.{}.{}", version_info.get("major", 0), version_info.get("minor", 0), version_info.get("patch", 0))

static func build_shell_argv(command: String) -> PackedStringArray:
	if is_windows():
		return PackedStringArray(["cmd.exe", "/c", "chcp 65001 >nul && " + command])
	return PackedStringArray(["/bin/sh", "-c", command])


# ----------------------------------------------------------------------------------------------------------------------
## Splits a command line into argv without any shell: quotes group one argument and are dropped,
## spaces and tabs separate arguments. Empty quoted arguments are ignored.
## Example: split_command_line("git --git-dir \"C:/a b\" add -A") -> ["git", "--git-dir", "C:/a b", "add", "-A"]
static func split_command_line(command: String) -> PackedStringArray:
	const QUOTES: PackedStringArray = ["\"", "'"]

	var argv := PackedStringArray()
	var current := StringUtils.EMPTY
	var quote := StringUtils.EMPTY
	for index in command.length():
		var character := command[index]
		if quote.is_empty():
			if QUOTES.has(character):
				quote = character
				continue
			if character == StringUtils.SPACE or character == StringUtils.TAB_ASCII:
				if not current.is_empty():
					argv.append(current)
					current = StringUtils.EMPTY
				continue
		elif character == quote:
			quote = StringUtils.EMPTY
			continue
		current += character
	if not current.is_empty():
		argv.append(current)
	return argv


# ----------------------------------------------------------------------------------------------------------------------
## Returns the value of [param flag] on the current command line, or empty when it is absent.
## Both `--flag value` and `--flag=value` work; args after `--` (OS.get_cmdline_user_args) win over
## engine args. Example: `godot --path . -- --data-dir C:/gai` -> get_cmdline_arg_value("--data-dir")
static func get_cmdline_arg_value(flag: String) -> String:
	var user_value := parse_cmdline_arg_value(OS.get_cmdline_user_args(), flag)
	return user_value if not user_value.is_empty() else parse_cmdline_arg_value(OS.get_cmdline_args(), flag)


## Extracts the value of [param flag] from [param args]; see [method get_cmdline_arg_value].
static func parse_cmdline_arg_value(args: PackedStringArray, flag: String) -> String:
	if StringUtils.is_blank(flag):
		return StringUtils.EMPTY
	for i in args.size():
		var arg := args[i]
		if arg == flag:
			return args[i + 1].strip_edges() if i + 1 < args.size() else StringUtils.EMPTY
		if arg.begins_with(flag + "="):
			return arg.substr(flag.length() + 1).strip_edges()
	return StringUtils.EMPTY
