extends RefCounted

## Drag slot — while a row is dragged, a slot of its size holds the landing spot in the list, so the
## list reflows before the drop and the row simply lands where the slot was.
##
## Cursor-driven placement and the drop glue read the live mouse through the engine, so the tests
## feed the cursor position to [method SessionRowDrag.place_slot_at_cursor] directly and then land
## with the same [method SessionRowDrag.commit_slot] the drop handlers call.


## The slot appears the moment the drag starts, in place of the hidden row.
func drag_slot_takes_the_hidden_row_place_test() -> void:
	var rig := await build_rig("drag_start")
	var drag: SessionRowDrag = rig["drag"]
	var rows: Array[SessionRow] = rig["rows"]
	var list: VBoxContainer = rig["unpinned_list"]

	drag.begin_drag(rows[0])
	assert(not rows[0].visible)
	assert(drag.slot != null and drag.slot.get_parent() == list)
	assert(drag.slot_visible_index() == 0)

	# A cancelled drag drops the slot and leaves the row where it started.
	drag.end_drag()
	assert(rows[0].visible)
	assert(drag.slot == null)
	assert(drag.dragged_row == null)
	assert(list.get_child(0) == rows[0])

	# The engine's drag-end notification (it reaches every node) releases the drag too.
	drag.begin_drag(rows[1])
	rows[1].notification(Node.NOTIFICATION_DRAG_END)
	assert(rows[1].visible)
	assert(drag.slot == null and drag.dragged_row == null)
	await cleanup(rig)
	pass


## The slot follows the cursor: it moves to the row boundary nearest the cursor before any drop.
func drag_slot_moves_with_the_cursor_test() -> void:
	var rig := await build_rig("drag_hover")
	var drag: SessionRowDrag = rig["drag"]
	var rows: Array[SessionRow] = rig["rows"]
	var list: VBoxContainer = rig["unpinned_list"]
	var last_center_y: float = rows[2].get_global_rect().get_center().y

	drag.begin_drag(rows[0])
	# Just below the middle of the last row: the slot lands after every other row.
	drag.place_slot_at_cursor(list, last_center_y + 2.0)
	assert(drag.slot_visible_index() == 2)
	# Just above its middle: the slot sits before that row.
	drag.place_slot_at_cursor(list, last_center_y - 2.0)
	assert(drag.slot_visible_index() == 1)
	# Hovering the same boundary again must leave the slot alone.
	var slot_index := drag.slot.get_index()
	drag.place_slot_at_cursor(list, last_center_y - 2.0)
	assert(drag.slot.get_index() == slot_index)
	drag.end_drag()
	await cleanup(rig)
	pass


## Dropping lands the row in the slot and mirrors the new order into the session index.
func drop_lands_the_row_in_the_slot_test() -> void:
	var rig := await build_rig("drag_drop")
	var drag: SessionRowDrag = rig["drag"]
	var rows: Array[SessionRow] = rig["rows"]
	var list: VBoxContainer = rig["unpinned_list"]

	drag.begin_drag(rows[0])
	drag.place_slot_at_cursor(list, rows[2].get_global_rect().get_center().y + 2.0)
	drag.commit_slot()
	assert(rows[0].visible)
	assert(drag.slot == null and drag.dragged_row == null)
	assert(list.get_child(2) == rows[0])
	assert(AgentSessionManager.session_indexes.indexes[2].id == rows[0].session_id)
	await cleanup(rig)
	pass


## Dragging across sections follows the slot: the row is pinned where the slot sat, and a drag that
## never lands leaves the row in its own list.
func drag_across_sections_follows_the_slot_test() -> void:
	var rig := await build_rig("drag_sections")
	var drag: SessionRowDrag = rig["drag"]
	var rows: Array[SessionRow] = rig["rows"]
	var pinned: VBoxContainer = rig["pinned_list"]
	var unpinned: VBoxContainer = rig["unpinned_list"]
	var pinned_row: SessionRow = rig["pinned_row"]

	# Slot parked at the end of the unpinned list, then landed.
	drag.begin_drag(pinned_row)
	var last_center_y: float = rows[2].get_global_rect().get_center().y
	drag.place_slot_at_cursor(unpinned, last_center_y + 2.0)
	assert(drag.slot.get_parent() == unpinned)
	drag.commit_slot()
	assert(not AgentSessionManager.is_pinned(pinned_row.session_id))
	assert(unpinned.get_child(3) == pinned_row)
	assert(pinned.get_child_count() == 0)
	assert(AgentSessionManager.session_indexes.indexes[3].id == pinned_row.session_id)

	# Slot parked at the head of the now empty pinned list.
	drag.begin_drag(rows[0])
	drag.place_slot_at_cursor(pinned, 0.0)
	drag.commit_slot()
	assert(AgentSessionManager.is_pinned(rows[0].session_id))
	assert(pinned.get_child(0) == rows[0])
	assert(AgentSessionManager.session_indexes.pinned_indexes[0].id == rows[0].session_id)

	# A drag cancelled while its slot sits in the other section restores the row in place.
	var row_before: SessionRow = unpinned.get_child(1)
	drag.begin_drag(row_before)
	drag.place_slot_at_cursor(pinned, 100.0)
	assert(drag.slot.get_parent() == pinned)
	AgentEvents.events.session_drag_ended.emit(row_before.session_id)
	assert(row_before.visible)
	assert(drag.slot == null)
	assert(row_before.get_parent() == unpinned)
	assert(not AgentSessionManager.is_pinned(row_before.session_id))
	await cleanup(rig)
	pass


## Hiding the dragged row makes its pressed button emit `pressed`, so a drag also reports a click
## on the row it just picked up. The sidebar has to ignore that click — on the open chat it opened a
## rename mid-drag (the field never got parented, leaving the row blank) and on any other row it
## re-selected it, and the same press out of the close button deleted the session.
func row_clicks_are_ignored_while_a_row_is_dragged_test() -> void:
	var saved_dir := AgentSessionScope.resolved_dir
	var saved_indexes := AgentSessionManager.session_indexes
	var saved_active := AgentSessionManager.active_session_id
	AgentSessionScope.resolved_dir = "user://drag_slot_press"
	DirAccess.make_dir_recursive_absolute(AgentSessionScope.resolved_dir)
	AgentSessionManager.session_indexes = AgentSessionIndexes.new()
	for session_id: int in [301, 302]:
		var entry := AgentSessionIndexes.SessionIndex.new()
		entry.id = session_id
		entry.title = "chat %d" % session_id
		AgentSessionManager.session_indexes.indexes.append(entry)

	var sidebar := AgentSessionSidebar.new()
	var dragged := SessionRow.new()

	# A plain click selects the other chat.
	AgentSessionManager.active_session_id = 301
	sidebar.on_session_row_pressed(302)
	assert(AgentSessionManager.active_session_id == 302)

	# The same click arriving mid-drag is not a click.
	AgentSessionManager.active_session_id = 301
	sidebar.session_row_drag.dragged_row = dragged
	sidebar.on_session_row_pressed(302)
	assert(AgentSessionManager.active_session_id == 301)
	# And the close button under the pickup must not delete anything.
	sidebar.on_session_delete_pressed(301)
	assert(AgentSessionManager.has_index(301))

	# Without a drag in flight the close button still deletes.
	sidebar.session_row_drag.dragged_row = null
	sidebar.on_session_delete_pressed(301)
	assert(not AgentSessionManager.has_index(301))

	AgentSessionManager.active_session_id = saved_active
	AgentSessionManager.session_indexes = saved_indexes
	AgentSessionScope.resolved_dir = saved_dir
	dragged.free()
	await settled()
	pass


## The empty Pinned slot has to be exactly as tall as a chat row, so it measures a live row.
func pinned_slot_matches_the_row_height_test() -> void:
	var rig := await build_rig("row_height")
	var sidebar := AgentSessionSidebar.new()
	sidebar.pinned_list = rig["pinned_list"]
	sidebar.unpinned_list = rig["unpinned_list"]
	var rows: Array[SessionRow] = rig["rows"]
	var row_height := int(round(rows[0].get_combined_minimum_size().y))
	assert(row_height > 0)
	assert(sidebar.row_slot_height() == row_height)

	# No rows at all falls back to a control tier rather than collapsing the slot to zero.
	sidebar.pinned_list = VBoxContainer.new()
	sidebar.unpinned_list = VBoxContainer.new()
	assert(sidebar.row_slot_height() == ControlSize.lg)
	await cleanup(rig)
	pass


func build_rig(tag: String) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var rig := {
		"saved_dir": AgentSessionScope.resolved_dir,
		"saved_indexes": AgentSessionManager.session_indexes,
		"session_rows": {} as Dictionary[int, SessionRow],
	}
	AgentSessionScope.resolved_dir = "user://drag_slot_" + tag
	DirAccess.make_dir_recursive_absolute(AgentSessionScope.resolved_dir)
	AgentSessionManager.session_indexes = AgentSessionIndexes.new()

	var host := Control.new()
	host.size = tree.root.size
	tree.root.add_child(host)
	rig["host"] = host

	var pinned := VBoxContainer.new()
	var unpinned := VBoxContainer.new()
	host.add_child(pinned)
	host.add_child(unpinned)
	rig["pinned_list"] = pinned
	rig["unpinned_list"] = unpinned

	var drag := SessionRowDrag.new()
	drag.setup(rig["session_rows"], pinned, unpinned)
	rig["drag"] = drag

	var pinned_row := append_row(pinned, rig, 10)
	drag.bind_row(pinned_row)
	rig["pinned_row"] = pinned_row

	var rows: Array[SessionRow] = [append_row(unpinned, rig, 11), append_row(unpinned, rig, 12), append_row(unpinned, rig, 13)]
	for row: SessionRow in rows:
		drag.bind_row(row)
	rig["rows"] = rows

	# Laid-out rows carry the rects the slot boundary is derived from.
	for _frame in 20:
		await settled()
		if rows[2].size.y > 0.0:
			break
	return rig


func append_row(list: VBoxContainer, rig: Dictionary, session_id: int) -> SessionRow:
	var row := SessionRow.new()
	row.build(session_id, "chat %d" % session_id)
	list.add_child(row)
	var session_rows: Dictionary[int, SessionRow] = rig["session_rows"]
	session_rows[session_id] = row

	var session_index := AgentSessionIndexes.SessionIndex.new()
	session_index.id = session_id
	session_index.title = row.title_button.text
	if list == rig["pinned_list"]:
		AgentSessionManager.session_indexes.pinned_indexes.append(session_index)
	else:
		AgentSessionManager.session_indexes.indexes.append(session_index)
	return row


func cleanup(rig: Dictionary) -> void:
	(rig["host"] as Node).queue_free()
	AgentSessionManager.session_indexes = rig["saved_indexes"]
	AgentSessionScope.resolved_dir = rig["saved_dir"]
	await settled()
	pass


static func settled() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	pass
