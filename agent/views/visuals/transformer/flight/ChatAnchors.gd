extends RefCounted

## Read only the visible question or reply, never a reasoning bubble. Cache
## one shaped line, but reapply the live canvas transform on every frame so
## an auto-scrolling message takes its insertion point along with it.
const Path := preload("FlightPath.gd")
var messages: VBoxContainer
var label: MarkdownRichTextLabel
var reading_reply := false
var text_length := -1
var word := ""
var extent := Vector2.ZERO
var first := Vector3.ZERO
var last := Vector3.ZERO


func bind(list: VBoxContainer) -> void:
	messages = list
	label = null
	word = ""
	text_length = -1
	pass


func find_label(reply: bool) -> MarkdownRichTextLabel:
	if not is_instance_valid(messages) or not messages.is_visible_in_tree():
		return null
	for i in range(messages.get_child_count() - 1, -1, -1):
		var node := messages.get_child(i)
		if node is UserBubble:
			return null if reply else (node as UserBubble).markdown_label
		if reply and node is AgentBubble:
			return (node as AgentBubble).markdown_label
	return null


## A single large delta can carry the first word above the scroll window
## before the letter forms. In that case select a still-visible piece of the
## same public stream once, while the particles are completely dispersed.
func choose_result(canvas: Control, preferred: String, tail: String) -> String:
	if preferred.is_empty() or locate(canvas, preferred, true).z > 0.0:
		return preferred
	var recent := Path.pick(tail, true)
	if not recent.is_empty() and locate(canvas, recent, true).z > 0.0:
		return recent
	return preferred


func locate(canvas: Control, piece: String, reply: bool, prefer_last: bool = false) -> Vector3:
	if piece.is_empty():
		return Vector3.ZERO
	if reading_reply != reply or not is_instance_valid(label) or not label.is_visible_in_tree():
		label = find_label(reply)
		reading_reply = reply
		text_length = -1
	if not is_instance_valid(label) or not label.is_visible_in_tree() or not label.is_finished():
		return Vector3.ZERO
	if word != piece or extent != label.size or text_length != label.get_total_character_count():
		text_length = label.get_total_character_count()
		extent = label.size
		word = piece
		var text := label.get_parsed_text()
		var a := text.find(piece)
		var b := text.rfind(piece)
		first = measure(label, text, a, piece.length())
		last = first if a == b else measure(label, text, b, piece.length())
	var use_first := reply and not prefer_last
	var point := project(canvas, label, first if use_first else last)
	if point.z == 0.0 and first != last:
		return project(canvas, label, last if use_first else first)
	return point


## Map a span to the engine's wrapped line, including its actual shaped
## width. The return vector contains the centre and em size in label space.
static func measure(body: RichTextLabel, raw: String, start: int, length: int) -> Vector3:
	if start < 0 or start >= raw.length() or body.size.x < 1.0:
		return Vector3.ZERO
	var line := body.get_character_line(start)
	if line < 0 or line >= body.get_line_count():
		return Vector3.ZERO
	var span := body.get_line_range(line)
	var text := raw.substr(span.x, span.y - span.x).trim_suffix("\n")
	if text.is_empty() or start < span.x:
		return Vector3.ZERO
	var left := start - span.x
	var font := body.get_theme_font("normal_font")
	var size := body.get_theme_font_size("normal_font_size")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var ratio := body.get_line_width(line) / maxf(1.0, width)
	var advance := font.get_string_size(text.left(left), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var end := font.get_string_size(text.left(left + length), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := 0.5 * (advance + end) * ratio
	var y := body.get_line_offset(line) + 0.5 * body.get_line_height(line)
	var p := body.get_theme_stylebox("normal").get_offset() + Vector2(x, y)
	return Vector3(p.x, p.y, size)


## Return normalized overlay coordinates. A message hidden behind the
## toolbar is outside the transcript even when it is inside the window.
static func project(canvas: Control, body: RichTextLabel, local: Vector3) -> Vector3:
	if local.z <= 0.0 or canvas.size.x < 1.0 or canvas.size.y < 1.0:
		return Vector3.ZERO
	var transform := body.get_global_transform_with_canvas()
	var screen := transform * Vector2(local.x, local.y)
	var parent := body.get_parent()
	while parent != null:
		if parent is Control and (parent as Control).clip_contents:
			var control := parent as Control
			var offset := control.get_global_transform_with_canvas().affine_inverse() * screen
			if not Rect2(Vector2.ZERO, control.size).has_point(offset):
				return Vector3.ZERO
		parent = parent.get_parent()
	var inverse := canvas.get_global_transform_with_canvas().affine_inverse()
	var uv := (inverse * screen) / canvas.size
	if not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv):
		return Vector3.ZERO
	return Vector3(uv.x, uv.y, (inverse * transform).y.length() * local.z / canvas.size.y)
