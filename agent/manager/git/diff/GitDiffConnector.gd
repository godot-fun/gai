class_name GitDiffConnector
extends Control

## Narrow center lane that visually connects corresponding old/new diff blocks.

signal revert_requested(hunk_index: int)

const MAX_FILLED_OFFSET_LINES := 3.0
const CURVE_SEGMENTS := 12
## An empty block (pure insertion/deletion side) is a thin bar this many lines above and below its boundary.
const EMPTY_BLOCK_HALF_LINES := 0.16
const REVERT_ICON_PATH := "res://agent/asset/mdi/keyboard_double_arrow_right.svg"
## Rasterize oversized so the icon stays crisp when drawn down to the button size.
const REVERT_ICON_RASTER_SCALE := 2.0

var left_edit: CodeEdit
var right_edit: CodeEdit
## Collapsed-gap index -> marker row, per side; pushed by the viewer whenever the fold layout changes.
var left_fold_lines: Dictionary[int, int] = {}
var right_fold_lines: Dictionary[int, int] = {}
class RevertButton:
	var hunk_index: int
	var rect: Rect2

	func _init(p_hunk_index: int, p_rect: Rect2) -> void:
		hunk_index = p_hunk_index
		rect = p_rect
		pass


class LineBlock:
	var start: float
	var end: float
	var empty: bool

	func _init(p_start: float, p_end: float, p_empty: bool = false) -> void:
		start = p_start
		end = p_end
		empty = p_empty
		pass

	func center() -> float:
		return (start + end) * 0.5


var hunks: Array[GitDiffParser.DiffHunk] = []
var revert_enabled := false
var revert_buttons: Array[RevertButton] = []
var hovered_button := -1
var revert_icons: Dictionary[Color, Texture2D] = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	clip_contents = false
	custom_minimum_size.x = ControlSize.lg
	resized.connect(queue_redraw)
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and hovered_button >= 0:
		hovered_button = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		queue_redraw()
	pass


## Only the revert buttons explain themselves; the empty lane shows no tooltip.
func _get_tooltip(at_position: Vector2) -> String:
	return I18n.t("git.revert_change") if button_at(at_position) >= 0 else StringUtils.EMPTY


func set_fold_lines(left_side: bool, lines: Dictionary[int, int]) -> void:
	if left_side:
		left_fold_lines = lines
	else:
		right_fold_lines = lines
	queue_redraw()
	pass


func set_editors(left: CodeEdit, right: CodeEdit) -> void:
	left_edit = left
	right_edit = right
	pass


func set_hunks(value: Array[GitDiffParser.DiffHunk]) -> void:
	hunks = value
	queue_redraw()
	pass


func set_revert_enabled(value: bool) -> void:
	revert_enabled = value
	queue_redraw()
	pass


# ---------------------------------------------------------------- drawing
func _draw() -> void:
	revert_buttons.clear()
	if left_edit == null or right_edit == null:
		return
	draw_fold_links()
	var line_height := float(left_edit.get_line_height())
	for index in hunks.size():
		var hunk := hunks[index]
		var old_rect := block_rect(left_edit, hunk.old_anchor(), hunk.old_count)
		var new_rect := block_rect(right_edit, hunk.new_anchor(), hunk.new_count)
		if old_rect.end < 0.0 and new_rect.end < 0.0 or old_rect.start > size.y and new_rect.start > size.y:
			continue
		if hunk.old_count <= 0 and hunk.new_count > 0:
			draw_insertion_marker(old_rect.center(), stroke_color(hunk))
		if absf(old_rect.center() - new_rect.center()) <= line_height * MAX_FILLED_OFFSET_LINES:
			draw_filled_connector(old_rect, new_rect, lane_color(hunk))
		else:
			draw_compact_connector(old_rect, new_rect, stroke_color(hunk))
		if revert_enabled:
			draw_revert_button(index, old_rect)
	pass


func draw_revert_button(index: int, old_rect: LineBlock) -> void:
	var button_size := float(ControlSize.xs)
	var line_height := float(left_edit.get_line_height())
	# Revert acts from left to right, so its stable anchor is the first row of the old block. Do not
	# move it to an unrelated right-side row when that anchor has scrolled outside the viewport.
	var center_y: float = old_rect.start + minf((old_rect.end - old_rect.start) * 0.5, line_height * 0.5)
	if center_y - button_size * 0.5 < 0.0 or center_y + button_size * 0.5 > size.y:
		return
	var rect := Rect2(Vector2(ControlSize.border_xs, center_y - button_size * 0.5), Vector2(button_size, button_size))
	revert_buttons.append(RevertButton.new(index, rect))
	var hovered := hovered_button == index
	if hovered:
		draw_style_box(StyleBoxHelper.create_style_box_flat(ThemeColor.selected_surface, ControlSize.radius_sm), rect)
	var icon_color := ThemeColor.accent_theme_color() if hovered else Color(ThemeColor.title_color, 0.82)
	draw_texture_rect(revert_icon(icon_color), rect, false)
	pass


## IDEA-style "apply left block to the right" glyph; tinted rasters are cached per color.
func revert_icon(color: Color) -> Texture2D:
	if not revert_icons.has(color):
		revert_icons[color] = ImageHelper.tint_svg(REVERT_ICON_PATH, color, REVERT_ICON_RASTER_SCALE)
	return revert_icons[color]


# ---------------------------------------------------------------- input
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var next_hover := button_at(event.position)
		if next_hover != hovered_button:
			hovered_button = next_hover
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hovered_button >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var index := button_at(event.position)
		if index >= 0:
			revert_requested.emit(index)
			accept_event()
	pass


func button_at(pos: Vector2) -> int:
	for button: RevertButton in revert_buttons:
		if button.rect.has_point(pos):
			return button.hunk_index
	return -1


# ---------------------------------------------------------------- connectors
## A filled band when the two blocks are nearly level.
func draw_filled_connector(old_rect: LineBlock, new_rect: LineBlock, color: Color) -> void:
	var right := size.x
	var left := left_edge()
	# A bare point tip thins to a hairline on steep slopes and detaches from the boundary stroke.
	var tip := link_width()
	var old_span := band_span(old_rect, new_rect, tip)
	var new_span := band_span(new_rect, old_rect, tip)
	var points := PackedVector2Array([
		Vector2(left, old_span.x), Vector2(right, new_span.x), Vector2(right, new_span.y), Vector2(left, old_span.y),
	])
	# clip_contents is off so the fill can reach left of this lane; clip vertically by hand.
	for clipped: PackedVector2Array in Geometry2D.intersect_polygons(points, clip_bounds(left, right)):
		draw_colored_polygon(clipped, color)
	pass


## Top/bottom of one band edge. An empty side facing a real block (insertion or deletion) narrows to
## a tip rather than a short vertical strip that would look like a real row.
func band_span(block: LineBlock, opposite: LineBlock, tip: float) -> Vector2:
	if block.empty and not opposite.empty:
		return Vector2(block.center() - tip, block.center() + tip)
	return Vector2(block.start, block.end)


func clip_bounds(left: float, right: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(left, 0.0), Vector2(right, 0.0), Vector2(right, size.y), Vector2(left, size.y)])


## Shows the exact insertion boundary across the old editor, which has no row to color.
func draw_insertion_marker(center_y: float, color: Color) -> void:
	if center_y < 0.0 or center_y > size.y:
		return
	# Soft like GitHub's boundary: a hint across the code, not a rule that competes with the text.
	draw_line(Vector2(-left_edit.size.x, center_y), Vector2(left_edge(), center_y), Color(color, Weights.w_6), link_width(), true)
	pass


## Links each collapsed-gap marker row on the left to the row with the same gap on the right.
func draw_fold_links() -> void:
	var half_line := float(left_edit.get_line_height()) * 0.5
	var left := left_edge()
	var color := Colors.surface_container_high
	for gap: int in left_fold_lines:
		if not right_fold_lines.has(gap):
			continue
		var old_y := row_top(left_edit, left_fold_lines[gap]) + half_line
		var new_y := row_top(right_edit, right_fold_lines[gap]) + half_line
		draw_clipped_polyline(curve_points(Vector2(left, old_y), Vector2(size.x, new_y)), color, link_width(), true)
	pass


## The split container keeps its grabber width between the left edit and this lane; drawing from
## the left edit's edge leaves no unfilled strip.
func left_edge() -> float:
	return minf(left_edit.global_position.x + left_edit.size.x - global_position.x, 0.0)


## One stroke for every lane line. Antialiased 1px strokes look thinner on steep curve segments
## than on flat ones, so the extra half pixel keeps the width visually even along a curve.
func link_width() -> float:
	return float(ControlSize.border_xs) * 1.5


## Dark theme: halfway from the editor surface to the changed-line fill, so the lane stays lighter than
## either pane. Light fills are already near-white, so blending them further would wash the lane out.
func lane_color(hunk: GitDiffParser.DiffHunk) -> Color:
	var fill := Colors.info_surface if hunk.is_modified() else Colors.error_surface if hunk.is_deleted() else Colors.success_surface
	return Colors.surface.lerp(fill, Weights.w_8) if ThemeColor.is_dark_theme() else fill


## Thin strokes need the saturated semantic hue; the muted fill tone reads as grey at line width.
func stroke_color(hunk: GitDiffParser.DiffHunk) -> Color:
	var hue := Colors.info if hunk.is_modified() else Colors.error if hunk.is_deleted() else Colors.success
	return Color(hue, Weights.w_9)


## Smoothstep S-curve: leaves and enters horizontally.
func curve_points(from: Vector2, to: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for segment in CURVE_SEGMENTS + 1:
		var progress := float(segment) / float(CURVE_SEGMENTS)
		var eased := progress * progress * (3.0 - 2.0 * progress)
		points.append(Vector2(lerpf(from.x, to.x, progress), lerpf(from.y, to.y, eased)))
	return points


func draw_clipped_polyline(points: PackedVector2Array, color: Color, width: float, antialiased: bool = false) -> void:
	for clipped: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(points, clip_bounds(-size.x, size.x * 2.0)):
		draw_polyline(clipped, color, width, antialiased)
	pass


## Distant blocks use a thin S-curve instead of a giant filled triangle that dominates the editor.
func draw_compact_connector(old_rect: LineBlock, new_rect: LineBlock, color: Color) -> void:
	var right := maxf(size.x - float(ControlSize.border_xs), 0.0)
	var points := curve_points(Vector2(0.0, old_rect.center()), Vector2(right, new_rect.center()))
	var width := link_width()
	draw_clipped_polyline(points, color, width, true)
	if not old_rect.empty:
		draw_clipped_polyline(PackedVector2Array([Vector2(0.0, old_rect.start), Vector2(0.0, old_rect.end)]), color, width)
	draw_clipped_polyline(PackedVector2Array([Vector2(right, new_rect.start), Vector2(right, new_rect.end)]), color, width)
	pass


## [param anchor] is the zero-based first row of the block; an empty block is a thin bar on the
## boundary above that row (below the last row when it is past the end).
func block_rect(edit: CodeEdit, anchor: int, line_count: int) -> LineBlock:
	var line_height := float(edit.get_line_height())
	var half_bar := line_height * EMPTY_BLOCK_HALF_LINES
	var total_lines := edit.get_line_count()
	if total_lines <= 0:
		var origin := edit.global_position.y - global_position.y
		return LineBlock.new(origin, origin + half_bar * 2.0, true)
	if line_count <= 0:
		var boundary := row_top(edit, total_lines - 1) + line_height if anchor >= total_lines else row_top(edit, maxi(anchor, 0))
		return LineBlock.new(boundary - half_bar, boundary + half_bar, true)
	var start_line := clampi(anchor, 0, total_lines - 1)
	var end_line := clampi(start_line + line_count - 1, start_line, total_lines - 1)
	return LineBlock.new(row_top(edit, start_line), row_top(edit, end_line) + line_height)


## Row top in connector space: editor-local Y (stylebox margin + scroll) shifted by the editor's offset.
func row_top(edit: CodeEdit, zero_based_line: int) -> float:
	return line_top(edit, zero_based_line) + edit.global_position.y - global_position.y


## Editor-local row top. TextEdit reports no rect for a row partly scrolled above the viewport, so
## that row falls back to scroll math instead of being dropped.
static func line_top(edit: CodeEdit, zero_based_line: int) -> float:
	var rect := edit.get_rect_at_line_column(zero_based_line, 0)
	if rect.position.y >= 0:
		return float(rect.position.y)
	var style := edit.get_theme_stylebox("normal")
	var top_margin := style.get_margin(SIDE_TOP) if style != null else 0.0
	return top_margin + (float(zero_based_line) - edit.scroll_vertical) * float(edit.get_line_height())
