class_name SessionRow
extends PanelContainer

## One full-width click and drag target. Only visible actions take space from the title.
## Selection, inline editing and the drag preview all keep the same text origin.

const DRAG_GHOST_ALPHA := 0.96

var session_id := 0
var selected := false
var hovered := false
var running := false
var selection_material: ShaderMaterial
var hover_material: ShaderMaterial

var title_button: TitleButton
var action_slot: MarginContainer
var delete_button: Button
var run_fx: SessionRowRunFx
var unread_label: Label
var rename_field: LineEdit


func build(p_session_id: int, title: String) -> void:
	session_id = p_session_id
	mouse_entered.connect(on_mouse_entered)
	mouse_exited.connect(on_mouse_exited)

	title_button = TitleButton.new()
	title_button.text = title
	title_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_button.focus_mode = Control.FOCUS_NONE
	title_button.mouse_filter = Control.MOUSE_FILTER_PASS
	title_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	title_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_button.pressed.connect(AgentEvents.events.session_select_pressed.emit.bind(session_id))
	add_child(title_button)

	# The button underneath still takes clicks on the unread dot, waveform and empty slot.
	action_slot = MarginContainer.new()
	action_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_slot.size_flags_horizontal = Control.SIZE_SHRINK_END
	action_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(action_slot)
	run_fx = SessionRowRunFx.new()
	action_slot.add_child(run_fx)

	unread_label = Label.new()
	unread_label.text = "●"
	unread_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	unread_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unread_label.visible = false
	action_slot.add_child(unread_label)

	delete_button = DeleteButton.new()
	delete_button.focus_mode = Control.FOCUS_NONE
	delete_button.mouse_filter = Control.MOUSE_FILTER_PASS
	delete_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	delete_button.tooltip_text = I18n.t("agent.sidebar.delete_chat")
	delete_button.pressed.connect(AgentEvents.events.session_delete_pressed.emit.bind(session_id))
	action_slot.add_child(delete_button)
	apply_style()
	pass


func _draw() -> void:
	var paint := material as ShaderMaterial
	if paint != null:
		# Both effects leave the title and action slot clear. The hover shader
		# shades the existing panel, while selection draws its own rounded rim.
		var box := title_button.get_theme_stylebox("normal")
		var action := box.get_margin(SIDE_RIGHT) if delete_button.visible or running or unread_label.visible else 0.0
		paint.set_shader_parameter("rect_size", size)
		paint.set_shader_parameter("label_end", box.get_margin(SIDE_LEFT) + title_button.text_width())
		paint.set_shader_parameter("action", action)
		if selected:
			paint.set_shader_parameter("hovered", hovered)
			draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
	elif not hovered and not is_renaming() and title_button != null:
		# Shelter the glyphs, leaving open space after a short title for the moving sky.
		var width := minf(size.x, title_button.text_width() + Margin.ma_3 * 2)
		var height := float(Typography.body_medium + Margin.ma_1)
		draw_style_box(get_theme_stylebox("title_veil"), Rect2(0.0, (size.y - height) * 0.5, width, height))
	pass


func set_title(title: String) -> void:
	if is_renaming() or title_button.text == title:
		return
	title_button.text = title
	queue_redraw()
	pass


func set_running(value: bool) -> void:
	running = value
	refresh_action_state()
	pass


func refresh_action_state() -> void:
	var unread := not running and AgentSessionManager.is_unread(session_id)
	if run_fx.visible == running and unread_label.visible == unread:
		return
	run_fx.set_running(running)
	unread_label.visible = unread
	refresh_appearance()
	pass


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	refresh_appearance()
	pass


func apply_style() -> void:
	custom_minimum_size.y = ControlSize.lg
	add_theme_stylebox_override("title_veil", SessionSidebarTheme.title_veil())
	action_slot.add_theme_constant_override("margin_right", Margin.ma_1)
	run_fx.custom_minimum_size = ControlSize.square(ControlSize.sm)
	run_fx.queue_redraw()
	unread_label.custom_minimum_size = ControlSize.square(ControlSize.sm)
	unread_label.add_theme_font_size_override("font_size", Typography.body_medium)
	unread_label.add_theme_color_override("font_color", SessionSidebarTheme.accent())
	SessionSidebarTheme.apply_delete(delete_button)
	refresh_appearance()
	pass


func refresh_appearance() -> void:
	var editing := is_renaming()
	delete_button.visible = hovered and not running and not unread_label.visible and not editing
	if editing:
		material = null
	elif selected:
		material = selection_material
	else:
		material = hover_material if hovered else null
	z_index = 1 if material != null else 0
	add_theme_stylebox_override("panel", SessionSidebarTheme.row(selected, hovered, editing))
	SessionSidebarTheme.apply_title(self)
	if editing:
		SessionSidebarTheme.apply_rename_field(rename_field, title_button)
	queue_redraw()
	pass


func apply_locale() -> void:
	delete_button.tooltip_text = I18n.t("agent.sidebar.delete_chat")
	if is_renaming():
		rename_field.placeholder_text = I18n.t("agent.sidebar.chat_title")
	pass


func on_mouse_entered() -> void:
	hovered = true
	refresh_appearance()
	pass


## Hiding a hovered child can drop the entire hover chain without another exit signal.
func on_mouse_exited() -> void:
	hovered = false
	# Hiding the button under the pointer inside its exit callback clears the next mouse target
	# as well. Wait until the viewport has delivered the enter event to the neighboring row.
	refresh_appearance.call_deferred()
	pass


# ---------------------------------------------------------------------------
# Inline rename
# ---------------------------------------------------------------------------

func is_renaming() -> bool:
	return rename_field != null


## Swaps the title button for a LineEdit in the same slot, so the row neither grows nor jumps.
## Enter / focus loss commit, Esc discards, a blank title keeps the previous name.
func open_rename() -> void:
	if rename_field != null:
		return
	var field := LineEdit.new()
	field.text = title_button.text
	field.placeholder_text = I18n.t("agent.sidebar.chat_title")
	field.mouse_filter = Control.MOUSE_FILTER_PASS
	field.alignment = HORIZONTAL_ALIGNMENT_LEFT
	field.select_all_on_focus = true
	field.drag_and_drop_selection_enabled = false
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.text_submitted.connect(func(_text: String) -> void: commit_rename())
	field.focus_exited.connect(commit_rename)
	field.gui_input.connect(on_rename_gui_input)

	rename_field = field
	title_button.visible = false
	add_child(field)
	refresh_appearance()
	# Deferred: the click that opened the field is still being handled here.
	field.call_deferred("grab_focus")
	pass


## Stores the typed title and puts the row back to its normal state. Wired to Enter, to focus loss
## (clicking another row, the chat input, …) and to the host's outside-click hook, so it has to be
## idempotent.
func commit_rename() -> void:
	if rename_field == null:
		return
	var title: String = rename_field.text
	close_rename_field()
	# A blank title is rejected by the manager, so the row falls back to its previous name.
	AgentSessionManager.set_title(session_id, title)
	pass


func cancel_rename() -> void:
	if rename_field == null:
		return
	# The single field is boxed: the title button still holds the stored name, so closing is all
	# that a discard needs.
	close_rename_field()
	pass


## Closes the field when the click landed outside it, keeping what was typed. The host calls this
## from its window mouse hook, because row buttons are [constant Control.FOCUS_NONE] — a click on
## another row never blurs the field, so focus loss alone cannot dismiss it.
## [param click_position] has to be in canvas coordinates, i.e. the space
## [method Control.get_global_rect] uses (see [method Control.get_global_mouse_position]).
func commit_rename_if_clicked_outside(click_position: Vector2) -> void:
	if rename_field == null or rename_field.get_global_rect().has_point(click_position):
		return
	commit_rename()
	pass


func on_rename_gui_input(event: InputEvent) -> void:
	if rename_field == null or not event.is_action_pressed("ui_cancel"):
		return
	var field: LineEdit = rename_field
	cancel_rename()
	field.accept_event()
	pass


## Drops the field first, so the focus loss it causes cannot re-enter the handlers above.
func close_rename_field() -> void:
	var field: LineEdit = rename_field
	rename_field = null
	if field == null:
		return
	# Hidden right away: the slot is handed back to the title button before the free lands.
	field.visible = false
	field.queue_free()
	title_button.visible = true
	refresh_appearance()
	pass


# ---------------------------------------------------------------------------
# Drag & drop — the sidebar binds the drag callbacks (see SessionRowDrag)
# ---------------------------------------------------------------------------

## [constant Node.NOTIFICATION_DRAG_END] reaches every node, not only the dragged one, so the row
## reports its own end and the drag controller picks the one it is holding.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		AgentEvents.events.session_drag_ended.emit(session_id)
	pass


## Row padding, title and close button are all drag handles and drop targets.
func bind_drag_forwarding(get_data: Callable, can_drop: Callable, drop: Callable) -> void:
	for host: Control in [self, title_button, delete_button]:
		host.set_drag_forwarding(get_data, can_drop, drop)
	pass


## Floating copy of the row that follows the cursor until the mouse is released.
func build_drag_preview() -> Control:
	var row_size: Vector2 = size
	if row_size.x < 1.0 or row_size.y < 1.0:
		row_size = get_combined_minimum_size()

	var preview: Control = Control.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.custom_minimum_size = row_size
	preview.size = row_size
	preview.modulate.a = DRAG_GHOST_ALPHA

	var ghost: PanelContainer = PanelContainer.new()
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.size = row_size
	ghost.add_theme_stylebox_override("panel", SessionSidebarTheme.drag_ghost())
	preview.add_child(ghost)

	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = title_button.text
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	SessionSidebarTheme.copy_font(label, title_button)
	label.add_theme_color_override("font_color", Colors.primary_text)
	ghost.add_child(label)

	# The engine moves `preview` to the cursor, so offset the ghost by the grab point — the cursor
	# can already sit a few pixels outside the row once the drag starts.
	var grab: Vector2 = get_local_mouse_position()
	ghost.position = -Vector2(clampf(grab.x, 0.0, row_size.x), clampf(grab.y, 0.0, row_size.y))
	return preview


## Construct the bin at the current UI scale so its strokes stay sharp at fractional sizes.
class DeleteButton extends Button:
	func _draw() -> void:
		var color := get_theme_color("font_color" if get_draw_mode() == DRAW_NORMAL else "font_hover_color")
		var unit := float(ControlSize.icon_sm) / ControlSize.ICON_SM
		draw_set_transform(size * 0.5, 0.0, Vector2.ONE * unit)
		draw_line(Vector2(-6, -4), Vector2(6, -4), color, 1.2, true)
		draw_line(Vector2(-2, -6), Vector2(2, -6), color, 1.2, true)
		draw_polyline(PackedVector2Array([Vector2(-4.5, -4), Vector2(-4, 5), Vector2(-3, 6),
				Vector2(3, 6), Vector2(4, 5), Vector2(4.5, -4)]), color, 1.2, true)
		for x in [-1.5, 1.5]:
			draw_line(Vector2(x, -1.5), Vector2(x, 3.5), color, 1.0, true)
		pass


## Use the current insets, even if the split was resized while the pointer stayed put.
class TitleButton extends Button:
	func text_width() -> float:
		return get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x

	func _get_tooltip(_at_position: Vector2) -> String:
		var available := size.x - get_theme_stylebox("normal").get_minimum_size().x
		return text if text_width() > available else ""

	func _make_custom_tooltip(for_text: String) -> Object:
		var label := Label.new()
		label.theme_type_variation = &"TooltipLabel"
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text = for_text
		var width := Fonts.regular().get_string_size(for_text, HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.body_medium).x
		label.custom_minimum_size.x = minf(ceilf(width), AgentLayout.sidebar_default_width)
		return label
