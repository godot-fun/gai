class_name AgentSessionSidebar
extends PanelContainer

## Left sidebar — pinned + unpinned session lists with select / delete / drag reorder.
##
## Both sections own their headers, counts and drop targets. Only the list scrolls, so creating a
## session remains one click away even at the bottom of a workspace with lots of chats.

const LANDSCAPE := preload("res://agent/views/sidebar/landscape.gdshader")
const SECTION_RULE := preload("res://agent/views/sidebar/section_rule.gdshader")
const SELECTION := preload("res://agent/views/sidebar/selection.gdshader")
const HOVER := preload("res://agent/views/sidebar/hover.gdshader")
const LANDSCAPE_CYCLE_SECONDS := 180.0
const SELECTION_SECONDS := 0.76
const EDGE_LIGHT_FADE_OUT_SECONDS := 0.8
const EDGE_LIGHT_FADE_IN_SECONDS := 1.2

@onready var landscape: ColorRect = $Landscape
@onready var column: VBoxContainer = $SidebarVBox
@onready var actions: MarginContainer = $SidebarVBox/Actions
@onready var new_session_button: NewSessionButton = $SidebarVBox/Actions/NewSessionButton
@onready var session_list_scroll: ScrollContainer = $SidebarVBox/SessionListScroll
@onready var gutter: MarginContainer = $SidebarVBox/SessionListScroll/Gutter
@onready var session_list: VBoxContainer = $SidebarVBox/SessionListScroll/Gutter/SessionList
@onready var pinned_section: SessionSection = $SidebarVBox/SessionListScroll/Gutter/SessionList/Pinned
@onready var chats_section: SessionSection = $SidebarVBox/SessionListScroll/Gutter/SessionList/Chats

var session_rows: Dictionary[int, SessionRow] = {}
var session_row_drag := SessionRowDrag.new()
var selected_row: SessionRow
var landscape_material := ShaderMaterial.new()
var rule_material := ShaderMaterial.new()
var selection_material := ShaderMaterial.new()
var hover_material := ShaderMaterial.new()
var hover_seconds := 0.0
var selection_progress := 1.0
var landscape_phase := 0.0
var edge_light_progress := 1.0


# ---------------------------------------------------------------------------
# Setup & theme
# ---------------------------------------------------------------------------

func _ready() -> void:
	set_process(false)
	pass


## Called after the app has resolved the locale, UI scale and theme.
func setup() -> void:
	landscape_material.shader = LANDSCAPE
	rule_material.shader = SECTION_RULE
	selection_material.shader = SELECTION
	hover_material.shader = HOVER
	set_edge_light(edge_light_progress)
	landscape.material = landscape_material
	landscape.resized.connect(update_landscape)
	landscape.visibility_changed.connect(update_landscape)
	session_list.resized.connect(update_landscape)
	session_list_scroll.item_rect_changed.connect(update_landscape)
	new_session_button.glint_moved.connect(on_glint_moved)
	on_glint_moved(0.0)

	session_row_drag.setup(pinned_section.rows, chats_section.rows)
	pinned_section.setup(session_row_drag, rule_material)
	chats_section.setup(session_row_drag, rule_material)

	new_session_button.pressed.connect(on_new_session_pressed)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_locale)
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

	# Any click outside the open rename field closes it: row buttons never take the focus, so
	# focus loss cannot do it. Same window-level hook the chat input uses for outside clicks.
	get_window().window_input.connect(on_window_input)
	get_window().focus_entered.connect(on_window_focus_entered)

	apply_theme()
	apply_locale()
	pass


## The skies, section headers and selected row share one clock, even with a full list.
## Pause it together with the hidden sidebar and resume in place.
func _process(delta: float) -> void:
	landscape_phase = fposmod(landscape_phase + delta * TAU / LANDSCAPE_CYCLE_SECONDS, TAU)
	landscape_material.set_shader_parameter("phase", landscape_phase)
	rule_material.set_shader_parameter("phase", landscape_phase)
	new_session_button.sky.set_shader_parameter("phase", landscape_phase)
	if selected_row != null:
		selection_material.set_shader_parameter("phase", landscape_phase)
		if selection_progress < 1.0:
			selection_progress = minf(1.0, selection_progress + delta / SELECTION_SECONDS)
			selection_material.set_shader_parameter("arrival", selection_progress)
	update_edge_light(delta)
	pass


## A single ripple follows the pointer. A new row starts at rest, even when the
## surrounding landscape has already faded out.
func begin_row_hover() -> void:
	hover_seconds = 0.0
	hover_material.set_shader_parameter("seconds", hover_seconds)
	pass


## Rows and the scrollbar share a hover target. Fade the landscape and header light
## while keeping the current conversation easy to identify.
func update_edge_light(delta: float) -> void:
	var hovered := get_viewport().gui_get_hovered_control()
	var reading := hovered != null and (hovered == session_list_scroll or session_list_scroll.is_ancestor_of(hovered))
	if reading:
		hover_seconds += delta
		hover_material.set_shader_parameter("seconds", hover_seconds)
	var target := 0.0 if reading else 1.0
	if edge_light_progress != target:
		var duration := EDGE_LIGHT_FADE_OUT_SECONDS if reading else EDGE_LIGHT_FADE_IN_SECONDS
		edge_light_progress = move_toward(edge_light_progress, target, delta / duration)
		set_edge_light(smoothstep(0.0, 1.0, edge_light_progress))
	pass


func set_edge_light(opacity: float) -> void:
	landscape_material.set_shader_parameter("edge_light_opacity", opacity)
	rule_material.set_shader_parameter("edge_light_opacity", opacity)
	pass


func on_glint_moved(progress: float) -> void:
	landscape_material.set_shader_parameter("travel", progress)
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


## Only unused space shows the painting at full contrast. Measure the list before its scroll
## offset so scrolling a long history never moves the mountains behind the text.
func update_landscape() -> void:
	var list_top := session_list_scroll.position.y
	var list_end := list_top + minf(session_list.size.y, session_list_scroll.size.y)
	var span := maxf(1.0, minf(landscape.size.x, landscape.size.y * 0.93))
	landscape_material.set_shader_parameter("rect_size", landscape.size)
	landscape_material.set_shader_parameter("list_top", list_top)
	landscape_material.set_shader_parameter("list_end", list_end)
	landscape_material.set_shader_parameter("span", span)
	set_process(landscape.is_visible_in_tree() and landscape.size.x > 0.0 and landscape.size.y > 0.0)
	pass


func apply_theme() -> void:
	theme = SessionSidebarTheme.tooltip_theme()
	add_theme_stylebox_override("panel", StyleBoxCache.empty)
	var surface := SessionSidebarTheme.surface()
	var accent := SessionSidebarTheme.accent()
	var mineral := SessionSidebarTheme.mineral()
	landscape_material.set_shader_parameter("surface", surface)
	selection_material.set_shader_parameter("surface", surface)
	for paint: ShaderMaterial in [landscape_material, rule_material, selection_material, hover_material]:
		paint.set_shader_parameter("accent", accent)
		paint.set_shader_parameter("mineral", mineral)
		paint.set_shader_parameter("night", ThemeColor.is_dark_theme())
	selection_material.set_shader_parameter("radius", float(ControlSize.radius_lg))
	update_landscape()
	column.add_theme_constant_override("separation", Margin.ma_4)
	actions.add_theme_constant_override("margin_top", Margin.ma_4)
	actions.add_theme_constant_override("margin_left", Margin.ma_3)
	actions.add_theme_constant_override("margin_right", Margin.ma_3)
	new_session_button.apply_theme()

	# Reserve the thumb in the right gutter so the row edges never shift when scrolling kicks in.
	var bar := session_list_scroll.get_v_scroll_bar()
	ScrollBarStyle.apply_custom(bar, ScrollBarStyle.Thickness.LG, Color(Colors.secondary_text, 0.35),
			Colors.secondary_text, SessionSidebarTheme.accent(), true)
	gutter.add_theme_constant_override("margin_left", Margin.ma_3)
	gutter.add_theme_constant_override("margin_right", Margin.ma_3 - ceili(bar.get_combined_minimum_size().x))
	gutter.add_theme_constant_override("margin_bottom", Margin.ma_3)
	session_list.add_theme_constant_override("separation", Margin.ma_4)
	pinned_section.apply_theme()
	chats_section.apply_theme()
	for row: SessionRow in session_rows.values():
		row.apply_style()
	pass


func apply_locale() -> void:
	new_session_button.apply_locale()
	pinned_section.apply_locale()
	chats_section.apply_locale()
	for row: SessionRow in session_rows.values():
		row.apply_locale()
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
	session_list_scroll.scroll_vertical = 0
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


## One material follows the current row, including selections made during a list rebuild.
## Selecting the same session again reveals it without replaying the entrance.
func select_item(session_id: int, _previous_session_id: int = 0) -> void:
	# Covers selection changes that no click triggered (e.g. the fallback after a delete).
	commit_open_rename()
	refresh_item(session_id)
	set_row_unread(session_id, false)
	var row: SessionRow = session_rows.get(session_id)
	if row != selected_row:
		if selected_row != null:
			selected_row.set_selected(false)
		selected_row = row
		if row != null:
			selection_progress = 0.0
			selection_material.set_shader_parameter("arrival", selection_progress)
			row.set_selected(true)
	if row != null and row.is_inside_tree():
		reveal_selected_row(session_id)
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


## Search and New Agent can select a row well outside the viewport. Let the containers finish
## placing a newly inserted row, then recheck the selection in case the workspace changed.
func reveal_selected_row(session_id: int) -> void:
	await get_tree().process_frame
	var row: SessionRow = session_rows.get(session_id)
	if row != null and row.selected and row.is_inside_tree():
		session_list_scroll.ensure_control_visible(row)
	pass


# ---------------------------------------------------------------------------
# Rows — build, refresh, remove
# ---------------------------------------------------------------------------

func append_row(session_id: int, title: String, pinned: bool) -> void:
	var row := SessionRow.new()
	row.selection_material = selection_material
	row.hover_material = hover_material
	row.mouse_entered.connect(begin_row_hover)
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
	if row == selected_row:
		selected_row = null
	row.queue_free()
	session_rows.erase(session_id)
	pass


func clear() -> void:
	session_row_drag.end_drag()
	selected_row = null
	for list: VBoxContainer in [pinned_section.rows, chats_section.rows]:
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
	chats_section.rows.move_child(session_rows[session_id], 0)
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
	var click_position := get_global_mouse_position()
	for row: SessionRow in session_rows.values():
		row.commit_rename_if_clicked_outside(click_position)
	pass
