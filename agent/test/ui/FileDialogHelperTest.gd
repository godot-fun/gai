## Unit tests for [FileDialogHelper]'s shared folder record. Loaded with the other UI scripts by
## [code]agent/test/ui/UiTest.tscn[/code] ([UnitTest]).

## A throwaway file for the read and write tests, so a run never rewrites the user's picker.
const TEST_FILE := "user://file_dialog_directories_test.json"

## The record sits where the app keeps its machine-local files, not inside the app folder.
func FileDialogHelper_path_test() -> void:
	assert(record_path().get_file() == FileDialogHelper.FILE_NAME)
	assert(record_path() == OSUtils.get_app_data_dir(FileDialogHelper.FILE_NAME))
	pass


## What is written is what is read: both lists, under the record's own property names.
func FileDialogHelper_round_trip_test() -> void:
	var snapshot := snapshot_state()
	var app_dir := Workspace.get_app_dir()
	var record := FileDialogHelper.Record.new()
	record.recent.assign([app_dir, app_dir.path_join("agent")])
	record.favorite.assign([app_dir.path_join("zfoo")])
	assert(FileDialogHelper.save_file(record, TEST_FILE) == OK)

	var reloaded := FileDialogHelper.read_file(TEST_FILE)
	assert(reloaded.recent == [app_dir, app_dir.path_join("agent")])
	assert(reloaded.favorite == [app_dir.path_join("zfoo")])
	var stored := FileUtils.read_file_to_string(TEST_FILE)
	assert(stored.contains("\"recent\""))
	assert(stored.contains("\"favorite\""))

	restore_state(snapshot)
	pass


## What a dialog cannot use is dropped: a folder deleted since it was stored, a blank or relative entry, a
## repeat, and anything past the cap.
func FileDialogHelper_restore_filters_test() -> void:
	var snapshot := snapshot_state()
	var app_dir := Workspace.get_app_dir()
	var record := FileDialogHelper.Record.new()
	record.recent.assign(["", "gai/agent", app_dir + "/", app_dir, app_dir.path_join("agent")])
	record.favorite.assign([app_dir.path_join("zfoo"), app_dir.path_join("missing-folder")])
	FileDialogHelper.save_file(record)
	FileDialogHelper.restored = false
	var dialog := FileDialog.new()
	FileDialogHelper.apply(dialog)
	dialog.free()

	# The engine hands both lists back with a trailing separator on every entry.
	assert(normalized(FileDialog.get_recent_list()) == [app_dir, app_dir.path_join("agent")])
	assert(normalized(FileDialog.get_favorite_list()) == [app_dir.path_join("zfoo")])
	# The cap keeps the leading entries and stops there.
	assert(FileDialogHelper.collect(FileDialog.get_recent_list(), 1) == [app_dir])

	restore_state(snapshot)
	pass


## A record that is not there answers empty lists; this is the first launch, and the case that must never
## keep a dialog from opening.
func FileDialogHelper_missing_file_test() -> void:
	var snapshot := snapshot_state()
	var missing_path := FileUtils.normalize_path("user://file_dialog_missing.json")
	FileUtils.delete_file_or_directory(missing_path)
	assert(not FileAccess.file_exists(missing_path))
	var record := FileDialogHelper.read_file(missing_path)
	assert(record.recent.is_empty())
	assert(record.favorite.is_empty())

	restore_state(snapshot)
	pass


## Closing a dialog is what writes: the engine lists stay in memory until then.
func FileDialogHelper_save_on_hide_test() -> void:
	var snapshot := snapshot_state()
	var app_dir := Workspace.get_app_dir()
	var dialog := FileDialog.new()
	Engine.get_main_loop().current_scene.add_child(dialog)
	FileDialogHelper.restored = false
	FileDialogHelper.apply(dialog)

	FileDialog.set_favorite_list(PackedStringArray([app_dir.path_join("agent")]))
	dialog.visible = true
	await Engine.get_main_loop().process_frame
	dialog.visible = false
	await Engine.get_main_loop().process_frame
	assert(FileDialogHelper.read_file().favorite == [app_dir.path_join("agent")])

	Engine.get_main_loop().current_scene.remove_child(dialog)
	dialog.free()
	restore_state(snapshot)
	pass


## Where the production code reads and writes: the app's machine-local data folder.
func record_path() -> String:
	return OSUtils.get_app_data_dir(FileDialogHelper.FILE_NAME)


## The engine lists are process-wide and the record is machine-local, so every test takes both over and
## hands them back — the file included, because saving goes through the one real path.
func normalized(directories: PackedStringArray) -> Array[String]:
	var paths: Array[String] = []
	for directory: String in directories:
		paths.append(FileUtils.normalize_path(directory))
	return paths


func snapshot_state() -> Dictionary:
	var snapshot := {
		"recent": FileDialog.get_recent_list(),
		"favorite": FileDialog.get_favorite_list(),
		"stored": FileUtils.read_file_to_string(record_path()),
	}
	return snapshot


func restore_state(snapshot: Dictionary) -> void:
	FileDialog.set_recent_list(snapshot["recent"])
	FileDialog.set_favorite_list(snapshot["favorite"])
	if StringUtils.is_blank(snapshot["stored"]):
		FileUtils.delete_file_or_directory(FileUtils.normalize_path(record_path()))
	else:
		FileUtils.write_string_to_file(record_path(), snapshot["stored"])
	FileUtils.delete_file_or_directory(FileUtils.normalize_path(TEST_FILE))
	pass
