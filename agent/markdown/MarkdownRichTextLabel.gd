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
## File this body was rendered from. Relative links resolve against its folder when it is an absolute path.
var document_path: String = ""
var code_blocks: Array[String] = []
var backgrounds: Dictionary[int, StyleBoxFlat] = {}
var background_layer: Node2D
var hovered_copy := ""
var copy_feedback: Dictionary[String, SceneTreeTimer] = {}
var images: Array[MarkdownParseResult.InlineImage] = []
## One texture per URL in this body. Null means the image is still loading.
var image_textures: Dictionary[String, Texture2D] = {}
var last_image_area := 0
var reading_paragraph := 0
var reading_offset := 0.0


func _init() -> void:
	# selection_enabled already forces FOCUS_ALL; focus loss stays as the cheap path for clicks that do
	# land on another focusable control.
	mouse_default_cursor_shape = Control.CURSOR_IBEAM
	selection_enabled = true
	deselect_on_focus_loss_enabled = true
	gui_input.connect(on_body_gui_input)
	focus_exited.connect(set_process_input.bind(false))
	meta_hover_started.connect(on_copy_hover.bind(true))
	meta_hover_ended.connect(on_copy_hover.bind(false))
	pass


## A script `_input` is auto-enabled on ready; only a highlight needs it here.
func _ready() -> void:
	set_process_input(false)
	pass


## One drawing layer for every panel in the label. The text remains selectable
## across code, alerts and ordinary paragraphs, including during streaming.
func set_blocks(source: String, result: MarkdownParseResult) -> void:
	# A streaming update can reuse decoded images without briefly collapsing them
	# to icons. A new document or explicit refresh must still reload edited files.
	var previous := image_textures
	image_textures = {}
	images.clear()
	last_image_area = 0
	reading_paragraph = 0
	reading_offset = 0.0
	if result != null and not raw_text.is_empty() and source.length() > raw_text.length() and source.begins_with(raw_text):
		for image in result.images:
			if image.icon == null and previous.has(image.url):
				image_textures[image.url] = previous[image.url]
			elif not image.key.is_empty() and (image.key == hovered_copy or copy_feedback.has(image.key)):
				image.icon = copy_icon(image.key)
	else:
		hovered_copy = ""
		copy_feedback.clear()
	raw_text = source
	if result == null:
		code_blocks.clear()
		backgrounds.clear()
	else:
		code_blocks = result.code_blocks
		backgrounds = result.backgrounds
	if background_layer == null and not backgrounds.is_empty():
		background_layer = Node2D.new()
		background_layer.show_behind_parent = true
		add_child(background_layer)
		background_layer.draw.connect(draw_backgrounds)
		draw.connect(background_layer.queue_redraw)
	if background_layer != null:
		background_layer.visible = not backgrounds.is_empty()
	pass


## Follow the engine's paragraph offsets, even for wrapped titles or a resized split view.
func draw_backgrounds() -> void:
	var style := get_theme_stylebox("normal")
	var origin := style.get_offset()
	var width := size.x - style.get_minimum_size().x
	var scroll := get_v_scroll_bar()
	if scroll_active and scroll.visible:
		origin.y -= scroll.value
		width -= scroll.size.x
	var gap := get_theme_constant("line_separation")
	var count := get_paragraph_count()
	for paragraph: int in backgrounds:
		if paragraph >= count:
			break
		var top := get_paragraph_offset(paragraph)
		if top + origin.y >= size.y:
			break
		var bottom := get_paragraph_offset(paragraph + 1) if paragraph + 1 < count else float(get_content_height())
		if bottom + origin.y > 0.0 and bottom > top + gap and width > 0.0:
			background_layer.draw_style_box(backgrounds[paragraph], Rect2(origin.x, origin.y + top, width, bottom - top - gap))
	pass


## The language and the icon share a link. Hovering either lights up the same action.
func on_copy_hover(meta: Variant, active: bool) -> void:
	var key := str(meta)
	if not key.begins_with(MarkdownParser.COPY_CODE_PREFIX):
		return
	hovered_copy = key if active else ""
	if not copy_feedback.has(key):
		update_image(key, UPDATE_TEXTURE, copy_icon(key))
	pass


func copy_icon(key: String) -> Texture2D:
	if copy_feedback.has(key):
		return IconStyle.tinted(Icons.MDI_CHECK, Colors.success)
	var color := Colors.teal if key == hovered_copy else MarkdownStyle.code_title_color()
	return IconStyle.tinted(Icons.MDI_CONTENT_COPY, color)


## Only the latest click in this document can restore its icon.
func show_code_copied(key: String) -> void:
	var timer := get_tree().create_timer(1.2)
	copy_feedback[key] = timer
	update_image(key, UPDATE_TEXTURE, copy_icon(key))
	await timer.timeout
	if copy_feedback.get(key) == timer:
		copy_feedback.erase(key)
		update_image(key, UPDATE_TEXTURE, copy_icon(key))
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
	var texture := image_textures[image.url]
	if texture == null:
		return 0
	var column := maxi(floori(available * image.width_share) - image.inset, 1)
	return mini(texture.get_width(), mini(column, ControlSize.image_xl))


## Remember the top paragraph before a resize. Godot may scroll to a line
## boundary while laying out the old image at the new width.
func remember_reading_position(top: float) -> void:
	if image_textures.is_empty() or (last_image_area > 0 and last_image_area != image_area_width()):
		return
	var first := 0
	var end := get_paragraph_count()
	while top > 0.0 and first + 1 < end:
		var middle := (first + end) / 2
		if get_paragraph_offset(middle) <= top:
			first = middle
		else:
			end = middle
	reading_paragraph = first
	reading_offset = top - get_paragraph_offset(first)
	pass


## A picture above the reader can grow after download or when the split moves.
## Keep the same paragraph at the same distance from the top of the preview.
func resize_images(changed_url: String = "") -> void:
	if image_textures.is_empty():
		return
	var available := image_area_width()
	var width_changed := last_image_area != available
	if not width_changed and changed_url.is_empty():
		return
	var anchor := reading_paragraph
	var offset := reading_offset
	for index in images.size():
		var url := images[index].url
		if not width_changed and url != changed_url:
			continue
		var width := image_width(index, available)
		if width > 0:
			update_image(index, UPDATE_TEXTURE | UPDATE_SIZE, image_textures[url], width, 0)
	if anchor > 0:
		get_v_scroll_bar().value = get_paragraph_offset(anchor) + offset
	last_image_area = available
	pass


func track_image(image: MarkdownParseResult.InlineImage) -> void:
	if not resized.is_connected(resize_images):
		resized.connect(resize_images, CONNECT_DEFERRED)
		if scroll_active:
			get_v_scroll_bar().value_changed.connect(remember_reading_position)
	images.append(image)
	if not image_textures.has(image.url):
		image_textures[image.url] = null
	pass


## RichTextLabel includes table separators and inline padding in selected text.
## Plain source text must keep all of its original whitespace.
func on_copy_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_copy"):
		accept_event()
		var selected := get_selected_text()
		ClipboardHelper.copy_text(MarkdownParser.strip_layout_spacing(selected) if bbcode_enabled else selected)
	pass


static func is_left_press(mouse: InputEventMouseButton) -> bool:
	return mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT


func on_body_gui_input(event: InputEvent) -> void:
	if is_left_press(event as InputEventMouseButton):
		set_process_input(true)
	pass


## Right click and wheel events leave the highlight available for copying.
func _input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if is_left_press(mouse) and not get_global_rect().has_point(mouse.position):
		set_process_input(false)
		deselect()
	pass
