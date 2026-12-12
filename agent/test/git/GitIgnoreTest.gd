extends RefCounted

## GitIgnore — agent data folders never reach the user's repository.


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
