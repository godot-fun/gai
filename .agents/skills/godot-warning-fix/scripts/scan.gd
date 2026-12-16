## Godot 4.8 runner (manifest godot). Use the default manifest Python wrapper to supply the file list and report paths.
## Usage from the repository root
## .dependency/python/python.exe .agents/skills/godot-warning-fix/scripts/scan.py --check
extends SceneTree


class Diagnostic extends RefCounted:
	var file: String
	var line: int
	var code: String
	var message: String

	func _init(_file: String, _line: int, _code: String, _message: String) -> void:
		file = _file
		line = _line
		code = _code
		message = _message
		pass

	static func to_dict(entry: Diagnostic) -> Dictionary[String, Variant]:
		return {"file": entry.file, "line": entry.line, "code": entry.code, "message": entry.message}


class Diagnostics extends Logger:
	var warnings: Array[Diagnostic] = []
	var errors: Array[Diagnostic] = []
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING and function != "GDScript::reload":
			return
		var entry := Diagnostic.new(file, line, code, rationale)
		var entries := warnings if error_type == ERROR_TYPE_WARNING else errors
		mutex.lock()
		entries.append(entry)
		mutex.unlock()
		pass

	func serialize(loaded: int) -> String:
		return JSON.stringify({
			"loaded": loaded,
			"warnings": warnings.map(Diagnostic.to_dict),
			"errors": errors.map(Diagnostic.to_dict),
		})


var diagnostics := Diagnostics.new()


## Install before autoloads compile. Even referencing a project class here can load it too early.
func _init() -> void:
	OS.add_logger(diagnostics)
	pass


func _initialize() -> void:
	scan.call_deferred()
	pass


func scan() -> void:
	var args := OS.get_cmdline_user_args()
	var scripts: Array[Script] = []
	# MemoryManager reads Markdown on a worker during static initialization.
	# Compile the parser on the main thread before loading its callers.
	const MARKDOWN := "res://agent/markdown/MarkdownFrontMatter.gd"
	if FileAccess.file_exists(MARKDOWN):
		scripts.append(load(MARKDOWN))
	var loaded := 0
	for path in FileAccess.get_file_as_string(args[0]).split("\n", false):
		var script := load(path) as Script
		if script != null:
			# Keep scripts alive so shared dependencies compile only once.
			scripts.append(script)
			loaded += 1
		else:
			push_error("Failed to load " + path)
	OS.remove_logger(diagnostics)
	var report := FileAccess.open(args[1], FileAccess.WRITE)
	if report != null:
		report.store_string(diagnostics.serialize(loaded))
		report.close()
	var framework := root.get_node_or_null("GodotFramework")
	if framework != null and framework.has_method("shutdown"):
		framework.get_script().call("shutdown")
	else:
		quit()
	pass
