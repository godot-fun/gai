class_name BubblePreview
extends Object

## Formats plain-text previews without Markdown or RichText rendering.
## The receiving TextEdit owns selection, copying, and its natural height.

const PREVIEW_LINES := 6
const PREVIEW_CHARS := 600


static func hidden_line_count(body: String, visible_line_count: int) -> int:
	var normalized := normalize_body(body)
	if StringUtils.is_blank(normalized):
		return 0
	return maxi(0, FileUtils.count_lines(normalized) - visible_line_count)


## Applies a plain-text preview to a read-only, selectable TextEdit.
static func apply(body_control: TextEdit, view_button: Button, line_label: Label, body: String,
		preview_lines: int = PREVIEW_LINES) -> void:
	if not is_instance_valid(body_control):
		return
	var normalized := normalize_body(body)
	var text := preview_text(normalized, preview_lines)
	var extra_lines := maxi(0, FileUtils.count_lines(normalized) - preview_lines)

	body_control.text = text
	body_control.visible = StringUtils.is_not_blank(text)
	view_button.visible = text != body
	line_label.visible = extra_lines > 0
	line_label.text = more_lines_text(extra_lines)
	pass


## Returns the tail of a plain-text body without leaving a trailing blank line as the preview.
static func preview_text(body: String, preview_lines: int = PREVIEW_LINES) -> String:
	var normalized := normalize_body(body)
	if StringUtils.is_blank(normalized):
		return normalized
	var text := StringUtils.last_lines(normalized, preview_lines)
	if text.length() > PREVIEW_CHARS:
		text = text.substr(text.length() - PREVIEW_CHARS)
	return text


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
