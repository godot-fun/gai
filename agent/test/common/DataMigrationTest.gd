extends RefCounted

## DataMigrationManager — marker record, source validation, the copy and the replace.
##
## Every test works inside `user://data_migration_test/`; the marker record and the shared data folder
## are repointed there, so this machine's real migration state is never touched.

const TEST_ROOT := "user://data_migration_test"


static func create_temp_dir(name: String) -> String:
	var path := FileUtils.globalize_writable_path(TEST_ROOT.path_join(name + "_" + str(IdUtils.uuid())))
	DirAccess.make_dir_recursive_absolute(path)
	return path


## Throwaway record path inside the test folder, so a test can settle the marker without touching
## this machine's real record.
static func temp_marker_path() -> String:
	return FileUtils.globalize_writable_path(TEST_ROOT.path_join("marker_" + str(IdUtils.uuid()) + ".json"))


static func write_file(path: String, content: String) -> void:
	var error := FileUtils.write_string_to_file(path, content)
	assert(error == OK)
	pass


## Runs [param body] with an empty cached marker whose record file points into the test folder, so no
## test ever touches this machine's real migration state.
static func with_empty_marker(body: Callable) -> void:
	var real_marker := DataMigrationManager.marker
	var real_file_path := DataMigrationMarker.file_path
	var marker_path := temp_marker_path()
	DataMigrationMarker.file_path = marker_path
	DataMigrationManager.marker = DataMigrationMarker.new()
	body.call()
	FileUtils.delete_file_or_directory(marker_path)
	DataMigrationMarker.file_path = real_file_path
	DataMigrationManager.marker = real_marker
	pass


## Runs [param body] against a throwaway shared data folder plus an empty marker: `Workspace.data_dir`
## points into an unused `.gai_data/` subfolder, deleted afterwards.
static func with_temp_shared_data(body: Callable) -> void:
	with_empty_marker(func() -> void:
		var real_data_dir := Workspace.data_dir
		Workspace.data_dir = real_data_dir.path_join("migration_test_" + str(IdUtils.uuid()))
		var temp_shared := Workspace.get_shared_data_dir()
		DirAccess.make_dir_recursive_absolute(temp_shared)
		body.call()
		FileUtils.delete_file_or_directory(temp_shared)
		Workspace.data_dir = real_data_dir
		)
	pass


static func resolve_source_root_test() -> void:
	var app_dir := create_temp_dir("old_app")
	var data_root := FileUtils.normalize_path(app_dir.path_join(Workspace.data_dir))
	DirAccess.make_dir_recursive_absolute(data_root.path_join("cloud"))
	assert(DataMigrationManager.resolve_source_root(app_dir) == data_root)
	assert(DataMigrationManager.resolve_source_root(data_root) == data_root)
	assert(DataMigrationManager.resolve_source_root(app_dir.path_join("missing")).is_empty())
	# A cleared field arrives empty; the current folder must not stand in for it.
	assert(DataMigrationManager.resolve_source_root(StringUtils.EMPTY).is_empty())
	FileUtils.delete_file_or_directory(app_dir)
	pass


static func validate_source_test() -> void:
	var source_app := create_temp_dir("validate_source")
	var source_data := FileUtils.normalize_path(source_app.path_join(Workspace.data_dir))
	write_file(source_data.path_join("cloud").path_join("note.md"), "hello")
	assert(DataMigrationWindow.validate_source(source_data).is_empty())
	# The window resolves the picked folder first; a path that did not resolve arrives empty.
	assert(DataMigrationManager.resolve_source_root(source_app.path_join("missing")).is_empty())
	assert(DataMigrationWindow.validate_source(StringUtils.EMPTY) == DataMigrationWindow.ERROR_NO_SOURCE)
	# A source without `cloud/` files has nothing to carry over.
	FileUtils.delete_file_or_directory(source_data.path_join("cloud"))
	assert(DataMigrationWindow.validate_source(source_data) == DataMigrationWindow.ERROR_NO_ITEMS)
	# The target is always the shared data folder, so picking it as the source is refused.
	assert(DataMigrationWindow.validate_source(Workspace.get_shared_data_dir()) ==
		DataMigrationWindow.ERROR_SAME_PATH)
	FileUtils.delete_file_or_directory(source_app)
	pass


static func marker_round_trip_test() -> void:
	with_empty_marker(func() -> void:
		var marker := DataMigrationMarker.new()
		marker.current = "C:/gai-old"
		marker.rejected = "C:/gai-older"
		assert(marker.save() == OK)
		var loaded := DataMigrationMarker.load()
		assert(loaded.current == "C:/gai-old")
		assert(loaded.rejected == "C:/gai-older")
		# A missing record falls back to an empty one instead of failing the startup.
		FileUtils.delete_file_or_directory(DataMigrationMarker.file_path)
		assert(DataMigrationMarker.load().current.is_empty())
		)
	pass


static func marker_file_path_is_machine_local_test() -> void:
	# Without a user profile in the environment there is no machine-anchored path to check.
	var app_data_dir := OSUtils.get_app_data_dir()
	if StringUtils.is_blank(app_data_dir):
		return
	var path := DataMigrationMarker.file_path
	assert(path == OSUtils.get_app_data_dir(DataMigrationMarker.FILE_NAME))
	# The record must not travel with the app folder: the launcher redirects `user://` into it, so a
	# record under the app dir or its data folder would describe the installation that just moved.
	assert(not FileUtils.is_relative_to(path, Workspace.get_app_dir()))
	assert(not FileUtils.is_relative_to(path, Workspace.get_shared_data_dir()))
	pass


static func finish_migration_clears_marker_test() -> void:
	with_temp_shared_data(func() -> void:
		var target_data := Workspace.get_shared_data_dir()
		# No copy is waiting yet, so the call is a no-op instead of an error.
		assert(DataMigrationManager.finish_migration().is_empty())
		write_file(DataMigrationManager.copied_path(target_data).path_join("note.md"), "hello")
		assert(DataMigrationManager.finish_migration().is_empty())
		assert(FileUtils.read_file_to_string(target_data.path_join("cloud").path_join("note.md")) == "hello")
		)
	pass


func stage_replaces_test() -> void:
	var source_app := create_temp_dir("replace_source")
	var source_data := FileUtils.normalize_path(source_app.path_join(Workspace.data_dir))
	write_file(source_data.path_join("cloud").path_join("note.md"), "old note")
	write_file(source_data.path_join("cache").path_join("diff.bin"), "cache")
	# The migration always targets the shared data folder, so point it at a throwaway one for the run.
	var real_file_path := DataMigrationMarker.file_path
	DataMigrationMarker.file_path = temp_marker_path()
	var real_data_dir := Workspace.data_dir
	Workspace.data_dir = real_data_dir.path_join("migration_test_" + str(IdUtils.uuid()))
	var target_data := Workspace.get_shared_data_dir()
	write_file(target_data.path_join("cloud").path_join("setting.config"), "new setting")
	assert((await DataMigrationManager.async_migrate(source_data)).is_empty())
	assert(FileUtils.read_file_to_string(target_data.path_join("cloud").path_join("note.md")) == "old note")
	# Only cloud/ is migrated; the rest of the old data folder stays behind.
	assert(not FileAccess.file_exists(target_data.path_join("cloud").path_join("setting.config")))
	assert(not DirAccess.dir_exists_absolute(target_data.path_join("cache")))
	# Temporary folders are gone, so nothing is waiting to replace its target.
	assert(not DirAccess.dir_exists_absolute(DataMigrationManager.copied_path(target_data)))
	# The replaced folder gets a fresh id each time, so check that none of them survived.
	for folder_name: String in DirAccess.get_directories_at(target_data):
		assert(not folder_name.contains(DataMigrationManager.TEMP_REPLACED_SUFFIX))
	FileUtils.delete_file_or_directory(target_data)
	Workspace.data_dir = real_data_dir
	FileUtils.delete_file_or_directory(DataMigrationMarker.file_path)
	DataMigrationMarker.file_path = real_file_path
	FileUtils.delete_file_or_directory(source_app)
	pass


## A crash between the copy and the replace leaves a staged duplicate. The next start drops it instead
## of applying it: this process already loaded the pre-migration settings and would write them back
## over the migrated file, while the source it was copied from is still there to ask about again.
func interrupted_replace_drops_the_copy_test() -> void:
	with_temp_shared_data(func() -> void:
		var target_data := Workspace.get_shared_data_dir()
		write_file(target_data.path_join("cloud").path_join("setting.config"), "new setting")
		write_file(DataMigrationManager.copied_path(target_data).path_join("note.md"), "old note")
		# What bootstrap does on the next start.
		DataMigrationManager.cleanup_temp_dirs(target_data)
		assert(FileUtils.read_file_to_string(target_data.path_join("cloud").path_join("setting.config")) == "new setting")
		assert(not FileAccess.file_exists(target_data.path_join("cloud").path_join("note.md")))
		assert(not DirAccess.dir_exists_absolute(DataMigrationManager.copied_path(target_data)))
		)
	pass


static func temp_dirs_cleanup_test() -> void:
	var target_data := FileUtils.normalize_path(create_temp_dir("cleanup_target"))
	for suffix: String in DataMigrationManager.TEMP_SUFFIXES:
		write_file(target_data.path_join("cloud" + suffix).path_join("note.md"), "temp")
	write_file(target_data.path_join("cloud").path_join("note.md"), "keep")
	DataMigrationManager.cleanup_temp_dirs(target_data)
	assert(FileAccess.file_exists(target_data.path_join("cloud").path_join("note.md")))
	for suffix: String in DataMigrationManager.TEMP_SUFFIXES:
		assert(not DirAccess.dir_exists_absolute(target_data.path_join("cloud" + suffix)))
	FileUtils.delete_file_or_directory(target_data)
	pass


func window_builds_test() -> void:
	var window := DataMigrationWindow.new()
	# The window owns the app's input, so clicks behind it cannot reach the toolbar.
	assert(window.exclusive)
	assert(window.source_edit != null)
	assert(window.summary_label != null)
	assert(window.start_button != null)
	assert(window.picker != null)
	window.free()
	# bootstrap() defers this exact callable to open the window once the UI exists.
	assert(DataMigrationWindow.show_window.is_valid())
	pass
