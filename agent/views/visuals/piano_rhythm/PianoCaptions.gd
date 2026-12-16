extends Node2D

## Captions stay inside the glass. At a shared speed, lines that fit on
## arrival cannot overtake one another, even in a very dense phrase.
const MAX_LINES := 12
const SPEED := 92.0
const LIFE := 4.4
const MAX_WIDTH := 356.0
const MAX_CHARS := 256


class FloatingLine:
	var source := ""
	var text := ""
	var anchor := Vector2.ZERO
	var position := Vector2.ZERO
	var width := 0.0
	var color := Color.WHITE
	var font_size := Typography.label_small
	var age := 0.0
	var life := LIFE


var bounds := Vector2.ZERO
var top := 0.0
var speed := SPEED
var max_width := MAX_WIDTH
var lines: Array[FloatingLine] = []


func reset() -> void:
	lines.clear()
	queue_redraw()
	pass


## Reflow short excerpts in the new width, keeping the pitch and fade phase.
func place(extent: Vector2, header: float, layout_scale: float) -> void:
	bounds = extent
	top = header
	speed = clampf(bounds.y - top, 1.0, SPEED * layout_scale)
	max_width = MAX_WIDTH * layout_scale
	if lines.is_empty():
		return
	var previous := lines.duplicate()
	reset()
	for line in previous:
		fit(line, line.age / line.life)
	pass


func add_line(text: String, origin: Vector2, color: Color, font_size: int) -> void:
	if lines.size() >= MAX_LINES or bounds.x <= 0.0 or bounds.y <= 0.0:
		return
	var line := FloatingLine.new()
	line.source = text.left(MAX_CHARS + 1)
	line.anchor = origin / bounds
	line.color = color
	line.font_size = font_size
	fit(line, 0.0)
	pass


func fit(line: FloatingLine, progress: float) -> void:
	var origin := line.anchor * bounds
	line.life = minf(LIFE, (origin.y - top - line.font_size - Margin.ma_1) / speed)
	if line.life < 0.45:
		return
	line.text = trim_line_text(line.source, line.font_size)
	if line.text.is_empty():
		return
	line.width = Fonts.medium().get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.font_size).x
	var half := line.width * 0.5 + Margin.ma_2
	if half * 2.0 > bounds.x:
		return
	line.age = progress * line.life
	line.position = Vector2(clampf(origin.x, half, bounds.x - half), origin.y - line.age * speed)
	for other in lines:
		if absf(other.position.y - line.position.y) < maxf(other.font_size, line.font_size) + Margin.ma_2:
			if absf(line.position.x - other.position.x) < half + 0.5 * other.width:
				return
	lines.append(line)
	queue_redraw()
	pass


func advance(delta: float) -> void:
	if lines.is_empty():
		return
	for index in range(lines.size() - 1, -1, -1):
		var line := lines[index]
		line.age += delta
		line.position.y -= speed * delta
		if line.age >= line.life:
			lines.remove_at(index)
	# The last removal also needs a repaint to clear the last line.
	queue_redraw()
	pass


## Bound shaping work even when a transcript contains a single very long line.
func trim_line_text(text: String, font_size: int) -> String:
	var font := Fonts.medium()
	var limit := minf(max_width, maxf(132.0, bounds.x * 0.26))
	limit = minf(limit, maxf(0.0, bounds.x - Margin.ma_4))
	var snippet := text.left(MAX_CHARS).replace("\n", " ").replace("\r", " ").strip_edges()
	if text.length() <= MAX_CHARS and font.get_string_size(snippet, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= limit:
		return snippet
	var low := 0
	var high := snippet.length()
	while low < high:
		var mid := (low + high + 1) / 2
		var width := font.get_string_size(snippet.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if width <= limit:
			low = mid
		else:
			high = mid - 1
	return snippet.left(low).strip_edges() + "…" if low > 0 else ""


func _draw() -> void:
	if lines.is_empty():
		return
	var font := Fonts.medium()
	var dark := ThemeColor.is_dark_theme()
	var outline := Colors.DARK_DEEP_SURFACE if dark else Colors.LIGHT_SURFACE
	for line in lines:
		var t := line.age / line.life
		var alpha := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.47, 1.0, t))
		var ink := line.color.lightened(0.58) if dark else line.color.darkened(0.24)
		var start := line.position - Vector2(line.width * 0.5, 0.0)
		draw_string_outline(font, start, line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.font_size, 4, Color(outline, alpha * 0.80))
		draw_string(font, start, line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.font_size, Color(ink, alpha))
	pass
