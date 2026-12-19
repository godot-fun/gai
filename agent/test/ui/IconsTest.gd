extends RefCounted

## Every icon constant in [Icons] must resolve to an existing SVG in its folder: MDI_ constants live
## in res://agent/asset/mdi/, APP_ICON is the project-root icon, everything else is res://agent/asset/icon/.
func Icons_constants_exist_test() -> void:
	var script: Script = load("res://agent/ui/style/Icons.gd")
	var constants: Dictionary = script.get_script_constant_map()
	assert(constants.size() > 0)
	for key: String in constants:
		var path: String = constants[key]
		var folder := "res://agent/asset/icon/"
		if key.begins_with("MDI_"):
			folder = "res://agent/asset/mdi/"
		elif key == "APP_ICON":
			folder = "res://"
		assert(path.begins_with(folder), "%s points outside %s: %s" % [key, folder, path])
		assert(FileAccess.file_exists(path), "%s points at a missing file: %s" % [key, path])
	pass


## Every SVG in the asset folders has a constant, so adding an asset also adds its entry.
func Icons_folder_has_constant_test() -> void:
	var script: Script = load("res://agent/ui/style/Icons.gd")
	var constants: Dictionary = script.get_script_constant_map()
	for file: String in DirAccess.get_files_at("res://agent/asset/mdi"):
		if file.get_extension() != "svg":
			continue
		var key := "MDI_" + file.get_basename().to_upper().replace("-", "_")
		assert(constants.has(key), "missing Icons.%s for %s" % [key, file])
	for file: String in DirAccess.get_files_at("res://agent/asset/icon"):
		if file.get_extension() != "svg":
			continue
		var key := icon_constant_key(file.get_basename())
		assert(constants.has(key), "missing Icons.%s for %s" % [key, file])
	pass


## Two icon stems cannot be a bare GDScript identifier: [code]3d.svg[/code] is digit-leading
## (spelled THREE_D) and [code]json.svg[/code] would shadow the native [code]JSON[/code] class
## (spelled JSON_FILE).
func icon_constant_key(stem: String) -> String:
	var key := stem.to_upper().replace("-", "_")
	match key:
		"3D":
			return "THREE_D"
		"JSON":
			return "JSON_FILE"
	return key


## [method Icons.mdi_icon] and [method Icons.icon] resolve SVG file stems at runtime, for icon names
## that are data (tool mappings, file extensions).
func Icons_runtime_lookup_test() -> void:
	assert(Icons.mdi_icon("search") == Icons.MDI_SEARCH)
	assert(FileAccess.file_exists(Icons.mdi_icon("search")))
	assert(Icons.icon("git") == Icons.GIT)
	assert(FileAccess.file_exists(Icons.icon("git")))
	assert(Icons.icon("godot-assets") == Icons.GODOT_ASSETS)
	assert(Icons.icon("3d") == Icons.THREE_D)
	assert(Icons.icon("json") == Icons.JSON_FILE)
	pass
