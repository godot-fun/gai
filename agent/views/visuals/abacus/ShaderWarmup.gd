extends RefCounted

## Compatibility renderers can link a program synchronously on its first
## draw. Probe the sky first. Only a slow first draw warrants submitting the
## 3D materials one at a time, before the entrance clock starts.
const PROBE_MSEC := 180
const PREVIEW_LAYER := 1 << 19
static var completed := false

var cameras: Array[Camera3D]
var masks := PackedInt32Array()
var queue: Array[GeometryInstance3D] = []
var current: GeometryInstance3D
var original_layer := 0
var start := Time.get_ticks_msec()
var probed := false
var stagger := false
var submitted := false


func _init(views: Array[Camera3D]) -> void:
	cameras = views
	for camera in cameras:
		masks.append(camera.cull_mask)
		camera.cull_mask = PREVIEW_LAYER
	pass


## Use the actual meshes and materials so the driver sees the same
## instancing flags, texture formats and render targets as in playback.
func advance(models_ready: bool) -> bool:
	if not probed:
		stagger = Time.get_ticks_msec() - start > PROBE_MSEC
		probed = true
	if not models_ready:
		return false
	if not submitted:
		submitted = true
		if stagger:
			var shaders: Array[Shader] = []
			for camera in cameras:
				for item: GeometryInstance3D in camera.get_parent().find_children("*", "GeometryInstance3D", true, false):
					var material := item.material_override as ShaderMaterial
					if material != null and not shaders.has(material.shader):
						queue.append(item)
						shaders.append(material.shader)
		else:
			restore()
		# Draw the small canvas effects before the first 3D pass.
		return false
	if current != null:
		current.layers = original_layer
		current = null
	if queue.is_empty():
		completed = true
		return true
	current = queue.pop_back()
	original_layer = current.layers
	current.layers = PREVIEW_LAYER
	return false


func restore() -> void:
	if current != null:
		current.layers = original_layer
		current = null
	for i in range(cameras.size()):
		cameras[i].cull_mask = masks[i]
	pass
