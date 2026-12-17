## Unit tests for [Model3DPreviewWindow]. Loaded with the other UI scripts by [code]agent/test/ui/UiTest.tscn[/code] ([UnitTest]).
extends RefCounted

const FILES_DIR := "user://model_preview_window_test"


## [method Model3DPreviewWindow.show_model] opens a centered window under the app node and frames the model.
func Model3DPreviewWindow_show_model_test() -> void:
	close_open_windows()
	var window := Model3DPreviewWindow.show_model(create_cube_scene(), "cube.glb - Model Preview")
	assert(window.visible)
	assert(window.title == "cube.glb - Model Preview")
	assert(window.get_parent() == gdf.gdf_node)
	assert(window.transient and not window.exclusive)
	assert(window.model_viewer.get_parent() == window.container)
	assert(Model3DPreviewWindow.is_open())
	assert(window.model_viewer.has_model())
	# Framing backs the camera off from the cube, and the bounds come from a real mesh.
	assert(window.model_viewer.model_bounds().size.x > 0.0)
	assert(window.model_viewer.distance > 0.0)
	assert(is_equal_approx(window.oversampling_override, DisplayScale.compute_ui_scale()))
	if has_display():
		var viewport := gdf.gdf_node.get_tree().root.get_visible_rect().size
		assert(window.size.x == int(viewport.x * Model3DPreviewWindow.WIDTH_PERCENT / 100.0))
		assert(window.size.y == int(viewport.y * Model3DPreviewWindow.HEIGHT_PERCENT / 100.0))
	# Hold the window open so a run with a display shows the preview.
	await ThreadUtils.async_sleep(1500)
	await close_window(window)
	assert(!Model3DPreviewWindow.is_open())
	pass


## [method Model3DPreviewWindow.show_window] loads a model file from a plain workspace path.
func Model3DPreviewWindow_show_window_test() -> void:
	close_open_windows()
	var model_path := write_cube_glb()
	assert(Model3DHelper.is_model_path(model_path))
	var window := await Model3DPreviewWindow.show_window(model_path, "Model Preview")
	assert(window != null)
	assert(window.title == "cube.glb - Model Preview")
	assert(window.model_viewer.model.find_children("*", "MeshInstance3D", true, false).size() == 1)
	await close_window(window)
	pass


## A path the helper cannot read reports a failure instead of opening an empty window.
func Model3DPreviewWindow_missing_path_test() -> void:
	close_open_windows()
	for filename: String in ["absent.glb", "absent.obj"]:
		var window := await Model3DPreviewWindow.show_window(FILES_DIR.path_join(filename), "Model Preview")
		assert(window == null)
		assert(!Model3DPreviewWindow.is_open())
	pass


## [method Model3DPreviewWindow] paints the frame from [ThemeColor] and the content from its inset surface.
func Model3DPreviewWindow_theme_test() -> void:
	var window := Model3DPreviewWindow.new()
	gdf.gdf_node.add_child(window)
	var border := window.get_theme_stylebox("embedded_border") as StyleBoxFlat
	assert(border.bg_color == ThemeColor.accent_surface)
	assert(window.get_theme_color("title_color") == ThemeColor.title_color)
	assert((window.container.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == ThemeColor.inset_surface)
	window.free()
	pass


## The headless dummy display clamps embedded windows to 1×1, so percent sizing is only measurable with a real one.
func has_display() -> bool:
	return DisplayServer.get_name() != "headless"


func close_open_windows() -> void:
	for child in gdf.gdf_node.get_children():
		if child is Model3DPreviewWindow:
			(child as Model3DPreviewWindow).on_close_requested()
	pass


func close_window(window: Model3DPreviewWindow) -> void:
	if is_instance_valid(window):
		window.on_close_requested()
	await gdf.gdf_node.get_tree().process_frame
	pass


func create_cube_scene() -> Node3D:
	var root := Node3D.new()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = BoxMesh.new()
	root.add_child(mesh_instance)
	return root


## Writes a one-cube glb the same way a modeling tool would, then returns the plain file path.
func write_cube_glb() -> String:
	var directory := FileUtils.normalize_path(ProjectSettings.globalize_path(FILES_DIR))
	var model_path := directory.path_join("cube.glb")
	var root := create_cube_scene()
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_scene(root, state)
	root.free()
	assert(error == OK)
	assert(FileUtils.write_byte_array_to_file(model_path, document.generate_buffer(state)) == OK)
	return model_path
