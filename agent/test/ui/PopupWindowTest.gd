## Unit tests for [PopupWindow]. Loaded with the other UI scripts by [code]agent/test/ui/UiTest.tscn[/code] ([UnitTest]).

class CloseTracker extends RefCounted:
	var saved: bool = false
	var saved_spin_value: float = -1.0


class SaveTrackingWindow extends CommonWindow:
	var tracker := CloseTracker.new()
	var spin := SpinBox.new()

	func _init() -> void:
		super()
		spin.min_value = 0.0
		spin.max_value = 100.0
		spin.value = 1.0
		container.add_child(spin)
		pass

	func on_close_requested() -> void:
		super()
		tracker.saved = true
		tracker.saved_spin_value = spin.value
		pass

## [method PopupWindow.show_window] opens a centered, read-only window sized as a percent of the screen.
func PopupWindow_show_window_test() -> void:
	close_open_windows()
	PopupWindow.show_window("feedback popup", "feedback popup body", 50, 60)
	var windows := open_windows()
	assert(windows.size() == 1)
	var window := windows[0]
	assert(window.visible)
	assert(window.title == "feedback popup")
	assert(window.text_edit.editable == false)
	assert(window.text_edit.text == "feedback popup body")
	if has_display():
		var viewport := gdf.gdf_node.get_tree().root.get_visible_rect().size
		assert(window.size.x == int(viewport.x * 0.5))
		assert(window.size.y == int(viewport.y * 0.6))
	# Hold the window open so a run with a display shows the popup.
	await ThreadUtils.async_sleep(1500)
	await close_window(window)
	pass


## Width and height percents are clamped to 1–100.
func PopupWindow_clamp_percent_test() -> void:
	close_open_windows()
	PopupWindow.show_window("feedback popup", "body", 0, 200)
	var windows := open_windows()
	assert(windows.size() == 1)
	if has_display():
		var viewport := gdf.gdf_node.get_tree().root.get_visible_rect().size
		assert(windows[0].size.x == int(viewport.x * 0.01))
		assert(windows[0].size.y == int(viewport.y))
	# Hold the window open so a run with a display shows the clamped popup.
	await ThreadUtils.async_sleep(1500)
	await close_window(windows[0])
	pass


## Popup title and body are translated at the display boundary.
func PopupWindow_i18n_text_test() -> void:
	close_open_windows()
	var translation := feedback_test_translation("feedback.popup.title", "Translated popup")
	translation.add_message("feedback.popup.body", "Translated popup body")
	PopupWindow.show_window("feedback.popup.title", "feedback.popup.body", 40, 40)
	var window := open_windows()[0]
	assert(window.title == "Translated popup")
	assert(window.text_edit.text == "Translated popup body")
	window.on_close_requested()
	await gdf.gdf_node.get_tree().process_frame
	TranslationServer.remove_translation(translation)
	pass


## [method PopupWindow.set_body] replaces the text and scrolls the read-only view to the last line.
func PopupWindow_set_body_test() -> void:
	var window := PopupWindow.new()
	gdf.gdf_node.add_child(window)
	window.size = Vector2i(400, 300)
	show_test_window(window)
	var body := ""
	for i in 200:
		body += "line-%d\n" % i
	window.set_body(body)
	assert(window.text_edit.text == body)
	# Scrolled to the end: the last line sits at the bottom of the view.
	var scroll_bar := window.text_edit.get_v_scroll_bar()
	assert(scroll_bar.max_value > 0.0)
	assert(is_equal_approx(window.text_edit.scroll_vertical, scroll_bar.max_value - scroll_bar.page))
	window.set_body("short body")
	await gdf.gdf_node.get_tree().process_frame
	assert(window.text_edit.text == "short body")
	assert(window.text_edit.scroll_vertical == 0.0)
	window.free()
	pass


## Wrapped lines make rows outnumber lines, so a line-count scroll stops short of the bottom;
## [method PopupWindow.set_body] scrolls by rows and lands on the last page.
## The headless dummy display never lays the text area out, so the wrap is only measurable with a display.
func PopupWindow_set_body_wrapped_test() -> void:
	var window := PopupWindow.new()
	gdf.gdf_node.add_child(window)
	window.size = Vector2i(400, 300)
	show_test_window(window)
	var body := ""
	for i: int in 200:
		body += "line-%d a log line long enough to wrap inside the narrow text area\n" % i
	window.set_body(body)
	# The wrap only exists once the popup has been laid out, so the scroll is re-applied after those frames.
	for frame: int in 3:
		await gdf.gdf_node.get_tree().process_frame
	window.set_body(body)
	if has_display():
		var text_edit := window.text_edit
		var scroll_bar := text_edit.get_v_scroll_bar()
		assert(text_edit.get_total_visible_line_count() > text_edit.get_line_count())
		assert(is_equal_approx(text_edit.scroll_vertical, scroll_bar.max_value - scroll_bar.page))
	await close_window(window)
	pass


## Esc dismisses the popup through [method PopupWindow.on_window_input]. A focused window owns its own
## Esc, so only the window closes; the root-window broadcast is covered by
## [method CommonWindow_parent_cancel_input_test].
func PopupWindow_cancel_input_test() -> void:
	close_open_windows()
	PopupWindow.show_window("feedback popup", "body", 40, 40)
	var windows := open_windows()
	assert(windows.size() == 1)
	var window := windows[0]
	var close_signal_count: Array[int] = [0]
	window.close_requested.connect(func() -> void: close_signal_count[0] += 1)
	# Hold the window open so a run with a display shows the popup before Esc.
	await ThreadUtils.async_sleep(1500)
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	if is_instance_valid(window):
		window.on_window_input(event)
	await gdf.gdf_node.get_tree().process_frame
	assert(close_signal_count[0] == 1)
	assert(!is_instance_valid(window))
	pass


## Esc commits a focused SpinBox before a subclass persists its current value.
func CommonWindow_cancel_input_commits_spin_box_test() -> void:
	var window := SaveTrackingWindow.new()
	var tracker := window.tracker
	gdf.gdf_node.add_child(window)
	show_test_window(window)
	window.spin.get_line_edit().grab_focus()
	await gdf.gdf_node.get_tree().process_frame
	assert(window.gui_get_focus_owner() == window.spin.get_line_edit())
	window.spin.get_line_edit().text = "42"
	assert(window.spin.get_line_edit().text == "42")
	assert(window.spin.value == 1.0)
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	window.on_window_input(event)
	await gdf.gdf_node.get_tree().process_frame
	assert(tracker.saved)
	assert(tracker.saved_spin_value == 42.0)
	assert(!is_instance_valid(window))
	pass


## Esc from the parent viewport reaches the app-wide ui_cancel broadcast, which closes the open window
## through [method CommonWindow.on_ui_cancel].
func CommonWindow_parent_cancel_input_test() -> void:
	var window := SaveTrackingWindow.new()
	var tracker := window.tracker
	gdf.gdf_node.add_child(window)
	show_test_window(window)
	var cancel_signal_count: Array[int] = [0]
	var count_cancel := func() -> void: cancel_signal_count[0] += 1
	AgentEvents.events.ui_cancel.connect(count_cancel)
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	var agent := Agent.new()
	agent.on_window_input(event)
	agent.free()
	await gdf.gdf_node.get_tree().process_frame
	assert(cancel_signal_count[0] == 1)
	assert(tracker.saved)
	assert(!is_instance_valid(window))
	AgentEvents.events.ui_cancel.disconnect(count_cancel)
	pass


## A fresh popup is a transient child window that stays hidden until [method PopupWindow.show_window] pops it.
## It is not [member Window.exclusive]: the engine drops a window's close request while it owns an
## exclusive embedded child, which left the main window unclosable while a popup was open.
func PopupWindow_transient_test() -> void:
	var window := PopupWindow.new()
	assert(window.transient)
	assert(not window.exclusive)
	assert(!window.visible)
	assert(window.text_edit.get_parent() == window.container)
	assert(window.container.get_parent() == window)
	assert(window.text_edit.editable == false)
	# The frame outline lives on the window's expand rectangle, so the content host fills the window
	# rect exactly instead of being nudged out by the border width.
	assert(window.container.offset_left == 0.0)
	assert(window.container.offset_top == 0.0)
	assert(window.container.offset_right == 0.0)
	assert(window.container.offset_bottom == 0.0)
	window.free()
	pass


## The popup lives under `gdf_node`, so it follows the app window and closes with it.
func PopupWindow_parent_test() -> void:
	close_open_windows()
	PopupWindow.show_window("feedback popup", "body", 40, 40)
	var windows := open_windows()
	assert(windows.size() == 1)
	assert(windows[0].get_parent() == gdf.gdf_node)
	assert(is_equal_approx(windows[0].oversampling_override, DisplayScale.compute_ui_scale()))
	# Hold the window open so a run with a display shows the popup.
	await ThreadUtils.async_sleep(1500)
	await close_window(windows[0])
	pass


## [method PopupWindow.apply_theme] paints the frame from [ThemeColor] and the text area from its inset surface.
func PopupWindow_theme_test() -> void:
	var window := PopupWindow.new()
	gdf.gdf_node.add_child(window)
	var border := window.get_theme_stylebox("embedded_border") as StyleBoxFlat
	assert(border.bg_color == ThemeColor.accent_surface)
	assert(border.corner_radius_top_left == ControlSize.radius_md)
	assert(border.get_minimum_size().y == window.get_theme_stylebox("embedded_unfocused_border").get_minimum_size().y)
	assert(window.get_theme_color("title_color") == ThemeColor.title_color)
	assert(window.get_theme_font("title_font") == Fonts.semibold())
	assert(window.get_theme_font_size("title_font_size") == Typography.title_medium)
	assert(window.get_theme_constant("title_height") == ControlSize.md)
	assert(window.get_theme_constant("close_h_offset") == ControlSize.icon_sm + ControlSize.border_sm)
	assert(window.get_theme_constant("close_v_offset") == roundi((ControlSize.md + ControlSize.icon_sm) * 0.5))
	assert(window.get_theme_icon("close").get_size() == ControlSize.square(ControlSize.icon_sm))
	assert(is_equal_approx(border.content_margin_left, Margin.ma_5 * 0.5))
	assert(is_equal_approx(border.content_margin_top, Margin.ma_7))
	assert(is_equal_approx(border.content_margin_right, Margin.ma_5 * 0.5))
	assert(is_equal_approx(border.content_margin_bottom, Margin.ma_2))
	assert(is_equal_approx(border.expand_margin_left, Margin.ma_2))
	assert(is_equal_approx(border.expand_margin_top, ControlSize.md))
	assert(is_equal_approx(border.expand_margin_right, Margin.ma_2))
	assert(is_equal_approx(border.expand_margin_bottom, Margin.ma_3 * 0.5))
	assert((window.get_theme_stylebox("embedded_unfocused_border") as StyleBoxFlat).bg_color == ThemeColor.accent_surface)
	assert((window.text_edit.get_theme_stylebox("read_only") as StyleBoxFlat).bg_color == ThemeColor.inset_surface)
	assert((window.text_edit.get_theme_stylebox("read_only") as StyleBoxFlat).content_margin_left == Margin.ma_4)
	assert((window.text_edit.get_theme_stylebox("read_only") as StyleBoxFlat).content_margin_top == 0)
	assert((window.text_edit.get_theme_stylebox("read_only") as StyleBoxFlat).content_margin_bottom == 0)
	assert(window.text_edit.get_theme_color("font_readonly_color") == ThemeColor.title_color)
	assert(window.text_edit.get_theme_color("caret_color") == ThemeColor.accent_theme_color())
	assert(window.text_edit.get_theme_font("font") == Fonts.regular())
	assert(window.text_edit.get_theme_font_size("font_size") == Typography.body_large)
	# The popup uses the shared thin scrollbar geometry and palette.
	var grabber := window.text_edit.get_v_scroll_bar().get_theme_stylebox("grabber") as StyleBoxFlat
	assert(grabber.bg_color == ThemeColor.body_color)
	window.free()
	pass


## A theme change repaints an open popup: the frame follows the accent, so does the caret.
func PopupWindow_theme_change_test() -> void:
	var window := PopupWindow.new()
	gdf.gdf_node.add_child(window)
	var original: Color = ThemeColor.theme_color
	# Start from an accent this test picks: the palette statics are only as fresh as the last refresh.
	ThemeColor.theme_color = Color(0.2, 0.45, 1.0)
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_color_changed.emit()
	var painted := window.get_theme_stylebox("embedded_border") as StyleBoxFlat
	assert(painted.bg_color == ThemeColor.accent_surface)
	ThemeColor.theme_color = Color(1.0, 0.35, 0.05)
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_color_changed.emit()
	var repainted := window.get_theme_stylebox("embedded_border") as StyleBoxFlat
	assert(repainted.bg_color == ThemeColor.accent_surface)
	assert(repainted.bg_color != painted.bg_color)
	assert(window.text_edit.get_theme_color("caret_color") == ThemeColor.accent_theme_color())
	# Back to the accent the project was started with, so no other test sees a repaint.
	ThemeColor.theme_color = original
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_color_changed.emit()
	AgentEvents.events.theme_changed.emit()
	assert(window.text_edit.get_theme_color("font_readonly_color") == ThemeColor.title_color)
	# The frame is rebuilt from the engine box on every repaint, so the geometry the theme sets survives.
	var final_border := window.get_theme_stylebox("embedded_border") as StyleBoxFlat
	assert(is_equal_approx(final_border.expand_margin_top, ControlSize.md))
	assert(is_equal_approx(final_border.expand_margin_left, Margin.ma_2))
	assert(is_equal_approx(final_border.expand_margin_bottom, Margin.ma_3 * 0.5))
	assert(is_equal_approx((window.get_theme_stylebox("embedded_unfocused_border") as StyleBoxFlat).expand_margin_top, ControlSize.md))
	window.free()
	pass


## The headless dummy display clamps embedded windows to 1×1, so percent sizing is only measurable with a real one.
func has_display() -> bool:
	return DisplayServer.get_name() != "headless"


## Shows a test window at a valid position. The headless dummy display is 1×1, so centering a real-sized
## window would spawn it at a negative position and log an engine error.
func show_test_window(window: Window) -> void:
	window.size = Vector2i(maxi(window.size.x, 320), maxi(window.size.y, 240))
	if has_display():
		window.popup_centered()
	else:
		window.popup(Rect2i(Vector2i.ZERO, window.size))
	pass


func open_windows() -> Array[PopupWindow]:
	var windows: Array[PopupWindow] = []
	for child in gdf.gdf_node.get_children():
		if child is PopupWindow:
			windows.push_back(child)
	return windows


func close_open_windows() -> void:
	for window in open_windows():
		window.on_close_requested()
	pass


func close_window(window: PopupWindow) -> void:
	if is_instance_valid(window):
		window.on_close_requested()
	await gdf.gdf_node.get_tree().process_frame
	pass


func feedback_test_translation(key: String, value: String) -> Translation:
	var translation := Translation.new()
	translation.locale = TranslationServer.get_locale()
	translation.add_message(key, value)
	TranslationServer.add_translation(translation)
	return translation
