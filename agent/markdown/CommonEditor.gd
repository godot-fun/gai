## Text editor. [method set_document] takes the text and a format suffix.
## Markdown suffixes keep the split editor and preview. Other suffixes are a single highlighted editor.
## Edit / split / preview float at the top-right of the content, and only for Markdown.
## Ctrl+F floats a find bar at the top-left; Ctrl+R adds replace. Both search the editor text.
## The editor owns every child it draws: window-level controls belong to the hosting window.
class_name CommonEditor
extends VBoxContainer

const DEFAULT_SPLIT_RATIO := 0.5

enum ViewMode { EDIT, SPLIT, PREVIEW }

## Emitted after the user edits the text. Assigning [member text] emits this too.
signal text_changed
## Emitted when [method set_view_mode] changes the mode.
signal view_mode_changed(mode: ViewMode)
## Emitted while the user drags the split. [param ratio] is the left pane as a fraction of the width.
signal split_ratio_changed(ratio: float)

var view_mode: ViewMode = ViewMode.SPLIT
## Left-pane width as a fraction of the split (0–1). Restored across resizes via split offset.
var split_ratio: float = DEFAULT_SPLIT_RATIO
## Path or suffix last passed to [method set_suffix]. Empty until the first call.
var source_path: String = ""
var content: Control
var mode_bar: HBoxContainer
var split_container: HSplitContainer
var text_edit: CodeEdit
var preview_panel: PanelContainer
var markdown_label: MarkdownRichTextLabel
var edit_mode_button: Button
var split_mode_button: Button
var preview_mode_button: Button
var mode_button_group := ButtonGroup.new()
var find_bar: PanelContainer
var replace_row: HBoxContainer
var find_edit: LineEdit
var replace_edit: LineEdit
var find_count_label: Label
var find_previous_button: Button
var find_next_button: Button
var replace_button: Button
var replace_all_button: Button
## Caret where this find session started. Typing in the query keeps searching from here.
var find_anchor: Vector2i = Vector2i.ZERO
## Selecting or replacing a match moves the caret without starting a new search.
var updating_match := false

var text: String:
	get:
		return text_edit.text
	set(value):
		if text_edit.text == value:
			refresh_preview()
			return
		# CodeEdit does not emit text_changed for a programmatic assignment.
		text_edit.text = value
		refresh_preview()
		text_changed.emit()
		pass

var placeholder_text: String:
	get:
		return text_edit.placeholder_text
	set(value):
		text_edit.placeholder_text = value
		pass

var editable: bool:
	get:
		return text_edit.editable
	set(value):
		text_edit.editable = value
		text_edit.caret_blink = value
		text_edit.highlight_current_line = value
		update_replace_buttons()
		pass


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	build_layout()
	apply_theme()
	apply_locale()
	set_view_mode(ViewMode.SPLIT)
	AgentEvents.events.locale_changed.connect(apply_locale)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	pass


## Shows [param body] and switches layout from [param suffix] ([code]md[/code], [code].gd[/code], or a file path).
func set_document(body: String, suffix: String) -> void:
	set_suffix(suffix)
	text = body
	pass


func set_suffix(suffix: String) -> void:
	if suffix == source_path:
		return
	source_path = suffix
	markdown_label.document_path = suffix if suffix.is_absolute_path() else StringUtils.EMPTY
	apply_format()
	pass


func build_layout() -> void:
	content = Control.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.resized.connect(position_mode_bar)
	content.resized.connect(position_find_bar)
	add_child(content)

	split_container = HSplitContainer.new()
	split_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split_container.add_theme_constant_override("separation", 0)
	split_container.dragged.connect(on_split_dragged)
	content.add_child(split_container)

	text_edit = CodeEdit.new()
	text_edit.editable = true
	text_edit.caret_blink = true
	text_edit.highlight_current_line = true
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	text_edit.gutters_draw_line_numbers = false
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_edit.text_changed.connect(on_text_changed)
	text_edit.caret_changed.connect(on_editor_caret_changed)
	text_edit.get_v_scroll_bar().value_changed.connect(on_editor_scroll_changed)
	split_container.add_child(text_edit)

	preview_panel = PanelContainer.new()
	preview_panel.visible = false
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split_container.add_child(preview_panel)

	markdown_label = MarkdownHelper.create_rich_text_label(Colors.primary_text, "", true)
	markdown_label.fit_content = false
	markdown_label.scroll_active = true
	markdown_label.clip_contents = true
	markdown_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	markdown_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	markdown_label.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	markdown_label.resized.connect(update_preview_insets)
	preview_panel.clip_contents = true
	preview_panel.add_child(markdown_label)

	edit_mode_button = make_mode_button(ViewMode.EDIT)
	split_mode_button = make_mode_button(ViewMode.SPLIT)
	preview_mode_button = make_mode_button(ViewMode.PREVIEW)
	mode_bar = HBoxContainer.new()
	mode_bar.visible = false
	mode_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mode_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	mode_bar.grow_vertical = Control.GROW_DIRECTION_END
	mode_bar.add_child(edit_mode_button)
	mode_bar.add_child(split_mode_button)
	mode_bar.add_child(preview_mode_button)
	content.add_child(mode_bar)
	build_find_bar()
	pass


func make_icon_button(action: Callable) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.pressed.connect(action)
	return button


func make_mode_button(mode: ViewMode) -> Button:
	var button := make_icon_button(set_view_mode.bind(mode))
	button.toggle_mode = true
	button.button_group = mode_button_group
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button


func apply_locale() -> void:
	edit_mode_button.tooltip_text = I18n.t("markdown.mode_edit")
	split_mode_button.tooltip_text = I18n.t("markdown.mode_split")
	preview_mode_button.tooltip_text = I18n.t("markdown.mode_preview")
	find_edit.placeholder_text = I18n.t("markdown.find_placeholder")
	replace_edit.placeholder_text = I18n.t("markdown.replace_placeholder")
	find_previous_button.tooltip_text = I18n.t("markdown.find_previous")
	find_next_button.tooltip_text = I18n.t("markdown.find_next")
	replace_button.tooltip_text = I18n.t("markdown.replace")
	replace_all_button.tooltip_text = I18n.t("markdown.replace_all")
	refresh_preview()
	position_find_bar()
	pass


func apply_theme() -> void:
	split_container.add_theme_icon_override("grabber", make_transparent_grabber())
	style_text_edit()
	style_mode_buttons()
	style_preview()
	style_find_bar()
	apply_highlighter()
	refresh_preview()
	position_mode_bar()
	position_find_bar()
	pass


func style_text_edit() -> void:
	# Current-line highlight stops at the style box's right content margin, so that side stays 0
	# and the tint reaches the pane edge. Left padding still insets the text.
	var style := StyleBoxHelper.create_style_box_flat(Colors.surface, 0, 0, 0)
	StyleBoxHelper.apply_margin(style, 0, 0, 0, Margin.ma_4)
	text_edit.add_theme_stylebox_override("normal", style)
	text_edit.add_theme_stylebox_override("focus", style.duplicate())
	text_edit.add_theme_stylebox_override("read_only", style.duplicate())
	text_edit.add_theme_color_override("background_color", Colors.surface)
	CodeEditStyle.apply_base(text_edit)
	text_edit.add_theme_color_override("font_placeholder_color", Colors.secondary_text)
	text_edit.add_theme_color_override("current_line_color", Color(ThemeColor.accent_theme_color(), 0.10))
	text_edit.add_theme_color_override("search_result_color", Color(ThemeColor.accent_theme_color(), 0.35))
	text_edit.add_theme_color_override("search_result_border_color", ThemeColor.accent_theme_color())
	text_edit.add_theme_font_size_override("font_size", Typography.body_large)
	if not is_markdown():
		text_edit.add_theme_color_override("line_number_color", Colors.secondary_text)
	pass


func style_preview() -> void:
	var style := StyleBoxHelper.create_style_box_flat(Colors.surface, 0, Margin.ma_4, Margin.ma_2)
	# Reserve space above the scrollable area so the mode buttons never cover a copy link.
	style.content_margin_top = Margin.ma_3 + mode_bar.get_combined_minimum_size().y
	if view_mode == ViewMode.SPLIT and is_markdown():
		style.border_color = Colors.outline_variant
		style.set_border_width(SIDE_LEFT, ControlSize.border_xs)
	preview_panel.add_theme_stylebox_override("panel", style)
	MarkdownHelper.apply_typography(markdown_label)
	MarkdownHelper.apply_markdown_spacing(markdown_label)
	update_preview_insets()
	markdown_label.add_theme_color_override("default_color", Colors.primary_text)
	MarkdownHelper.apply_selection_theme(markdown_label)
	ScrollBarStyle.apply(markdown_label.get_v_scroll_bar(), ScrollBarStyle.Thickness.LG)
	pass


## Inset the text inside the label so the scrollbar stays against the pane edge. The small
## minimum inset also keeps table borders off the clip boundary in narrow split views.
func update_preview_insets() -> void:
	var inset := MarkdownHelper.reading_inset(markdown_label.size.x, Margin.ma_2)
	StyleBoxHelper.apply_margin(markdown_label.get_theme_stylebox("normal"), Margin.ma_2, inset, Margin.ma_4, inset)
	pass


func style_mode_buttons() -> void:
	mode_bar.add_theme_constant_override("separation", Margin.ma_1)
	style_icon_button(edit_mode_button, Icons.MDI_EDIT)
	style_icon_button(split_mode_button, Icons.MDI_VERTICAL_SPLIT)
	style_icon_button(preview_mode_button, Icons.MDI_VISIBILITY)
	pass


func position_mode_bar() -> void:
	var bar_size := mode_bar.get_combined_minimum_size()
	mode_bar.offset_top = Margin.ma_3
	mode_bar.offset_right = -Margin.ma_8
	mode_bar.offset_left = -Margin.ma_8 - bar_size.x
	mode_bar.offset_bottom = Margin.ma_3 + bar_size.y
	pass


func style_icon_button(button: Button, icon_path: String) -> void:
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	button.add_theme_constant_override("icon_max_width", ControlSize.icon_sm)
	button.add_theme_constant_override("icon_max_height", ControlSize.icon_sm)
	var normal := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, ControlSize.radius_sm)
	var accent := ThemeColor.accent_theme_color()
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.16))
	var pressed := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.28))
	ButtonStyle.apply_style(button, normal, hover, pressed)
	if button.toggle_mode:
		button.add_theme_stylebox_override("disabled", normal.duplicate())
	var color := ThemeColor.mix_with_theme_color(Colors.primary_text, Weights.w_7) if button.button_pressed else Colors.primary_text
	button.icon = IconStyle.tinted(icon_path, color)
	pass


func make_transparent_grabber() -> ImageTexture:
	var image := Image.create(ControlSize.border_xs, ControlSize.border_xs, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	return ImageTexture.create_from_image(image)


func set_view_mode(mode: ViewMode) -> void:
	var changed := view_mode != mode
	view_mode = mode
	edit_mode_button.set_pressed_no_signal(mode == ViewMode.EDIT)
	split_mode_button.set_pressed_no_signal(mode == ViewMode.SPLIT)
	preview_mode_button.set_pressed_no_signal(mode == ViewMode.PREVIEW)
	style_mode_buttons()
	update_view_layout()
	focus_editor()
	if changed:
		view_mode_changed.emit(mode)
	pass


func focus_editor() -> void:
	if is_markdown() and view_mode == ViewMode.PREVIEW:
		return
	if is_inside_tree() and is_visible_in_tree():
		text_edit.grab_focus()
	pass


func on_text_changed() -> void:
	refresh_preview()
	if is_instance_valid(find_bar) and find_bar.visible and not updating_match:
		update_find_count()
	text_changed.emit()
	pass


func refresh_preview() -> void:
	if preview_panel.visible:
		MarkdownHelper.update_rich_text_label_text(markdown_label, text_edit.text, true)
	pass


## Split view only. The preview is a different height from the source, so the scrollbar fraction is what lines the two panes up.
func on_editor_scroll_changed(_value: float) -> void:
	if not is_markdown() or view_mode != ViewMode.SPLIT:
		return
	var source := text_edit.get_v_scroll_bar()
	var target := markdown_label.get_v_scroll_bar()
	var source_span := scroll_bar_span(source)
	var target_span := scroll_bar_span(target)
	if source_span <= 0.0 or target_span <= 0.0:
		return
	var ratio := clampf((source.value - source.min_value) / source_span, 0.0, 1.0)
	target.value = target.min_value + ratio * target_span
	pass


func scroll_bar_span(scroll_bar: ScrollBar) -> float:
	return (scroll_bar.max_value - scroll_bar.page) - scroll_bar.min_value


func on_split_dragged(_offset: int) -> void:
	var width := split_container.size.x
	if width <= 0.0:
		return
	# split_offset is center-relative; convert back to a left-pane ratio.
	split_ratio = float(split_container.split_offset) / width + 0.5
	split_ratio_changed.emit(split_ratio)
	pass


func set_split_ratio(ratio: float) -> void:
	split_ratio = ratio
	reset_split()
	pass


func reset_split() -> void:
	if not split_container.visible:
		return
	if not text_edit.visible or not preview_panel.visible:
		return
	var width := split_container.size.x
	if width <= 0.0:
		return
	split_container.split_offset = roundi(width * (split_ratio - 0.5))
	pass


func is_markdown() -> bool:
	return text_edit.syntax_highlighter is MarkdownHighlighter


func apply_format() -> void:
	apply_highlighter()
	var markdown := is_markdown()
	mode_bar.visible = markdown
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY if markdown else TextEdit.LINE_WRAPPING_NONE
	text_edit.gutters_draw_line_numbers = not markdown and not source_path.is_empty()
	style_text_edit()
	update_view_layout()
	position_mode_bar()
	pass


func update_view_layout() -> void:
	var markdown := is_markdown()
	text_edit.visible = not markdown or view_mode != ViewMode.PREVIEW
	preview_panel.visible = markdown and view_mode != ViewMode.EDIT
	style_preview()
	refresh_preview()
	if markdown and view_mode == ViewMode.SPLIT:
		reset_split.call_deferred()
	pass


func apply_highlighter() -> void:
	text_edit.syntax_highlighter = CommonHighlighter.create(source_path)
	pass


func _unhandled_input(event: InputEvent) -> void:
	if handle_find_shortcut(event):
		get_viewport().set_input_as_handled()
	pass


## Ctrl+F opens find. Ctrl+R opens replace. Esc closes the bar.
func handle_find_shortcut(event: InputEvent) -> bool:
	if not is_visible_in_tree():
		return false
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if key.alt_pressed or key.shift_pressed:
		return false
	var command := key.ctrl_pressed or key.meta_pressed
	if key.keycode == KEY_ESCAPE and not command and find_bar.visible:
		close_find()
		return true
	if command and key.keycode in [KEY_F, KEY_R]:
		open_find(key.keycode == KEY_R)
		return true
	return false


func build_find_bar() -> void:
	find_bar = PanelContainer.new()
	find_bar.visible = false
	find_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(find_bar)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", Margin.ma_1)
	grid.add_theme_constant_override("v_separation", Margin.ma_1)
	find_bar.add_child(grid)

	find_edit = make_find_line_edit()
	find_edit.text_changed.connect(on_find_query_changed)
	grid.add_child(find_edit)

	var find_row := HBoxContainer.new()
	find_row.add_theme_constant_override("separation", Margin.ma_1)
	find_row.alignment = BoxContainer.ALIGNMENT_CENTER
	grid.add_child(find_row)

	find_count_label = Label.new()
	find_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	find_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	find_count_label.custom_minimum_size = Vector2(ControlSize.xl, ControlSize.sm)
	find_row.add_child(find_count_label)

	find_previous_button = make_icon_button(find_previous)
	find_row.add_child(find_previous_button)

	find_next_button = make_icon_button(find_next)
	find_row.add_child(find_next_button)

	replace_edit = make_find_line_edit()
	replace_edit.visible = false
	grid.add_child(replace_edit)

	replace_row = HBoxContainer.new()
	replace_row.visible = false
	replace_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	replace_row.add_theme_constant_override("separation", Margin.ma_1)
	replace_row.alignment = BoxContainer.ALIGNMENT_CENTER
	grid.add_child(replace_row)

	var replace_spacer := Control.new()
	replace_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	replace_row.add_child(replace_spacer)

	replace_button = make_icon_button(replace_current)
	replace_row.add_child(replace_button)

	replace_all_button = make_icon_button(replace_all_matches)
	replace_row.add_child(replace_all_button)
	pass


func make_find_line_edit() -> LineEdit:
	var edit := LineEdit.new()
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(ControlSize.image_md, ControlSize.sm)
	edit.gui_input.connect(on_find_line_input.bind(edit))
	return edit


func style_find_bar() -> void:
	var panel := StyleBoxHelper.create_style_box_flat(Colors.surface_container_high, ControlSize.radius_md, Margin.ma_2, Margin.ma_2, Colors.outline_variant, ControlSize.border_xs)
	find_bar.add_theme_stylebox_override("panel", panel)
	for edit: LineEdit in [find_edit, replace_edit]:
		LineEditStyle.apply(edit)
		edit.add_theme_font_override("font", Fonts.regular())
		edit.add_theme_font_size_override("font_size", Typography.label_large)
	find_count_label.add_theme_font_override("font", Fonts.regular())
	find_count_label.add_theme_font_size_override("font_size", Typography.label_medium)
	find_count_label.add_theme_color_override("font_color", Colors.secondary_text)
	style_icon_button(find_previous_button, Icons.MDI_KEYBOARD_ARROW_UP)
	style_icon_button(find_next_button, Icons.MDI_KEYBOARD_ARROW_DOWN)
	style_icon_button(replace_button, Icons.MDI_FIND_REPLACE)
	style_icon_button(replace_all_button, Icons.MDI_DONE_ALL)
	pass


func position_find_bar() -> void:
	if not is_inside_tree() or not is_instance_valid(find_bar):
		return
	var bar_size := find_bar.get_combined_minimum_size()
	find_bar.offset_left = Margin.ma_3
	find_bar.offset_top = Margin.ma_3
	find_bar.offset_right = Margin.ma_3 + bar_size.x
	find_bar.offset_bottom = Margin.ma_3 + bar_size.y
	pass


## Shows the top-left find bar. [param replace_mode] also shows the replace row.
## A single-line selection seeds the query only when the bar was closed.
## Preview mode switches to split so the match is visible.
func open_find(replace_mode: bool) -> void:
	if is_markdown() and view_mode == ViewMode.PREVIEW:
		set_view_mode(ViewMode.SPLIT)
	var opening := not find_bar.visible
	if opening:
		# Caret sits at the end of a selection, so anchor on the selection start.
		if text_edit.has_selection():
			find_anchor = Vector2i(text_edit.get_selection_from_line(), text_edit.get_selection_from_column())
			var selected := text_edit.get_selected_text()
			if not selected.is_empty() and not selected.contains("\n"):
				find_edit.text = selected
		else:
			find_anchor = Vector2i(text_edit.get_caret_line(), text_edit.get_caret_column())
	find_bar.visible = true
	set_replace_visible(replace_mode)
	update_replace_buttons()
	var origin := current_match_origin(find_edit.text)
	position_find_bar()
	# Focusing the field clears the editor selection, so restore it afterwards.
	focus_find_input(replace_mode)
	if opening:
		select_find_match()
	else:
		if origin.x >= 0:
			select_match(origin, find_edit.text.length())
		update_find_count()
	pass


func close_find() -> void:
	find_bar.visible = false
	set_replace_visible(false)
	clear_find_highlight()
	focus_editor()
	pass


## LineEdit.text assignment does not emit text_changed, so callers refresh the match explicitly.
func set_find_query(query: String) -> void:
	find_edit.text = query
	on_find_query_changed(query)
	pass


func set_replace_visible(show_replace: bool) -> void:
	replace_edit.visible = show_replace
	replace_row.visible = show_replace
	pass


func focus_find_input(replace_mode: bool) -> void:
	if not is_inside_tree():
		return
	var edit := replace_edit if replace_mode else find_edit
	if not edit.is_visible_in_tree():
		return
	edit.grab_focus()
	edit.select_all()
	pass


func on_find_query_changed(_query: String) -> void:
	update_replace_buttons()
	select_find_match()
	pass


func on_editor_caret_changed() -> void:
	if updating_match or not is_instance_valid(find_bar) or not find_bar.visible:
		return
	find_anchor = Vector2i(text_edit.get_caret_line(), text_edit.get_caret_column())
	pass


func on_find_line_input(event: InputEvent, edit: LineEdit) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return
	if key.keycode == KEY_ESCAPE and not key.shift_pressed:
		close_find()
	elif key.keycode not in [KEY_ENTER, KEY_KP_ENTER]:
		return
	elif edit == replace_edit:
		replace_current()
	elif key.shift_pressed:
		find_previous()
	else:
		find_next()
	edit.accept_event()
	pass


func find_next() -> void:
	select_find_match(1)
	pass


func find_previous() -> void:
	select_find_match(-1)
	pass


## A new query starts at the original caret. Navigation steps from the selection
## when possible. Otherwise include a match exactly at the caret in either direction.
func select_find_match(step: int = 0) -> void:
	var query := find_edit.text
	if query.is_empty():
		clear_find_highlight()
		return
	var matches := collect_matches(query)
	if matches.is_empty():
		show_find_count(0, 0)
		return
	# The (line, column) pairs are already in Vector2i sort order.
	var index := matches.find(current_match_origin(query)) if step != 0 else -1
	if index >= 0:
		index += step
	elif step < 0:
		index = matches.bsearch(find_anchor, false) - 1
	else:
		index = matches.bsearch(find_anchor)
	index = posmod(index, matches.size())
	select_match(matches[index], query.length())
	if find_bar.visible:
		show_find_count(index + 1, matches.size())
	else:
		clear_find_highlight()
	pass


## Replaces the selected match and selects the next one.
## When the selection is not the query, selects the next match and leaves the text unchanged.
func replace_current() -> void:
	if not editable:
		return
	var query := find_edit.text
	if query.is_empty():
		return
	if current_match_origin(query).x < 0:
		find_next()
		return
	var replacement := replace_edit.text
	updating_match = true
	text_edit.begin_complex_operation()
	text_edit.insert_text_at_caret(replacement)
	text_edit.end_complex_operation()
	updating_match = false
	find_next()
	pass


## Replaces every match in one undo step, then reports how many were replaced.
func replace_all_matches() -> void:
	if not editable:
		return
	var query := find_edit.text
	if query.is_empty():
		return
	var matches := collect_matches(query)
	var replacement := replace_edit.text
	if not matches.is_empty():
		updating_match = true
		text_edit.begin_complex_operation()
		for index in range(matches.size() - 1, -1, -1):
			var origin := matches[index]
			text_edit.select(origin.x, origin.y, origin.x, origin.y + query.length())
			text_edit.insert_text_at_caret(replacement)
		text_edit.end_complex_operation()
		updating_match = false
	find_count_label.text = StringUtils.format(I18n.t("markdown.replaced_count"), matches.size())
	apply_find_highlight(query)
	position_find_bar()
	pass


func select_match(origin: Vector2i, length: int) -> void:
	updating_match = true
	text_edit.select(origin.x, origin.y, origin.x, origin.y + length)
	text_edit.center_viewport_to_caret()
	updating_match = false
	pass


func update_find_count() -> void:
	var query := find_edit.text
	if query.is_empty() or not find_bar.visible:
		clear_find_highlight()
		return
	var matches := collect_matches(query)
	show_find_count(matches.find(current_match_origin(query)) + 1, matches.size())
	pass


func show_find_count(current: int, total: int) -> void:
	apply_find_highlight(find_edit.text)
	find_count_label.text = StringUtils.format(I18n.t("markdown.find_count"), current, total)
	position_find_bar()
	pass


func clear_find_highlight() -> void:
	text_edit.set_search_text("")
	find_count_label.text = ""
	pass


func apply_find_highlight(query: String) -> void:
	text_edit.set_search_flags(TextEdit.SEARCH_MATCH_CASE)
	text_edit.set_search_text(query)
	pass


func update_replace_buttons() -> void:
	if replace_button == null:
		return
	var enabled := editable and not find_edit.text.is_empty()
	replace_button.disabled = not enabled
	replace_all_button.disabled = not enabled
	pass


## Match positions are [code](line, column)[/code]. [method TextEdit.search] returns the opposite axis order and wraps, so matches are collected per line.
func collect_matches(query: String) -> Array[Vector2i]:
	var matches: Array[Vector2i] = []
	if query.is_empty():
		return matches
	for line in text_edit.get_line_count():
		var line_text := text_edit.get_line(line)
		var column := line_text.find(query)
		while column >= 0:
			matches.append(Vector2i(line, column))
			column = line_text.find(query, column + query.length())
	return matches


func current_match_origin(query: String) -> Vector2i:
	if query.is_empty() or not text_edit.has_selection():
		return Vector2i(-1, -1)
	if text_edit.get_selection_from_line() != text_edit.get_selection_to_line():
		return Vector2i(-1, -1)
	if text_edit.get_selected_text() != query:
		return Vector2i(-1, -1)
	return Vector2i(text_edit.get_selection_from_line(), text_edit.get_selection_from_column())
