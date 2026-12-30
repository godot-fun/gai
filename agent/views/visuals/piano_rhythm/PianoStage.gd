extends TextureRect

## A single transparent surface keeps the notes, glows and ink together
## before compositing behind the chat. The layout supplies a fixed bottom margin.
const COMPOSITE := preload("composite.gdshader")
const MAX_PIXELS := 5760000.0

var surface := SubViewport.new()
var canvas := Node2D.new()
var glow := ColorRect.new()
var paint := ShaderMaterial.new()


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
	glow.name = "Halation"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.z_index = 2
	var scatter := ShaderMaterial.new()
	scatter.shader = preload("halation.gdshader")
	glow.material = scatter
	canvas.add_child(glow)
	pass


func frame(extent: Vector2, edge: float, header: float) -> void:
	size = extent
	visible = size.x >= 180.0 and size.y >= 160.0
	if not visible:
		return
	var resolution := Vector2i((size * minf(1.0, sqrt(MAX_PIXELS / (size.x * size.y)))).ceil())
	surface.size = resolution
	canvas.scale = Vector2(resolution) / size
	glow.size = size
	paint.set_shader_parameter(&"toolbar", header / size.y)
	paint.set_shader_parameter(&"safe_edge", clampf(edge / size.y, 0.0, 1.0))
	pass
