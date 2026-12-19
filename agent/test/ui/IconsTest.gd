extends RefCounted

## Every glyph constant in [Icons] must resolve to an existing SVG, so a renamed or deleted asset
## fails here instead of leaving an icon button blank at runtime.
func Icons_constants_exist_test() -> void:
	var script: Script = load("res://agent/ui/style/Icons.gd")
	var constants: Dictionary = script.get_script_constant_map()
	assert(constants.size() > 0)
	for key: String in constants:
		assert(key.begins_with("MDI_"), "%s must carry the MDI_ prefix" % key)
		var path: String = constants[key]
		assert(path.begins_with("res://agent/asset/mdi/"), "%s is not an mdi path: %s" % [key, path])
		assert(FileAccess.file_exists(path), "%s points at a missing file: %s" % [key, path])
	pass


## Every SVG in the mdi folder has a constant, so adding an asset also adds its entry.
func Icons_folder_has_constant_test() -> void:
	var script: Script = load("res://agent/ui/style/Icons.gd")
	var constants: Dictionary = script.get_script_constant_map()
	for file: String in DirAccess.get_files_at("res://agent/asset/mdi"):
		if file.get_extension() != "svg":
			continue
		var key := "MDI_" + file.get_basename().to_upper()
		assert(constants.has(key), "missing Icons.%s for %s" % [key, file])
	pass


## [method Icons.glyph] resolves a glyph file stem at runtime, for icon names that are data.
func Icons_glyph_resolves_stem_test() -> void:
	assert(Icons.glyph("search") == Icons.MDI_SEARCH)
	assert(FileAccess.file_exists(Icons.glyph("search")))
	pass
