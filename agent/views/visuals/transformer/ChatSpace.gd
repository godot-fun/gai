extends RefCounted

## Keep the overlay's rectangle fixed. Dolly the artwork inside that plate
## when a long reply would cross the luminous word. Candidates are small
## shifts in UV space and a uniform zoom, never positions of UI controls.
const HOME := Vector3(0, 0, 1)
const CENTER := Vector2(0.5, 406.0 / 900.0)
const SHOTS := [
	HOME, Vector3(0.105, 0, 0.91), Vector3(0.18, 0, 0.78),
	Vector3(0.24, 0, 0.65), Vector3(0.294, 0, 0.51),
	Vector3(0, 0.126, 0.78), Vector3(0, -0.128, 0.78),
	Vector3(0.12, 0.15, 0.72), Vector3(0.12, -0.15, 0.72),
	Vector3(0.235, 0.166, 0.59), Vector3(0.235, -0.166, 0.59),
]

var shot := HOME
var motion := HOME
var target := HOME
var check_at := 0.0
var margin := Rect2()


func advance(canvas: Control, rect: Rect2, messages: VBoxContainer, time: float, delta: float) -> void:
	if time >= check_at and rect.has_area():
		target = choose(read_lines(canvas, rect, messages), target, inset(rect, margin))
		check_at = time + 0.26
	var weight := 1.0 - exp(-delta * 5.6)
	motion = motion.lerp(target, weight)
	shot = shot.lerp(motion, weight)
	pass


func unproject(uv: Vector2) -> Vector2:
	return (uv - Vector2(0.5 + shot.x, 0.5 + shot.y)) / shot.z + Vector2(0.5, 0.5)


## When the document covers every shot, keep the same moving image in
## the unused space beside the composer. Preserve the plate's aspect ratio.
static func inset(rect: Rect2, room: Rect2) -> Vector3:
	if not rect.has_area() or not room.has_area():
		return Vector3.ZERO
	var fit := room.size / rect.size
	var zoom := minf(0.33, minf(fit.x, fit.y))
	var center := (room.get_center() - rect.position) / rect.size - Vector2(0.5, 0.5)
	return Vector3(center.x, center.y, zoom)


## The chat is a VBox. Jump directly to the bottom visible card when
## scrolling back through a long history, independently of its length.
static func visible_end(messages: VBoxContainer, bottom: float) -> int:
	var low := 0
	var high := messages.get_child_count()
	while low < high:
		var mid := (low + high) >> 1
		var card := messages.get_child(mid) as Control
		if card == null or card.position.y < bottom:
			low = mid + 1
		else:
			high = mid
	return low


## Read only geometry. Find the first visible line by its vertical offset,
## then sample at most one viewport of lines even in a large document.
static func read_lines(canvas: Control, rect: Rect2, messages: VBoxContainer) -> Array[Rect2]:
	var rows: Array[Rect2] = []
	if not is_instance_valid(messages) or not messages.is_visible_in_tree():
		return rows
	var inverse := canvas.get_global_transform_with_canvas().affine_inverse()
	var list_to_canvas := inverse * messages.get_global_transform_with_canvas()
	var bottom := (list_to_canvas.affine_inverse() * rect.end).y
	var end := visible_end(messages, bottom)
	for index in range(end - 1, maxi(-1, end - 17), -1):
		var card := messages.get_child(index) as Control
		if card == null or not card.is_visible_in_tree():
			continue
		var bounds := list_to_canvas * card.get_rect()
		if bounds.end.y < rect.position.y:
			break
		var body: RichTextLabel
		if card is AgentBubble:
			body = (card as AgentBubble).markdown_label
		elif card is UserBubble:
			body = (card as UserBubble).markdown_label
		if not is_instance_valid(body) or not body.is_visible_in_tree() or not body.is_finished():
			# Large previews (code, media, tools) occupy a continuous area.
			if bounds.size.y > rect.size.y * 0.18:
				rows.append(Rect2((bounds.position - rect.position) / rect.size, bounds.size / rect.size))
			continue
		var tx := inverse * body.get_global_transform_with_canvas()
		var box := tx * Rect2(Vector2.ZERO, body.size)
		if box.end.y < rect.position.y:
			break
		if not box.intersects(rect):
			continue
		var scale := Vector2(tx.x.length(), tx.y.length()) / rect.size
		var base := (tx * body.get_theme_stylebox("normal").get_offset() - rect.position) / rect.size
		var first := 0
		var last := body.get_line_count()
		while first < last:
			var mid := (first + last) >> 1
			if base.y + scale.y * body.get_line_offset(mid) < 0.0:
				first = mid + 1
			else:
				last = mid
		for line in range(maxi(0, first - 1), mini(body.get_line_count(), first + 64)):
			var y := base.y + body.get_line_offset(line) * scale.y
			if y > 1.0:
				break
			var span := Vector2(body.get_line_width(line), body.get_line_height(line)) * scale
			if span.x > 0.0:
				rows.append(Rect2(Vector2(base.x, y), span))
	return rows


## Favor an unobstructed central glyph over the far edges of the corona.
## Normalize by the footprint so a page full of text doesn't always select
## the smallest shot. A small persistence cost prevents position hunting.
static func choose(rows: Array[Rect2], previous: Vector3, corner: Vector3 = Vector3.ZERO) -> Vector3:
	var best := HOME
	var least := INF
	for pose: Vector3 in SHOTS:
		var center := Vector2(pose.x, pose.y) + Vector2(0.5, 0.5) + (CENTER - Vector2(0.5, 0.5)) * pose.z
		var core := Rect2(center, Vector2.ZERO).grow(0.127 * pose.z)
		var rim := Rect2(center, Vector2.ZERO).grow(0.30 * pose.z)
		var score := (1.0 - pose.z) * 0.42 + previous.distance_to(pose) * 0.093
		for row in rows:
			score += core.intersection(row).get_area() / core.get_area()
			score += rim.intersection(row).get_area() / rim.get_area() * 0.27
		if score < least:
			least = score
			best = pose
	# Require a real opening before the artwork grows back onto the page.
	if corner.z > 0.0 and least > (0.55 if previous == corner else 0.84):
		return corner
	return best
