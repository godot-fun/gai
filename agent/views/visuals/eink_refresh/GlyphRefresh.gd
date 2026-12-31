extends RefCounted

## A streaming bubble can add several characters in a single 100 ms flush.
## Schedule the visible clusters once the label has laid out that batch.
const LIMIT := 24 # Matches the two uniform arrays in EInkRefresh.gdshader.
const SETTLE := 0.27
const FLUSH_SECONDS := ChatBubbleFlusher.FLUSH_MS * 0.001

var messages: VBoxContainer:
	set(value):
		if messages != value:
			clear()
			messages = value
var body: Control
var pending := 0
var thinking := false
var row := -1
var width := 0.0
var visible_length := -1
var thought_signature := 0
var cells: Array[Rect2] = []
var ages: Array[float] = []
var boxes := PackedVector4Array()
var clock := PackedFloat32Array()
var printed := Vector4.ZERO
var shielding := false


func _init() -> void:
	boxes.resize(LIMIT)
	clock.resize(LIMIT)
	pass


func clear() -> void:
	body = null
	pending = 0
	row = -1
	width = 0.0
	visible_length = -1
	thought_signature = 0
	cells.clear()
	ages.clear()
	pass


func queue_batch(amount: int, thought: bool) -> void:
	if not is_instance_valid(messages):
		return
	if thinking != thought:
		pending = 0
		thinking = thought
	pending = mini(LIMIT, pending + amount)
	pass


func is_printing() -> bool:
	if not is_instance_valid(messages) or not messages.is_visible_in_tree():
		return false
	return pending > 0 or (printed != Vector4.ZERO and not ages.is_empty() and ages[-1] < 0.125)


func advance(delta: float) -> void:
	for i in range(ages.size() - 1, -1, -1):
		ages[i] += delta
		if ages[i] >= SETTLE:
			ages.remove_at(i)
			cells.remove_at(i)
	pass


func observe() -> void:
	if not is_instance_valid(messages) or not messages.is_visible_in_tree() or messages.get_child_count() == 0:
		clear()
		return
	var bubble := messages.get_child(-1) as BubbleContainer
	var target: Control
	if not thinking and bubble is AgentBubble:
		target = (bubble as AgentBubble).markdown_label
	elif thinking and bubble is ThinkingBubble:
		target = (bubble as ThinkingBubble).body
	if not is_instance_valid(target) or not target.is_visible_in_tree():
		clear()
		return
	if not is_instance_valid(body) or body != target:
		var queued := pending
		clear()
		body = target
		pending = queued
		visible_length = maxi(0, bubble.chat_entry.body.length() - pending)
	if body is MarkdownRichTextLabel:
		measure_reply(body)
	elif body is TextEdit:
		measure_thought(body)
	pass


## The event updates ChatEntry immediately. The rendered text can still be
## one flush behind. Never pulse the previous end of the line while waiting.
func measure_reply(label: MarkdownRichTextLabel) -> void:
	if not label.is_finished() or label.get_line_count() == 0:
		return
	var last := label.get_line_count() - 1
	var available := label.raw_text.length()
	var amount := mini(pending, available - visible_length)
	if amount > 0:
		# A whole word can jump to the next row, or Markdown can collapse
		# its delimiters. Discard positions invalidated by that reflow.
		if row >= 0 and (row > last or label.get_line_width(row) < width):
			cells.clear()
			ages.clear()
		var additions: Array[Rect2] = []
		var parsed := label.get_parsed_text()
		var end := parsed.length()
		var origin := label.get_theme_stylebox("normal").get_offset()
		origin.y -= label.get_v_scroll_bar().value
		var font := label.get_theme_font("normal_font")
		var size := label.get_theme_font_size("normal_font_size")
		var remaining := amount
		# The first part of a flush can finish the preceding wrapped row.
		for line in range(last, maxi(-1, last - LIMIT), -1):
			if remaining <= 0 or line < row:
				break
			var start := label.get_line_range(line).x
			if start < 0 or start > end:
				break
			var offset := maxi(start, end - remaining * 2)
			var suffix := parsed.substr(offset, end - offset).replace(MarkdownParser.WORD_JOINER, "").right(remaining)
			var x := width if line == row else 0.0
			var pos := origin + Vector2(x, label.get_line_offset(line))
			var band := Rect2(pos, Vector2(label.get_line_width(line) - x, label.get_line_height(line)))
			additions = shape(suffix.trim_suffix("\n"), font, size, band) + additions
			remaining -= suffix.length()
			end = start
		schedule(additions)
		pending -= amount
	visible_length = available
	row = last
	width = label.get_line_width(last)
	pass


## Thinking previews use a read-only TextEdit. Its column bounds already
## account for wrapping, variable glyph advances and the internal scroll.
func measure_thought(edit: TextEdit) -> void:
	var line := edit.get_line_count() - 1
	var text := edit.get_line(line)
	var signature := text.hash()
	if row == line and signature == thought_signature:
		return
	var additions: Array[Rect2] = []
	var first := maxi(0, text.length() - pending)
	for end in TextServerManager.get_primary_interface().string_get_character_breaks(text.substr(first), ""):
		var column := first + end
		if text.unicode_at(column - 1) <= 32:
			continue
		var rect := Rect2(edit.get_rect_at_line_column(line, column))
		if rect.has_area() and (additions.is_empty() or additions[-1] != rect):
			additions.append(rect)
	schedule(additions)
	row = line
	thought_signature = signature
	pending = 0
	pass


## Keep combining accents with their base and use the shaped advances for
## proportional text. The real label supplies the end of the printed span.
func shape(text: String, font: Font, size: int, band: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if text.is_empty() or band.size.x < 1.0:
		return result
	var shaped := TextLine.new()
	shaped.add_string(text, font, size)
	var measured := shaped.get_line_width()
	if measured < 1.0:
		return result
	var scale := band.size.x / measured
	if scale > 1.15 or scale < 0.8:
		scale = 1.0
	var left := band.end.x - measured * scale
	var server := TextServerManager.get_primary_interface()
	var first := 0
	for stop in server.string_get_character_breaks(text, ""):
		if text.unicode_at(first) > 32:
			for span in server.shaped_text_get_selection(shaped.get_rid(), first, stop):
				var x := maxf(band.position.x, left + span.x * scale)
				var advance_width := left + span.y * scale - x
				if advance_width > 1.0:
					result.append(Rect2(x, band.position.y, advance_width, band.size.y))
		first = stop
	return result


func schedule(additions: Array[Rect2]) -> void:
	# Start the entire batch before the next regular flush, even on bursts.
	var delay := minf(0.042, FLUSH_SECONDS / maxi(1, additions.size()))
	for i in additions.size():
		if cells.size() == LIMIT:
			cells.pop_front()
			ages.pop_front()
		cells.append(additions[i])
		ages.append(-delay * i)
	pass


## Positions stay in label space until the last possible moment so a
## scrolling bubble carries the waveform with it. The shader uses pixels.
func upload(panel: Control, material: ShaderMaterial, sensor: ShaderMaterial) -> void:
	var bounds := Rect2()
	var count := 0
	if not cells.is_empty() and is_instance_valid(body) and body.is_visible_in_tree():
		var viewport := panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, panel.size)
		var local := body.get_global_transform_with_canvas()
		var clip := viewport.intersection(local * Rect2(Vector2.ZERO, body.size))
		var parent := body.get_parent()
		while parent != null and clip.has_area():
			if parent is Control and (parent as Control).clip_contents:
				var control := parent as Control
				clip = clip.intersection(control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size))
			parent = parent.get_parent()
		clip = clip.grow(0.01)
		for i in cells.size():
			var rect := local * cells[i]
			if not clip.encloses(rect):
				continue
			rect.position -= viewport.position
			boxes[count] = Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y)
			clock[count] = ages[i]
			bounds = rect if count == 0 else bounds.merge(rect)
			count += 1
	if count == 0 and printed == Vector4.ZERO and not shielding:
		return
	# The sensor samples the previous displayed frame. Rebase those pixels
	# during a reversal so the negative never creates a second, false edit.
	sensor.set_shader_parameter("driven", printed)
	shielding = printed != Vector4.ZERO
	printed = Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y)
	material.set_shader_parameter("driven", printed)
	material.set_shader_parameter("cell_count", count)
	if count > 0:
		material.set_shader_parameter("cells", boxes)
		material.set_shader_parameter("ages", clock)
	pass
