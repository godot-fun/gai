extends RefCounted

## Workspace — workspace and app dir resolution, path normalization, and the three data folders.
## Read-only: writing the workspace would persist into the shared settings file and leak into other suites.


static func workspace_dir_is_a_real_directory_test() -> void:
	# A saved workspace that no longer exists must fall back, so whatever comes back has to be usable.
	assert(DirAccess.dir_exists_absolute(Workspace.get_workspace_dir()))
	pass


## The app dir is where the toolchain and the app's own skills live; it never follows a workspace switch,
## so it stays the folder that carries `project.godot` while `get_workspace_dir()` may point elsewhere.
static func app_dir_is_the_project_folder_test() -> void:
	var app_dir := Workspace.get_app_dir()
	assert(DirAccess.dir_exists_absolute(app_dir))
	assert(FileAccess.file_exists(app_dir.path_join("project.godot")))
	assert(FileUtils.is_same_path(app_dir, FileUtils.get_project_root_path()))
	assert(Workspace.get_shared_data_dir().begins_with(app_dir))
	pass


## A relative path lands in the workspace, while engine and absolute paths are only normalized.
static func resolve_workspace_path_test() -> void:
	var workspace := Workspace.get_workspace_dir()
	# Empty input means "the workspace itself".
	assert(Workspace.resolve_workspace_path("") == workspace)
	assert(Workspace.resolve_workspace_path("   ") == workspace)
	# Relative paths hang off the workspace.
	assert(Workspace.resolve_workspace_path("sub/file.gd") == FileUtils.normalize_path(workspace.path_join("sub/file.gd")))
	# Absolute and engine paths are only normalized, never joined.
	assert(Workspace.resolve_workspace_path("res://zfoo") == FileUtils.normalize_path("res://zfoo"))
	assert(Workspace.resolve_workspace_path("user://logs") == FileUtils.normalize_path("user://logs"))
	pass


static func data_dir_anchors_test() -> void:
	# Per-workspace data follows the workspace dir.
	var data_dir := Workspace.get_workspace_data_dir()
	assert(data_dir == Workspace.get_workspace_dir().path_join(Workspace.data_dir))
	assert(Workspace.get_workspace_data_dir("checkpoints") == data_dir.path_join("checkpoints"))
	# Shared data is anchored at the application root instead, so switching workspace cannot
	# duplicate it.
	var shared_dir := Workspace.get_shared_data_dir()
	assert(shared_dir == FileUtils.get_project_root_path().path_join(Workspace.data_dir))
	assert(Workspace.get_shared_data_dir("cache/diff") == shared_dir.path_join("cache/diff"))
	pass


static func cloud_dir_is_a_subfolder_of_shared_data_test() -> void:
	var cloud_dir := Workspace.get_cloud_data_dir()
	assert(cloud_dir == Workspace.get_shared_data_dir().path_join(Workspace.CLOUD_SUBDIR))
	assert(Workspace.get_cloud_data_dir("sessions") == cloud_dir.path_join("sessions"))
	pass


static func event_lives_on_the_framework_bus_test() -> void:
	# The switch is a framework lifecycle event, so it is declared on gdf.events and stays
	# available to static-init listeners.
	assert(gdf.events.has_signal("workspace_changed"))
	pass
