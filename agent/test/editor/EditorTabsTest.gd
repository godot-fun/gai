extends RefCounted

const TREE_DIR := "user://editor_file_tree_test"
const FILES_DIR := "user://editor_tabs_test"
const GAI_DIR := "user://editor_tabs_gai_test"


class EventRecorder extends RefCounted:
	var paths: Array[String] = []

	func record(path: String) -> void:
		paths.append(path)
		pass


static func editor_file_icon_matches_name_and_extension_test() -> void:
	assert(FileIcon.icon_path("res://player.gd").ends_with("godot.svg"))
	assert(FileIcon.icon_path("C:/src/Player.GD").ends_with("godot.svg"))
	assert(FileIcon.icon_path("res://scene.tscn").ends_with("godot-assets.svg"))
	assert(FileIcon.icon_path("Dockerfile").ends_with("docker.svg"))
	assert(FileIcon.icon_path("Makefile").ends_with("makefile.svg"))
	assert(FileIcon.icon_path(".editorconfig").ends_with("editorconfig.svg"))
	assert(FileIcon.icon_path(".gitignore").ends_with("git.svg"))
	assert(FileIcon.icon_path("notes.md").ends_with("markdown.svg"))
	assert(FileIcon.icon_path("pic.png").ends_with("image.svg"))
	assert(FileIcon.icon_path("data.json").ends_with("json.svg"))
	assert(FileIcon.icon_path("tank_final.glb").ends_with("3d.svg"))
	assert(FileIcon.icon_path("chair.blend").ends_with("blender.svg"))
	assert(FileColors.category_for_path("tank_final.glb") == FileColors.Category.MODEL_3D)
	assert(FileColors.color_for_path("tank_final.glb") == FileColors.model_3d_color)
	assert(FileIcon.icon_path("unknown.zzz").ends_with("file.svg"))
	pass


static func editor_tabs_open_and_save_test() -> void:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR))
	var note_path := directory.path_join("note.md")
	var other_path := directory.path_join("other.txt")
	var image_path := directory.path_join("pic.png")
	var binary_path := directory.path_join("blob.bin")
	FileUtils.write_string_to_file(note_path, "one")
	FileUtils.write_string_to_file(other_path, "two")
	FileUtils.write_string_to_file(image_path, "not-an-image")
	FileUtils.write_byte_array_to_file(binary_path, PackedByteArray([1, 0, 2]))

	assert(EditorDocument.can_open(note_path))
	assert(EditorDocument.can_open(image_path))
	assert(not EditorDocument.can_open(binary_path))
	assert(not EditorDocument.can_open(directory.path_join("missing.md")))

	var tabs := EditorTabs.new()
	var note := tabs.open_file(note_path)
	assert(note != null)
	assert(note.text == "one")
	assert(not note.is_dirty())
	assert(tabs.active_index == 0)
	note.text = "one!"
	assert(note.is_dirty())
	assert(tabs.dirty_files().size() == 1)

	var other := tabs.open_file(other_path)
	assert(other != null)
	assert(tabs.files.size() == 2)
	assert(tabs.active() == other)
	var again := tabs.open_file(note_path)
	assert(again == note)
	assert(again.text == "one!")
	assert(tabs.active_index == 0)
	assert(note.save() == OK)
	assert(not note.is_dirty())
	assert(FileUtils.read_file_to_string(note_path) == "one!")
	var image := tabs.open_file(image_path)
	assert(image != null)
	assert(image.kind == EditorDocument.Kind.IMAGE)
	assert(not image.is_dirty())
	assert(tabs.active_index == 2)

	tabs.close_at(2)
	assert(tabs.files.size() == 2)
	tabs.close_at(0)
	assert(tabs.files.size() == 1)
	assert(tabs.active() == other)
	tabs.close_at(0)
	assert(tabs.active() == null)
	assert(tabs.dirty_files().is_empty())
	pass


static func editor_view_factory_matches_document_kind_test() -> void:
	var text_document := EditorDocument.new()
	text_document.kind = EditorDocument.Kind.TEXT
	var image_document := EditorDocument.new()
	image_document.kind = EditorDocument.Kind.IMAGE
	var model_document := EditorDocument.new()
	model_document.kind = EditorDocument.Kind.MODEL_3D
	var text_view := EditorViewFactory.create(text_document)
	var image_view := EditorViewFactory.create(image_document)
	var model_view := EditorViewFactory.create(model_document)
	assert(text_view is EditorTextView)
	assert(image_view is EditorImageView)
	assert(model_view is EditorModel3DView)
	text_view.free()
	image_view.free()
	model_view.free()
	pass


## A glb written from a one-cube scene travels the same path as the tank model a user opens: the
## loader returns a real node tree instead of a blank editor pane.
static func editor_model_view_loads_glb_test() -> void:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_model"))
	var model_path := directory.path_join("cube.glb")
	assert(write_glb(model_path))
	assert(Model3DHelper.is_model_path(model_path))
	assert(EditorDocument.can_open(model_path))
	var document := EditorDocument.read(model_path)
	assert(document != null)
	assert(document.kind == EditorDocument.Kind.MODEL_3D)
	assert(not document.is_text())
	assert(document.text.is_empty())
	var scene := await Model3DHelper.async_load_scene(model_path)
	assert(scene != null)
	# The scene the viewer gets holds real, renderable meshes — not import-time nodes.
	assert(scene.find_children("*", "MeshInstance3D", true, false).size() == 1)
	scene.free()
	pass


static func model_viewer_frames_loaded_glb_test() -> void:
	var model_path := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_model/cube.glb"))
	var scene := await Model3DHelper.async_load_scene(model_path)
	assert(scene != null)
	var viewer := Model3DViewer.new()
	gdf.gdf_node.add_child(viewer)
	viewer.show_model(scene)
	assert(viewer.has_model())
	var bounds := viewer.model_bounds()
	assert(bounds.size.x > 0.0 and bounds.size.y > 0.0 and bounds.size.z > 0.0)
	# Framing puts the camera on the default orbit, looking at the model center.
	assert(viewer.distance > 0.0)
	assert(viewer.camera.position.is_equal_approx(viewer.target + viewer.view_axes()[2] * viewer.distance))
	# Zooming stays clamped and keeps aiming at the same target.
	var wide := viewer.distance
	viewer.zoom_by(0.5)
	assert(viewer.distance < wide)
	viewer.clear_model()
	assert(not viewer.has_model())
	viewer.free()
	pass


## The fit distance depends on the viewport aspect, and a preview window or an editor tab reaches its real
## size only after the model is handed over, so an untouched model is re-framed whenever the view resizes.
static func model_viewer_refits_on_resize_test() -> void:
	var model_path := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_model/cube.glb"))
	var scene := await Model3DHelper.async_load_scene(model_path)
	assert(scene != null)
	var viewer := Model3DViewer.new()
	gdf.gdf_node.add_child(viewer)
	# `stretch` hands the viewport size to the control, so resizing the viewer is what resizes the view.
	viewer.size = Vector2(1600, 900)
	viewer.show_model(scene)
	var wide := viewer.distance
	# A narrower view loses horizontal room, so the camera backs off to keep the same box in frame.
	viewer.size = Vector2(800, 900)
	assert(viewer.distance > wide)
	# Rotating and zooming is the user's framing choice: resizing must not undo it.
	viewer.zoom_by(0.5)
	var zoomed := viewer.distance
	viewer.size = Vector2(400, 900)
	assert(is_equal_approx(viewer.distance, zoomed))
	# Double click hands the framing back, so the next resize fits the model again.
	viewer.reset_view()
	var reset := viewer.distance
	viewer.size = Vector2(1600, 900)
	assert(viewer.distance < reset)
	viewer.clear_model()
	viewer.free()
	pass


static func write_glb(path: String) -> bool:
	var root := Node3D.new()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = BoxMesh.new()
	root.add_child(mesh_instance)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_scene(root, state)
	root.free()
	if error != OK:
		return false
	return FileUtils.write_byte_array_to_file(path, document.generate_buffer(state)) == OK


static func editor_tabs_close_under_folder_test() -> void:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_close_under"))
	var nested_path := directory.path_join("src/nested.md")
	var other_path := directory.path_join("other.md")
	FileUtils.write_string_to_file(nested_path, "nested")
	FileUtils.write_string_to_file(other_path, "other")
	var tabs := EditorTabs.new()
	assert(tabs.open_file(nested_path) != null)
	assert(tabs.open_file(other_path) != null)
	assert(tabs.close_under(directory.path_join("src")))
	assert(tabs.files.size() == 1)
	assert(tabs.active().path == other_path)
	assert(not tabs.close_under(directory.path_join("missing")))
	pass


static func editor_tabs_close_all_test() -> void:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_close_all"))
	var first_path := directory.path_join("first.md")
	var second_path := directory.path_join("second.md")
	FileUtils.write_string_to_file(first_path, "first")
	FileUtils.write_string_to_file(second_path, "second")
	var tabs := EditorTabs.new()
	assert(tabs.open_file(first_path) != null)
	assert(tabs.open_file(second_path) != null)
	tabs.close_all()
	assert(tabs.files.is_empty())
	assert(tabs.active_index == -1)
	assert(tabs.active() == null)
	pass


static func editor_tabs_close_others_test() -> void:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_close_others"))
	var first_path := directory.path_join("first.md")
	var second_path := directory.path_join("second.md")
	var third_path := directory.path_join("third.md")
	FileUtils.write_string_to_file(first_path, "first")
	FileUtils.write_string_to_file(second_path, "second")
	FileUtils.write_string_to_file(third_path, "third")
	var tabs := EditorTabs.new()
	assert(tabs.open_file(first_path) != null)
	assert(tabs.open_file(second_path) != null)
	assert(tabs.open_file(third_path) != null)
	tabs.close_others(1)
	assert(tabs.files.size() == 1)
	assert(tabs.active_index == 0)
	assert(tabs.active().path == second_path)
	pass


static func editor_tabs_gai_json_test() -> void:
	var workspace := FileUtils.normalize_path(ProjectSettings.globalize_path(GAI_DIR))
	var prior_workspace := Workspace.get_workspace_dir()
	Workspace.set_workspace_dir(workspace)
	var note_path := workspace.path_join("note.md")
	var other_path := workspace.path_join("other.txt")
	FileUtils.write_string_to_file(note_path, "one")
	FileUtils.write_string_to_file(other_path, "two")

	var tabs := EditorTabs.new()
	var note := tabs.open_file(note_path)
	assert(note != null)
	assert(tabs.open_file(other_path) != null)
	note.text = "one!"
	tabs.save()

	var loaded := EditorTabs.load()
	assert(loaded.files.size() == 2)
	assert(loaded.files[0].path == note_path)
	assert(loaded.files[0].text == "one!")
	assert(loaded.files[0].saved_text == "one")
	assert(loaded.files[1].path == other_path)
	assert(loaded.active_index == 1)
	Workspace.set_workspace_dir(prior_workspace)
	pass


static func editor_tabs_gai_load_clamps_active_index_test() -> void:
	var workspace := FileUtils.normalize_path(ProjectSettings.globalize_path(GAI_DIR + "_clamp"))
	var prior_workspace := Workspace.get_workspace_dir()
	Workspace.set_workspace_dir(workspace)
	var note_path := workspace.path_join("note.md")
	FileUtils.write_string_to_file(note_path, "one")
	var tabs := EditorTabs.new()
	assert(tabs.open_file(note_path) != null)
	tabs.save()
	var gai_path := Workspace.get_workspace_data_dir(EditorTabs.EDITOR_GAI)
	FileUtils.write_string_to_file(gai_path, FileUtils.read_file_to_string(gai_path).replace("\"active_index\": 0", "\"active_index\": 9"))
	var loaded := EditorTabs.load()
	assert(loaded.files.size() == 1)
	assert(loaded.active_index == 0)
	Workspace.set_workspace_dir(prior_workspace)
	pass


static func editor_file_tree_lists_workspace_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR))
	# The folder outlives a run, so entries left behind by an earlier test would break the exact listing.
	if DirAccess.dir_exists_absolute(root_path):
		assert(FileUtils.delete_file_or_directory(root_path) == OK)
	DirAccess.make_dir_recursive_absolute(root_path)
	DirAccess.make_dir_recursive_absolute(root_path.path_join(".git"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join(Workspace.DEFAULT_DATA_DIR_NAME))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("src/.godot"))
	FileUtils.write_string_to_file(root_path.path_join("readme.md"), "r")
	FileUtils.write_string_to_file(root_path.path_join("src/a.md"), "a")
	FileUtils.write_string_to_file(root_path.path_join("src/b.txt"), "b")

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var top := child_names(tree.get_root())
	# Dot folders are listed like any other entry; folders sort before files.
	assert(top.size() == 4)
	assert(top[0] == Workspace.DEFAULT_DATA_DIR_NAME)
	assert(top[1] == ".git")
	assert(top[2] == "src")
	assert(top[3] == "readme.md")

	var src := tree.get_root().get_child(2)
	tree.ensure_loaded(src)
	var nested := child_names(src)
	assert(nested.size() == 3)
	assert(nested[0] == ".godot")
	assert(nested[1] == "a.md")
	assert(nested[2] == "b.txt")
	tree.free()
	pass


## A file opened from outside the tree — a chat asset, the OS, the Git diff viewer — becomes the selected
## row, which first expands and loads the folded folders on the way down to it.
static func editor_file_tree_reveal_path_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_reveal"))
	# The folder outlives a run, and this test asserts that a freshly written file has no row yet.
	if DirAccess.dir_exists_absolute(root_path):
		assert(FileUtils.delete_file_or_directory(root_path) == OK)
	var deep_path := root_path.path_join("src/nested/deep.md")
	DirAccess.make_dir_recursive_absolute(deep_path.get_base_dir())
	assert(FileUtils.write_string_to_file(deep_path, "d") == OK)
	assert(FileUtils.write_string_to_file(root_path.path_join("readme.md"), "r") == OK)

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	# Folders start folded, so the deep row does not exist yet and nothing is selected.
	assert(tree.get_selected() == null)
	assert(tree.find_item_by_path(tree.get_root(), deep_path) == null)

	assert(tree.reveal_path(deep_path))
	var selected := tree.get_selected()
	assert(selected != null)
	assert(FileUtils.is_same_path(str(selected.get_metadata(0)), deep_path))
	# Every folder on the way stays expanded and shows the open glyph, so the row is on screen.
	var src := tree.find_item_by_path(tree.get_root(), root_path.path_join("src"))
	assert(src != null and not src.collapsed and src.get_icon(0) == FileIcon.folder_texture(true))
	var nested := tree.find_item_by_path(src, root_path.path_join("src/nested"))
	assert(nested != null and not nested.collapsed and nested.get_icon(0) == FileIcon.folder_texture(true))
	assert(tree.find_item_by_path(nested, deep_path).is_selected(0))

	# A second reveal of another file moves the selection instead of growing it.
	var readme_path := root_path.path_join("readme.md")
	assert(tree.reveal_path(readme_path))
	assert(FileUtils.is_same_path(str(tree.get_selected().get_metadata(0)), readme_path))
	assert(!selected.is_selected(0))
	# A file that appeared after the tree read its folder — the agent writing a new asset, an external
	# tool — has no row yet; the reveal re-reads the folder instead of giving up.
	var fresh_path := root_path.path_join("src/fresh.md")
	assert(FileUtils.write_string_to_file(fresh_path, "f") == OK)
	assert(tree.find_item_by_path(tree.get_root(), fresh_path) == null)
	assert(tree.reveal_path(fresh_path))
	assert(FileUtils.is_same_path(str(tree.get_selected().get_metadata(0)), fresh_path))
	# Same for a folder that did not exist when the tree was read.
	var added_file := root_path.path_join("added/deep/entry.md")
	DirAccess.make_dir_recursive_absolute(added_file.get_base_dir())
	assert(FileUtils.write_string_to_file(added_file, "e") == OK)
	assert(tree.reveal_path(added_file))
	assert(FileUtils.is_same_path(str(tree.get_selected().get_metadata(0)), added_file))
	# A case-insensitive path match still resolves the row: [method FileUtils.is_relative_to] ignores case
	# on Windows, so the reveal cannot slice the workspace prefix with a case-sensitive trim.
	if OSUtils.is_windows():
		assert(tree.reveal_path(deep_path.to_upper()))
		assert(FileUtils.is_same_path(str(tree.get_selected().get_metadata(0)), deep_path))
	# Paths outside this tree's workspace have no row to select.
	assert(!tree.reveal_path(FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_elsewhere/note.md"))))
	assert(!tree.reveal_path(root_path))
	tree.free()
	pass


## Opening a file from outside the tree — a chat asset, the OS, the Git diff viewer — reaches the editor
## through [signal AgentEvents.editor_file_selected]; the sidebar must select that file, unfolding the
## folded folders above it, so the row the user is looking at is the one highlighted.
static func editor_on_file_selected_reveals_in_file_tree_test() -> void:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR + "_reveal"))
	var deep_path := directory.path_join("src/inner/note.md")
	DirAccess.make_dir_recursive_absolute(deep_path.get_base_dir())
	assert(FileUtils.write_string_to_file(deep_path, "x") == OK)
	var other_path := directory.path_join("readme.md")
	assert(FileUtils.write_string_to_file(other_path, "r") == OK)
	var prior_workspace := Workspace.get_workspace_dir()
	Workspace.set_workspace_dir(directory)
	var editor: PanelContainer = load("res://agent/app/editor/Editor.tscn").instantiate()
	gdf.gdf_node.add_child(editor)
	AgentEvents.events.editor_file_selected.emit(deep_path)
	await gdf.gdf_node.get_tree().process_frame
	assert(editor.tabs.find_index(deep_path) >= 0)
	var selected: TreeItem = editor.file_tree.get_selected()
	assert(selected != null)
	assert(FileUtils.is_same_path(str(selected.get_metadata(0)), deep_path))
	# Switching tabs moves the sidebar selection with the shown file, not only opening does.
	AgentEvents.events.editor_file_selected.emit(other_path)
	await gdf.gdf_node.get_tree().process_frame
	assert(FileUtils.is_same_path(str(editor.file_tree.get_selected().get_metadata(0)), other_path))
	editor.activate_tab(editor.tabs.find_index(deep_path))
	assert(FileUtils.is_same_path(str(editor.file_tree.get_selected().get_metadata(0)), deep_path))
	editor.queue_free()
	await gdf.gdf_node.get_tree().process_frame
	Workspace.set_workspace_dir(prior_workspace)
	pass


static func editor_file_tree_folder_icon_follows_expanded_state_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_icons"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("src"))
	FileUtils.write_string_to_file(root_path.path_join("note.md"), "n")

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var folder := tree.get_root().get_first_child()
	var closed := folder.get_icon(0)
	assert(closed != null)
	assert(closed == FileIcon.folder_texture(false))

	folder.collapsed = false
	tree.on_item_collapsed(folder)
	var expanded := folder.get_icon(0)
	assert(expanded != null)
	assert(expanded != closed)
	assert(expanded == FileIcon.folder_texture(true))

	var note := folder.get_next()
	assert(note.get_icon(0) == FileIcon.texture(root_path.path_join("note.md")))
	tree.free()
	pass


static func editor_file_tree_empty_folder_keeps_folder_icon_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_empty"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("empty"))

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var folder := tree.get_root().get_first_child()
	assert(folder.get_icon(0) == FileIcon.folder_texture(false))

	folder.collapsed = false
	tree.ensure_loaded(folder)
	assert(folder.get_first_child() == null)
	tree.ensure_loaded(folder)
	assert(folder.get_first_child() == null)
	# An empty folder keeps the folder glyph instead of falling back to the generic file icon.
	var icon := folder.get_icon(0)
	assert(icon == FileIcon.folder_texture(not folder.collapsed))
	assert(icon != FileIcon.texture(root_path.path_join("empty")))
	tree.free()
	pass


static func editor_file_tree_refreshes_changed_folder_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_refresh"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("src/nested"))
	FileUtils.write_string_to_file(root_path.path_join("src/nested/file.txt"), "content")
	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var src := tree.get_root().get_first_child()
	tree.ensure_loaded(src)
	src.collapsed = false
	var new_path := root_path.path_join("src/new.txt")
	FileUtils.write_string_to_file(new_path, "new")
	AgentEvents.events.editor_file_created.emit(new_path)
	assert(src == tree.get_root().get_first_child())
	assert(not src.collapsed)
	assert(child_names(src).has("new.txt"))
	tree.free()
	pass


static func editor_file_tree_opens_on_double_click_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_open"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("src"))
	var note_path := FileUtils.normalize_path(root_path.path_join("note.md"))
	FileUtils.write_string_to_file(note_path, "n")

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var recorder := EventRecorder.new()
	AgentEvents.events.editor_file_selected.connect(recorder.record)

	var folder := tree.get_root().get_first_child()
	folder.select(0)
	assert(recorder.paths.is_empty())
	tree.on_item_activated()
	assert(recorder.paths.is_empty())
	assert(not folder.collapsed)

	var note := folder.get_next()
	note.select(0)
	assert(recorder.paths.is_empty())
	tree.on_item_activated()
	assert(recorder.paths.size() == 1)
	assert(FileUtils.normalize_path(recorder.paths[0]) == note_path)
	AgentEvents.events.editor_file_selected.disconnect(recorder.record)
	tree.free()
	pass


static func editor_file_tree_copies_selected_path_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_copy_selected"))
	var note_path := root_path.path_join("note.md")
	FileUtils.write_string_to_file(note_path, "note")
	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	assert(not tree.copy_selected())
	var note := tree.get_root().get_first_child()
	note.select(0)
	assert(tree.copy_selected())
	assert(tree.copied_path == note_path)
	tree.free()
	pass


static func editor_file_tree_copies_pastes_and_deletes_multiple_paths_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_multi_selected"))
	var first_path := root_path.path_join("a.md")
	var second_path := root_path.path_join("b.txt")
	var target_dir := root_path.path_join("dest")
	FileUtils.delete_file_or_directory(root_path)
	DirAccess.make_dir_recursive_absolute(target_dir)
	FileUtils.write_string_to_file(target_dir.path_join("nested.txt"), "nested")
	FileUtils.write_string_to_file(first_path, "first")
	FileUtils.write_string_to_file(second_path, "second")
	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var target := tree.get_root().get_first_child()
	var first := target.get_next()
	var second := first.get_next()
	tree.ensure_loaded(target)
	var nested := target.get_first_child()
	target.select(0)
	nested.select(0)
	assert(tree.selected_paths() == [target_dir])
	tree.deselect_all()
	first.select(0)
	second.select(0)
	assert(tree.selected_paths().size() == 2)
	assert(tree.drag_paths_for_item(first).size() == 2)
	assert(PackedStringArray(tree.drag_paths_for_item(target)) == PackedStringArray([target_dir]))
	assert(tree.copy_selected())
	assert(tree.copied_paths.size() == 2)
	tree.context_path = target_dir
	tree.paste_copied()
	assert(FileUtils.read_file_to_string(target_dir.path_join("a.md")) == "first")
	assert(FileUtils.read_file_to_string(target_dir.path_join("b.txt")) == "second")
	tree.reload(root_path)
	target = tree.get_root().get_first_child()
	first = target.get_next()
	second = first.get_next()
	first.select(0)
	second.select(0)
	assert(tree.delete_selected())
	assert(not FileAccess.file_exists(first_path))
	assert(not FileAccess.file_exists(second_path))
	tree.free()
	pass


static func editor_file_tree_pastes_into_selected_folder_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_paste_selected"))
	var source_path := root_path.path_join("note.md")
	var target_path := root_path.path_join("src/note.md")
	DirAccess.make_dir_recursive_absolute(root_path.path_join("src"))
	FileUtils.write_string_to_file(source_path, "note")
	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var folder := tree.get_root().get_first_child()
	var note := folder.get_next()
	note.select(0)
	assert(tree.copy_selected())
	assert(tree.can_paste())
	folder.select(0)
	tree.paste_selected()
	assert(FileUtils.read_file_to_string(target_path) == "note")
	tree.free()
	pass


static func editor_file_tree_delete_removes_selected_file_and_folder_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_delete"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("src"))
	var nested_path := FileUtils.normalize_path(root_path.path_join("src/nested.md"))
	var note_path := FileUtils.normalize_path(root_path.path_join("note.md"))
	var other_path := FileUtils.normalize_path(root_path.path_join("other.md"))
	FileUtils.write_string_to_file(nested_path, "nested")
	FileUtils.write_string_to_file(note_path, "n")
	FileUtils.write_string_to_file(other_path, "o")

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var recorder := EventRecorder.new()
	AgentEvents.events.editor_file_deleted.connect(recorder.record)

	var folder := tree.get_root().get_first_child()
	folder.select(0)
	assert(tree.delete_selected())
	assert(recorder.paths.size() == 1)
	assert(FileUtils.normalize_path(recorder.paths[0]) == root_path.path_join("src"))
	assert(not DirAccess.dir_exists_absolute(root_path.path_join("src")))
	assert(not FileAccess.file_exists(nested_path))

	var note := tree.get_selected()
	note.select(0)
	assert(tree.delete_selected())
	assert(recorder.paths.size() == 2)
	assert(FileUtils.normalize_path(recorder.paths[1]) == note_path)
	assert(not FileAccess.file_exists(note_path))
	assert(FileAccess.file_exists(other_path))
	assert(tree.get_selected().get_text(0) == "other.md")
	AgentEvents.events.editor_file_deleted.disconnect(recorder.record)
	tree.free()
	pass


static func editor_file_tree_lists_every_entry_test() -> void:
	var root_path := FileUtils.normalize_path(ProjectSettings.globalize_path(TREE_DIR + "_ignore"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("node_modules/pkg"))
	DirAccess.make_dir_recursive_absolute(root_path.path_join("target/debug"))
	FileUtils.write_string_to_file(root_path.path_join("node_modules/pkg/index.js"), "x")
	FileUtils.write_string_to_file(root_path.path_join("target/debug/out.txt"), "y")
	FileUtils.write_string_to_file(root_path.path_join("visible.md"), "v")
	FileUtils.write_string_to_file(root_path.path_join("visible.md.uid"), "uid")
	FileUtils.write_string_to_file(root_path.path_join("sprite.png.import"), "import")

	var tree := EditorFileTree.new()
	gdf.gdf_node.add_child(tree)
	tree.reload(root_path)
	var top := child_names(tree.get_root())
	# Folders first, then files — every entry is listed, ignore rules and sidecars included.
	assert(top == ["node_modules", "target", "sprite.png.import", "visible.md", "visible.md.uid"])
	tree.free()
	pass


static func child_names(item: TreeItem) -> Array[String]:
	var names: Array[String] = []
	var child := item.get_first_child()
	while child != null:
		if not EditorFileTree.is_placeholder(child):
			names.append(child.get_text(0))
		child = child.get_next()
	return names
