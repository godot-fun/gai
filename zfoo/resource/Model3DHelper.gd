class_name Model3DHelper
extends Object

## Runtime loading of 3D model files that are not project resources. Godot imports a `.glb` /
## `.gltf` under `res://` into a [PackedScene]; a plain file (workspace folder, `user://`) has to
## go through [GLTFDocument] instead.
##
##     var scene := await Model3DHelper.async_load_scene("C:/model/tank_final.glb")
##     if scene != null:
##         add_child(scene)

const glb := "glb"
const gltf := "gltf"
## Formats [method async_load_scene] can read. Other model files (`obj`, `fbx`, `stl`, ...) need an
## importer step and stay with the OS default program.
const EXTENSIONS: PackedStringArray = [glb, gltf]


static func is_model_path(path: String) -> bool:
	var clean_path := path.get_slice("?", 0).get_slice("#", 0)
	return EXTENSIONS.has(clean_path.get_extension().to_lower())


## Returns null for missing or unsupported files so the caller can present feedback.
## Reads the file on a worker thread and parses it on the calling thread. The parse has to stay on
## the main thread: a [GLTFState] parsed elsewhere only yields import-time [ImporterMeshInstance3D]
## nodes, which cannot be rendered, instead of [MeshInstance3D]s.
static func async_load_scene(path: String) -> Node3D:
	if not is_model_path(path) or not FileAccess.file_exists(path):
		return null
	var buffer: PackedByteArray = await ExecutorHelper.async_execute_pooled(
		func() -> PackedByteArray: return FileAccess.get_file_as_bytes(path))
	if buffer.is_empty():
		Log.error("model file read failed path:[{}]", path)
		return null
	return load_scene_from_buffer(buffer, path.get_base_dir())


## Parses [param buffer] and builds the scene. [param base_path] resolves the buffers and images a
## `.gltf` references by relative path.
static func load_scene_from_buffer(buffer: PackedByteArray, base_path: String) -> Node3D:
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	var error := document.append_from_buffer(buffer, base_path, state, 0)
	if error != OK:
		Log.error("model parse failed base:[{}] err:[{}]", base_path, error_string(error))
		return null
	var scene := document.generate_scene(state)
	if scene == null:
		Log.error("model scene generate failed base:[{}]", base_path)
	return scene
