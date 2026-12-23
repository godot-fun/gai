extends RefCounted

## GitIgnore — agent data folders never reach the user's repository.


static func search_ignore_dirs_test() -> void:
	var dirs := GitIgnore.search_ignore_dirs
	var rules := GitIgnore.search_ignore_rules()
	assert(dirs.has(".dependency"))
	for dir in dirs:
		assert(rules.has(dir + "/"))
		assert(not dir.contains("/") and not dir.contains("*"))
		assert(dirs.count(dir) == 1)
	pass


static func data_dir_rules_test() -> void:
	GitIgnore.refresh_ignore_rules()
	# The active folder plus the default name, because another launch mode writes that one.
	assert(GitIgnore.ignore_rules.has(Workspace.data_dir + "/"))
	assert(GitIgnore.ignore_rules.has(Workspace.DEFAULT_DATA_DIR_NAME + "/"))
	pass


static func data_dir_rules_are_unique_test() -> void:
	GitIgnore.refresh_ignore_rules()
	assert(GitIgnore.ignore_rules.count(Workspace.data_dir + "/") == 1)
	pass


## Every classified asset extension and its Godot import sidecar rule comes from AssetTracker's tables.
static func resource_rules_are_generated_from_asset_tracker_test() -> void:
	GitIgnore.refresh_ignore_rules()
	for rule: String in AssetTracker.build_resource_ignore_rules().split(FileUtils.NEWLINE_LF):
		assert(GitIgnore.ignore_rules.has(rule))
	assert(GitIgnore.ignore_rules.has("*.gz"))
	assert(not GitIgnore.ignore_rules.has("*.ts"))
	pass


## Checkpoints hide media assets, searches do not — `**/*.svg` must find the SVG files.
static func search_rules_keep_media_assets_test() -> void:
	GitIgnore.refresh_ignore_rules()
	for rule: String in ["*.svg", "*.svg.import", "*.png", "*.glb", "*.wav", "*.mp4"]:
		assert(GitIgnore.ignore_rules.has(rule))
		assert(not GitIgnore.search_ignore_rules().has(rule))
	# Everything else the checkpoint list hides stays hidden from searches.
	for rule: String in [".git/", "*.log", "node_modules/"]:
		assert(GitIgnore.search_ignore_rules().has(rule))
	pass


static func search_glob_finds_svg_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	var workspace := FileUtils.normalize_path(ProjectSettings.globalize_path("user://git_ignore_svg_workspace"))
	FileUtils.delete_file_or_directory(workspace)
	DirAccess.make_dir_recursive_absolute(workspace.path_join("icon"))
	FileUtils.write_string_to_file(workspace.path_join("icon/logo.svg"), "<svg/>")
	assert(Workspace.set_workspace_dir(workspace))
	GitIgnore.refresh_ignore_rules()
	var ignore_path := workspace.path_join(".gitignore")
	FileUtils.write_string_to_file(ignore_path, "generated-cache/")
	assert(not GitIgnore.search_ignore_dirs.has("generated-cache"))
	GitIgnore.refresh_search_cache()
	assert(GitIgnore.search_ignore_dirs.has("generated-cache"))
	GitIgnore.refresh_ignore_rules()
	assert(GitIgnore.search_ignore_rules().has("generated-cache/"))
	assert(GitIgnore.search_ignore_dirs.has("generated-cache"))
	assert(GitIgnore.ignore_rules.has("generated-cache/"))
	var matches: Array[String] = await GlobUtils.async_glob(workspace, "**/*.svg", true, 0, GitIgnore.search_ignore_rules())
	assert(matches.size() == 1)
	assert(matches[0].replace("\\", "/").ends_with("icon/logo.svg"))
	Workspace.set_workspace_dir(previous_workspace)
	GitIgnore.refresh_ignore_rules()
	FileUtils.delete_file_or_directory(workspace)
	pass
