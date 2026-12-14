## Unit tests for [FileDialogStyle]'s browser lists. Loaded with the other UI scripts by
## [code]agent/test/ui/UiTest.tscn[/code] ([UnitTest]).

## Every list and tree the dialog builds takes the same enlarged size, so the file grid and the
## shortcuts panel never look shrunken beside each other.
func FileDialogStyle_list_font_size_test() -> void:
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
	pass


## Every list FileDialog builds internally, including the ones under the shortcuts panel.
func collect_item_lists(root: Node) -> Array[ItemList]:
	var lists: Array[ItemList] = []
	for child in root.get_children(true):
		if child is ItemList:
			lists.append(child as ItemList)
		lists.append_array(collect_item_lists(child))
	return lists
