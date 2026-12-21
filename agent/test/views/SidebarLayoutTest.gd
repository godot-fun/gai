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
	sidebar.select_item(1)
	var panel := row.get_theme_stylebox("panel") as StyleBoxFlat
	assert(panel.get_minimum_size() == Vector2.ZERO and row.material == sidebar.selection_material)
	assert(row.title_button.get_theme_stylebox("normal").get_margin(SIDE_LEFT) == idle.get_margin(SIDE_LEFT))
	row.open_rename()
	await settle()
	assert(row.material == null)
	assert(row.get_global_rect() == rect)
	assert(row.rename_field.get_theme_stylebox("normal").get_margin(SIDE_LEFT) == idle.get_margin(SIDE_LEFT))
	row.cancel_rename()
	assert(row.material == sidebar.selection_material)
	cleanup()
	pass


func hover_ripple_follows_the_row_without_restarting_over_delete_test() -> void:
	await build_sidebar()
	var first := sidebar.session_rows[1]
	var second := sidebar.session_rows[2]
	var ripple := sidebar.hover_material
	sidebar.set_process(false)
	await move_mouse(first.get_global_rect().get_center())
	assert(first.material == ripple and second.material == null)
	assert(is_zero_approx(ripple.get_shader_parameter("seconds")))
	assert(ripple.get_shader_parameter("label_end") > first.size.x)
	sidebar._process(0.5)
	await move_mouse(first.delete_button.get_global_rect().get_center())
	assert(stage.gui_get_hovered_control() == first.delete_button)
	assert(is_equal_approx(ripple.get_shader_parameter("seconds"), 0.5))
	await move_mouse(second.get_global_rect().get_center())
	assert(first.material == null and second.material == ripple)
	assert(is_zero_approx(ripple.get_shader_parameter("seconds")))
	assert(ripple.get_shader_parameter("rect_size") == second.size)
	assert(ripple.get_shader_parameter("label_end") < second.size.x)
	assert(ripple.get_shader_parameter("action") >= second.delete_button.size.x)
	sidebar.select_item(2)
	await settle()
	assert(second.material == sidebar.selection_material)
	await move_mouse(first.get_global_rect().get_center())
	assert(first.material == ripple and second.material == sidebar.selection_material)
	first.open_rename()
	await settle()
	assert(first.material == null)
	first.cancel_rename()
	await move_mouse(sidebar.new_session_button.get_global_rect().get_center())
	assert(first.material == null and second.material == sidebar.selection_material)
	cleanup()
	pass


func selection_light_follows_only_the_current_row_test() -> void:
	await build_sidebar()
	var first := sidebar.session_rows[1]
	var second := sidebar.session_rows[2]
	var paint := sidebar.selection_material
	sidebar.set_process(false)
	sidebar.select_item(1)
	assert(first.material == paint and second.material == null)
	assert(is_zero_approx(paint.get_shader_parameter("arrival")))
	sidebar._process(AgentSessionSidebar.SELECTION_SECONDS * 0.5)
	sidebar.select_item(1, 1)
	assert(is_equal_approx(paint.get_shader_parameter("arrival"), 0.5))
	sidebar.select_item(2)
	assert(second.material == paint and first.material == null and not first.selected)
	assert(is_zero_approx(paint.get_shader_parameter("arrival")))
	sidebar._process(AgentSessionSidebar.SELECTION_SECONDS * 2.0)
	assert(is_equal_approx(paint.get_shader_parameter("arrival"), 1.0))
	assert(is_equal_approx(paint.get_shader_parameter("phase"), sidebar.landscape_phase))
	sidebar.remove_row(2)
	await settle()
	assert(sidebar.selected_row == null)
	sidebar.select_item(1, 2)
	assert(first.material == paint)
	sidebar.clear()
	assert(sidebar.selected_row == null)
	cleanup()
	pass


func selection_light_leaves_title_and_action_space_free_test() -> void:
	await build_sidebar()
	var row := sidebar.session_rows[2]
	var paint := sidebar.selection_material
	sidebar.select_item(2)
	await settle()
	var box := row.title_button.get_theme_stylebox("normal")
	assert(paint.get_shader_parameter("rect_size") == row.size)
	assert(is_equal_approx(paint.get_shader_parameter("label_end"), box.get_margin(SIDE_LEFT) + row.title_button.text_width()))
	assert(is_zero_approx(paint.get_shader_parameter("action")))
	await move_mouse(row.get_global_rect().get_center())
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_OUT_SECONDS)
	assert(is_zero_approx(sidebar.landscape_material.get_shader_parameter("edge_light_opacity")))
	var phase: float = paint.get_shader_parameter("phase")
	await settle()
	assert(row.material == paint and paint.get_shader_parameter("phase") > phase)
	assert(paint.get_shader_parameter("hovered") and paint.get_shader_parameter("action") >= row.delete_button.size.x)
	row.set_running(true)
	await move_mouse(sidebar.new_session_button.get_global_rect().get_center())
	assert(not paint.get_shader_parameter("hovered") and paint.get_shader_parameter("action") >= row.run_fx.size.x)
	AgentSessionManager.set_unread(2, true)
	row.set_running(false)
	await settle()
	assert(row.unread_label.visible and paint.get_shader_parameter("action") >= row.unread_label.size.x)
	sidebar.select_item(1, 2)
	await settle()
	assert(paint.get_shader_parameter("label_end") > sidebar.session_rows[1].size.x)
	sidebar.size.x = AgentLayout.sidebar_default_width * 2
	sidebar.session_rows[1].set_title("Chat")
	await settle()
	assert(paint.get_shader_parameter("rect_size") == sidebar.session_rows[1].size)
	assert(paint.get_shader_parameter("label_end") < sidebar.session_rows[1].size.x)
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


func landscape_follows_the_list_and_button_test() -> void:
	await build_sidebar()
	var art := sidebar.landscape
	var material := sidebar.landscape_material
	var button := sidebar.new_session_button
	assert(art.mouse_filter == Control.MOUSE_FILTER_IGNORE and button.background.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(button.icon == null and sidebar.session_rows[1].delete_button.icon == null)
	assert(is_zero_approx(material.get_shader_parameter("travel")))
	assert(is_zero_approx(button.sky.get_shader_parameter("hover")))
	assert(material.get_shader_parameter("rect_size") == sidebar.size)
	var top := sidebar.session_list_scroll.get_global_rect().position.y - sidebar.global_position.y
	assert(top >= button.get_global_rect().end.y - sidebar.global_position.y)
	assert(is_equal_approx(material.get_shader_parameter("list_top"), top))
	var last := sidebar.session_rows[2].get_global_rect().end.y - sidebar.global_position.y
	assert(is_equal_approx(material.get_shader_parameter("list_end"), last))
	sidebar.size.x = AgentLayout.sidebar_default_width * 2
	await settle()
	assert(art.size == sidebar.size and material.get_shader_parameter("rect_size") == sidebar.size)
	assert(button.sky.get_shader_parameter("rect_size") == button.size)
	var label_width := Fonts.semibold().get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.title_medium).x
	assert(button.sky.get_shader_parameter("label_end") >= button.get_theme_stylebox("normal").get_margin(SIDE_LEFT) + label_width)
	assert(is_equal_approx(material.get_shader_parameter("list_top"), top))
	assert(is_equal_approx(material.get_shader_parameter("list_end"), last))
	button.move_glint(0.37)
	assert(is_equal_approx(material.get_shader_parameter("travel"), button.sky.get_shader_parameter("hover")))
	button.set_hover(false)
	button.transition.custom_step(1.0)
	assert(is_zero_approx(material.get_shader_parameter("travel")))
	cleanup()
	pass


func button_and_landscape_follow_theme_changes_during_hover_test() -> void:
	await build_sidebar()
	var original := ThemeColor.current_theme
	var button := sidebar.new_session_button
	sidebar.select_item(2)
	button.move_glint(0.5)
	var button_modes: Array[bool] = []
	var lake_modes: Array[bool] = []
	var rule_modes: Array[bool] = []
	var selection_modes: Array[bool] = []
	var hover_modes: Array[bool] = []
	# Exercise the live theme signal without saving anything to the user's settings.
	for theme: ThemeColor.ThemeEnum in [ThemeColor.ThemeEnum.LIGHT, ThemeColor.ThemeEnum.DARK, original]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		AgentEvents.events.theme_changed.emit()
		button_modes.append(button.sky.get_shader_parameter("night"))
		lake_modes.append(sidebar.landscape_material.get_shader_parameter("night"))
		rule_modes.append(sidebar.rule_material.get_shader_parameter("night"))
		selection_modes.append(sidebar.selection_material.get_shader_parameter("night"))
		hover_modes.append(sidebar.hover_material.get_shader_parameter("night"))
	assert(button_modes == [false, true, ThemeColor.is_dark_theme()])
	assert(lake_modes == button_modes and rule_modes == button_modes)
	assert(selection_modes == button_modes and sidebar.session_rows[2].material == sidebar.selection_material)
	assert(hover_modes == button_modes)
	assert(is_equal_approx(button.sky.get_shader_parameter("hover"), 0.5))
	assert(is_equal_approx(sidebar.landscape_material.get_shader_parameter("travel"), 0.5))
	cleanup()
	pass


func new_session_hover_reverses_from_the_current_position_test() -> void:
	await build_sidebar()
	var button := sidebar.new_session_button
	var bounds := button.get_global_rect()
	button.set_hover(true)
	button.transition.custom_step(0.2)
	var halfway: float = button.sky.get_shader_parameter("hover")
	assert(halfway > 0.0 and halfway < 1.0)
	button.set_hover(false)
	assert(is_equal_approx(button.sky.get_shader_parameter("hover"), halfway))
	button.transition.custom_step(0.08)
	var returning: float = button.sky.get_shader_parameter("hover")
	assert(returning > 0.0 and returning < halfway)
	assert(is_equal_approx(sidebar.landscape_material.get_shader_parameter("travel"), returning))
	button.set_hover(true)
	assert(is_equal_approx(button.sky.get_shader_parameter("hover"), returning))
	button.transition.custom_step(1.0)
	assert(is_equal_approx(sidebar.landscape_material.get_shader_parameter("travel"), 1.0))
	assert(button.get_global_rect() == bounds)
	cleanup()
	pass


func both_skies_animate_without_hover_even_when_the_list_is_full_test() -> void:
	await build_sidebar()
	var button := sidebar.new_session_button
	var lake := sidebar.landscape_material
	var start := sidebar.landscape_phase
	await settle()
	assert(sidebar.landscape_phase > start)
	for index in range(3, 24):
		add_chat(index, "Chat %d" % index)
	await settle()
	assert(is_equal_approx(lake.get_shader_parameter("list_end"), sidebar.size.y))
	start = sidebar.landscape_phase
	await settle()
	assert(sidebar.is_processing() and sidebar.landscape_phase > start)
	assert(is_zero_approx(button.sky.get_shader_parameter("hover")))
	assert(is_equal_approx(button.sky.get_shader_parameter("phase"), sidebar.landscape_phase))
	assert(is_equal_approx(lake.get_shader_parameter("phase"), sidebar.landscape_phase))
	for section: SessionSection in [sidebar.pinned_section, sidebar.chats_section]:
		assert(section.rule.material == sidebar.rule_material)
		assert(section.rule.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(section.rule.get_instance_shader_parameter("pinned") == section.pinned)
	assert(is_equal_approx(sidebar.rule_material.get_shader_parameter("phase"), sidebar.landscape_phase))
	cleanup()
	pass


func landscape_keeps_bright_details_below_the_visible_list_test() -> void:
	await build_sidebar()
	for index in range(3, 24):
		add_chat(index, "一段很长的会话标题".repeat(10))
	var scroll := sidebar.session_list_scroll
	var material := sidebar.landscape_material
	await settle()
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await settle()
	assert(scroll.scroll_vertical > 0)
	assert(is_equal_approx(material.get_shader_parameter("list_end"), sidebar.size.y))
	for index in range(3, 24):
		sidebar.remove_row(index)
	await settle()
	var last := sidebar.session_rows[2].get_global_rect().end.y - sidebar.global_position.y
	assert(scroll.scroll_vertical == 0 and last < sidebar.size.y)
	assert(is_equal_approx(material.get_shader_parameter("list_end"), last))
	cleanup()
	pass


func edge_light_reverses_from_current_opacity_at_the_list_boundary_test() -> void:
	await build_sidebar()
	sidebar.select_item(2)
	await settle()
	var material := sidebar.landscape_material
	var inside := sidebar.session_rows[1].get_global_rect().get_center()
	var outside := sidebar.new_session_button.get_global_rect().get_center()
	# Drive the fade independently of frame rate while the viewport handles real input.
	sidebar.set_process(false)
	# With time frozen, hovering a different row must leave every selection parameter intact.
	var selection := sidebar.selection_material
	var before := {}
	for uniform: Dictionary in selection.shader.get_shader_uniform_list():
		before[uniform.name] = selection.get_shader_parameter(uniform.name)
	assert(is_equal_approx(material.get_shader_parameter("edge_light_opacity"), 1.0))
	await move_mouse(inside)
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_OUT_SECONDS * 0.5)
	var halfway: float = material.get_shader_parameter("edge_light_opacity")
	assert(is_equal_approx(halfway, 0.5))
	assert(is_equal_approx(sidebar.rule_material.get_shader_parameter("edge_light_opacity"), halfway))
	for parameter in before:
		assert(selection.get_shader_parameter(parameter) == before[parameter])
	await move_mouse(outside)
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_IN_SECONDS * 0.25)
	var returning: float = material.get_shader_parameter("edge_light_opacity")
	assert(returning > halfway and returning < 1.0)
	await move_mouse(inside)
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_OUT_SECONDS * 0.25)
	assert(is_equal_approx(material.get_shader_parameter("edge_light_opacity"), halfway))
	await move_mouse(outside)
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_IN_SECONDS)
	assert(is_equal_approx(material.get_shader_parameter("edge_light_opacity"), 1.0))
	cleanup()
	pass


func edge_light_stays_dim_across_rows_actions_and_scrolling_test() -> void:
	await build_sidebar()
	for index in range(3, 24):
		add_chat(index, "Chat %d" % index)
	await settle()
	var material := sidebar.landscape_material
	var scroll := sidebar.session_list_scroll
	var row := sidebar.session_rows[1]
	var start := sidebar.landscape_phase
	await move_mouse(row.get_global_rect().get_center())
	assert(material.get_shader_parameter("edge_light_opacity") < 1.0)
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_OUT_SECONDS)
	var action := row.delete_button.get_global_rect().get_center()
	var second := sidebar.session_rows[2].get_global_rect().get_center()
	var gap := row.get_global_rect().get_center().lerp(second, 0.5)
	var header := sidebar.chats_section.header.get_global_rect().get_center()
	var bar := scroll.get_v_scroll_bar()
	for point: Vector2 in [action, gap, second, header, bar.get_global_rect().get_center()]:
		await move_mouse(point)
		assert(is_zero_approx(material.get_shader_parameter("edge_light_opacity")))
		assert(is_zero_approx(sidebar.rule_material.get_shader_parameter("edge_light_opacity")))
	scroll.scroll_vertical = int(bar.max_value)
	await settle()
	assert(scroll.scroll_vertical > 0 and sidebar.landscape_phase > start)
	assert(is_zero_approx(material.get_shader_parameter("edge_light_opacity")))
	stage.notify_mouse_exited()
	sidebar.update_edge_light(AgentSessionSidebar.EDGE_LIGHT_FADE_IN_SECONDS)
	assert(is_equal_approx(material.get_shader_parameter("edge_light_opacity"), 1.0))
	assert(is_equal_approx(sidebar.rule_material.get_shader_parameter("edge_light_opacity"), 1.0))
	cleanup()
	pass


func landscape_pauses_out_of_view_and_resumes_in_place_test() -> void:
	await build_sidebar()
	sidebar.hide()
	var paused := sidebar.landscape_phase
	await settle()
	assert(not sidebar.is_processing() and sidebar.landscape_phase == paused)
	sidebar.show()
	await settle()
	assert(sidebar.is_processing() and sidebar.landscape_phase > paused)
	assert(is_equal_approx(sidebar.landscape_material.get_shader_parameter("phase"), sidebar.landscape_phase))
	assert(is_equal_approx(sidebar.new_session_button.sky.get_shader_parameter("phase"), sidebar.landscape_phase))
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
	assert(is_equal_approx(sidebar.landscape_material.get_shader_parameter("list_end"), sidebar.size.y))
	var before_scroll := sidebar.landscape_phase
	sidebar.select_item(1)
	await settle()
	assert(scroll.get_global_rect().encloses(first.get_global_rect()))
	assert(is_equal_approx(sidebar.landscape_material.get_shader_parameter("list_end"), sidebar.size.y))
	assert(sidebar.is_processing() and sidebar.landscape_phase > before_scroll)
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
