## Lazy workspace-folder picker shared by the toolbar and future workspace entry points.
class_name WorkspaceWindow
extends FileDialog

## A double click on an entry of the built-in `Recent:` list switches to that folder straight away, so
## a project visited before is one gesture apart instead of "navigate, then confirm". The list belongs
## to [FileDialog] and has no accessor, so it is found through the caption beside it — the same internal
## walk [FileDialogStyle] already relies on for styling.

static var instance: WorkspaceWindow


func _init() -> void:
	file_mode = FileDialog.FILE_MODE_OPEN_DIR
	access = FileDialog.ACCESS_FILESYSTEM
	dir_selected.connect(on_dir_selected)
	AgentEvents.events.locale_changed.connect(apply_locale)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	apply_locale()
	pass


func open() -> void:
	current_dir = Workspace.get_workspace_dir()
	FileDialogStyle.present_center_percent(self, 60, 70, I18nHelper.file_dialog_label_texts())
	# FileDialog builds and fills its shortcuts panel once it is in the tree, so the list is looked up
	# after the popup has laid itself out rather than inside open().
	wire_recent_double_click.call_deferred()
	pass


## This dialog's captions, the engine's own labels included: those are built in English and only
## translated through [FileDialogStyle], so every locale change re-applies the whole style.
func apply_locale() -> void:
	title = I18n.t("agent.workspace.dialog_title")
	ok_button_text = I18n.t("common.select")
	get_cancel_button().text = I18n.t("common.cancel")
	apply_theme()
	pass


func apply_theme() -> void:
	FileDialogStyle.apply(self, I18nHelper.file_dialog_label_texts())
	pass


func on_dir_selected(path: String) -> void:
	Workspace.set_workspace_dir(path)
	pass


# ---------------------------------------------------------------------------
# Recent list — double click switches the workspace
# ---------------------------------------------------------------------------

## Wires the shortcuts list. The reference-counted flag makes reopening harmless: connecting again
## keeps the single connection instead of stacking one per open, and a rebuilt panel is wired alike.
func wire_recent_double_click() -> void:
	var list := find_recent_list(self)
	if list == null:
		return
	list.item_activated.connect(on_recent_activated.bind(list), CONNECT_REFERENCE_COUNTED)
	pass


## Double click — or Enter — on a Recent entry confirms that folder instead of only navigating into it,
## because picking a project already in the list is the whole reason the list is here.
func on_recent_activated(index: int, list: ItemList) -> void:
	var path := get_recent_path(list, index)
	if StringUtils.is_blank(path):
		return
	hide()
	on_dir_selected(path)
	pass


## Absolute path of a Recent entry. [FileDialog] keeps the folder itself as the item metadata and only
## the folder name as its text, with a trailing separator on the stored value.
func get_recent_path(list: ItemList, index: int) -> String:
	if list == null or index < 0 or index >= list.item_count:
		return StringUtils.EMPTY
	var path := FileUtils.normalize_path(str(list.get_item_metadata(index)))
	return path if DirAccess.dir_exists_absolute(path) else StringUtils.EMPTY


## Finds the shortcuts list under the Recent caption — Favorites use the same layout, so the caption
## beside the list is the only thing telling the two apart.
func find_recent_list(root: Node) -> ItemList:
	for child: Node in root.get_children(true):
		if child is ItemList:
			var parent := child.get_parent()
			var caption := parent.get_child(0) if parent != null and parent.get_child_count() > 0 else null
			if caption is Label and is_recent_caption((caption as Label).text):
				return child as ItemList
		var nested := find_recent_list(child)
		if nested != null:
			return nested
	return null


## Compares caption stems, so both `Recent:` and the localized `最近：` answer.
func is_recent_caption(text: String) -> bool:
	var stem := text.strip_edges().trim_suffix(":").trim_suffix("：")
	var localized := I18n.t("file_dialog.recent").strip_edges().trim_suffix(":").trim_suffix("：")
	return not stem.is_empty() and (stem == "Recent" or stem == localized)


####################################################################################################
# Static methods


static func show_workspace() -> void:
	if instance == null or not is_instance_valid(instance):
		instance = WorkspaceWindow.new()
		gdf.gdf_node.add_child(instance)
	instance.open()
	pass
