class_name EditorFileTree
extends Tree

## Workspace file tree. Folders load their children the first time they expand.
## Every filesystem entry is listed — no ignore rules — except Godot `.uid` / `.import` sidecar
## files, which stay hidden so the tree shows the workspace the user actually works in.

enum MenuAction { NEW_FILE, NEW_FOLDER, COPY, PASTE, DELETE }
enum CreateKind { FILE, FOLDER }

var root_path: String = ""
var copied_path: String = ""
var copied_paths: Array[String] = []
var context_path: String = ""
var pending_create_kind: CreateKind = CreateKind.FILE
var menu: PopupMenu
var name_dialog: ConfirmationDialog
var name_edit: LineEdit
var delete_dialog: ConfirmationDialog


func _ready() -> void:
	hide_root = true
	column_titles_visible = false
	hide_folding = false
	allow_reselect = false
	select_mode = Tree.SELECT_MULTI
	item_collapsed.connect(on_item_collapsed)
	item_activated.connect(on_item_activated)
	gui_input.connect(on_gui_input)
	set_drag_forwarding(_get_drag_data, can_drop_editor_data, drop_editor_data)
	AgentEvents.events.editor_file_created.connect(on_file_created)
	AgentEvents.events.editor_directory_changed.connect(on_directory_changed)
	pass


func _get_drag_data(pos: Vector2) -> Variant:
	var item := get_item_at_position(pos)
	var paths := drag_paths_for_item(item)
	if paths.is_empty():
		return null
	NativeOS.drag_files(PackedStringArray(paths))
	return null


func can_drop_editor_data(_position: Vector2, _data: Variant) -> bool:
	return false


func drop_editor_data(_position: Vector2, _data: Variant) -> bool:
	return false


func drag_paths_for_item(item: TreeItem) -> Array[String]:
	var empty: Array[String] = []
	if item == null or is_placeholder(item):
		return empty
	var path := FileUtils.normalize_path(str(item.get_metadata(0)))
	if path.is_empty() or not FileUtils.exists(path):
		return empty
	if item.is_selected(0):
		return selected_paths()
	var paths: Array[String] = [path]
	return paths


func ensure_context_ui() -> void:
	if menu != null:
		return
	build_menu()
	build_dialogs()
	pass


func build_menu() -> void:
	menu = PopupMenu.new()
	menu.id_pressed.connect(on_menu_action)
	add_child(menu)
	pass


func build_dialogs() -> void:
	name_dialog = ConfirmationDialog.new()
	name_dialog.exclusive = true
	name_dialog.min_size.x = ControlSize.image_lg
	name_edit = LineEdit.new()
	name_edit.custom_minimum_size.x = ControlSize.image_sm
	name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_edit.text_submitted.connect(func(_text: String) -> void: name_dialog.get_ok_button().pressed.emit())
	name_dialog.get_label().get_parent().add_child(name_edit)
	name_dialog.confirmed.connect(on_name_confirmed)
	add_child(name_dialog)
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.exclusive = true
	delete_dialog.min_size = Vector2i(ControlSize.image_lg, ControlSize.image_xs)
	delete_dialog.confirmed.connect(delete_context_entry)
	add_child(delete_dialog)
	pass


func apply_menu_theme() -> void:
	ensure_context_ui()
	PopupMenuStyle.apply(menu)
	LineEditStyle.apply(name_edit)
	ConfirmationDialogStyle.apply(name_dialog)
	ConfirmationDialogStyle.apply(delete_dialog)
	pass


func apply_locale() -> void:
	ensure_context_ui()
	name_dialog.ok_button_text = I18n.t("common.create")
	name_dialog.cancel_button_text = I18n.t("common.cancel")
	delete_dialog.title = I18n.t("editor.delete_title")
	delete_dialog.ok_button_text = I18n.t("common.delete")
	delete_dialog.cancel_button_text = I18n.t("common.cancel")
	pass


func reload(path: String) -> void:
	root_path = FileUtils.normalize_path(path)
	clear()
	var root := create_item()
	populate(root, root_path)
	pass


## Folder rows keep one stub child until their children are read, so the folding arrow shows up.
## Stubs carry no path metadata, which is what tells them apart from real rows.
static func is_placeholder(item: TreeItem) -> bool:
	return item.get_metadata(0) == null


## A folder is loaded once the stub is replaced by real entries; a file row has no children either.
static func is_loaded(item: TreeItem) -> bool:
	var child := item.get_first_child()
	return child == null or not is_placeholder(child)


func on_file_created(path: String) -> void:
	refresh_directory(path.get_base_dir())
	pass


func on_directory_changed(parent_path: String) -> void:
	refresh_directory(parent_path)
	pass


func refresh_directory(path: String) -> void:
	var normalized := FileUtils.normalize_path(path)
	if not DirAccess.dir_exists_absolute(normalized):
		return
	refresh_item(get_root() if normalized == root_path else find_item_by_path(get_root(), normalized), normalized)
	pass


## Re-reads the children of a folder row from [param path], keeping its expanded state. The root row
## carries no path of its own, so the folder path comes from the caller.
func refresh_item(item: TreeItem, path: String) -> void:
	if item == null or not is_loaded(item):
		return
	var collapsed := item.collapsed
	var child := item.get_first_child()
	while child != null:
		var next := child.get_next()
		child.free()
		child = next
	populate(item, path)
	item.collapsed = collapsed
	pass


func find_item_by_path(parent: TreeItem, path: String) -> TreeItem:
	if parent == null:
		return null
	var child := parent.get_first_child()
	while child != null:
		if not is_placeholder(child):
			# Compared through is_same_path, which also ignores case on Windows: callers pass plain
			# filesystem paths, not paths this tree normalized itself.
			if FileUtils.is_same_path(str(child.get_metadata(0)), path):
				return child
			var found := find_item_by_path(child, path)
			if found != null:
				return found
		child = child.get_next()
	return null


func select_path(path: String) -> void:
	var item := find_item_by_path(get_root(), FileUtils.normalize_path(path))
	if item != null:
		item.select(0)
	pass


## Selects the row for [param path] and scrolls it into view, expanding and loading the folders on the
## way. [method select_path] only sees the rows that already exist, so it cannot reach a file below a
## collapsed folder — a file opened from the chat or the OS has no row to select until it is revealed.
## A folder read before the entry existed is re-read once on the way down, so an asset the agent just
## wrote into the workspace still gets a row. Returns false when the path has no row to select.
func reveal_path(path: String) -> bool:
	var root := get_root()
	var normalized := FileUtils.normalize_path(path)
	if root == null or normalized.is_empty() or not FileUtils.is_relative_to(normalized, root_path):
		return false
	# The relative part is sliced by length, not by trim_prefix: is_relative_to ignores case on Windows,
	# but trim_prefix does not, and a workspace path that differs only in case would lose its slice.
	if normalized.length() <= root_path.length():
		return false
	var segments := normalized.substr(root_path.length()).split("/", false)
	var current := root
	var current_path := root_path
	for index in segments.size():
		current_path = current_path.path_join(segments[index])
		var child := find_item_by_path(current, current_path)
		if child == null:
			# The row can be missing because this folder was read before the entry existed: the agent,
			# a tool, or another program writes into the workspace while the tree stays open.
			refresh_item(current, current_path.get_base_dir())
			child = find_item_by_path(current, current_path)
		if child == null:
			return false
		current = child
		if index >= segments.size() - 1:
			continue
		# The next segment only has a row once this folder has loaded its children; [method on_item_collapsed]
		# also loads deferred, which is too late for the walk.
		current.collapsed = false
		ensure_loaded(current)
	# The tree selects multiple rows for batch copy / delete, but a file that just opened is the one
	# the user is looking at, so it becomes the only selected row.
	deselect_all()
	current.select(0)
	# Off center: a row that is already on screen stays where it is, and a deep row lands with its
	# parent folders still visible around it.
	scroll_to_item(current, false)
	return true


func on_item_collapsed(item: TreeItem) -> void:
	if item == null or is_placeholder(item):
		return
	apply_icon(item)
	# create_item() returns null while this signal is running, so load on the next frame. The row is
	# found again by path then: a folder refresh in between frees this item, and a deferred call holding
	# the freed row cannot even be made.
	if not item.collapsed and not is_loaded(item):
		ensure_loaded_path.call_deferred(str(item.get_metadata(0)))
	pass


func ensure_loaded_path(path: String) -> void:
	var item := find_item_by_path(get_root(), path)
	if item != null:
		ensure_loaded(item)
	pass


## Deletes the selected file or folder and drops its row.
func delete_selected() -> bool:
	var paths := selected_paths()
	if paths.is_empty():
		return false
	var deleted: Array[String] = []
	var changed_directories: Array[String] = []
	for path in paths:
		var error := FileUtils.delete_file_or_directory(path)
		if error != OK:
			Log.error("editor delete failed path:[{}] err:[{}]", path, error_string(error))
			continue
		deleted.append(path)
		var parent_path := path.get_base_dir()
		if not changed_directories.has(parent_path):
			changed_directories.append(parent_path)
		AgentEvents.events.editor_file_deleted.emit(path)
	for directory in changed_directories:
		AgentEvents.events.editor_directory_changed.emit(directory)
	if deleted.is_empty():
		Alert.alert(I18n.t("editor.delete_failed"), Colors.error)
		return false
	var first_parent_path := deleted[0].get_base_dir()
	var parent := get_root() if first_parent_path == root_path else find_item_by_path(get_root(), first_parent_path)
	if parent != null and parent.get_first_child() != null:
		parent.get_first_child().select(0)
	var deleted_label := deleted[0].get_file() if deleted.size() == 1 else str(deleted.size())
	Alert.alert(StringUtils.format(I18n.t("editor.delete_succeeded"), deleted_label), Colors.success)
	return deleted.size() == paths.size()


func on_item_activated() -> void:
	var item := get_selected()
	if item == null or is_placeholder(item):
		return
	var path := str(item.get_metadata(0))
	if path.is_empty():
		return
	if DirAccess.dir_exists_absolute(path):
		item.collapsed = not item.collapsed
		return
	AgentEvents.events.editor_file_selected.emit(path)
	pass


func on_gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if mouse == null or not mouse.pressed or mouse.button_index != MOUSE_BUTTON_RIGHT:
		return
	ensure_context_ui()
	var item := get_item_at_position(mouse.position)
	if item != null and not is_placeholder(item):
		if not item.is_selected(0):
			deselect_all()
			item.select(0)
		context_path = FileUtils.normalize_path(str(item.get_metadata(0)))
	else:
		context_path = ""
	show_context_menu(Vector2i(mouse.position))
	accept_event()
	pass


func target_directory(path: String) -> String:
	if path.is_empty():
		return root_path
	if DirAccess.dir_exists_absolute(path):
		return path
	return path.get_base_dir()


func copy_selected() -> bool:
	var paths := selected_paths()
	if paths.is_empty():
		return false
	copied_paths.assign(paths)
	copied_path = copied_paths[0]
	return true


func can_paste() -> bool:
	if copied_paths.is_empty() and not copied_path.is_empty():
		return FileUtils.exists(copied_path)
	for path in copied_paths:
		if not FileUtils.exists(path):
			return false
	return not copied_paths.is_empty()


func paste_selected() -> void:
	var item := get_selected()
	context_path = "" if item == null or is_placeholder(item) else FileUtils.normalize_path(str(item.get_metadata(0)))
	paste_copied()
	pass


func show_context_menu(local_position: Vector2i) -> void:
	menu.clear()
	menu.add_item(I18n.t("editor.new_file"), MenuAction.NEW_FILE)
	menu.add_item(I18n.t("editor.new_folder"), MenuAction.NEW_FOLDER)
	menu.add_separator()
	menu.add_item(I18n.t("common.copy"), MenuAction.COPY)
	menu.set_item_disabled(menu.item_count - 1, context_path.is_empty())
	menu.add_item(I18n.t("editor.paste"), MenuAction.PASTE)
	menu.set_item_disabled(menu.item_count - 1, not can_paste())
	menu.add_separator()
	menu.add_item(I18n.t("common.delete"), MenuAction.DELETE)
	menu.set_item_disabled(menu.item_count - 1, context_path.is_empty())
	PopupMenuStyle.apply(menu)
	var popup_position := Vector2i(global_position) + local_position
	menu.popup(Rect2i(popup_position, Vector2i.ZERO))
	pass


func on_menu_action(action: int) -> void:
	match action:
		MenuAction.NEW_FILE:
			prompt_create(CreateKind.FILE)
		MenuAction.NEW_FOLDER:
			prompt_create(CreateKind.FOLDER)
		MenuAction.COPY:
			copy_selected()
		MenuAction.PASTE:
			paste_copied()
		MenuAction.DELETE:
			prompt_delete()
	pass


func prompt_create(kind: CreateKind) -> void:
	pending_create_kind = kind
	name_dialog.title = I18n.t("editor.new_folder") if kind == CreateKind.FOLDER else I18n.t("editor.new_file")
	name_dialog.dialog_text = I18n.t("editor.name_prompt")
	name_edit.text = ""
	name_dialog.popup_centered()
	name_edit.grab_focus.call_deferred()
	pass


func on_name_confirmed() -> void:
	var entry_name := name_edit.text.strip_edges()
	if not FileUtils.is_valid_file_name(entry_name):
		Alert.alert(I18n.t("editor.invalid_name"), Colors.error)
		return
	var directory := target_directory(context_path)
	var path := FileUtils.normalize_path(directory.path_join(entry_name))
	if FileUtils.exists(path):
		Alert.alert(I18n.t("editor.name_exists"), Colors.error)
		return
	var error := DirAccess.make_dir_recursive_absolute(path) if pending_create_kind == CreateKind.FOLDER else FileUtils.write_string_to_file(path, "")
	if error != OK:
		Alert.alert(I18n.t("editor.create_failed"), Colors.error)
		return
	AgentEvents.events.editor_file_created.emit(path)
	select_path(path)
	Alert.alert(StringUtils.format(I18n.t("editor.created"), entry_name), Colors.success)
	pass


func paste_copied() -> void:
	var sources: Array[String] = []
	if not copied_paths.is_empty():
		sources.assign(copied_paths)
	elif not copied_path.is_empty():
		sources.append(copied_path)
	if sources.is_empty() or not can_paste():
		Alert.alert(I18n.t("editor.copy_source_missing"), Colors.error)
		return
	var directory := target_directory(context_path)
	var targets: Array[String] = []
	for source in sources:
		var target := FileUtils.normalize_path(directory.path_join(source.get_file()))
		if targets.has(target) or FileUtils.exists(target):
			Alert.alert(I18n.t("editor.name_exists"), Colors.error)
			return
		targets.append(target)
	for index in sources.size():
		var error := FileUtils.copy(sources[index], targets[index])
		if error != OK:
			Alert.alert(I18n.t("editor.paste_failed"), Colors.error)
			return
		AgentEvents.events.editor_file_created.emit(targets[index])
	deselect_all()
	for target in targets:
		select_path(target)
	var pasted_label := targets[0].get_file() if targets.size() == 1 else str(targets.size())
	Alert.alert(StringUtils.format(I18n.t("editor.pasted"), pasted_label), Colors.success)
	pass


func prompt_delete() -> void:
	var paths := selected_paths()
	var delete_label := context_path.get_file() if paths.size() <= 1 else str(paths.size())
	delete_dialog.dialog_text = StringUtils.format(I18n.t("editor.delete_confirm"), delete_label)
	delete_dialog.popup_centered()
	pass


func delete_context_entry() -> void:
	if not selected_paths().has(context_path):
		return
	delete_selected()
	pass


## Returns selected filesystem paths, dropping descendants when their parent folder is also selected.
func selected_paths() -> Array[String]:
	var paths: Array[String] = []
	var item := get_next_selected(null)
	while item != null:
		if not is_placeholder(item):
			var path := FileUtils.normalize_path(str(item.get_metadata(0)))
			if not path.is_empty() and FileUtils.is_relative_to(path, root_path) and FileUtils.exists(path):
				paths.append(path)
		item = get_next_selected(item)
	var top_level_paths: Array[String] = []
	for path in paths:
		var nested := false
		for parent_path in paths:
			if path != parent_path and FileUtils.is_relative_to(path, parent_path):
				nested = true
				break
		if not nested:
			top_level_paths.append(path)
	return top_level_paths


func ensure_loaded(item: TreeItem) -> void:
	if item == null or is_loaded(item):
		return
	var path := str(item.get_metadata(0))
	var placeholder := item.get_first_child()
	if placeholder != null:
		placeholder.free()
	populate(item, path)
	pass


func populate(parent: TreeItem, dir_path: String) -> void:
	var directory := DirAccess.open(dir_path)
	if directory == null:
		return
	var names: Array[String] = []
	directory.list_dir_begin()
	var entry_name := directory.get_next()
	while not entry_name.is_empty():
		if entry_name != "." and entry_name != ".." and not is_sidecar(dir_path, entry_name):
			names.append(entry_name)
		entry_name = directory.get_next()
	directory.list_dir_end()
	names.sort_custom(func(a: String, b: String) -> bool: return entry_before(dir_path, a, b))
	for entry in names:
		add_entry(parent, dir_path, entry)
	pass


## Godot keeps a `.uid` file beside every script and an `.import` file beside every imported asset;
## they belong to the engine, not to the workspace the user browses. A folder that happens to carry
## such a suffix is still listed.
static func is_sidecar(dir_path: String, entry_name: String) -> bool:
	if not (entry_name.ends_with(".uid") or entry_name.ends_with(".import")):
		return false
	return not DirAccess.dir_exists_absolute(dir_path.path_join(entry_name))


func add_entry(parent: TreeItem, dir_path: String, entry_name: String) -> void:
	var item := create_item(parent)
	if item == null:
		return
	var full_path := FileUtils.normalize_path(dir_path.path_join(entry_name))
	var is_directory := DirAccess.dir_exists_absolute(full_path)
	item.set_text(0, entry_name)
	item.set_tooltip_text(0, full_path)
	item.set_metadata(0, full_path)
	if is_directory:
		create_item(item)
		item.collapsed = true
	apply_icon(item)
	pass


## Applies the row icon; folders swap between the closed and open glyph for their expanded state.
func apply_icon(item: TreeItem) -> void:
	var path := str(item.get_metadata(0))
	var icon: Texture2D
	if DirAccess.dir_exists_absolute(path):
		icon = FileIcon.folder_texture(not item.collapsed)
	else:
		icon = FileIcon.texture(path)
	if icon != null:
		item.set_icon(0, icon)
	pass


## Re-applies every row icon so folder glyphs pick up a changed accent color.
func refresh_icons() -> void:
	var root := get_root()
	if root == null:
		return
	var item := root.get_first_child()
	while item != null:
		if not is_placeholder(item):
			apply_icon(item)
		item = item.get_next_in_tree()
	pass


static func entry_before(dir_path: String, a: String, b: String) -> bool:
	var a_dir := DirAccess.dir_exists_absolute(dir_path.path_join(a))
	var b_dir := DirAccess.dir_exists_absolute(dir_path.path_join(b))
	if a_dir != b_dir:
		return a_dir
	return a.naturalnocasecmp_to(b) < 0
