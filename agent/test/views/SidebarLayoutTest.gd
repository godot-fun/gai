extends RefCounted

## Exercise the real containers and mouse hit targets in a private viewport. Synthetic events
## never move the user's cursor, and the test index is separate from the workspace's chats.

const SIDEBAR := preload("res://agent/views/sidebar/AgentSessionSidebar.tscn")

var stage: SubViewport
var sidebar: AgentSessionSidebar
var saved_indexes: AgentSessionIndexes
var saved_dir: String
var pointer := Vector2.ZERO


func title_keeps_its_width_and_origin_test() -> void:
	await build_sidebar()
	var row := sidebar.session_rows[1]
	var other := sidebar.session_rows[2]
	var idle := row.title_button.get_theme_stylebox("normal")
	assert(sidebar.size.x == AgentLayout.sidebar_min_width)
	assert(row.title_button.icon == null)
	assert(not row.delete_button.visible)
	assert(idle.get_margin(SIDE_LEFT) == Margin.ma_3 and idle.get_margin(SIDE_RIGHT) == Margin.ma_3)
	assert(row.title_button.size.x == row.size.x)
	var rect := row.get_global_rect()
	await move_mouse(rect.get_center())
	assert(row.hovered and row.delete_button.visible)
	assert(row.title_button.get_tooltip() == row.title_button.text)
	var hovered := row.title_button.get_theme_stylebox("normal")
	assert(hovered.get_margin(SIDE_LEFT) == idle.get_margin(SIDE_LEFT))
	assert(hovered.get_margin(SIDE_RIGHT) >= row.delete_button.size.x)
	await move_mouse(row.delete_button.get_global_rect().get_center())
	assert(stage.gui_get_hovered_control() == row.delete_button)
	await move_mouse(other.get_global_rect().get_center())
	assert(not row.hovered and not row.delete_button.visible and other.hovered)
	assert(other.title_button.get_tooltip().is_empty())
	other.set_running(true)
	assert(other.run_fx.visible and other.run_fx.is_processing() and not other.delete_button.visible)
	other.set_running(false)
	assert(not other.run_fx.is_processing())
	row.set_selected(true)
	var panel := row.get_theme_stylebox("panel") as StyleBoxFlat
	assert(panel.get_minimum_size() == Vector2.ZERO and panel.border_width_left < row.size.x)
	row.open_rename()
	await settle()
	assert(row.get_global_rect() == rect)
	assert(row.rename_field.get_theme_stylebox("normal").get_margin(SIDE_LEFT) == idle.get_margin(SIDE_LEFT))
	row.cancel_rename()
	cleanup()
	pass


func clipped_titles_wrap_in_the_tooltip_test() -> void:
	await build_sidebar()
	var row := sidebar.session_rows[1]
	var button := row.title_button
	for title: String in ["一段长到最窄的侧边栏无法显示完整的聊天标题".repeat(3), "InternalProjectCacheIdentifier__".repeat(2)]:
		row.set_title(title)
		assert(button.get_tooltip() == title)
		var label := button._make_custom_tooltip(title) as Label
		button.add_child(label)
		await settle()
		assert(label.text == title and label.get_line_count() > 1)
		assert(label.size.x <= AgentLayout.sidebar_default_width)
		label.free()
	sidebar.size.x = AgentLayout.sidebar_default_width * 3
	await settle()
	assert(button.get_tooltip().is_empty())
	cleanup()
	pass


## Release immediately after entering the empty section. A disappearing drop target would lose
## this release unless the pointer moved a second time.
func drop_into_empty_section_preserves_unread_test() -> void:
	await build_sidebar()
	var row := sidebar.session_rows[1]
	AgentSessionManager.get_session_index(1).unread = true
	row.refresh_action_state()
	await move_mouse(row.get_global_rect().get_center())
	mouse_button(true)
	await move_mouse(pointer - Vector2(0, ControlSize.icon_sm), true)
	assert(sidebar.session_row_drag.dragged_row == row)
	await move_mouse(sidebar.pinned_section.empty_target.get_global_rect().get_center(), true)
	assert(not sidebar.pinned_section.empty_target.visible)
	mouse_button(false)
	await settle()
	assert(AgentSessionManager.is_pinned(1))
	assert(row.unread_label.visible and AgentSessionManager.is_unread(1))
	assert(sidebar.pinned_section.count.text == "1" and sidebar.chats_section.count.text == "1")
	# A real removal, unlike a move, must clear the indicator for all observers.
	AgentSessionManager.delete_session(1)
	assert(not row.unread_label.visible and not AgentSessionManager.has_index(1))
	cleanup()
	pass


func selecting_an_offscreen_row_reveals_it_test() -> void:
	await build_sidebar()
	var first := sidebar.session_rows[1]
	for index in range(3, 24):
		add_chat(index, "Chat %d" % index)
	await settle()
	var scroll := sidebar.session_list_scroll
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await settle()
	assert(not scroll.get_global_rect().intersects(first.get_global_rect()))
	sidebar.select_item(1)
	await settle()
	assert(scroll.get_global_rect().encloses(first.get_global_rect()))
	assert(not scroll.get_h_scroll_bar().visible)
	cleanup()
	pass


func build_sidebar() -> void:
	saved_indexes = AgentSessionManager.session_indexes
	saved_dir = AgentSessionScope.resolved_dir
	AgentSessionScope.resolved_dir = Workspace.get_shared_data_dir("tests/sidebar_layout")
	DirAccess.make_dir_recursive_absolute(AgentSessionScope.resolved_dir)
	AgentSessionManager.session_indexes = AgentSessionIndexes.new()
	stage = SubViewport.new()
	stage.size = Vector2i(AgentLayout.sidebar_min_width, ControlSize.xxl * 10)
	stage.handle_input_locally = true
	(Engine.get_main_loop() as SceneTree).root.add_child(stage)
	sidebar = SIDEBAR.instantiate()
	sidebar.size = stage.size
	stage.add_child(sidebar)
	sidebar.setup()
	stage.notify_mouse_entered()
	add_chat(1, "一段长到超出最小侧边栏宽度的对话标题，悬停后仍然可以完整阅读")
	add_chat(2, "Chat")
	await settle()
	pass


func add_chat(id: int, title: String) -> void:
	var entry := AgentSessionIndexes.SessionIndex.new()
	entry.id = id
	entry.title = title
	AgentSessionManager.session_indexes.indexes.append(entry)
	sidebar.append_row(id, title, false)
	pass


func move_mouse(point: Vector2, held: bool = false) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = point - pointer
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	pointer = point
	stage.push_input(event, true)
	await settle()
	pass


func mouse_button(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = pointer
	event.global_position = pointer
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	stage.push_input(event, true)
	pass


func settle() -> void:
	await stage.get_tree().process_frame
	await stage.get_tree().process_frame
	pass


func cleanup() -> void:
	stage.free()
	AgentSessionManager.session_indexes = saved_indexes
	AgentSessionScope.resolved_dir = saved_dir
	pass
