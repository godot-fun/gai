class_name FileUtils
extends Object

# ---------------------------------------------------------------------------
# Constants — byte/bit units and line endings
# ---------------------------------------------------------------------------

# Bytes
const ONE_BYTE: int = 1
const BYTES_PER_KB: int = 1024
const BYTES_PER_MB: int = BYTES_PER_KB * 1024
const BYTES_PER_GB: int = BYTES_PER_MB * 1024

# Bits
const BITS_PER_BYTE: int = 8
const BITS_PER_KB: int = BYTES_PER_KB * 8
const BITS_PER_MB: int = BYTES_PER_MB * 8
const BITS_PER_GB: int = BYTES_PER_GB * 8

# Line endings (text files)
const NEWLINE_LF: String = "\n"
const NEWLINE_CR: String = "\r"
const NEWLINE_CRLF: String = "\r\n"


## Converts a byte count to a human-readable binary size using B, KiB, MiB, GiB, and larger units.
static func humanize_bytes(bytes: int) -> String:
	var size := float(maxi(bytes, 0))
	var units: Array[String] = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
	var unit_index := 0
	while size >= float(BYTES_PER_KB) and unit_index < units.size() - 1:
		size /= float(BYTES_PER_KB)
		unit_index += 1
	if unit_index == 0:
		return StringUtils.format("{} {}", int(size), units[unit_index])
	return "%.2f %s" % [size, units[unit_index]]


# ---------------------------------------------------------------------------
# Line endings
# ---------------------------------------------------------------------------

static func normalize_line_endings_to_lf(s: String) -> String:
	return s.replace(NEWLINE_CRLF, NEWLINE_LF).replace(NEWLINE_CR, NEWLINE_LF)


static func count_lines(text: String) -> int:
	if text.is_empty():
		return 0
	return text.count(NEWLINE_LF) + (0 if text.ends_with(NEWLINE_LF) else 1)


# ---------------------------------------------------------------------------
# Project root
# ---------------------------------------------------------------------------

## Returns the absolute path to the folder containing project.godot.
static func get_project_root_path() -> String:
	var dir := ProjectSettings.globalize_path("res://")
	for _i in range(8):
		if FileAccess.file_exists(dir.path_join("project.godot")):
			return dir
		var parent := dir.get_base_dir()
		if parent == dir:
			break
		dir = parent
	return ProjectSettings.globalize_path("res://")


## Returns a simplified absolute resource path or normalized filesystem path.
## Display casing is preserved; Windows case-insensitive comparison belongs to the caller.
static func normalize_path(path: String) -> String:
	var normalized := path.strip_edges()
	if normalized.is_empty():
		return StringUtils.EMPTY
	if normalized.begins_with("res://") or normalized.begins_with("user://"):
		normalized = ProjectSettings.globalize_path(normalized)
	return normalized.replace("\\", "/").simplify_path()


## Returns whether [param text] contains [param path] as a path string.
## Path separators are treated equivalently, path edges are trimmed, and Windows matching ignores case.
## This is a lexical text check; it does not resolve relative paths or access the filesystem.
static func text_contains_path(text: String, path: String) -> bool:
	if StringUtils.is_blank(text) or StringUtils.is_blank(path):
		return false
	var normalized_text := text.replace("\\", "/")
	var normalized_path := path.strip_edges().replace("\\", "/")
	if OSUtils.is_windows():
		normalized_text = normalized_text.to_lower()
		normalized_path = normalized_path.to_lower()
	return normalized_text.contains(normalized_path)


## Returns whether [param path] is [param base_path] itself or one of its descendants.
## Paths are simplified before comparison; Windows comparisons are case-insensitive.
## This is a lexical check and does not resolve symbolic links or directory junctions.
static func is_relative_to(path: String, base_path: String) -> bool:
	if StringUtils.is_blank(path) or StringUtils.is_blank(base_path):
		return false
	var current := normalize_path(path)
	var base := normalize_path(base_path)
	if OSUtils.is_windows():
		current = current.to_lower()
		base = base.to_lower()
	while true:
		if current == base:
			return true
		var next := current.get_base_dir()
		if next == current:
			return false
		current = next
	return false


## Returns whether both paths are the same spelled location — `C:/a/b`, `c:\a\b\` and `C:/a/./b`
## match. This is a lexical test like [method is_relative_to]: it compares simplified strings, so it
## resolves neither symbolic links nor hard links and cannot see that macOS is usually case-insensitive.
## A blank path never matches, so callers can compare an unresolved value without a guard first.
static func is_same_path(path: String, other_path: String) -> bool:
	return is_relative_to(path, other_path) and is_relative_to(other_path, path)


## Returns whether [param path] points to an existing file or directory.
static func exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


## Copies a file or directory from [param source] to [param target].
## Directories are copied recursively and cannot be copied into themselves.
static func copy(source: String, target: String) -> Error:
	var normalized_source := normalize_path(source)
	var normalized_target := normalize_path(target)
	if DirAccess.dir_exists_absolute(normalized_source):
		if is_relative_to(normalized_target, normalized_source):
			return ERR_INVALID_PARAMETER
		var make_error := DirAccess.make_dir_recursive_absolute(normalized_target)
		if make_error != OK:
			return make_error
		var directory := DirAccess.open(normalized_source)
		if directory == null:
			return DirAccess.get_open_error()
		for file_name in directory.get_files():
			var copy_error := DirAccess.copy_absolute(normalized_source.path_join(file_name), normalized_target.path_join(file_name))
			if copy_error != OK:
				return copy_error
		for directory_name in directory.get_directories():
			var copy_error := copy(normalized_source.path_join(directory_name), normalized_target.path_join(directory_name))
			if copy_error != OK:
				return copy_error
		return OK
	if not FileAccess.file_exists(normalized_source):
		return ERR_FILE_NOT_FOUND
	return DirAccess.copy_absolute(normalized_source, normalized_target)


# ---------------------------------------------------------------------------
# File read / write / delete
# ---------------------------------------------------------------------------

## Converts `user://` / `res://` to an absolute path and creates the parent directory.
## Returns the absolute path, or empty string if the parent directory cannot be created.
static func globalize_writable_path(path: String) -> String:
	var absolute := path
	if path.begins_with("user://") or path.begins_with("res://"):
		absolute = ProjectSettings.globalize_path(path)
	var dir := absolute.get_base_dir()
	if not dir.is_empty() and not DirAccess.dir_exists_absolute(dir):
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			return StringUtils.EMPTY
	return absolute


## Opens a file or directory with the operating system's default application.
## If a file has no associated application, opens its containing folder instead.
static func open_file(path: String) -> int:
	var normalized := normalize_path(path)
	if normalized.is_empty():
		return ERR_FILE_NOT_FOUND
	if DirAccess.dir_exists_absolute(normalized):
		return OS.shell_open(normalized)
	if not FileAccess.file_exists(normalized):
		return ERR_FILE_NOT_FOUND
	var error := OS.shell_open(normalized)
	if error == OK:
		return OK
	var folder_path := normalized.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder_path):
		return error
	return OS.shell_open(folder_path)

## Writes [param content] to [param path], creating parent directories when needed.
## Returns [constant OK] on success or the first filesystem error encountered.
static func write_string_to_file(path: String, content: String) -> Error:
	var absolute := globalize_writable_path(path)
	if absolute.is_empty():
		return ERR_CANT_CREATE
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(content)
	var error := file.get_error()
	file = null
	return error


## Writes [param bytes] to [param path], creating parent directories when needed.
static func write_byte_array_to_file(path: String, bytes: PackedByteArray) -> Error:
	var absolute := globalize_writable_path(path)
	if absolute.is_empty():
		return ERR_CANT_CREATE
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	var error := file.get_error()
	file = null
	return error


static func read_file_to_string(filePath: String) -> String:
	if not FileAccess.file_exists(filePath):
		return StringUtils.EMPTY
	var bytes := read_file_to_byte_array(filePath)
	if bytes.is_empty():
		return StringUtils.EMPTY
	# Avoid get_as_text() — NUL bytes log "Unexpected NUL character" and become U+FFFD.
	if bytes.find(0) >= 0:
		return StringUtils.EMPTY
	var text := bytes.get_string_from_utf8()
	if text.is_empty() and bytes.size() > 0:
		return StringUtils.EMPTY
	return text


static func read_file_to_byte_array(filePath: String) -> PackedByteArray:
	# make sure our file exists on users system
	if !FileAccess.file_exists(filePath):
		return PackedByteArray()

	# allow reading only for file
	var file := FileAccess.open(filePath, FileAccess.READ)

	var buffer := file.get_buffer(file.get_length())
	file = null
	return buffer


## Reads a text file as packed lines; empty for missing, binary, or non-UTF-8 files.
static func read_file_to_lines(abs_path: String, allow_empty: bool = false) -> PackedStringArray:
	var text := read_file_to_string(abs_path)
	if text.is_empty():
		return PackedStringArray()
	return text.split(NEWLINE_LF, allow_empty)


## Deletes [param path] — a file, or a directory with everything inside it.
## Directories are removed recursively without following directory links,
## so a link is unlinked instead of emptying the folder it points at.
## Returns [constant OK] on success or the first filesystem error encountered.
static func delete_file_or_directory(path: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		var dir := DirAccess.open(path)
		if dir == null:
			return DirAccess.get_open_error()
		for file_name in dir.get_files():
			var file_error := delete_file_or_directory(path.path_join(file_name))
			if file_error != OK:
				return file_error
		for directory_name in dir.get_directories():
			var directory_path := path.path_join(directory_name)
			if dir.is_link(directory_name):
				var link_error := DirAccess.remove_absolute(directory_path)
				if link_error != OK:
					return link_error
				continue
			var directory_error := delete_file_or_directory(directory_path)
			if directory_error != OK:
				return directory_error
		dir = null
		return DirAccess.remove_absolute(path)
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	# Git marks loose objects read-only on Windows.
	var read_only_error := FileAccess.set_read_only_attribute(path, false)
	if read_only_error != OK:
		return read_only_error
	return DirAccess.remove_absolute(path)


# ---------------------------------------------------------------------------
# Directory listing
# ---------------------------------------------------------------------------

# Returns absolute paths of all files in the given folder.
# Set recursive to true to include files in subfolders.
static func get_all_files_in_folder(folderPath: String, recursive: bool = false) -> Array[String]:
	var files: Array[String] = []
	var dir := DirAccess.open(folderPath)
	if dir == null:
		return files

	for file_name in dir.get_files():
		files.append(folderPath.path_join(file_name))

	if recursive:
		for dir_name in dir.get_directories():
			files.append_array(get_all_files_in_folder(folderPath.path_join(dir_name), true))

	return files


# Returns absolute paths of subdirectories in the given folder.
# Set recursive to true to include nested subdirectories (not the root folder itself).
static func get_all_directories_in_folder(folderPath: String, recursive: bool = false) -> Array[String]:
	var dirs: Array[String] = []
	var dir := DirAccess.open(folderPath)
	if dir == null:
		return dirs
	for dir_name in dir.get_directories():
		var abs_folder := folderPath.path_join(dir_name)
		dirs.append(abs_folder)
		if recursive:
			dirs.append_array(get_all_directories_in_folder(abs_folder, true))
	return dirs


# ---------------------------------------------------------------------------
# Folder queries
# ---------------------------------------------------------------------------


## Recursive file count and summed size of the folder [param path]; a missing folder yields `(0, 0)`.
## [code]key[/code] is the file count, [code]value[/code] the size in bytes.
static func get_file_count_and_size(path: String) -> PairInt:
	var files := get_all_files_in_folder(path, true)
	var bytes := 0
	for file_path in files:
		bytes += FileAccess.get_size(file_path)
	return PairInt.new(files.size(), bytes)


# ---------------------------------------------------------------------------
# Folder file queries
# ---------------------------------------------------------------------------

# Returns the absolute path of the newest file in folderPath (non-recursive).
static func get_newest_file_in_folder(folder_path: String) -> String:
	if not DirAccess.dir_exists_absolute(folder_path):
		return ""

	var newest_path := ""
	var newest_time := -1
	for file_path in get_all_files_in_folder(folder_path, false):
		var modified := FileAccess.get_modified_time(file_path)
		if modified > newest_time:
			newest_time = modified
			newest_path = file_path
	return newest_path


## When [param folder_path] exceeds [param max_bytes], deletes the oldest files until its size is
## no larger than [param max_bytes] multiplied by [param target_ratio].
## Non-recursive. Safe to run on a worker thread (file IO only).
static func cleanup_cache_folder(folder_path: String, max_bytes: int, target_ratio: float = 0.8) -> void:
	if max_bytes < 0 or not DirAccess.dir_exists_absolute(folder_path):
		return
	var cache_files := get_all_files_in_folder(folder_path)
	var total_bytes := 0
	for file_path in cache_files:
		total_bytes += FileAccess.get_size(file_path)
	if total_bytes <= max_bytes:
		return
	var target_bytes := int(float(max_bytes) * clampf(target_ratio, 0.0, 1.0))
	cache_files.sort_custom(func(left: String, right: String) -> bool:
		var left_modified := FileAccess.get_modified_time(left)
		var right_modified := FileAccess.get_modified_time(right)
		return left_modified < right_modified if left_modified != right_modified else left < right
	)
	for file_path in cache_files:
		var file_size := FileAccess.get_size(file_path)
		if DirAccess.remove_absolute(file_path) == OK:
			total_bytes -= file_size
		if total_bytes <= target_bytes:
			break
	pass


# ---------------------------------------------------------------------------
# Filename sanitization
# ---------------------------------------------------------------------------

## Returns whether [param file_name] is a single non-empty file or directory name
## without path separators or characters rejected by Windows filesystems.
static func is_valid_file_name(file_name: String) -> bool:
	var trimmed := file_name.strip_edges()
	if trimmed.is_empty() or trimmed == "." or trimmed == "..":
		return false
	for invalid in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		if invalid in trimmed:
			return false
	return true


# Convert a string into a valid filename using underscores as separators.
# aa bb cc dd -> aa_bb_cc
static func sanitize_filename(name: String) -> String:
	var regex := RegEx.new()

	# Replace all non-alphanumeric characters with '_'
	regex.compile("[^a-zA-Z0-9_-]")

	var result := regex.sub(name, "_", true)

	regex.compile("_+")
	result = regex.sub(result, "_", true)

	result = result.strip_edges()
	result = result.trim_prefix("_")
	result = result.trim_suffix("_")

	if StringUtils.is_blank(result):
		result = "unnamed"

	return result
