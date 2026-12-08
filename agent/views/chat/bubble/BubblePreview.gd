class_name BubblePreview
extends Object

## Formats plain-text previews without Markdown or RichText rendering.
## The receiving TextEdit owns selection, copying, and its preview window height.

const PREVIEW_LINES := 3
## Only bounds the work on a huge single line; it must stay far above what [constant PREVIEW_LINES]
## wrapped rows hold, so it never takes part in the window height.
const PREVIEW_MAX_CHARS := 4000


## Lines the preview drops for a body; shared by the "more lines" label and [method apply].
static func hidden_line_count(body: String, visible_line_count: int) -> int:
	var normalized := normalize_body(body)
	if StringUtils.is_blank(normalized):
		return 0
	return maxi(0, FileUtils.count_lines(normalized) - visible_line_count)


## Applies a plain-text preview to a read-only, selectable TextEdit.
## The window is capped at [param preview_lines] wrapped rows: a short body keeps its own height
## (no reserved blank rows) while a longer one stays pinned, so streaming text can only grow.
static func apply(body_control: TextEdit, view_button: Button, line_label: Label, body: String,
		preview_lines: int = PREVIEW_LINES) -> void:
	if not is_instance_valid(body_control):
		return
	var preview := preview_text(body, preview_lines)
	var hidden_lines := hidden_line_count(body, preview_lines)

	# Reassigning the same text reflows the TextEdit and resets its scroll, so only write on change.
	if body_control.text != preview:
		body_control.text = preview
	body_control.visible = StringUtils.is_not_blank(preview)
	pin_window(body_control, preview_lines)

	view_button.visible = hidden_lines > 0
	line_label.visible = hidden_lines > 0
	line_label.text = more_lines_text(hidden_lines)
	pass


## Returns the tail of a plain-text body without leaving a trailing blank line as the preview.
static func preview_text(body: String, preview_lines: int = PREVIEW_LINES) -> String:
	var normalized := normalize_body(body)
	if StringUtils.is_blank(normalized):
		return normalized
	var text := StringUtils.last_lines(normalized, preview_lines)
	if text.length() > PREVIEW_MAX_CHARS:
		text = text.right(PREVIEW_MAX_CHARS)
	return text


## Pins the window to the wrapped rows the tail needs, capped at [param preview_lines], so streaming
## text can only grow the bubble, and scrolls to the end like `tail -f`. Before the first layout the
## TextEdit counts logical lines — a lower bound — and clamps the scroll, so a body measured that
## early shows the start of the tail text until the next refresh.
static func pin_window(body_control: TextEdit, preview_lines: int) -> void:
	var total_rows := body_control.get_total_visible_line_count()
	body_control.scroll_fit_content_height = false
	body_control.custom_minimum_size.y = float(clampi(total_rows, 1, preview_lines)) * row_height(body_control)
	# `scroll_vertical` counts wrapped rows, so the line count reaches the very end.
	body_control.scroll_vertical = total_rows
	pass


## Row height from live theme metrics: [method TextEdit.get_line_height] reads a theme cache that is
## only filled once the node is in the tree, and chat bubbles are measured before that.
static func row_height(body_control: TextEdit) -> float:
	var font := body_control.get_theme_font(&"font")
	var font_size := body_control.get_theme_font_size(&"font_size")
	return float(font.get_height(font_size) + body_control.get_theme_constant(&"line_spacing"))


static func normalize_body(body: String) -> String:
	var normalized := FileUtils.normalize_line_endings_to_lf(body)
	while normalized.ends_with(FileUtils.NEWLINE_LF):
		normalized = normalized.trim_suffix(FileUtils.NEWLINE_LF)
	return normalized


static func more_lines_text(extra_lines: int) -> String:
	if extra_lines <= 0:
		return StringUtils.EMPTY
	var line_key := "agent.chat.more_line" if extra_lines == 1 else "agent.chat.more_lines"
	return StringUtils.format(I18n.t(line_key), extra_lines)
