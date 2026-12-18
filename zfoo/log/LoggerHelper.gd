class_name LoggerHelper
extends Object

## Absolute path of the log file this process writes: Godot's default `{user_data}/logs/godot.log`, or the
## `-- --log-file <path>` user arg resolved once in [method init].
static var LOG_FILE_PATH: String = OS.get_user_data_dir() + "/logs/godot.log"

static func init() -> void:
	var configured_log_file := FileUtils.globalize_writable_path(OSUtils.parse_cmdline_arg_value(OS.get_cmdline_user_args(), "--log-file"))
	if !StringUtils.is_blank(configured_log_file):
		LOG_FILE_PATH = configured_log_file
	if OS.has_feature("android"):
		var file_logger := FileLogger.new()
		if file_logger.is_writable():
			OS.add_logger(file_logger)
		else:
			OS.add_logger(ConsoleLogger.new())
			printerr("Cannot open log file: ", LOG_FILE_PATH)
	else:
		OS.add_logger(ConsoleLogger.new())
	# Reported in both builds so the resolved location is visible at startup.
	Log.info("log file:[{}]", LOG_FILE_PATH)
	pass


@warning_ignore("unused_parameter")
static func log_format_error_message(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> String:
	# Match Godot console-like format as much as possible.
	var first_line := ""
	if !StringUtils.is_blank(code):
		first_line = StringUtils.format("{} [ERROR] - Caused by: {}", TimeUtils.date(), code)
	elif !StringUtils.is_blank(rationale):
		first_line = StringUtils.format("{} [ERROR] - Caused by: {}", TimeUtils.date(), rationale)
	else:
		first_line = StringUtils.format("{} [ERROR] - (no details)", TimeUtils.date())

	var builder := StringBuilder.new()
	builder.append(first_line)
	if script_backtraces != null and script_backtraces.size() > 0:
		for bt in script_backtraces:
			var part := str(bt)
			if StringUtils.is_blank(part):
				continue
			builder.append(StringUtils.format("at {}", part))
	gdf.events.log_error.emit()
	return builder.build_joined(FileUtils.NEWLINE_LF)



static func tail_log(line_count: int = 128) -> String:
	const CHUNK_SIZE := 4096

	if not FileAccess.file_exists(LOG_FILE_PATH):
		return StringUtils.format("Log file not found:[{}]", LOG_FILE_PATH)

	var file := FileAccess.open(LOG_FILE_PATH, FileAccess.READ)
	if file == null:
		return StringUtils.format("Failed to open log file:[{}]", LOG_FILE_PATH)

	var file_len := file.get_length()
	var pos := file_len
	var chunks: Array[String] = []
	var newlines := 0

	while pos > 0 and newlines <= line_count:
		var start := maxi(0, pos - CHUNK_SIZE)
		var read_len := pos - start
		file.seek(start)
		var bytes := file.get_buffer(read_len)
		var chunk := bytes.get_string_from_utf8()
		chunks.append(chunk)
		newlines += chunk.count(FileUtils.NEWLINE_LF) + chunk.count(FileUtils.NEWLINE_CR)
		pos = start

	file.close()

	chunks.reverse()
	var builder := StringBuilder.new()
	for chunk: String in chunks:
		builder.append(chunk)
	var collected := FileUtils.normalize_line_endings_to_lf(builder.build_string())
	var lines := collected.split(FileUtils.NEWLINE_LF, false)
	if lines.size() > line_count:
		lines = lines.slice(lines.size() - line_count, lines.size())

	var tail_text := FileUtils.NEWLINE_LF.join(lines)
	return tail_text
