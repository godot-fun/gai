## Unit tests for [FileDialogStyle]'s browser lists. Loaded with the other UI scripts by
## [code]agent/test/ui/UiTest.tscn[/code] ([UnitTest]).

## Every list and tree the dialog builds takes the same enlarged size, so the file grid and the
## shortcuts panel never look shrunken beside each other.
func FileDialogStyle_list_font_size_test() -> void:
	# The engine lists are process-wide and closing a dialog writes the machine-local record, so the test
	# takes both over and hands them back, the record included.
	var original_recent := FileDialog.get_recent_list()
	var original_favorite := FileDialog.get_favorite_list()
	var original_stored := FileUtils.read_file_to_string(OSUtils.get_app_data_dir(FileDialogHelper.FILE_NAME))
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	FileDialog.set_recent_list(PackedStringArray([Workspace.get_app_dir()]))
	Engine.get_main_loop().current_scene.add_child(dialog)
	dialog.visible = true
	await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().process_frame

	FileDialogStyle.apply(dialog, I18nHelper.file_dialog_label_texts())
	var lists := collect_item_lists(dialog)
	assert(lists.size() >= 2)
	for list: ItemList in lists:
		assert(list.get_theme_font_size("font_size") == Typography.title_large)
		assert(list.get_theme_font_size("font_size") > Typography.body_medium)

	dialog.visible = false
	Engine.get_main_loop().current_scene.remove_child(dialog)
	dialog.free()
	FileDialog.set_recent_list(original_recent)
	FileDialog.set_favorite_list(original_favorite)
	var record_path := OSUtils.get_app_data_dir(FileDialogHelper.FILE_NAME)
	if StringUtils.is_blank(original_stored):
		FileUtils.delete_file_or_directory(record_path)
	else:
		FileUtils.write_string_to_file(record_path, original_stored)
	pass


## Every list FileDialog builds internally, including the ones under the shortcuts panel.
func collect_item_lists(root: Node) -> Array[ItemList]:
	var lists: Array[ItemList] = []
	for child in root.get_children(true):
		if child is ItemList:
			lists.append(child as ItemList)
		lists.append_array(collect_item_lists(child))
	return lists
