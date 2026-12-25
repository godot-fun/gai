class_name MarkdownRichTextLabel
extends RichTextLabel

## Rendered Markdown body: a selectable [RichTextLabel] that also drops its highlight when a click lands
## outside it, and remembers the Markdown it was rendered from.
##
## `deselect_on_focus_loss_enabled` only fires when focus moves to another *focusable* control, and a
## click on a bubble background never moves focus at all (chat lists and their panels are not focusable),
## so the highlight outlived the click that was meant to clear it. The label therefore watches presses
## itself: [method _input] runs before GUI routing, so pressing outside clears the highlight before the
## click reaches whatever is underneath. Watch starts on the press that selects and ends with the
## highlight, so labels without one stay out of the input path.

## Markdown this body was rendered from. Two files can share a name, and a link click has to know which
## one holds this very text; the rendered text itself has already lost its markers.
var raw_text: String = ""
var code_blocks: Array[String] = []
var code_paragraphs := PackedInt32Array()
var code_background: Node2D
var images: Array[MarkdownParseResult.InlineImage] = []
## Intrinsic widths for the current body only. Zero means the placeholder is still loading.
var image_widths: Dictionary[String, int] = {}
var last_image_area := 0


func _init() -> void:
	# selection_enabled already forces FOCUS_ALL; focus loss stays as the cheap path for clicks that do
	# land on another focusable control.
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	selection_enabled = true
	deselect_on_focus_loss_enabled = true
	gui_input.connect(on_body_gui_input)
	focus_exited.connect(stop_outside_press_watch)
	pass


## A script `_input` is auto-enabled on ready; only a highlight needs it here.
func _ready() -> void:
	stop_outside_press_watch()
	pass


## A single drawing layer per label with fences. The code, copy links and surrounding
## text all stay inside the same selectable RichTextLabel, including during streaming.
func set_code_blocks(result: MarkdownParseResult) -> void:
	if result == null:
		code_blocks.clear()
		code_paragraphs.clear()
	else:
		code_blocks = result.code_blocks
		code_paragraphs = result.code_paragraphs
	if code_background == null and not code_paragraphs.is_empty():
		code_background = Node2D.new()
		code_background.show_behind_parent = true
		add_child(code_background)
		code_background.draw.connect(draw_code_backgrounds)
		draw.connect(code_background.queue_redraw)
	if code_background != null:
		code_background.visible = not code_paragraphs.is_empty()
	pass


## A fence is one outer paragraph, even when its nested table spans many wrapped lines.
## Use the engine's layout so scrolling, image loads and split dragging need no second text layout.
func draw_code_backgrounds() -> void:
	var style := get_theme_stylebox("normal")
	var origin := style.get_offset()
	var width := size.x - style.get_minimum_size().x
	var scroll := get_v_scroll_bar()
	if scroll_active and scroll.visible:
		origin.y -= scroll.value
		width -= scroll.size.x
	var gap := get_theme_constant("line_separation")
	var count := get_paragraph_count()
	var panel := MarkdownStyle.code_panel()
	for paragraph in code_paragraphs:
		if paragraph >= count:
			break
		var top := get_paragraph_offset(paragraph)
		if top + origin.y >= size.y:
			break
		var bottom := get_paragraph_offset(paragraph + 1) if paragraph + 1 < count else float(get_content_height())
		if bottom + origin.y > 0.0 and bottom > top + gap and width > 0.0:
			code_background.draw_style_box(panel, Rect2(origin.x, origin.y + top, width, bottom - top - gap))
	pass


## The editor places its reading margins inside the label. Chat and article previews
## place them outside it. Only the editor's own scrollbar consumes text width.
func image_area_width() -> int:
	if size.x <= 0.0:
		return ControlSize.image_xl
	var available := size.x - get_theme_stylebox("normal").get_minimum_size().x
	if scroll_active:
		# Reserve a stable gutter. If the image just fits vertically, subtracting this
		# only when visible would make the scrollbar show and hide indefinitely.
		available -= get_v_scroll_bar().get_combined_minimum_size().x
	return maxi(floori(available), 1)


func image_width(index: int, available: int) -> int:
	var image := images[index]
	var column := maxi(floori(available * image.width_share) - image.inset, 1)
	return mini(image_widths[image.url], mini(column, ControlSize.image_xl))


## Wait until the editor has updated its insets. Resizing the image can change the
## label's height again, so only touch the engine's image items on width changes.
func resize_images() -> void:
	if image_widths.is_empty():
		return
	var available := image_area_width()
	if last_image_area == available:
		return
	last_image_area = available
	for index in images.size():
		var width := image_width(index, available)
		if width > 0:
			update_image(index, UPDATE_SIZE, null, width, 0)
	pass


func reset_images() -> void:
	images.clear()
	image_widths.clear()
	last_image_area = 0
	pass


func track_image(image: MarkdownParseResult.InlineImage) -> void:
	if not resized.is_connected(resize_images):
		resized.connect(resize_images, CONNECT_DEFERRED)
	images.append(image)
	image_widths[image.url] = 0
	pass


## Left press inside — RichTextLabel starts (or clears) a highlight from here.
func on_body_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		start_outside_press_watch()
	pass


## Input processing is the watch: outside this window [method _input] is not called at all.
func start_outside_press_watch() -> void:
	set_process_input(true)
	pass


func stop_outside_press_watch() -> void:
	set_process_input(false)
	pass


## Right click opens the copy menu and the wheel only scrolls the chat history — both read the
## highlight, so a left press outside is the one that clears it.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	if get_global_rect().has_point(mouse.position):
		return
	stop_outside_press_watch()
	deselect()
	pass
