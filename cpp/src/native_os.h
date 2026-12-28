#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/rect2i.hpp>

using namespace godot;

/// Native OS helpers that work while the Godot window is unfocused.
///
/// Windows covers synthesizing Ctrl+V into the foreground app (`SendInput`),
/// native file dragging, and hiding the real browser window.
///
/// GDScript example
/// ----------------
/// ```gdscript
/// DisplayServer.clipboard_set("hello")
/// NativeOS.paste_clipboard()
/// ```
class NativeOS : public Object {
	GDCLASS(NativeOS, Object)

public:
	static NativeOS *get_singleton();
	/// Allocate the singleton and register it with `Engine` as `"NativeOS"`.
	static void create_singleton();
	/// Unregister from `Engine` and free the singleton.
	static void destroy_singleton();

	/// Synthesize Ctrl+V into the foreground window (Windows `SendInput`).
	/// Call after putting text on the clipboard so another app can receive a paste while Godot is unfocused.
	void paste_clipboard();
	/// Windows DWM immersive dark title bar ([param dark_mode]). Returns [code]false[/code] off Windows or when HWND is missing.
	bool apply_title_bar_dark_mode(int window_id, bool dark_mode);
	/// Main thread only. Toggle Camoufox windows under the web server PID, including new windows while hidden.
	/// Showing requests the foreground for one browser window unless activate is false.
	/// Returns the number of visibility changes requested, excluding focus-only changes.
	int set_browser_window_visible(int process_id, bool visible, bool activate = true);
	/// Main thread only. Returns true if a visible Camoufox window is already in front or Windows accepts activation.
	bool focus_browser_window(int process_id);
	/// Main thread only. Restore one minimized Camoufox window and request the foreground.
	/// Returns true when a restore was requested, even if Windows denies activation.
	bool restore_browser_window(int process_id);
	/// Start a native Windows OLE file drag and block until the user drops or cancels it.
	/// The paths are exposed as CF_HDROP, so Godot windows receive them through files_dropped.
	bool drag_files(const PackedStringArray &paths) const;

	PackedStringArray list_windows();
	int64_t foreground_window();
	String window_title(int64_t window);
	bool focus_window(int64_t window);
	Rect2i window_rect(int64_t window);
	String mouse_move(const Vector2i &point);
	String mouse_click(const Vector2i &point, const String &mouse, const PackedInt32Array &keys);
	String mouse_double_click(const Vector2i &point);
	String mouse_scroll(const Vector2i &point, int scroll_x, int scroll_y, const PackedInt32Array &keys);
	String mouse_drag(const Vector2i &point, const PackedInt32Array &keys, bool start, bool end);
	String keypress(const PackedInt32Array &keys);
	String type_text(const String &text, bool start, bool end);
	void release_inputs();

protected:
	static void _bind_methods();

private:
	static NativeOS *singleton;

#ifdef _WIN32
	void stop_browser_window_hook();
#endif
};
