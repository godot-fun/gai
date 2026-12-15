class_name SessionRowDrag
extends RefCounted

## Row drag & drop — reorder inside a list, move between the pinned and unpinned sections.
##
## The dragged row itself marks the landing spot: every hover moves it to the boundary nearest the
## cursor, so a drop lands where the row already sits. A drag that ends without a drop puts the row
## back where it was picked up.

## Alpha of the row while it is in flight — the preview under the cursor is what the mouse carries.
const DRAGGED_ALPHA: float = 0.45

var pinned_list: VBoxContainer
var unpinned_list: VBoxContainer

## Row in flight. Null while idle.
var dragged_row: SessionRow
## Where the row was picked up, so a cancelled drag can put it back.
var origin_list: VBoxContainer
var origin_index: int = 0


func setup(p_pinned_list: VBoxContainer, p_unpinned_list: VBoxContainer) -> void:
	pinned_list = p_pinned_list
	unpinned_list = p_unpinned_list
	AgentEvents.events.session_drag_ended.connect(on_session_drag_ended)
	pass


func list_for_pinned(pinned: bool) -> VBoxContainer:
	return pinned_list if pinned else unpinned_list


## True from the moment a row is picked up until it lands or the drag is cancelled. The mouse press
## that started the drag also arrives as a click on the row, so the sidebar asks this to tell a
## drag apart from a click.
func is_dragging() -> bool:
	return dragged_row != null


## Whole row (padding, title, close button) is a drag handle and a drop target.
## Bound arguments come last, so these three keep the engine's callback shape.
func bind_row(row: SessionRow) -> void:
	row.bind_drag_forwarding(get_row_drag_data.bind(row), can_drop_on_row.bind(row), drop_on_row.bind(row))
	pass


## A list and its header accept drops too — the row then moves to the cursor inside that list.
func bind_list(host: Control, pinned: bool) -> void:
	host.set_drag_forwarding(
		func(_at_position: Vector2) -> Variant: return null,
		can_drop_on_list.bind(pinned),
		drop_on_list.bind(pinned)
	)
	pass


## The drag payload is the session id of the dragged row; anything else is not ours.
func is_our_drag(data: Variant) -> bool:
	return dragged_row != null and typeof(data) == TYPE_INT and data == dragged_row.session_id


func get_row_drag_data(_at_position: Vector2, row: SessionRow) -> Variant:
	# While the row is being renamed the drag must not steal the click and move it away.
	if row == null or row.is_renaming():
		return null
	row.set_drag_preview(row.build_drag_preview())
	begin_drag(row)
	return row.session_id


# ---------------------------------------------------------------------------
# Follow — the row marks the landing spot while it is in flight
# ---------------------------------------------------------------------------

func begin_drag(row: SessionRow) -> void:
	dragged_row = row
	origin_list = row.get_parent() as VBoxContainer
	origin_index = row.get_index()
	row.modulate.a = DRAGGED_ALPHA
	pass


## Puts the dragged row into [param list] at the boundary nearest the cursor: every row whose middle
## is above the cursor counts.
func place_at_cursor(list: VBoxContainer, cursor_y: float) -> void:
	if dragged_row == null or list == null:
		return
	if dragged_row.get_parent() != list:
		dragged_row.reparent(list)
	var index := 0
	for child in list.get_children():
		if child == dragged_row:
			continue
		if (child as SessionRow).get_global_rect().get_center().y < cursor_y:
			index += 1
	if dragged_row.get_index() != index:
		list.move_child(dragged_row, index)
	pass


# ---------------------------------------------------------------------------
# Hover — query only, the landing is applied in the drop handlers
# ---------------------------------------------------------------------------

func can_drop_on_row(_at_position: Vector2, data: Variant, target: SessionRow) -> bool:
	if not is_our_drag(data) or target == null or target == dragged_row:
		return false
	place_at_cursor(target.get_parent() as VBoxContainer, target.get_global_mouse_position().y)
	return true


func drop_on_row(_at_position: Vector2, data: Variant, target: SessionRow) -> bool:
	if not can_drop_on_row(_at_position, data, target):
		return false
	commit_drop()
	return true


func can_drop_on_list(_at_position: Vector2, data: Variant, pinned: bool) -> bool:
	if not is_our_drag(data):
		return false
	place_at_cursor(list_for_pinned(pinned), pinned_list.get_global_mouse_position().y)
	return true


func drop_on_list(_at_position: Vector2, data: Variant, pinned: bool) -> bool:
	if not can_drop_on_list(_at_position, data, pinned):
		return false
	commit_drop()
	return true


# ---------------------------------------------------------------------------
# Landing & cancel
# ---------------------------------------------------------------------------

## The row already sits at the landing spot, so a drop only mirrors the move into the index.
func commit_drop() -> void:
	if dragged_row == null:
		return
	var row := dragged_row
	var to_pinned := row.get_parent() == pinned_list
	var to_index := row.get_index()
	var section_changed := (origin_list == pinned_list) != to_pinned
	var moved := section_changed or to_index != origin_index
	clear_drag()
	if not moved:
		return
	if section_changed:
		AgentSessionManager.transfer_session_index(row.session_id, to_pinned, to_index)
	else:
		AgentSessionManager.move_index_in_list(row.session_id, to_index, to_pinned)
	pass


## A drag that ended without a drop puts the row back where it was picked up.
func end_drag() -> void:
	if dragged_row == null:
		return
	var row := dragged_row
	var list := origin_list
	var index := origin_index
	clear_drag()
	if row.get_parent() != list:
		row.reparent(list)
	list.move_child(row, index)
	pass


func clear_drag() -> void:
	dragged_row.modulate.a = 1.0
	dragged_row = null
	origin_list = null
	origin_index = 0
	pass


## Every row reports the engine's drag end, so only the one in flight cancels the drag.
func on_session_drag_ended(session_id: int) -> void:
	if dragged_row != null and dragged_row.session_id == session_id:
		end_drag()
	pass
