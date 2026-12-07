class_name BubblePreview
extends Object

## Shared plain-text preview calculations for chat bubbles.
## Result / Thinking keep the last PREVIEW_LINES, then the last PREVIEW_CHARS of that window.

const PREVIEW_LINES := 6
const PREVIEW_CHARS := 600


static func hidden_line_count(body: String, visible_line_count: int) -> int:
	if StringUtils.is_blank(body):
		return 0
	return maxi(0, body.count(FileUtils.NEWLINE_LF) + 1 - visible_line_count)


static func apply(body_label: Label, view_button: Button, line_label: Label, body: String,
		fixed_height_at_limit: bool = false, preview_lines: int = PREVIEW_LINES) -> void:
	if not is_instance_valid(body_label):
		return
	apply_label(body_label, view_button, line_label, body, fixed_height_at_limit, preview_lines)
	pass


# -----------------------------------------------------------------------------
# Plain Label preview
# -----------------------------------------------------------------------------

static func apply_label(body_label: Label, view_button: Button, line_label: Label, body: String,
		fixed_height_at_limit: bool, preview_lines: int) -> void:
	var text := StringUtils.last_lines(body, preview_lines)
	if text.length() > PREVIEW_CHARS:
		text = text.substr(text.length() - PREVIEW_CHARS)
	view_button.visible = text != body
	var extra_lines := 0 if StringUtils.is_empty(body) else maxi(0, body.count(FileUtils.NEWLINE_LF) + 1 - preview_lines)
	line_label.visible = extra_lines > 0
	if extra_lines > 0:
		var line_key := "agent.chat.more_line" if extra_lines == 1 else "agent.chat.more_lines"
		line_label.text = StringUtils.format(I18n.t(line_key), extra_lines)
	body_label.text = text
	body_label.visible = StringUtils.is_not_blank(body)
	apply_height_limit(body_label, fixed_height_at_limit and extra_lines > 0, preview_lines)
	pass


## Stay compact for short content; lock the preview window only once truncation starts.
static func apply_height_limit(body_label: Label, limit_reached: bool, preview_lines: int = PREVIEW_LINES) -> void:
	apply_label_height_limit(body_label, limit_reached, preview_lines)
	pass


# -----------------------------------------------------------------------------
# Plain Label height and wrapping
# -----------------------------------------------------------------------------

static func apply_label_height_limit(body_label: Label, limit_reached: bool, preview_lines: int = PREVIEW_LINES) -> void:
	if not limit_reached:
		body_label.max_lines_visible = 0
		body_label.lines_skipped = 0
		body_label.custom_minimum_size.y = 0.0
		return
	apply_preview_height(body_label, preview_lines)
	pass


## Sizes the preview window to [param preview_lines] rendered lines.
##
## Label can skip rendered lines directly, which keeps the tail visible even when a long
## plain-text line wraps to multiple display lines.
static func apply_preview_height(body_label: Label, preview_lines: int) -> void:
	if not body_label.is_inside_tree():
		gdf.callable_deferred(func() -> void:
			gdf.callable_deferred(func() -> void:
				if is_instance_valid(body_label):
					apply_preview_height(body_label, preview_lines)
			)
		)
		return
	var line_count := body_label.get_line_count()
	if line_count <= 0 or body_label.get_line_height() <= 0:
		if StringUtils.is_blank(body_label.text):
			return
		gdf.callable_deferred(func() -> void:
			if is_instance_valid(body_label):
				apply_preview_height(body_label, preview_lines)
		)
		return
	body_label.max_lines_visible = preview_lines
	body_label.lines_skipped = maxi(0, line_count - preview_lines)
	# Label's natural line box includes the font's top/bottom padding, so use its measured
	# minimum height after max_lines_visible is applied instead of multiplying line height.
	body_label.custom_minimum_size.y = body_label.get_minimum_size().y
	gdf.callable_deferred(func() -> void:
		if is_instance_valid(body_label) and body_label.get_line_count() != line_count:
			apply_preview_height(body_label, preview_lines)
	)
	pass
