extends SubViewport

## Preserve one resolved view per finished model. Only the sculpture
## texture is sampled. No screen capture or readback to the CPU.
const COPY := preload("Cameo.gdshader")
const SIDE := 8
const TILE := 160
var stamp := TextureRect.new()
var stars := MultiMeshInstance2D.new()
var printed: Dictionary[int, int] = {}
var pending: GeometricGenesis.GeometrySeal


func setup(surface: Texture2D, dust: MultiMeshInstance2D) -> void:
	name = "Cameos"
	transparent_bg = true
	disable_3d = true
	gui_disable_input = true
	handle_input_locally = false
	var ink := ShaderMaterial.new()
	ink.shader = COPY
	stamp.material = ink
	stamp.texture = surface
	stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stamp.size = Vector2.ONE * TILE
	add_child(stamp)
	# Most of the spiral galaxy lives outside the opaque depth pass.
	stamp.clip_contents = true
	stars.visible = false
	stars.multimesh = dust.multimesh
	stars.material = dust.material
	stars.position = stamp.size * 0.5
	stamp.add_child(stars)
	release()
	pass


func release() -> void:
	render_target_update_mode = UPDATE_DISABLED
	pending = null
	printed.clear()
	size = Vector2i(2, 2)
	pass


static func tile_origin(index: int) -> Vector2:
	return Vector2(index % SIDE, index / SIDE) * TILE


func has_pose(seal: GeometricGenesis.GeometrySeal) -> bool:
	return printed.get(seal.index, 0) == seal.turn


## A turn may be preempted before it reaches its resting pose. In that
## case the original compass drawing is the only ink carried to the wing.
func record(seal: GeometricGenesis.GeometrySeal, span: float) -> void:
	if pending != null and pending != seal:
		render_target_update_mode = UPDATE_DISABLED
		pending = null
	if seal == null or pending != null or has_pose(seal):
		return
	if size.x != SIDE * TILE:
		render_target_clear_mode = CLEAR_MODE_ONCE
		size = Vector2i.ONE * SIDE * TILE
	pending = seal
	stamp.position = tile_origin(seal.index)
	stars.visible = int(seal.sculpture.x) == GeometricGenesis.Sculpture.GALAXY
	stars.scale = Vector2.ONE * TILE / maxf(1.0, span)
	render_target_update_mode = UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(on_stamp_printed):
		RenderingServer.frame_post_draw.connect(on_stamp_printed, CONNECT_ONE_SHOT)
	pass


func on_stamp_printed() -> void:
	if pending != null:
		printed[pending.index] = pending.turn
		pending = null
	pass


func paint(canvas: Node2D, seal: GeometricGenesis.GeometrySeal, pos: Vector2, radius: float, alpha: float) -> void:
	var half := Vector2.ONE * radius
	var source := Rect2(tile_origin(seal.index) + Vector2.ONE, Vector2.ONE * (TILE - 2))
	canvas.draw_texture_rect_region(get_texture(), Rect2(pos - half, half * 2.0), source, Color(Color.WHITE, alpha))
	pass
