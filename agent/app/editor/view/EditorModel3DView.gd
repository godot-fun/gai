## Read-only 3D model view backed by [Model3DViewer]. Only the formats [Model3DHelper] can read open here.
class_name EditorModel3DView
extends EditorView

var model_viewer: Model3DViewer
var loading_path: String = ""


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	model_viewer = Model3DViewer.new()
	add_child(model_viewer)
	model_viewer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func open_document(document: EditorDocument) -> void:
	loading_path = document.path
	var scene := await Model3DHelper.async_load_scene(document.path)
	if loading_path != document.path:
		# The tab switched while the model was parsing.
		if scene != null:
			scene.queue_free()
		return
	if scene == null:
		Log.error("failed to display editor model path:[{}]", document.path)
		Alert.alert(I18n.t("Unable to load model"), Colors.error)
		return
	model_viewer.show_model(scene)
	pass


func focus_view() -> void:
	model_viewer.grab_focus()
	pass
