extends Node2D

## A small, private type plate. Only rerasterize when text changes. The grains
## read coverage in the vertex shader, so shaping, CJK and font fallback use
## Godot's own fonts without any GPU readback or CPU scan of the desktop.
const Flow := preload("TransformerFlow.gd")
const SIZE := Vector2i(1536, 768)
const TILE := Vector2(256, 112)
const WORD := Rect2(0, 336, 768, 264)
const REPLY := Rect2(0, 600, 1536, 168)
const LIMIT := 10

var plate := SubViewport.new()
var pieces: Array[String] = []
var word := ""
var reply := ""
var bounds := PackedVector4Array()
var word_rect := Vector4.ZERO
var reply_rect := Vector4.ZERO
var font_sizes := PackedInt32Array()


func setup(parent: SubViewport) -> void:
	plate.size = SIZE
	plate.disable_3d = true
	plate.gui_disable_input = true
	plate.handle_input_locally = false
	plate.transparent_bg = true
	plate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(plate)
	plate.add_child(self)
	bounds.resize(Flow.Sequence.CAPACITY)
	font_sizes.resize(Flow.Sequence.CAPACITY + 2)
	pass


static func shorten(text: String, limit: int = LIMIT) -> String:
	return text if text.length() <= limit else text.left(limit - 1) + "…"


func fit(text: String, box: Rect2, slot: int) -> Vector4:
	var font := Fonts.medium()
	var size := floori(box.size.y * 0.76)
	var span := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	size = maxi(1, floori(minf(size, size * (box.size.x - 8.0) / maxf(1.0, span))))
	font_sizes[slot] = size
	span = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var extent := Vector2(minf(box.size.x, span + 4.0), minf(box.size.y, size * 1.29)).ceil()
	var center := box.get_center()
	return Vector4(center.x, center.y, extent.x, extent.y)


func refresh(flow: Flow) -> bool:
	var changed := false
	if flow.opening < Flow.VECTOR_END and pieces.is_empty():
		for i in flow.sequence.pieces.size():
			var text := shorten(flow.sequence.pieces[i])
			pieces.append(text)
			var offset := Vector2(i % 6, floorf(float(i) / 6.0)) * TILE
			bounds[i] = fit(text, Rect2(offset, TILE), i)
		changed = true
	if not flow.selected.is_empty() and word != shorten(flow.selected):
		stamp_word(flow.selected)
		changed = true
	if not flow.returned and flow.closing >= 0.0 and reply.is_empty() and not flow.answer.strip_edges().is_empty():
		reply = flow.answer.strip_edges()
		if reply.length() > 36:
			reply = "…" + reply.right(35)
		reply_rect = fit(reply, REPLY, Flow.Sequence.CAPACITY + 1)
		changed = true
	if changed:
		update_plate()
	return changed


func stamp_word(piece: String) -> void:
	word = shorten(piece)
	word_rect = fit(word, WORD, Flow.Sequence.CAPACITY)
	pass


func reset() -> void:
	pieces.clear()
	word = ""
	reply = ""
	word_rect = Vector4.ZERO
	reply_rect = Vector4.ZERO
	bounds.fill(Vector4.ZERO)
	update_plate()
	pass


func update_plate() -> void:
	queue_redraw()
	plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


## Centre the visible ink, particularly for a full-width comma or full stop.
## The advance box is correct for a line, but can be mostly empty for one mark.
static func center_glyph(text: String, size: int, fallback: Vector2) -> Vector2:
	var server := TextServerManager.get_primary_interface()
	var key := Vector2i(size, 0)
	var glyph := GlyphAtlas.render_glyph(Fonts.medium(), text, server, key, size)
	if glyph.is_empty():
		return fallback
	var rid: RID = glyph.rid
	var index := server.font_get_glyph_index(rid, size, text.unicode_at(0), 0)
	var offset := server.font_get_glyph_offset(rid, key, index)
	return -offset - server.font_get_glyph_size(rid, key, index) * 0.5


func stamp(text: String, rect: Vector4, slot: int) -> void:
	var font := Fonts.medium()
	var size := font_sizes[slot]
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := 0.5 * (font.get_ascent(size) - font.get_descent(size))
	var offset := Vector2(-width * 0.5, baseline)
	if slot == Flow.Sequence.CAPACITY:
		offset.y -= size * 0.11
		if text.length() == 1:
			offset = center_glyph(text, size, offset)
	var pen := (Vector2(rect.x, rect.y) + offset).round()
	draw_string(font, pen, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
	pass


func _draw() -> void:
	for i in pieces.size():
		stamp(pieces[i], bounds[i], i)
	if not word.is_empty():
		stamp(word, word_rect, Flow.Sequence.CAPACITY)
	if not reply.is_empty():
		stamp(reply, reply_rect, Flow.Sequence.CAPACITY + 1)
	pass
