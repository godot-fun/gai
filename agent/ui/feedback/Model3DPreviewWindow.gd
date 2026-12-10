## Transient window hosting a [Model3DViewer]. Only the formats [Model3DHelper] can read open here.
class_name Model3DPreviewWindow
extends CommonWindow

## A model has no natural pixel size to fit like an image, so the window keeps a fixed share of the
## screen and the viewer frames the model inside it.
const WIDTH_PERCENT: int = 60
const HEIGHT_PERCENT: int = 80
const GROUP_NAME: StringName = &"model3d_preview_window"

var model_viewer: Model3DViewer


func _init() -> void:
	super()
	add_to_group(GROUP_NAME)
	model_viewer = Model3DViewer.new()
	container.add_child(model_viewer)
	apply_theme()
	pass


func set_scene(scene: Node3D) -> void:
	model_viewer.show_model(scene)
	pass


func get_scene() -> Node3D:
	return model_viewer.model


## Show the window centered; the viewer frames whatever model it currently holds.
func present_model() -> void:
	present_centered(WIDTH_PERCENT, HEIGHT_PERCENT)
	pass


func apply_theme() -> void:
	super()
	if container != null:
		var background := StyleBoxHelper.create_style_box_flat(ThemeColor.inset_surface, 0)
		container.add_theme_stylebox_override("panel", background)
	pass


####################################################################################################
# Static methods

## Whether a model preview window is currently open.
static func is_open() -> bool:
	return gdf.is_ready() and not gdf.gdf_node.get_tree().get_nodes_in_group(GROUP_NAME).is_empty()


## Load a model from a path, then open it through [method show_model].
static func show_window(path: String, i18n_title: String = "Model Preview") -> Model3DPreviewWindow:
	var scene := await Model3DHelper.async_load_scene(path)
	if scene == null:
		Alert.alert(I18n.t("Unable to load model"), Colors.error)
		return null
	i18n_title = StringUtils.format("{} - {}", path.get_file(), I18n.t(i18n_title))
	return show_model(scene, i18n_title)


## Open a centered preview for a model scene that is already loaded.
static func show_model(scene: Node3D, i18n_title: String = "Model Preview") -> Model3DPreviewWindow:
	var window := create_window(i18n_title)
	window.set_scene(scene)
	window.present_model()
	return window


static func create_window(i18n_title: String) -> Model3DPreviewWindow:
	var window := Model3DPreviewWindow.new()
	window.title = I18n.t(i18n_title)
	gdf.gdf_node.add_child(window)
	return window
