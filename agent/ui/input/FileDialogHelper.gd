class_name FileDialogHelper
extends Object

## The recent and favorite folders every application FileDialog shares, kept in one JSON file.
##
## Godot keeps both lists in static memory only — [method FileDialog.set_recent_list] and
## [method FileDialog.set_favorite_list] exist because persisting them is the application's job. They
## are read once per process and written back whenever a dialog closes.

const FILE_NAME := "file_dialog_directories.json"

const MAX_RECENT := 12
const MAX_FAVORITE := 6

## Set once the file has fed the engine lists. Re-reading on every [method apply] would throw away the
## favorites and recent folders added in this process, because the file is only written on close.
static var restored := false


## The file itself — both lists under their property names, which is what [JsonUtils] reads and writes.
class Record:
	var recent: Array[String] = []
	var favorite: Array[String] = []


## Reads the file once per process and saves whenever a dialog closes.
static func apply(dialog: FileDialog) -> void:
	if not restored:
		restored = true
		var record := read_file()
		FileDialog.set_recent_list(PackedStringArray(record.recent))
		FileDialog.set_favorite_list(PackedStringArray(record.favorite))
	var visibility_callable := on_dialog_visibility_changed.bind(dialog)
	if not dialog.visibility_changed.is_connected(visibility_callable):
		dialog.visibility_changed.connect(visibility_callable)
	pass


## Hiding a dialog is when its lists are worth keeping — that is when the user stopped editing them.
static func on_dialog_visibility_changed(dialog: FileDialog) -> void:
	if not dialog.visible:
		var record := Record.new()
		record.recent.assign(FileDialog.get_recent_list())
		record.favorite.assign(FileDialog.get_favorite_list())
		save_file(record)
	pass


## The record as stored in the app's machine-local data folder; empty lists when that file is missing or
## unreadable, because a lost convenience record must not keep a dialog from opening.
static func read_file(path := OSUtils.get_app_data_dir(FILE_NAME)) -> Record:
	var record := JsonUtils.json_to_object(FileUtils.read_file_to_string(path), Record) as Record
	if record == null:
		record = Record.new()
	record.recent = collect(PackedStringArray(record.recent), MAX_RECENT)
	record.favorite = collect(PackedStringArray(record.favorite), MAX_FAVORITE)
	return record


## Writes [param record] after the same filtering [method read_file] applies, so the file never holds a
## trailing separator, a repeated folder, or one that no longer exists.
static func save_file(record: Record, path := OSUtils.get_app_data_dir(FILE_NAME)) -> Error:
	record.recent = collect(PackedStringArray(record.recent), MAX_RECENT)
	record.favorite = collect(PackedStringArray(record.favorite), MAX_FAVORITE)
	var error := FileUtils.write_string_to_file(path, JsonUtils.object_to_json(record))
	if error != OK:
		# Only costs the next launch a shorter list, so it must never fail the caller.
		Log.error("file dialog directories save failed path:[{}] error:[{}]", path, error)
	return error


## Existing folders in the given order, normalized, de-duplicated, and capped — a folder deleted since it
## was stored, a blank entry, or a relative path never reaches a dialog list.
static func collect(raw: PackedStringArray, max_count: int) -> Array[String]:
	var directories: Array[String] = []
	for entry: String in raw:
		var path := FileUtils.normalize_path(entry)
		if path.is_empty() or directories.has(path) or not FileUtils.exists(path):
			continue
		directories.append(path)
		if directories.size() >= max_count:
			break
	return directories
