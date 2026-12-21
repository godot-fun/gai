extends RefCounted

## A read-only description of the visible type on the page. All rectangles
## are in the grade's canvas, independent of the internal render resolution.
## Cached rows keep geometry, instance IDs and signatures only.
const MAX_NODES := 2400
const MAX_ROWS := 48
const MAX_LINE_LENGTH := 512
const LINES_PER_EDGE := 8

class Row:
	var cells: Array[Rect2] = []
	var id := 0
	var source_id := 0
	var rich := false
	var priority := 0.0
	var signature := 0

	func _init(control: Control, line: int) -> void:
		source_id = control.get_instance_id()
		id = hash([source_id, line])
		pass

var rows: Array[Row] = []
var cache: Dictionary[int, Row] = {}
var remaining := MAX_NODES
var inverse := Transform2D.IDENTITY


func collect(root: Node, overlay: Control, stage_size: Vector2, excluded: Node) -> Array[Row]:
	for row in rows:
		cache[row.id] = row
	rows = []
	remaining = MAX_NODES
	inverse = overlay.get_global_transform_with_canvas().affine_inverse()
	visit(root, Rect2(Vector2.ZERO, stage_size), excluded)
	cache.clear()
	return rows


func visit(node: Node, clip: Rect2, excluded: Node) -> void:
	remaining -= 1
	if node == excluded or node is Viewport or node is LineEdit or node is TextEdit:
		return
	if node is CanvasLayer and not (node as CanvasLayer).visible:
		return
	if node is CanvasItem and (not (node as CanvasItem).is_visible_in_tree() or (node as CanvasItem).modulate.a < 0.01):
		return
	if node is Control:
		var control := node as Control
		var is_text := control is Label or control is RichTextLabel or control is Button
		if is_text or control.clip_contents:
			var local := inverse * control.get_global_transform_with_canvas()
			var bounds := local * Rect2(Vector2.ZERO, control.size)
			if control.clip_contents:
				clip = clip.intersection(bounds)
				if not clip.has_area():
					return
			var upright := local.x.x > 0.0 and local.y.y > 0.0 and is_zero_approx(local.x.y) and is_zero_approx(local.y.x)
			if is_text and upright and control.self_modulate.a > 0.01 and clip.intersects(bounds):
				var visible := clip.intersection(bounds)
				if control is Label:
					read_label(control, local, visible)
				elif control is RichTextLabel:
					read_rich(control, local, visible)
				else:
					read_button(control, local, visible)
	# Start at the newest messages on long, scrolled transcripts.
	for i in range(node.get_child_count() - 1, -1, -1):
		if remaining <= 0 or rows.size() >= MAX_ROWS:
			break
		visit(node.get_child(i), clip, excluded)
	pass


func add_cell(row: Row, rect: Rect2, clip: Rect2) -> void:
	# A clipped ascender or a line above the scroll window must not lift
	# a strip of the neighbouring toolbar along with the glyph.
	if rect.size.x >= 2.0 and rect.size.y >= 8.0 and clip.encloses(rect):
		row.cells.append(rect)
	pass


func read_label(label: Label, local: Transform2D, clip: Rect2) -> void:
	var text := label.text
	var count := mini(text.length(), MAX_LINE_LENGTH)
	if label.visible_characters >= 0:
		count = mini(count, label.visible_characters)
	var row := Row.new(label, 0)
	var previous := Rect2()
	for i in count:
		if text.unicode_at(i) <= 32:
			continue
		var rect := label.get_character_bounds(i)
		if rect == previous or not rect.has_area():
			continue
		if rect.position.y != previous.position.y and not row.cells.is_empty():
			rows.append(row)
			if rows.size() >= MAX_ROWS:
				return
			row = Row.new(label, i)
		add_cell(row, local * rect, clip)
		previous = rect
	if not row.cells.is_empty():
		rows.append(row)
	pass


## RichTextLabel reports wrapped line ranges and widths. Shape each
## visible line once, then fit its advances to the actual styled width.
## Grapheme boundaries keep combining marks with their base letters.
func read_rich(body: RichTextLabel, local: Transform2D, clip: Rect2) -> void:
	if not body.is_finished() or body.get_total_character_count() == 0:
		return
	var style := body.get_theme_stylebox("normal")
	var origin := style.get_offset()
	var room := body.size - style.get_minimum_size()
	origin.y -= body.get_v_scroll_bar().value
	if body.vertical_alignment != VERTICAL_ALIGNMENT_TOP:
		origin.y += aligned_offset(body.vertical_alignment, room.y - body.get_content_height())
	var count := body.get_line_count()
	var text := body.get_parsed_text()
	var font := body.get_theme_font("normal_font")
	var font_size := body.get_theme_font_size("normal_font_size")
	var from_y := (clip.position.y - local.origin.y) / local.y.y - origin.y
	var to_y := from_y + clip.size.y / local.y.y
	var first := lower_bound(body, count, from_y - 0.01)
	var end := lower_bound(body, count, to_y)
	# Sample both ends of a long message. Adding a line only changes
	# the boundary of the sample, keeping flights on the other rows.
	var lines := PackedInt32Array()
	for i in range(first, end):
		if body.get_line_width(i) > 0:
			lines.append(i)
	for j in lines.size():
		if rows.size() >= MAX_ROWS:
			break
		if j >= LINES_PER_EDGE and j < lines.size() - LINES_PER_EDGE:
			continue
		var i := lines[j]
		var top := body.get_line_offset(i)
		var span := body.get_line_range(i)
		var width := body.get_line_width(i)
		# A wrapped style run can omit its last cluster from the range.
		# The next run starts after it and any discarded break spaces.
		var stop := body.get_line_range(i + 1).x if i + 1 < count else text.length()
		if span.x < 0 or stop <= span.x or stop > text.length() or stop - span.x > MAX_LINE_LENGTH:
			continue
		var line := text.substr(span.x, stop - span.x).strip_edges(false, true)
		var pos := origin + Vector2(aligned_offset(body.horizontal_alignment, room.x - width), top)
		var visible := line.length()
		if body.visible_characters >= 0:
			visible = mini(visible, body.visible_characters - span.x)
		if visible > 0:
			var row := Row.new(body, i)
			row.rich = true
			shape_row(line, font, font_size, Rect2(pos, Vector2(width, body.get_line_height(i))), visible, local, clip, row)
	pass


static func lower_bound(body: RichTextLabel, count: int, offset: float) -> int:
	var first := 0
	while first < count:
		var middle := (first + count) >> 1
		if body.get_line_offset(middle) < offset:
			first = middle + 1
		else:
			count = middle
	return first


func read_button(button: Button, local: Transform2D, clip: Rect2) -> void:
	if button.icon != null or button.text.is_empty() or button.text.length() > MAX_LINE_LENGTH or "\n" in button.text:
		return
	var font := button.get_theme_font("font")
	var font_size := button.get_theme_font_size("font_size")
	var style := button.get_theme_stylebox("normal")
	var room := button.size - style.get_minimum_size()
	var size := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	if size.x > room.x + 1.0:
		return
	var pos := style.get_offset() + Vector2(aligned_offset(button.alignment, room.x - size.x), (room.y - size.y) * 0.5)
	shape_row(button.text, font, font_size, Rect2(pos.round(), size), button.text.length(), local, clip, Row.new(button, 0))
	pass


static func aligned_offset(alignment: int, space: float) -> float:
	if alignment == HORIZONTAL_ALIGNMENT_CENTER:
		return space * 0.5
	return space if alignment == HORIZONTAL_ALIGNMENT_RIGHT else 0.0


func shape_row(text: String, font: Font, font_size: int, bounds: Rect2, visible: int, local: Transform2D, clip: Rect2, row: Row) -> void:
	# Store geometry only. A hash also detects same-length edits.
	row.signature = hash([text.hash(), visible, font.get_instance_id(), font_size, bounds, local, clip])
	if cache.has(row.id) and cache[row.id].signature == row.signature:
		rows.append(cache[row.id])
		return
	var line := TextLine.new()
	line.add_string(text, font, font_size)
	var scale := bounds.size.x / maxf(1.0, line.get_line_width())
	var server := TextServerManager.get_primary_interface()
	var rid := line.get_rid()
	var first := 0
	for end in server.string_get_character_breaks(text, ""):
		if end > visible:
			break
		if text.unicode_at(first) > 32:
			# A single offset is ambiguous at a bidi boundary. The
			# selection of a whole grapheme gives both visual edges.
			for span in server.shaped_text_get_selection(rid, first, end):
				var rect := Rect2(bounds.position.x + span.x * scale, bounds.position.y, (span.y - span.x) * scale, bounds.size.y)
				add_cell(row, local * rect, clip)
		first = end
	if not row.cells.is_empty():
		rows.append(row)
	pass
