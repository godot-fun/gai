class_name AgentSessionSidebar
extends RefCounted

## Left sidebar — pinned + unpinned session lists with select / delete / drag reorder.
##
## Wiring only: rows are [SessionRow] nodes, styling is [SessionSidebarTheme] and drag & drop is
## [SessionRowDrag]. The outside-click handling of an open rename rides on the window input hook
## (see [method on_window_input]).

var pinned_header: Label
var pinned_list: VBoxContainer
## Hint slot shown while nothing is pinned; also the drop target for pinning a row.
var pinned_placeholder: Label
var pinned_separator: HSeparator
var unpinned_header: Label
var unpinned_list: VBoxContainer
var session_list_scroll: ScrollContainer
var new_session_button: Button
var sidebar_panel: PanelContainer

var session_rows: Dictionary[int, SessionRow] = {}
var session_row_drag := SessionRowDrag.new()


# ---------------------------------------------------------------------------
# Setup & theme
# ---------------------------------------------------------------------------

func setup(
	p_pinned_header: Label,
	p_pinned_list: VBoxContainer,
	p_pinned_separator: HSeparator,
	p_unpinned_header: Label,
	p_unpinned_list: VBoxContainer,
	p_session_list_scroll: ScrollContainer,
	p_new_session_button: Button,
	p_sidebar_panel: PanelContainer,
	p_pinned_placeholder: Label
) -> void:
	pinned_header = p_pinned_header
	pinned_list = p_pinned_list
	pinned_separator = p_pinned_separator
	unpinned_header = p_unpinned_header
	unpinned_list = p_unpinned_list
	session_list_scroll = p_session_list_scroll
	new_session_button = p_new_session_button
	sidebar_panel = p_sidebar_panel
	pinned_placeholder = p_pinned_placeholder
	session_row_drag.setup(pinned_list, unpinned_list)

	new_session_button.pressed.connect(on_new_session_pressed)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_locale)
	AgentEvents.events.ui_scale_changed.connect(on_ui_scale_changed)
	AgentEvents.events.session_added.connect(on_session_added)
	AgentEvents.events.session_removed.connect(remove_row)
	AgentEvents.events.session_selected.connect(select_item)
	AgentEvents.events.session_unread_changed.connect(on_session_unread_changed)
	AgentEvents.events.session_title_changed.connect(on_session_refresh)
	AgentEvents.events.session_select_pressed.connect(on_session_row_pressed)
	AgentEvents.events.session_delete_pressed.connect(on_session_delete_pressed)
	AgentEvents.events.agent_start.connect(on_session_refresh)
	AgentEvents.events.session_stop.connect(on_session_stop)
	AgentEvents.events.compaction_start.connect(on_compaction_start)
	AgentEvents.events.compaction_end.connect(on_compaction_end)
	gdf.events.workspace_changed.connect(on_workspace_changed)

	# Lists, headers and the Pinned pad are drop targets — the padding between rows has to accept a
	# drop too.
	pinned_header.mouse_filter = Control.MOUSE_FILTER_PASS
	unpinned_header.mouse_filter = Control.MOUSE_FILTER_PASS
	for host: Control in [pinned_list, pinned_header, pinned_placeholder]:
		session_row_drag.bind_list(host, true)
	for host: Control in [unpinned_list, unpinned_header]:
		session_row_drag.bind_list(host, false)

	# Rows are appended, moved between sections and freed from several places, so the separator and
	# the unpin drop pad follow the lists themselves instead of every caller remembering to ask.
	for list: VBoxContainer in [pinned_list, unpinned_list]:
		list.child_entered_tree.connect(on_section_changed)
		list.child_exiting_tree.connect(on_section_changed)
	# Any click outside the open rename field closes it: row buttons never take the focus, so
	# focus loss cannot do it. Same window-level hook the chat input uses for outside clicks.
	sidebar_panel.get_window().window_input.connect(on_window_input)
	sidebar_panel.get_window().focus_entered.connect(on_window_focus_entered)

	apply_theme()
	apply_locale()
	pass


func on_session_refresh(session_id: int, _arg: Variant = null) -> void:
	refresh_item(session_id)
	pass


func on_session_stop(session_id: int, _error_message: String) -> void:
	mark_session_finished(session_id, ScreenUtils.window_is_focused())
	pass


func on_compaction_start(session_id: int) -> void:
	refresh_item(session_id)
	pass


func on_compaction_end(session_id: int, _success: bool) -> void:
	# Automatic compaction runs between turns of a busy session; only an idle one counts as finished.
	if RuntimeManager.is_running(session_id):
		refresh_item(session_id)
		return
	mark_session_finished(session_id, ScreenUtils.window_is_focused())
	pass


## A finished run is watched only while the session is the open one and the window is in front —
## in the background the result went unseen, so the flag stays until [method on_window_focus_entered].
func mark_session_finished(session_id: int, window_focused: bool) -> void:
	refresh_item(session_id)
	set_row_unread(session_id, not (window_focused and AgentSessionManager.is_active(session_id)))
	pass


## The open session was flagged while the window sat in the background — bringing the window back
## means the user is looking at it, so the flag clears with the focus.
func on_window_focus_entered() -> void:
	set_row_unread(AgentSessionManager.active_session_id, false)
	pass


func on_workspace_changed(_path: String) -> void:
	reload_sessions()
	pass


func apply_theme() -> void:
	# chrome_surface alone separates the sidebar from the chat area; no hairline between them.
	sidebar_panel.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Colors.chrome_surface))
	pinned_header.add_theme_color_override("font_color", Colors.secondary_text)
	unpinned_header.add_theme_color_override("font_color", Colors.secondary_text)
	pinned_separator.add_theme_stylebox_override("separator", SessionSidebarTheme.pinned_separator())
	SessionSidebarTheme.apply_pinned_placeholder(pinned_placeholder)
	# Keep the dense session list quieter than the main chat history.
	ScrollBarStyle.apply(session_list_scroll.get_v_scroll_bar(), ScrollBarStyle.Thickness.LG)
	SessionSidebarTheme.apply_new_session_button(new_session_button)
	for row: SessionRow in session_rows.values():
		row.apply_style()
	pass


func apply_locale() -> void:
	pinned_header.text = I18n.t("agent.sidebar.pinned")
	unpinned_header.text = I18n.t("agent.sidebar.chats")
	new_session_button.text = I18n.t("agent.sidebar.new_session")
	pinned_placeholder.text = I18n.t("agent.sidebar.pinned_placeholder")
	for row: SessionRow in session_rows.values():
		row.apply_locale()
	pass


func on_ui_scale_changed(_scale: float) -> void:
	sync_sections()
	pass


# ---------------------------------------------------------------------------
# List rebuild & refresh
# ---------------------------------------------------------------------------

## Every workspace keeps its own session folder (see [method AgentSessionScope.get_dir]), so switching
## workspace swaps the whole set.
func reload_sessions() -> void:
	AgentSessionManager.load_from_disk()
	RuntimeManager.clear()
	clear()
	for session_index: AgentSessionIndexes.SessionIndex in AgentSessionManager.session_indexes.pinned_indexes:
		append_row(session_index.id, session_index.title, true)
	for session_index: AgentSessionIndexes.SessionIndex in AgentSessionManager.session_indexes.indexes:
		append_row(session_index.id, session_index.title, false)
	select_item(AgentSessionManager.active_session_id)
	# A workspace without any row fires no child signal, so settle the sections here as well.
	sync_sections()
	pass


func refresh_item(session_id: int) -> void:
	var row: SessionRow = session_rows.get(session_id)
	if row == null:
		return
	# A live rename owns the title until it is committed; the run state still refreshes.
	row.set_title(AgentSessionManager.get_title(session_id))
	var active := RuntimeManager.is_running(session_id) or CompactionManager.is_compacting(session_id)
	row.set_running(active)
	pass


## Only the row that lost the selection and the one that gained it need a restyle —
## the rest are already styled when they are built.
func select_item(session_id: int, previous_session_id: int = 0) -> void:
	# Covers selection changes that no click triggered (e.g. the fallback after a delete).
	commit_open_rename()
	refresh_item(session_id)
	set_row_unread(session_id, false)
	set_row_selected(previous_session_id, false)
	set_row_selected(session_id, true)
	pass


## Rows only render what [AgentSessionManager] holds, so the flag is written there and the row
## follows through [method on_session_unread_changed].
func set_row_unread(session_id: int, unread: bool) -> void:
	AgentSessionManager.set_unread(session_id, unread)
	pass


func on_session_unread_changed(session_id: int, _unread: bool) -> void:
	var row: SessionRow = session_rows.get(session_id)
	if row != null:
		row.refresh_action_state()
	pass


func set_row_selected(session_id: int, selected: bool) -> void:
	var row: SessionRow = session_rows.get(session_id)
	if row != null:
		row.set_selected(selected)
	pass


## A row entered / left one of the lists — settle the sections once the tree has stopped moving.
## [signal Node.child_exiting_tree] still counts the leaving row, and a section move fires both
## signals in a row, so this has to wait for the end of the frame.
func on_section_changed(_node: Node) -> void:
	sync_sections.call_deferred()
	pass


func sync_sections() -> void:
	var has_pinned := pinned_list.get_child_count() > 0
	var has_unpinned := unpinned_list.get_child_count() > 0
	pinned_separator.visible = has_pinned and has_unpinned
	# An empty section has no row hit target — a drop pad of one control tier keeps both sections
	# droppable while they are empty, and the Pinned pad carries the hint text.
	pinned_placeholder.visible = not has_pinned
	pinned_placeholder.custom_minimum_size = Vector2(0, ControlSize.lg)
	unpinned_list.custom_minimum_size = Vector2(0, ControlSize.lg) if has_pinned and not has_unpinned else Vector2.ZERO
	pass


# ---------------------------------------------------------------------------
# Rows — build, refresh, remove
# ---------------------------------------------------------------------------

func append_row(session_id: int, title: String, pinned: bool) -> void:
	var row := SessionRow.new()
	row.build(session_id, title)
	session_row_drag.list_for_pinned(pinned).add_child(row)
	# Registered before the refresh: refresh looks rows up by session id.
	session_rows[session_id] = row
	session_row_drag.bind_row(row)
	refresh_item(session_id)
	pass


func remove_row(session_id: int) -> void:
	var row: SessionRow = session_rows.get(session_id)
	if row == null:
		return
	# A deleted row can be the one in flight — cancel the drag before it is freed.
	if row == session_row_drag.dragged_row:
		session_row_drag.end_drag()
	row.queue_free()
	session_rows.erase(session_id)
	pass


func clear() -> void:
	session_row_drag.end_drag()
	for list: VBoxContainer in [pinned_list, unpinned_list]:
		for child in list.get_children():
			list.remove_child(child)
			child.queue_free()
	session_rows.clear()
	pass


# ---------------------------------------------------------------------------
# Event handlers
# ---------------------------------------------------------------------------

func on_session_added(session_id: int, title: String) -> void:
	append_row(session_id, title, false)
	unpinned_list.move_child(session_rows[session_id], 0)
	pass


func on_new_session_pressed() -> void:
	var session := AgentSessionManager.create_session()
	AgentSessionManager.select_session(session.id)
	pass


func on_session_row_pressed(session_id: int) -> void:
	# A drag in flight must not also act as a click on the row it grabbed.
	if session_row_drag.dragged_row != null:
		return
	# Clicking the chat that is already open starts renaming it instead of re-opening it.
	if AgentSessionManager.is_active(session_id):
		begin_rename(session_id)
		return
	AgentSessionManager.select_session(session_id)
	pass


func on_session_delete_pressed(session_id: int) -> void:
	# Dragging out of the close button must not delete the session.
	if session_row_drag.dragged_row != null:
		return
	AgentSessionManager.delete_session(session_id)
	pass


# ---------------------------------------------------------------------------
# Inline rename — click the open chat again to edit its title where the title sits
# ---------------------------------------------------------------------------

## The field lives in the row, so "is anything being renamed" is asked, never mirrored here.
func begin_rename(session_id: int) -> void:
	var row: SessionRow = session_rows.get(session_id)
	if row == null or row.is_renaming():
		return
	commit_open_rename()
	row.open_rename()
	pass


## Commits the open rename, if any. Rows are few and [method SessionRow.commit_rename] no-ops on
## rows that are not editing, so sweeping them beats tracking which one is open.
func commit_open_rename() -> void:
	for row: SessionRow in session_rows.values():
		row.commit_rename()
	pass


## A click that never moved the focus (row buttons, toolbars, empty areas) still has to close the
## field. Window input coordinates do not share the canvas transform of
## [method Control.get_global_rect] while the viewport is stretched, so the mouse is read through
## a control — the same trick as [method AgentChatInput.on_global_input].
func on_window_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not (event as InputEventMouseButton).pressed:
		return
	var click_position := sidebar_panel.get_global_mouse_position()
	for row: SessionRow in session_rows.values():
		row.commit_rename_if_clicked_outside(click_position)
	pass
