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


## 3D assets and their Godot import sidecars are skipped like images and videos, so staging and
## diffing never hash a model file.
static func media_rules_cover_3d_assets_test() -> void:
	GitIgnore.refresh_ignore_rules()
	for rule: String in ["*.fbx", "*.fbx.import", "*.gltf", "*.glb", "*.glb.import", "*.obj", "*.obj.import", "*.blend", "*.usdz", "*.abc", "*.usd"]:
		assert(GitIgnore.ignore_rules.has(rule))
	pass
