## Unit tests for [WorkspaceWindow]'s Recent-list double click. Loaded with the other view scripts by
## [code]agent/test/views/UiTest.tscn[/code] ([UnitTest]).

## Closing a dialog writes the machine-local record, so a test points it at a throwaway file.
## The Recent caption is matched on its stem, so the English source and the localized text both answer
## while Favorites stays a different list.
func WorkspaceWindow_recent_caption_test() -> void:
	var window := WorkspaceWindow.new()
	assert(window.is_recent_caption("Recent:"))
	assert(window.is_recent_caption("Recent"))
	assert(window.is_recent_caption(I18nHelper.file_dialog_label_texts()["Recent:"]))
	assert(not window.is_recent_caption("Favorites:"))
	assert(not window.is_recent_caption(StringUtils.EMPTY))
	window.free()
	pass


## FileDialog keeps only the folder name as item text, so the absolute path has to come from the item
## metadata — that is what a double click switches to.
func WorkspaceWindow_recent_path_test() -> void:
	var snapshot := snapshot_lists()
	var window := WorkspaceWindow.new()
	Engine.get_main_loop().current_scene.add_child(window)
	var app_dir := Workspace.get_app_dir()
	FileDialog.set_recent_list(PackedStringArray([app_dir, app_dir.path_join("agent")]))
	window.visible = true
	await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().process_frame

	var list := window.find_recent_list(window)
	assert(list != null)
	assert(list.item_count == 2)
	assert(list.get_item_text(0) != app_dir)
	assert(window.get_recent_path(list, 0) == app_dir)
	assert(window.get_recent_path(list, 1) == app_dir.path_join("agent"))
	# Out-of-range and non-folder entries resolve to nothing rather than to a wrong path.
	assert(window.get_recent_path(list, -1).is_empty())
	assert(window.get_recent_path(list, list.item_count).is_empty())
	assert(window.get_recent_path(null, 0).is_empty())

	window.visible = false
	Engine.get_main_loop().current_scene.remove_child(window)
	window.free()
	restore_lists(snapshot)
	pass


## Wiring is idempotent: reopening the picker keeps one connection instead of stacking a handler per
## open, and the reference-counted connect is what makes that safe.
func WorkspaceWindow_wire_recent_test() -> void:
	var snapshot := snapshot_lists()
	var window := WorkspaceWindow.new()
	Engine.get_main_loop().current_scene.add_child(window)
	FileDialog.set_recent_list(PackedStringArray([Workspace.get_app_dir()]))
	window.visible = true
	await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().process_frame

	var list := window.find_recent_list(window)
	assert(list != null)
	window.wire_recent_double_click()
	window.wire_recent_double_click()
	assert(list.item_activated.get_connections().size() == 1)

	window.visible = false
	Engine.get_main_loop().current_scene.remove_child(window)
	window.free()
	restore_lists(snapshot)
	pass

## The engine lists are process-wide and closing a dialog saves them, so a test that opens one hands both
## lists back instead of leaving its own folders in the user's picker.
func snapshot_lists() -> Dictionary:
	return {
		"recent": FileDialog.get_recent_list(),
		"favorite": FileDialog.get_favorite_list(),
		"stored": FileUtils.read_file_to_string(OSUtils.get_app_data_dir(FileDialogHelper.FILE_NAME)),
	}


func restore_lists(snapshot: Dictionary) -> void:
	FileDialog.set_recent_list(snapshot["recent"])
	FileDialog.set_favorite_list(snapshot["favorite"])
	var record_path := OSUtils.get_app_data_dir(FileDialogHelper.FILE_NAME)
	if StringUtils.is_blank(snapshot["stored"]):
		FileUtils.delete_file_or_directory(record_path)
	else:
		FileUtils.write_string_to_file(record_path, snapshot["stored"])
	pass
