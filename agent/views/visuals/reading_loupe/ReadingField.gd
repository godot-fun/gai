extends RefCounted

## Visible typeset lines in bubble coordinates. Keep these local so the
## reading light follows a scroll between two layout measurements.

# Keep the outermost stroke inside the flat part of the convex element.
const CLEAR_DIAMETER := 1.55
const MAX_COMPACT_RADIUS := 1.16

var anchor := Vector2.ZERO
var radius_factor := 1.0
var zoom_limit := INF
var lines: Array[Rect2] = []
var line := Rect2()
var code_focus := Rect2()
var code_cell := Rect2()
var cursor := 0
var dwell := 0.0
var owner_id := 0
var code_score := -INF


static func text_body(bubble: Control) -> Control:
	if bubble is AgentBubble:
		return (bubble as AgentBubble).markdown_label
	if bubble is UserBubble:
		return (bubble as UserBubble).markdown_label
	if bubble is ThinkingBubble:
		return (bubble as ThinkingBubble).body
	if bubble is ToolBubble:
		return (bubble as ToolBubble).body
	if bubble is BashToolBubble:
		return (bubble as BashToolBubble).body
	if bubble is ResultBubble:
		return (bubble as ResultBubble).body
	return null


func clear_layout() -> void:
	lines.clear()
	code_focus = Rect2()
	code_cell = Rect2()
	code_score = -INF
	radius_factor = 1.0
	zoom_limit = INF
	pass


func measure(bubble: Control, body: Control, clip: Rect2, preferred: Vector2, radius: float) -> void:
	clear_layout()
	if radius <= 0.0 or not is_instance_valid(body) or not body.is_visible_in_tree():
		return
	var page := body.get_global_rect().intersection(clip)
	if not page.has_area():
		return
	page.position -= bubble.global_position
	var origin := body.global_position - bubble.global_position
	var preferred_y := preferred.y - bubble.global_position.y
	if body is MarkdownRichTextLabel:
		measure_markdown(body, origin, page, preferred_y)
	elif body is TextEdit:
		measure_plain(body, origin, page)
	if lines.is_empty():
		return
	compose(preferred_y, radius)
	if owner_id != bubble.get_instance_id() or not lines.any(near_current_line):
		owner_id = bubble.get_instance_id()
		cursor = 0
		dwell = 0.0
		line = lines[0]
	pass


func near_current_line(row: Rect2) -> bool:
	return absf(row.position.y - line.position.y) < row.size.y


## Tool results and reasoning previews are read-only TextEdits. Query the
## visible rows directly, including wrapped lines of a long tool result.
func measure_plain(body: TextEdit, origin: Vector2, page: Rect2) -> void:
	var height := body.get_line_height()
	if height <= 0:
		return
	var start := body.get_theme_stylebox("read_only").get_offset()
	start.y -= fposmod(body.scroll_vertical, 1.0) * height
	var top := origin.y + start.y
	var first := maxi(0, floori((page.position.y - top) / height))
	var end := ceili((page.end.y - top) / height)
	for index in range(first, end):
		var center := start + Vector2(1.0, (index + 0.5) * height)
		var at := body.get_line_column_at_pos(center, false, true)
		if at.y < 0 or at.x < 0:
			continue
		var wrap := body.get_line_wrap_index_at_column(at.y, at.x)
		var width := body.get_line_width(at.y, wrap)
		append_line(Rect2(origin.x + start.x, top + index * height, width, height), page)
	pass


func measure_markdown(body: MarkdownRichTextLabel, origin: Vector2, page: Rect2, preferred_y: float) -> void:
	if not body.is_finished() or body.get_total_character_count() == 0:
		return
	origin += body.get_theme_stylebox("normal").get_offset()
	origin.y -= body.get_v_scroll_bar().value
	var count := body.get_line_count()
	var first := maxi(0, lower_bound(body, count, page.position.y - origin.y) - 1)
	var end := lower_bound(body, count, page.end.y - origin.y)
	for index in range(first, end):
		var width := body.get_line_width(index)
		if width <= 0:
			continue
		var top := origin.y + body.get_line_offset(index)
		var row := Rect2(origin.x, top, width, body.get_line_height(index))
		if not body.backgrounds.is_empty():
			var character := body.get_line_range(index).x
			if character < 0 or character >= body.get_total_character_count():
				continue
			var paragraph := body.get_character_paragraph(character)
			var style: StyleBoxFlat = body.backgrounds.get(paragraph)
			if style != null and style == MarkdownStyle.code_header():
				continue
			if style != null and style == MarkdownStyle.code_panel():
				measure_code(body, paragraph, row, page, preferred_y)
				continue
		append_line(row, page)
	pass


func append_line(row: Rect2, page: Rect2) -> void:
	var visible := row.intersection(page)
	if visible.size.x > 0 and visible.size.y >= row.size.y * 0.55:
		lines.append(visible)
	pass


## A fenced block is a RichTextLabel table. Its outer paragraph includes
## cell padding and all code lines. Inspect just the visible part of the cell.
func measure_code(body: MarkdownRichTextLabel, paragraph: int, row: Rect2, page: Rect2, preferred_y: float) -> void:
	var index := 0
	for key: int in body.backgrounds:
		if key >= paragraph:
			break
		if body.backgrounds[key] == MarkdownStyle.code_panel():
			index += 1
	var source := body.code_blocks[index] if index < body.code_blocks.size() else ""
	var stride := Fonts.code().get_height(Typography.body_medium) + MarkdownStyle.line_spacing()
	var start := row.position.y + Margin.ma_2
	var rows := roundi((row.end.y - Margin.ma_3 - start) / stride)
	# Wrapped rows no longer correspond to source lines. In that case use
	# visible geometry even when the source is a single long expression.
	var mapped := source.length() < 32768 and source.count("\n") + 1 == rows
	var first := maxi(0, floori((page.position.y - start) / stride))
	var end := mini(rows, ceili((page.end.y - start) / stride))
	for i in range(first, end):
		var rect := Rect2(row.position.x + Margin.ma_4, start + stride * i, row.size.x - 2 * Margin.ma_4, stride)
		var visible := rect.intersection(page)
		if visible.size.x <= 0.0 or visible.size.y < stride * 0.55:
			continue
		var score := -absf(visible.get_center().y - preferred_y)
		# A declaration or return expression gives the eye a better stopping
		# place than a blank line or closing brace. Bound work on large fences.
		if mapped and i < 128:
			var text := source.get_slice("\n", i).strip_edges()
			if text.is_empty():
				continue
			var word := text.get_slice(" ", 0)
			if word in ["func", "def", "fn", "function", "class", "static"]:
				score += 5.0 * stride
			elif word in ["return", "var", "const", "let"] or text.contains(" = "):
				score += 2.0 * stride
		if score > code_score:
			code_focus = visible
			code_cell = row
			code_score = score
		lines.append(visible)
	pass


## Fit a compact message by its ink bounds. Longer passages park on a full
## line near the reading height. Only the highlight moves while reasoning.
func compose(preferred_y: float, radius: float) -> void:
	var bounds := lines[0]
	var best := lines[0]
	var best_score := INF
	for row: Rect2 in lines:
		bounds = bounds.merge(row)
		var score := absf(row.get_center().y - preferred_y) + maxf(0.0, radius * 0.42 - row.size.x)
		if score < best_score:
			best_score = score
			best = row
	if code_focus.has_area():
		best = code_focus
		anchor = best.position + Vector2(minf(best.size.x * 0.5, radius * 0.405), best.size.y * 0.5)
		# Leave room below a function signature for the start of its body.
		if best.end.y + best.size.y <= minf(bounds.end.y, code_cell.end.y):
			anchor.y += best.size.y * 0.43
		radius_factor = 1.055
	elif lines.size() <= 2 and bounds.size.length() <= radius * CLEAR_DIAMETER:
		# For a short answer, reserve both ends of the line. Grow the case
		# first, then limit the automatic zoom to the available clear aperture.
		anchor = bounds.get_center()
		var diagonal := bounds.size.length() / radius
		radius_factor = clampf(diagonal * 1.12, 0.87, MAX_COMPACT_RADIUS)
		zoom_limit = CLEAR_DIAMETER * radius_factor / diagonal
	elif bounds.size.length() < radius * 1.06:
		anchor = bounds.get_center()
		radius_factor = clampf(bounds.size.length() / radius * 1.025, 0.87, 1.065)
	else:
		anchor = best.position + Vector2(minf(best.size.x * 0.5, radius * 0.39), best.size.y * 0.5)
		radius_factor = lerpf(0.98, 1.055, smoothstep(3.0, 10.0, lines.size()))
	# Limit the sequence to rows inside the clear reading zone.
	var selected: Array[Rect2] = []
	for row: Rect2 in lines:
		if code_focus.has_area() and (row.position.y < best.position.y or not code_cell.intersects(row)):
			continue
		if absf(row.get_center().y - anchor.y) <= 0.34 * radius:
			selected.append(row)
	if selected.is_empty():
		selected.append(best)
	lines = selected
	pass


func advance(delta: float, thinking: bool) -> void:
	if lines.is_empty():
		return
	cursor = mini(cursor, lines.size() - 1)
	if thinking and cursor + 1 < lines.size():
		dwell += delta
		if dwell >= 1.1:
			dwell -= 1.1
			cursor += 1
	var next := lines[cursor]
	var weight := 1.0 - exp(-delta * 15.0)
	line = Rect2(line.position.lerp(next.position, weight), line.size.lerp(next.size, weight))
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
