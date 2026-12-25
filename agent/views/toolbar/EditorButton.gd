class_name EditorButton
extends HBoxContainer

## Toolbar entry point for the editor window.

@onready var button: Button = $EditorButton
@onready var select_button: Button = $EditorSelectButton
@onready var popup: PopupMenu = $EditorSelectButton/PopupMenu
var available_editors: Array[EditorApplication] = []


func setup() -> void:
	popup.id_pressed.connect(on_editor_selected)
	button.pressed.connect(on_button_pressed)
	select_button.pressed.connect(on_select_pressed)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(reload_editors.bind(true))
	apply_theme()
	reload_editors()
	pass


func on_button_pressed() -> void:
	var editor := selected_editor()
	if editor == null:
		return
	if editor.id == EditorDiscovery.BUILTIN_ID:
		EditorWindow.show_editor()
		return
	if not open_external_editor(editor, Workspace.get_workspace_dir()):
		Alert.alert(StringUtils.format(I18n.t("editor.launch_failed"), editor.label), Colors.error)
	pass


func open_external_editor(editor: EditorApplication, workspace: String) -> bool:
	if editor.id == EditorDiscovery.FILE_EXPLORER_ID:
		return EditorDiscovery.open_in_file_explorer(workspace)
	if editor.id == EditorDiscovery.GIT_BASH_ID:
		return EditorDiscovery.open_in_git_bash(workspace)
	var executable := editor.executable
	var arguments := editor.arguments.duplicate()
	arguments.append(workspace)
	if executable.get_extension().to_lower() == "cmd":
		arguments = PackedStringArray(["/c", executable]) + arguments
		executable = "cmd.exe"
	return OS.create_process(executable, arguments, false) >= 0


func apply_theme() -> void:
	var editor := selected_editor()
	var tooltip := I18n.t("editor.title") if editor == null else StringUtils.format(I18n.t("editor.open_with"), editor.label)
	AgentToolbarButton.style_tool(button, tooltip, Icons.MDI_CODE)
	if editor != null:
		button.icon = editor_icon(editor)
		# External icons and the GAI logo already carry their own palette.
		ButtonStyle.apply_icon_colors(button, Color.WHITE, Color.WHITE, Color.WHITE)
	AgentToolbarButton.style_tool(select_button, I18n.t("editor.select_tooltip"), Icons.MDI_KEYBOARD_ARROW_DOWN, false, ControlSize.icon_sm)
	select_button.custom_minimum_size.x = ControlSize.xs
	style_split_button(button, true)
	style_split_button(select_button, false)
	PopupMenuStyle.apply(popup)
	style_popup_spacing()
	pass


func style_split_button(part: Button, main: bool) -> void:
	var normal := StyleBoxHelper.create_style_box_flat(Color(Colors.primary_text, 0.055), 0, Margin.ma_1, Margin.ma_1)
	normal.set_corner_radius(CORNER_TOP_LEFT if main else CORNER_TOP_RIGHT, ControlSize.radius_lg)
	normal.set_corner_radius(CORNER_BOTTOM_LEFT if main else CORNER_BOTTOM_RIGHT, ControlSize.radius_lg)
	if not main:
		normal.border_width_left = ControlSize.border_xs
		normal.border_color = Color(Colors.primary_text, 0.12)
	var accent := AgentToolbarButton.ink()
	var hover := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.14))
	var pressed := StyleBoxHelper.duplicate_with_bg_color(normal, Color(accent, 0.23))
	ButtonStyle.apply_style(part, normal, hover, pressed, hover, normal, pressed)
	pass


func style_popup_spacing() -> void:
	popup.add_theme_constant_override("v_separation", Margin.ma_3)
	popup.add_theme_constant_override("h_separation", Margin.ma_2)
	popup.add_theme_constant_override("item_start_padding", Margin.ma_2)
	popup.add_theme_constant_override("item_end_padding", Margin.ma_2)
	var panel := StyleBoxHelper.create_style_box_flat(ThemeColor.inset_surface, ControlSize.radius_lg,
		Margin.ma_2, Margin.ma_2, Colors.outline_variant, ControlSize.border_xs)
	popup.add_theme_stylebox_override("panel", panel)
	pass


func reload_editors(invalidate_cache: bool = false) -> void:
	button.disabled = true
	select_button.disabled = true
	if invalidate_cache:
		EditorDiscovery.invalidate_cache()
	var discovered: Variant = await ExecutorHelper.async_execute_pooled(EditorDiscovery.discover)
	if not is_instance_valid(button):
		return
	var editors := discovered as Array[EditorApplication]
	available_editors = editors if editors != null else []
	var selected_id := AgentSetting.get_workspace_editor()
	if EditorDiscovery.find_editor(available_editors, selected_id) == null:
		AgentSetting.set_workspace_editor(EditorDiscovery.BUILTIN_ID)
	button.disabled = available_editors.is_empty()
	select_button.disabled = available_editors.is_empty()
	apply_theme()
	pass


func selected_editor() -> EditorApplication:
	var selected := EditorDiscovery.find_editor(available_editors, AgentSetting.get_workspace_editor())
	return selected if selected != null else (available_editors[0] if not available_editors.is_empty() else null)


func editor_icon(editor: EditorApplication) -> Texture2D:
	var icon_path := editor.icon_path
	var icon_size := ControlSize.icon_md
	if icon_path == Icons.APP_ICON:
		return IconStyle.square(LogoHelper.load_logo(), icon_size)
	match icon_path.get_extension().to_lower():
		"ico":
			return IconStyle.square(ImageHelper.load_ico(icon_path, icon_size), icon_size)
		"png":
			return IconStyle.square(ImageHelper.load_external_image(icon_path), icon_size)
	# Brand SVGs carry their own fills, so only monochrome glyphs such as the File Explorer
	# folder take this tint; it keeps them in step with the user accent color.
	return IconStyle.tinted(icon_path, ThemeColor.accent_theme_color(), icon_size)


func on_select_pressed() -> void:
	popup.clear()
	var selected_id := AgentSetting.get_workspace_editor()
	for index in available_editors.size():
		var editor := available_editors[index]
		popup.add_icon_radio_check_item(editor_icon(editor), editor.label, index)
		popup.set_item_checked(index, editor.id == selected_id)
	var content_size := popup.get_contents_minimum_size()
	var popup_min_width := ControlSize.image_sm - Margin.ma_5
	var popup_size := Vector2i(maxi(int(content_size.x), popup_min_width), int(content_size.y))
	var popup_position := Vector2i(int(button.global_position.x), int(select_button.global_position.y + select_button.size.y + Margin.ma_1))
	popup.popup(Rect2i(popup_position, popup_size))
	popup.oversampling_override = DisplayScale.compute_ui_scale()
	pass


func on_editor_selected(index: int) -> void:
	if index < 0 or index >= available_editors.size():
		return
	AgentSetting.set_workspace_editor(available_editors[index].id)
	apply_theme()
	pass
