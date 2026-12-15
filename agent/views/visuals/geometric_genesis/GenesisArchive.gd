extends Node2D

## A single texture holds the historical seals. The ink and the erase pass
## share a list of dirty cells so a late result updates only its own proof.
const MAX_EXTENT := 3072

var paper := SubViewport.new()
var eraser := Node2D.new()
var ink := Node2D.new()
var effect: GeometricGenesis
var cells: Array[Rect2] = []
var extent := Vector2.ZERO
var pending: Dictionary[int, GeometricGenesis.GeometrySeal] = {}
var printed: Dictionary[int, int] = {}


func setup(host: GeometricGenesis, stage: SubViewport) -> void:
	effect = host
	paper.size = Vector2i(2, 2)
	paper.transparent_bg = true
	paper.disable_3d = true
	paper.handle_input_locally = false
	paper.render_target_update_mode = SubViewport.UPDATE_DISABLED
	paper.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	stage.add_child(paper)
	var clear := ShaderMaterial.new()
	clear.shader = Shader.new()
	clear.shader.code = "shader_type canvas_item; render_mode blend_disabled; void fragment() { COLOR = vec4(0.0); }"
	eraser.material = clear
	paper.add_child(eraser)
	paper.add_child(ink)
	eraser.draw.connect(erase_cells)
	ink.draw.connect(print_cells)
	var flat := CanvasItemMaterial.new()
	flat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = flat
	show_behind_parent = true
	pass


## Pack the largest impressions first. Each rect includes its own formula
## and pen halos and stays fixed for the lifetime of this board.
func fit() -> void:
	cells.clear()
	extent = Vector2.ZERO
	var area := 0.0
	for i in effect.radii.size():
		var half := Vector2.ONE * (effect.radii[i] * 1.59 + 8.0)
		var label := effect.formula_layout[i]
		if label.has_area():
			half = half.max((label.get_center() - effect.positions[i]).abs() + label.size * 0.5)
		var box := Rect2(Vector2.ZERO, (half + Vector2.ONE * 3.0).ceil() * 2.0)
		cells.append(box)
		area += box.get_area()
	var width := ceilf(sqrt(area))
	var cursor := Vector2.ZERO
	for i in cells.size():
		if cursor.x + cells[i].size.x > width:
			cursor = Vector2(0.0, extent.y)
		cells[i].position = cursor
		extent = extent.max(cells[i].end)
		cursor.x += cells[i].size.x
	refresh(true)
	pass


func release() -> void:
	paper.render_target_update_mode = SubViewport.UPDATE_DISABLED
	paper.size = Vector2i(2, 2)
	cells.clear()
	pending.clear()
	printed.clear()
	extent = Vector2.ZERO
	ink.queue_redraw()
	eraser.queue_redraw()
	queue_redraw()
	pass


func invalidate(slot: int) -> void:
	printed.erase(slot)
	pass


func refresh(rebuild: bool = false) -> void:
	# Coalesce bursts of events before the next frame is rendered.
	pending.clear()
	if rebuild:
		printed.clear()
	if cells.is_empty() or effect.board_size == Vector2.ZERO:
		return
	for seal in effect.seals:
		if effect.in_history(seal) and printed.get(seal.index, 0) != seal.turn:
			pending[seal.index] = seal
	if not pending.is_empty():
		# A single-turn session needs no history texture. Allocate and clear
		# it on the first actual impression, independently of redraw timing.
		if paper.size == Vector2i(2, 2):
			paper.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
			var scale_factor := minf(1.0, MAX_EXTENT / maxf(extent.x, extent.y))
			paper.size = Vector2i((extent * scale_factor).round()).maxi(2)
			paper.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(paper.size) / extent)
		eraser.queue_redraw()
		ink.queue_redraw()
		paper.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()
	pass


func erase_cells() -> void:
	for slot in pending:
		eraser.draw_rect(cells[slot], Color.WHITE)
	pass


func print_cells() -> void:
	for slot in pending:
		var seal := pending[slot]
		effect.drawing.impression(ink, seal, cells[slot].get_center())
		printed[slot] = seal.turn
	pass


## Stagger the small constructions in a burst without delaying the
## newest turn. Both the impression and its glint follow the same clock.
static func arrival(last: int, turn: int, focus: GeometricGenesis.GeometrySeal) -> float:
	var order := float(turn - last) / (focus.turn - last)
	var start := 0.32 + 0.29*order
	return clampf((focus.growth - start) / 0.24, 0.0, 1.0)


func draw_stamp(slot: int, alpha: float, growth: float) -> void:
	var source := cells[slot]
	var scale_factor := Vector2(paper.size) / extent
	var extent_on_sheet := source.size * growth
	var pos := effect.positions[slot].round() - extent_on_sheet * 0.5
	var tint := Color(alpha, alpha, alpha, alpha)
	var pixels := Rect2(source.position * scale_factor, source.size * scale_factor)
	draw_texture_rect_region(paper.get_texture(), Rect2(pos, extent_on_sheet), pixels, tint)
	pass


func _draw() -> void:
	if cells.is_empty():
		return
	for seal in effect.seals:
		if not effect.in_history(seal):
			continue
		var fade := 1.0
		var growth := 1.0
		if seal == effect.outgoing:
			# The moving cameo must reach its slot before the stationary copy appears.
			var start := 0.704 if effect.drawing.cameos.has_pose(seal) else 0.54
			fade = smoothstep(start, GeometricGenesis.LANDING, effect.focus.growth)
		elif effect.outgoing != null and seal.turn > effect.outgoing.turn:
			var t := arrival(effect.outgoing.turn, seal.turn, effect.focus)
			fade = smoothstep(0.01, 0.75, t)
			growth = lerpf(0.31, 1.0, smoothstep(0.0, 0.74, t))
		if fade > 0.0:
			draw_stamp(seal.index, fade, growth)
	pass
