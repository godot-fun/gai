class_name BubblePreview
extends Object

## Builds plain-text previews and screenshot thumbnails for chat bubbles.
## The receiving TextEdit owns selection, copying, and its preview window height.

const SCREENSHOT_MAX_EDGE := 1024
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
static func apply(body_control: TextEdit, view_button: Button, line_label: Label, body: String, preview_lines: int = PREVIEW_LINES) -> void:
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


## Pins the window to [param preview_lines] wrapped rows and scrolls to the end like `tail -f`, so
## streaming text can only grow the bubble. The TextEdit fits its own content height and
## [member Control.custom_maximum_size] caps that height, so no row counting happens here; the wheel
## is passed on to the chat list because this window follows the tail by itself.
static func pin_window(body_control: TextEdit, preview_lines: int) -> void:
	body_control.scroll_fit_content_height = true
	body_control.custom_maximum_size.y = float(preview_lines) * row_height(body_control)
	body_control.mouse_force_pass_scroll_events = true
	# `scroll_vertical` counts wrapped rows, so the line count reaches the very end.
	body_control.scroll_vertical = body_control.get_total_visible_line_count()
	hide_scroll_bar(body_control)
	pass


## The window pins itself to the tail, so a scrollbar would only blink in and out as the tail grows
## past the cap; empty styleboxes leave the bar zero-width and unpainted at every theme change
## instead of fighting its visibility, which the TextEdit re-decides on every text update.
static func hide_scroll_bar(body_control: TextEdit) -> void:
	var bar := body_control.get_v_scroll_bar()
	if bar.has_theme_stylebox_override(&"grabber"):
		return
	for slot: StringName in [&"scroll", &"grabber", &"grabber_highlight", &"grabber_pressed"]:
		bar.add_theme_stylebox_override(slot, StyleBoxCache.empty)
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


## Downscale before creating the texture so each bubble keeps only a thumbnail in memory.
## The full cached screenshot is loaded on demand when clicked.
static func async_add_scaled_screenshot(parent: VBoxContainer, entry: ChatEntry) -> void:
	var screenshot_path: String = entry.details.get(ChatEntry.DETAIL_SCREENSHOT_PATH, "")
	if StringUtils.is_blank(screenshot_path) or not FileAccess.file_exists(screenshot_path):
		return
	var thumbnail := await ExecutorHelper.async_execute_pooled(func() -> Image:
		var image := Image.load_from_file(screenshot_path)
		ImageHelper.resize_image_to_max_size(image, Vector2i(SCREENSHOT_MAX_EDGE, SCREENSHOT_MAX_EDGE))
		return image
	) as Image
	if thumbnail == null or thumbnail.is_empty():
		Log.error("failed to load screenshot path:[{}]", screenshot_path)
		return
	if not is_instance_valid(parent):
		return
	var preview := TextureRect.new()
	preview.texture = ImageTexture.create_from_image(thumbnail)
	preview.custom_minimum_size = thumbnail.get_size()
	preview.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.tooltip_text = screenshot_path
	preview.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	preview.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if FileAccess.file_exists(screenshot_path):
				ImagePreviewWindow.show_window(screenshot_path)
			else:
				ImagePreviewWindow.show_image(preview.texture, screenshot_path.get_file())
	)
	parent.add_child(preview)
	pass
