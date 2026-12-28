## Unit tests for NativeOS paste and window helpers.
extends RefCounted


static func native_file_drag_rejects_empty_paths_test() -> void:
	assert(not NativeOS.drag_files(PackedStringArray()))
	pass


func native_os_apply_title_bar_dark_mode_smoke_test() -> void:
	var ok: bool = NativeOS.apply_title_bar_dark_mode(0, true)
	if not OSUtils.is_windows():
		assert(not ok)
		return
	assert(typeof(ok) == TYPE_BOOL)
	pass


func native_os_set_browser_window_visible_smoke_test() -> void:
	assert(NativeOS.set_browser_window_visible(0, false) == 0)
	assert(NativeOS.set_browser_window_visible(0, true) == 0)
	assert(NativeOS.set_browser_window_visible(0, true, false) == 0)
	assert(not NativeOS.focus_browser_window(0))
	assert(not NativeOS.restore_browser_window(0))
	pass


func browser_focus_ignores_unrelated_windows_test() -> void:
	# The test process has no Camoufox child, even if another browser is running.
	var pid := OS.get_process_id()
	assert(not NativeOS.focus_browser_window(pid))
	assert(not NativeOS.restore_browser_window(pid))
	assert(NativeOS.set_browser_window_visible(pid, true) == 0)
	pass


static func computer_invalid_target_test() -> void:
	var point := Vector2i(2147483647, 0)
	var keys := PackedInt32Array()
	assert(not NativeOS.mouse_move(point).is_empty())
	assert(not NativeOS.mouse_click(point, "left", keys).is_empty())
	assert(not NativeOS.mouse_double_click(point).is_empty())
	assert(not NativeOS.mouse_scroll(point, 0, 1, keys).is_empty())
	assert(not NativeOS.mouse_drag(point, keys, true, false).is_empty())
	assert(not NativeOS.keypress(keys).is_empty())
	assert(not NativeOS.type_text("", true, true).is_empty())
	pass

static func computer_windows_test() -> void:
	assert(NativeOS.list_windows() is PackedStringArray)
	assert(not NativeOS.focus_window(0))
	assert(NativeOS.window_rect(0) == Rect2i())
	pass
