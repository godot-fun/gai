extends SubViewport

## A cached, input-free 2x rendering of just the transcript under the lens.
## Keep the original layout in logical pixels. Only glyph rasterization and
## the local render target see the higher resolution.

const ReadingField := preload("res://agent/views/visuals/reading_loupe/ReadingField.gd")
const SCALE := 2
const TILE := 64
const MAX_SIDE := 1024
const MAX_CHARACTERS := 16384
const SETTLE_TIME := 0.086

var paper := ColorRect.new()
var typeset: Control
var body_id := 0
var revision := ""
var formatted := false
var point_size := 0
var age := 0.0
var tile := Rect2()
var page_size := Vector2.ZERO
var body_rect := Rect2()
var sheet_rect := Rect2()
var ink := Color.TRANSPARENT


func _ready() -> void:
	disable_3d = true
	gui_disable_input = true
	oversampling_override = SCALE
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper)
	pass


func invalidate() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	body_id = 0
	revision = ""
	tile = Rect2()
	age = 0.0
	if is_instance_valid(typeset):
		typeset.queue_free()
		typeset = null
	pass


## Only mirror completed, stationary text. Never refetch embedded media or
## draw a cached selection over the live control. Icons on code blocks are local.
func available(body: Control) -> bool:
	if body is MarkdownRichTextLabel:
		var label := body as MarkdownRichTextLabel
		return label.is_finished() and label.get_selection_from() < 0 and label.visible_characters == -1 \
				and label.images.is_empty() and label.hovered_copy.is_empty() and label.copy_feedback.is_empty() \
				and not label.scroll_active and label.raw_text.length() <= MAX_CHARACTERS
	if body is TextEdit:
		var edit := body as TextEdit
		return not edit.editable and not edit.has_selection() and not edit.has_focus() \
				and edit.get_line_count() <= 512 and edit.scroll_vertical == 0.0 and edit.scroll_horizontal == 0
	return false


func make_page(body: Control) -> Control:
	if body is MarkdownRichTextLabel:
		var label := MarkdownHelper.create_rich_text_label(ink, revision, formatted)
		label.add_theme_font_size_override("normal_font_size", point_size)
		return label
	return BubbleContainer.create_plain_text_edit(revision, ink, point_size)


func same_layout(body: Control) -> bool:
	if body is MarkdownRichTextLabel:
		var original := body as MarkdownRichTextLabel
		var copy := typeset as MarkdownRichTextLabel
		return copy.is_finished() and original.get_line_count() == copy.get_line_count() \
				and original.get_content_height() == copy.get_content_height()
	var edit := body as TextEdit
	var plain := typeset as TextEdit
	return plain.get_line_height() == edit.get_line_height() and plain.get_total_visible_line_count() == edit.get_total_visible_line_count()


## Ease from the live screen to new glyphs. Stale or selected text
## must bypass the cache immediately, without a reverse transition.
func blend() -> float:
	return smoothstep(SETTLE_TIME, SETTLE_TIME + 0.056, age)


## Snap the cache to tiles in document space. A small pointer movement or
## a scroll only changes the UV transform, without another raster pass.
func prepare(bubble: BubbleContainer, bounds: Rect2, clip: Rect2, delta: float) -> bool:
	var body := ReadingField.text_body(bubble)
	if not is_instance_valid(body) or not body.is_visible_in_tree() or not available(body):
		return false
	var rect := body.get_global_rect()
	var region := bounds.intersection(clip).intersection(rect)
	if not region.has_area() or not rect.size.is_equal_approx(body.size):
		return false
	var markdown := body as MarkdownRichTextLabel
	var text := markdown.raw_text if markdown else (body as TextEdit).text
	if text.is_empty() or text.length() > MAX_CHARACTERS:
		return false
	var colour := body.get_theme_color("default_color" if markdown else "font_readonly_color")
	var use_markup := markdown != null and markdown.bbcode_enabled
	var font_size := body.get_theme_font_size("normal_font_size" if markdown else "font_size")
	var panel := bubble.get_theme_stylebox("panel") as StyleBoxFlat
	if panel == null or panel.bg_color.a < 0.999:
		return false
	if body_id != body.get_instance_id() or text != revision or page_size != rect.size \
			or ink != colour or paper.color != panel.bg_color or use_markup != formatted or font_size != point_size:
		invalidate()
		body_id = body.get_instance_id()
		formatted = use_markup
		point_size = font_size
		revision = text
		page_size = rect.size
		paper.color = panel.bg_color
		ink = colour
		return false
	age += delta
	if age < SETTLE_TIME:
		return false
	if typeset == null:
		typeset = make_page(body)
		typeset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		typeset.focus_mode = Control.FOCUS_NONE
		add_child(typeset)
		typeset.size = page_size
		paper.size = page_size
	if not same_layout(body):
		return false
	var local := Rect2(region.position - rect.position, region.size)
	if not tile.encloses(local):
		var start := (local.position / TILE).floor() * TILE
		var end := (local.end / TILE).ceil() * TILE
		var span := end - start
		if span.x > MAX_SIDE or span.y > MAX_SIDE:
			return false
		tile = Rect2(start, span)
		size = Vector2i(span) * SCALE
		canvas_transform = Transform2D(0.0, Vector2.ONE * SCALE, 0.0, -start * SCALE)
		render_target_update_mode = SubViewport.UPDATE_ONCE
	body_rect = rect.intersection(clip)
	sheet_rect = Rect2(rect.position + tile.position, tile.size)
	return true
