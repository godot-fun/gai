extends SubViewport

## Redraw the UI canvases at reduced resolution, excluding the overlay itself.
## All six jump lengths reuse a single back buffer. The outer viewport keeps
## the preceding distances to detect newly drawn edges without a CPU readback.

const DISTANCE_SHADER := preload("ContourField.gdshader")
const CHARGE_SHADER := preload("ContourCharge.gdshader")
const JUMPS := [0, 32, 16, 8, 4, 2, 1]
const MAX_CELLS := 1024 * 640
const DISPLAY_BIT := 19
const FLASH_SECONDS := 0.56

var source: Viewport
var layers: Array[CanvasLayer] = []
var capture := SubViewport.new()
var charge_material := ShaderMaterial.new()
var priming := true
var decay_remainder := 0.0


func _init() -> void:
	name = "ContourField"
	render_target_clear_mode = CLEAR_MODE_NEVER
	transparent_bg = true
	capture.name = "Edges"
	for target: SubViewport in [self, capture]:
		target.disable_3d = true
		target.gui_disable_input = true
		target.render_target_update_mode = UPDATE_DISABLED
		target.size = Vector2i(2, 2)
	add_child(capture)
	pass


func setup(effect: Control) -> void:
	source = effect.get_viewport()
	capture.canvas_cull_mask = source.canvas_cull_mask
	var target := capture.get_viewport_rid()
	RenderingServer.viewport_attach_canvas(target, source.find_world_2d().canvas)
	# The app uses the default canvas. The preview also has a separate UI layer.
	var overlay := effect.get_canvas_layer_node()
	if overlay == null:
		capture.set_canvas_cull_mask_bit(DISPLAY_BIT, false)
	else:
		for sibling: Node in overlay.get_parent().get_children():
			if sibling is CanvasLayer and sibling.layer < overlay.layer and sibling.get_viewport() == source:
				layers.append(sibling)
				RenderingServer.viewport_attach_canvas(target, sibling.get_canvas())
				RenderingServer.viewport_set_canvas_stacking(target, sibling.get_canvas(), sibling.layer, sibling.get_index() + 1)

	var passes := CanvasLayer.new()
	passes.layer = 128
	capture.add_child(passes)
	for stride_px: int in JUMPS:
		var copy := BackBufferCopy.new()
		copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		passes.add_child(copy)
		var paint := ShaderMaterial.new()
		paint.shader = DISTANCE_SHADER
		paint.set_shader_parameter("stride_px", stride_px)
		add_pass(passes, paint)

	charge_material.shader = CHARGE_SHADER
	charge_material.set_shader_parameter("distances", capture.get_texture())
	add_pass(self, charge_material)
	pass


static func add_pass(parent: Node, paint: ShaderMaterial) -> void:
	var surface := ColorRect.new()
	surface.material = paint
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func fit(rect: Rect2, pitch: float) -> void:
	var scale := minf(0.5 / pitch, sqrt(MAX_CELLS / rect.get_area()))
	size = Vector2i(rect.size * scale).max(Vector2i(2, 2))
	capture.size = size
	var transform := Transform2D(0.0, -rect.position).scaled(Vector2(size) / rect.size)
	var target := capture.get_viewport_rid()
	RenderingServer.viewport_set_canvas_transform(target, source.find_world_2d().canvas, transform * source.canvas_transform)
	for layer in layers:
		if is_instance_valid(layer):
			RenderingServer.viewport_set_canvas_transform(target, layer.get_canvas(), transform * layer.transform)
	priming = true
	pass


## VisualLayer keeps the last effect mounted after a run. Release its targets
## when hidden but keep them warm for short pauses in the stream.
func shrink() -> void:
	size = Vector2i(2, 2)
	capture.size = size
	pass


func set_running(running: bool) -> void:
	render_target_update_mode = UPDATE_ALWAYS if running else UPDATE_DISABLED
	capture.render_target_update_mode = render_target_update_mode
	if not running:
		priming = true
	pass


func advance(delta: float) -> void:
	if priming:
		priming = false
		decay_remainder = 0.0
		charge_material.set_shader_parameter("decay", -1.0)
		return
	# Carry partial steps across frames so an 8-bit channel ages at the same
	# rate on high refresh displays, even when a step rounds down to zero.
	decay_remainder += 255.0 * delta / FLASH_SECONDS
	var steps := floorf(decay_remainder)
	decay_remainder -= steps
	charge_material.set_shader_parameter("decay", steps / 255.0)
	pass
