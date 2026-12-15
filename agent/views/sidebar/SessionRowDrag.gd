class_name SessionRowDrag
extends RefCounted

## Row drag & drop — reorder inside a list, move between the pinned and unpinned sections.
##
## The host hands in its row map and the two lists. Rows are added to / erased from that same
## dictionary (never reassigned), so this controller always sees the live set.
##
## While a row is dragged it stays parented where it was but hidden, and a slot of the same size
## takes its place in a list. The slot follows the cursor, so the landing spot is reserved and the
## list reflows before the mouse is released; dropping simply lands the row in that slot.

var session_rows: Dictionary[int, SessionRow] = {}
var pinned_list: VBoxContainer
var unpinned_list: VBoxContainer

## Row in flight. Null while idle.
var dragged_row: SessionRow
## Slot marking where the dragged row would land. Null while idle.
var slot: PanelContainer


func setup(
	p_session_rows: Dictionary[int, SessionRow],
	p_pinned_list: VBoxContainer,
	p_unpinned_list: VBoxContainer
) -> void:
	session_rows = p_session_rows
	pinned_list = p_pinned_list
	unpinned_list = p_unpinned_list
	AgentEvents.events.session_drag_ended.connect(on_session_drag_ended)
	pass


func list_for_pinned(pinned: bool) -> VBoxContainer:
	return pinned_list if pinned else unpinned_list


## True from the moment a row is picked up until it lands or the drag is cancelled. The mouse press
## that started the drag still reports a click on the picked-up row (hiding a pressed button emits
## its `pressed` signal), so the sidebar asks this to tell a drag apart from a click.
func is_dragging() -> bool:
	return dragged_row != null


## The drag payload is the session id of the dragged row; anything else is not ours.
func row_of_drag_data(data: Variant) -> SessionRow:
	if typeof(data) != TYPE_INT:
		return null
	return session_rows.get(data)


## Whole row (padding, title, close button) is a drag handle and a drop target.
## Bound arguments come last, so these three keep the engine's callback shape.
func bind_row(row: SessionRow) -> void:
	row.bind_drag_forwarding(get_row_drag_data.bind(row), can_drop_on_row.bind(row), drop_on_row.bind(row))
	pass


## A list and its header accept drops too — the slot then sits at the cursor inside that list.
func bind_list(host: Control, pinned: bool) -> void:
	host.set_drag_forwarding(
		func(_at_position: Vector2) -> Variant: return null,
		can_drop_on_list.bind(pinned),
		drop_on_list.bind(pinned)
	)
	pass


func get_row_drag_data(_at_position: Vector2, row: SessionRow) -> Variant:
	# While the row is being renamed the drag must not steal the click and move it away.
	if row == null or row.is_renaming():
		return null
	row.set_drag_preview(row.build_drag_preview())
	begin_drag(row)
	return row.session_id


# ---------------------------------------------------------------------------
# Slot — reserves the landing spot while the row is in flight
# ---------------------------------------------------------------------------

func begin_drag(row: SessionRow) -> void:
	dragged_row = row
	var row_height: float = row.size.y if row.size.y > 0.0 else ControlSize.lg
	slot = PanelContainer.new()
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.custom_minimum_size = Vector2(0.0, row_height)
	slot.add_theme_stylebox_override("panel", SessionSidebarTheme.drag_slot())
	# Hidden rather than removed: a hidden child keeps its index out of the layout, which is how the
	# row's own list still counts it while the slot takes the visible space.
	row.visible = false
	place_slot(row.get_parent() as VBoxContainer, row.get_index())
	pass


## Slot position counted in rows only — the hidden dragged row and the slot itself take no slot.
func slot_visible_index() -> int:
	var parent := slot.get_parent() as VBoxContainer
	if parent == null:
		return -1
	var index := 0
	for child in parent.get_children():
		if child == slot:
			return index
		if child is SessionRow and child != dragged_row:
			index += 1
	return -1


## Puts the slot into [param list] before the row at [param visible_index] (rows only, no hidden
## dragged row). Does nothing when the slot already holds that spot, so a hovering cursor is quiet.
func place_slot(list: VBoxContainer, visible_index: int) -> void:
	if slot == null or list == null:
		return
	if slot.get_parent() == list and slot_visible_index() == visible_index:
		return
	if slot.get_parent() != null:
		slot.get_parent().remove_child(slot)
	var target := list.get_child_count()
	var seen := 0
	for index in list.get_child_count():
		if list.get_child(index) == dragged_row:
			continue
		if seen == visible_index:
			target = index
			break
		seen += 1
	list.add_child(slot)
	list.move_child(slot, target)
	pass


## Slot sits at the row boundary nearest the cursor: every row whose middle is above it counts.
## Equal heights of slot and rows keep this stable — moving the slot cannot flip the boundary back.
func place_slot_at_cursor(list: VBoxContainer, cursor_y: float) -> void:
	var visible_index := 0
	for child in list.get_children():
		if not child is SessionRow or child == dragged_row:
			continue
		if (child as SessionRow).get_global_rect().get_center().y < cursor_y:
			visible_index += 1
	place_slot(list, visible_index)
	pass


func detach_slot() -> void:
	if slot == null:
		return
	if slot.get_parent() != null:
		slot.get_parent().remove_child(slot)
	slot.free()
	slot = null
	pass


# ---------------------------------------------------------------------------
# Hover — query only, the landing is applied in the drop handlers
# ---------------------------------------------------------------------------

func can_drop_on_row(_at_position: Vector2, data: Variant, target: SessionRow) -> bool:
	if row_of_drag_data(data) == null or dragged_row == null or target == null or target == dragged_row:
		return false
	place_slot_at_cursor(target.get_parent() as VBoxContainer, target.get_global_mouse_position().y)
	return true


func drop_on_row(_at_position: Vector2, data: Variant, target: SessionRow) -> bool:
	if not can_drop_on_row(_at_position, data, target):
		return false
	commit_slot()
	return true


func can_drop_on_list(_at_position: Vector2, data: Variant, pinned: bool) -> bool:
	if row_of_drag_data(data) == null or dragged_row == null:
		return false
	place_slot_at_cursor(list_for_pinned(pinned), pinned_list.get_global_mouse_position().y)
	return true


func drop_on_list(_at_position: Vector2, data: Variant, pinned: bool) -> bool:
	if not can_drop_on_list(_at_position, data, pinned):
		return false
	commit_slot()
	return true


# ---------------------------------------------------------------------------
# Landing & cancel
# ---------------------------------------------------------------------------

## Lands the dragged row in the slot and removes it.
func commit_slot() -> void:
	if dragged_row == null or slot == null:
		return
	var target_list := slot.get_parent() as VBoxContainer
	var to_index := slot_visible_index()
	var to_pinned := target_list == pinned_list
	var row := dragged_row
	detach_slot()
	dragged_row = null
	row.visible = true
	apply_row_move(row, target_list, to_index, to_pinned)
	pass


## A drag that was cancelled (Esc, dropped outside the lists) leaves the row where it started —
## it never left its list, so showing it again is the whole rollback.
func end_drag() -> void:
	if dragged_row == null:
		return
	detach_slot()
	dragged_row.visible = true
	dragged_row = null
	pass


## Every row reports the engine's drag end, so only the one in flight cancels the drag.
func on_session_drag_ended(session_id: int) -> void:
	if dragged_row != null and dragged_row.session_id == session_id:
		end_drag()
	pass


## Moves the node and mirrors the move into the session index (order and pinned section).
func apply_row_move(from_row: SessionRow, target_list: VBoxContainer, to_index: int, to_pinned: bool) -> void:
	var session_id := from_row.session_id
	var need_section_change := AgentSessionManager.is_pinned(session_id) != to_pinned
	if from_row.get_parent() != target_list:
		from_row.reparent(target_list)

	to_index = clampi(to_index, 0, maxi(0, target_list.get_child_count() - 1))
	var from_index := from_row.get_index()
	if not need_section_change and from_index == to_index:
		return

	if from_index != to_index:
		target_list.move_child(from_row, to_index)

	if need_section_change:
		AgentSessionManager.transfer_session_index(session_id, to_pinned, from_row.get_index())
	elif from_index != to_index:
		AgentSessionManager.move_index_in_list(session_id, from_row.get_index(), to_pinned)
	pass
