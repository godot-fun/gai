extends Node

## Exercise the real toolbar with a private viewport, settings and editor list.

const TOOLBAR := preload("res://agent/views/toolbar/AgentToolbar.tscn")

var stage: SubViewport
var toolbar: AgentToolbar
var saved_settings: ConfigFile
var saved_path: String
var saved_editors: Array[EditorApplication]


func build_toolbar() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	saved_settings = Setting.configFile
	saved_path = Setting.file_path
	Setting.configFile = ConfigFile.new()
	Setting.file_path = Workspace.get_shared_data_dir("tests/toolbar/setting.config")
	Setting.set_bool(NoteSetting.OPEN_ON_STARTUP_KEY, false)
	saved_editors = EditorDiscovery.cached_editors
	EditorDiscovery.cached_editors = [EditorApplication.new(EditorDiscovery.BUILTIN_ID, "GAI", "", Icons.APP_ICON)]
	stage = SubViewport.new()
	stage.size = Vector2i(AgentLayout.window_min_size.x * 3, AgentLayout.toolbar_height)
	stage.handle_input_locally = true
	tree.root.add_child(stage)
	toolbar = TOOLBAR.instantiate()
	stage.add_child(toolbar)
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toolbar.setup()
	stage.notify_mouse_entered()
	await settle()
	pass


func settle() -> void:
	await stage.get_tree().process_frame
	await stage.get_tree().process_frame
	pass


func cleanup() -> void:
	stage.free()
	EditorDiscovery.cached_editors = saved_editors
	Setting.configFile = saved_settings
	Setting.file_path = saved_path
	pass


## Changing the accent repaints the logo, sky and buttons without resetting any toggles.
func AgentToolbar_accent_color_repaint_test() -> void:
	var original := ThemeColor.theme_color
	await build_toolbar()
	assert(AgentEvents.events.theme_color_changed.is_connected(toolbar.apply_theme))
	var memory := toolbar.memory_toggle
	var toggles: Array[bool] = []
	memory.toggled.connect(func(pressed: bool) -> void: toggles.append(pressed))
	ThemeColor.set_theme_color(Color("#ff5c8a"))
	assert(toolbar.theme_color_select.color_picker.color == ThemeColor.theme_color)
	var first := toolbar.logo_label.get_theme_color("font_color")
	assert(first.r > first.g and first == AgentToolbarButton.ink())
	var workspace := toolbar.workspace_button
	assert(workspace.get_theme_color("font_pressed_color") == first)
	assert(toolbar.sky.paint.get_shader_parameter("accent") == first)
	var first_light: Color = toolbar.sky.paint.get_shader_parameter("starlight")
	assert(first_light.r > first_light.g)

	ThemeColor.set_theme_color(Color("#35c2a0"))
	assert(toolbar.theme_color_select.color_picker.color == ThemeColor.theme_color)
	var second := toolbar.logo_label.get_theme_color("font_color")
	assert(second.g > second.r and second == AgentToolbarButton.ink())
	assert(workspace.get_theme_color("font_pressed_color") == second)
	assert(toolbar.sky.paint.get_shader_parameter("accent") == second)
	var second_light: Color = toolbar.sky.paint.get_shader_parameter("starlight")
	assert(second_light.g > second_light.r)
	assert(memory.get_theme_color("font_pressed_color") == second)
	assert(memory.button_pressed and toggles.is_empty())
	ThemeColor.set_theme_color(original)
	cleanup()
	pass


func toolbar_resizes_without_losing_actions_test() -> void:
	await build_toolbar()
	var editor := toolbar.editor_button.button
	var workspace := toolbar.workspace_button
	var shortcut := toolbar.search_button.shortcut
	assert(editor.global_position.x == AgentLayout.chat_content_left)
	assert(toolbar.workflow_button.text == I18n.t("agent.toolbar.workflow"))
	assert(toolbar.spacer.size.x > 0)
	var opening: Vector2 = toolbar.sky.paint.get_shader_parameter("opening")
	assert(opening.x >= toolbar.actions.get_global_rect().end.x)
	assert(opening.y <= toolbar.context.global_position.x)
	assert(opening.y - opening.x == toolbar.spacer.size.x)
	assert(toolbar.sky.mouse_filter == Control.MOUSE_FILTER_IGNORE)

	var path := "C:/" + "nested/".repeat(30) + "Project"
	workspace.on_workspace_changed(path)
	stage.size.x = AgentLayout.window_min_size.x
	await settle()
	assert(toolbar.workflow_button.text.is_empty())
	assert(workspace.text == path and workspace.tooltip_text.contains(path))
	assert(toolbar.search_button.shortcut == shortcut and shortcut != null)
	assert(toolbar.strip.scroll_horizontal == 0)
	var previous_end := 0.0
	var buttons := toolbar.row.find_children("*", "Button")
	assert(buttons.size() == 16)
	for button: Button in buttons:
		var bounds := button.get_global_rect()
		assert(stage.get_visible_rect().encloses(bounds) and bounds.position.x >= previous_end, str(button.name))
		assert(button.size.y >= ControlSize.sm and not button.tooltip_text.is_empty())
		assert(button.icon != null or not button.text.is_empty())
		previous_end = bounds.end.x
		move_to(button)
		assert(stage.gui_get_hovered_control() == button, str(button.name))

	stage.size.x = AgentLayout.window_min_size.x * 3
	await settle()
	assert(workspace.text == path)
	assert(toolbar.note_button.text == I18n.t("note.title"))
	assert(editor.global_position.x == AgentLayout.chat_content_left)
	cleanup()
	pass


func workspace_path_test() -> void:
	await build_toolbar()
	var target := toolbar.workspace_button
	assert(target.text == Workspace.get_workspace_dir() and target.icon == null)
	assert(target.clip_text and target.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS)
	for path: String in ["C:/", "D:/client/示例-v2"]:
		target.on_workspace_changed(path)
		assert(target.text == path and target.tooltip_text.contains(path))
	cleanup()
	pass


func toolbar_search_shortcut_test() -> void:
	await build_toolbar()
	var search := toolbar.search_button
	var key := KEY_F | KEY_MASK_CTRL | KEY_MASK_SHIFT
	ShortcutSetting.set_search_shortcut(key)
	var event := search.shortcut.events[0] as InputEventKey
	assert(event.get_keycode_with_modifiers() == key)
	assert(search.tooltip_text.contains(OS.get_keycode_string(key)))
	cleanup()
	pass


func toolbar_captions_return_one_at_a_time_test() -> void:
	await build_toolbar()
	var actions := [toolbar.workflow_button, toolbar.browser_button, toolbar.log_button, toolbar.note_button]
	for count in range(1, actions.size() + 1):
		stage.size.x = ceili(toolbar.caption_widths[count - 1])
		await settle()
		assert(toolbar.editor_button.button.global_position.x == AgentLayout.chat_content_left)
		assert(toolbar.spacer.size.x >= AgentLayout.toolbar_height)
		for index in actions.size():
			var action: Button = actions[index]
			assert(action.text.is_empty() == (index >= count))
			assert(action.icon.get_width() == ControlSize.icon_md)
	assert(toolbar.editor_button.select_button.icon.get_width() == ControlSize.icon_sm)
	cleanup()
	pass


func move_to(control: Control, offset: Vector2 = Vector2.ZERO) -> void:
	var event := InputEventMouseMotion.new()
	event.position = control.get_global_rect().get_center() + offset
	event.global_position = event.position
	stage.push_input(event, true)
	pass


## Crossing the open gap guides the glint, never a button. After the crossing and the
## press wave, the shader keeps its quiet motion without a per-frame script callback.
func toolbar_sky_tracks_pointer_then_rests_test() -> void:
	await build_toolbar()
	var sky := toolbar.sky
	assert(not sky.is_processing())
	move_to(toolbar.spacer, toolbar.spacer.size * Vector2(0.25, -0.25))
	assert(stage.gui_get_hovered_control() == toolbar.spacer)
	assert(sky.is_processing())
	sky._process(0.08)
	assert(sky.steering.x > 0.0 and sky.steering.y > 0.0)
	assert(sky.paint.get_shader_parameter("steering") == sky.steering)
	move_to(toolbar.search_button)
	sky._process(2.0)
	assert(sky.steering == Vector3.ZERO and not sky.is_processing())
	assert(sky.hover.x == sky.button_center(toolbar.search_button))
	move_to(toolbar.setting_button)
	sky._process(1.0)
	var spot: Vector2 = sky.paint.get_shader_parameter("hover")
	assert(spot.x == sky.button_center(toolbar.setting_button))
	move_to(toolbar.logo_label)
	sky.send_pulse(toolbar.setting_button)
	sky._process(ToolbarSky.PULSE_SECONDS)
	assert(sky.hover.y == 0.0 and sky.pulse.y == 1.0 and not sky.is_processing())
	cleanup()
	pass


func toolbar_context_clicks_update_each_setting_once_test() -> void:
	await build_toolbar()
	var enabled := [AgentSetting.get_memory_in_prompt_enabled, AgentSetting.get_skill_in_prompt_enabled,
			AgentSetting.get_agent_prompt_in_prompt_enabled, AgentSetting.get_system_prompt_in_prompt_enabled]
	for index in enabled.size():
		var button := toolbar.toggles.get_child(index) as Button
		assert(button.button_pressed and enabled[index].call())
		var tooltip := button.tooltip_text
		var changes: Array[bool] = []
		button.toggled.connect(func(pressed: bool) -> void: changes.append(pressed))
		move_to(button)
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = button.get_global_rect().get_center()
			click.global_position = click.position
			stage.push_input(click, true)
		await settle()
		assert(not button.button_pressed and not enabled[index].call())
		assert(changes == [false] and button.tooltip_text != tooltip)
		var pulse: Vector2 = toolbar.sky.paint.get_shader_parameter("pulse")
		assert(pulse.x == toolbar.sky.button_center(button))
	cleanup()
	pass


## sync_button restores the pressed state from WebServer without firing a second toggle.
func browser_toggle_sync_test() -> void:
	assert(WebServer.server_pid == 0)
	var original := WebServer.browser_window_visible
	WebServer.set_browser_window_visible(true, false)
	var button := BrowserButton.new()
	button.toggle_mode = true
	add_child(button)
	button.setup()
	assert(button.button_pressed and button.tooltip_text == I18n.t("browser.hide"))
	assert(not WebServer.browser_focus_pending)
	button.button_pressed = false
	var normal := button.get_theme_stylebox("normal")
	var toggles: Array[bool] = []
	button.toggled.connect(func(pressed: bool) -> void: toggles.append(pressed))

	button.button_pressed = true
	assert(WebServer.browser_window_visible and WebServer.browser_focus_pending)
	assert(button.tooltip_text == I18n.t("browser.hide"))
	button.set_pressed_no_signal(false)
	button.sync_button()
	assert(button.button_pressed and toggles == [true])

	button.button_pressed = false
	assert(not WebServer.browser_window_visible and not WebServer.browser_focus_pending)
	assert(button.tooltip_text == I18n.t("browser.show"))
	assert(toggles == [true, false])
	assert(button.get_theme_stylebox("normal") == normal)
	button.free()
	WebServer.set_browser_window_visible(original, false)
	pass
