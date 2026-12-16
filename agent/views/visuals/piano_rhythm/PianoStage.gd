extends TextureRect

## A single transparent surface keeps the notes, glows and ink together
## before compositing over the chat. The input area is always clear.
const COMPOSITE := preload("composite.gdshader")
const MAX_PIXELS := 5760000.0

var surface := SubViewport.new()
var canvas := Node2D.new()
var paint := ShaderMaterial.new()
var bottom := 0.0
var input_height := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.transparent_bg = true
	surface.disable_3d = true
	surface.gui_disable_input = true
	surface.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(surface)
	surface.add_child(canvas)
	texture = surface.get_texture()
	material = paint
	paint.shader = COMPOSITE
	pass


func frame(extent: Vector2, edge: float, header: float) -> void:
	size = extent
	bottom = edge
	visible = size.x >= 180.0 and size.y >= 160.0
	if not visible:
		return
	var resolution := Vector2i((size * minf(1.0, sqrt(MAX_PIXELS / (size.x * size.y)))).ceil())
	surface.size = resolution
	canvas.scale = Vector2(resolution) / size
	paint.set_shader_parameter(&"toolbar", header / size.y)
	update_safe_edge()
	pass


## A growing editor or queue only moves the mask, never the notes in flight.
func on_chat_input_height_changed(height: float) -> void:
	input_height = height
	update_safe_edge()
	pass


func update_safe_edge() -> void:
	if size.y > 0.0:
		var edge := maxf(0.0, minf(bottom, size.y - input_height))
		paint.set_shader_parameter(&"safe_edge", edge / size.y)
	pass
