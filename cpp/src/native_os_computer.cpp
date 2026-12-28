#include "native_os.h"

#ifdef _WIN32
#include <windows.h>
#include <dwmapi.h>
#include <vector>

namespace {
// Headless hosts may be DPI-unaware. Keep hit testing and virtual desktop units physical.
struct PhysicalPixels {
	DPI_AWARENESS_CONTEXT previous = SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
	~PhysicalPixels() {
		if (previous) SetThreadDpiAwarenessContext(previous);
	}
};

INPUT mouse_input(DWORD flags, DWORD data = 0) {
	INPUT input{};
	input.type = INPUT_MOUSE;
	input.mi.dwFlags = flags;
	input.mi.mouseData = data;
	return input;
}

INPUT key_input(WORD code, bool unicode = false) {
	INPUT input{};
	input.type = INPUT_KEYBOARD;
	if (unicode) {
		input.ki.wScan = code;
		input.ki.dwFlags = KEYEVENTF_UNICODE;
	} else {
		input.ki.wVk = code;
		if ((code >= VK_PRIOR && code <= VK_DELETE) || code == VK_LWIN) input.ki.dwFlags = KEYEVENTF_EXTENDEDKEY;
	}
	return input;
}

INPUT up(INPUT input) {
	if (input.type == INPUT_KEYBOARD) input.ki.dwFlags |= KEYEVENTF_KEYUP;
	else input.mi.dwFlags <<= 1; // Mouse DOWN flags are each followed by UP.
	return input;
}

std::vector<INPUT> held;
// Only guard consecutive chunks of one drag or text input.
HWND action_focus = nullptr;

String send_events(HWND hwnd, std::vector<INPUT> &events, bool start = true, bool end = true) {
	if (events.empty()) return "No input events";
	if ((!start && hwnd != action_focus) || GetForegroundWindow() != hwnd) return "Focus changed, observe again";
	action_focus = end ? nullptr : hwnd;

	// Track only unmatched downs accepted by SendInput, including partial writes.
	constexpr DWORD mouse_down = MOUSEEVENTF_LEFTDOWN | MOUSEEVENTF_RIGHTDOWN | MOUSEEVENTF_MIDDLEDOWN | MOUSEEVENTF_XDOWN;
	constexpr DWORD mouse_up = MOUSEEVENTF_LEFTUP | MOUSEEVENTF_RIGHTUP | MOUSEEVENTF_MIDDLEUP | MOUSEEVENTF_XUP;
	UINT sent = SendInput(UINT(events.size()), events.data(), sizeof(INPUT));
	for (UINT i = 0; i < sent; ++i) {
		const auto &event = events[i];
		if (event.type == INPUT_MOUSE && !(event.mi.dwFlags & (mouse_down | mouse_up))) continue;
		bool released = event.type == INPUT_KEYBOARD ? bool(event.ki.dwFlags & KEYEVENTF_KEYUP) : bool(event.mi.dwFlags & mouse_up);
		if (!released) held.push_back(up(event));
		else if (!held.empty()) held.pop_back();
	}
	return sent == events.size() ? String() : String("Input incomplete, check window permissions and observe before retrying");
}

bool external_window(HWND hwnd) {
	DWORD pid = 0;
	return hwnd && IsWindowEnabled(hwnd) && GetWindowThreadProcessId(hwnd, &pid) && pid != GetCurrentProcessId();
}

void append_keys(std::vector<INPUT> &events, const PackedInt32Array &keys, bool pressed) {
	if (pressed) {
		for (int code : keys) events.push_back(key_input(code));
	} else {
		for (int i = keys.size() - 1; i >= 0; --i) events.push_back(up(key_input(keys[i])));
	}
}

String send_mouse(const Vector2i &point, const PackedInt32Array &keys, const std::vector<INPUT> &buttons,
		bool start = true, bool end = true) {
	PhysicalPixels physical;
	HWND hwnd = GetForegroundWindow();
	Rect2i desktop(GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN),
			GetSystemMetrics(SM_CXVIRTUALSCREEN), GetSystemMetrics(SM_CYVIRTUALSCREEN));
	if (!desktop.has_point(point) || !MonitorFromPoint({point.x, point.y}, MONITOR_DEFAULTTONULL)) return "Point outside desktop";
	auto move = mouse_input(MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK);
	// Center the normalized value within the destination pixel.
	move.mi.dx = LONG((int64_t(point.x - desktop.position.x) * 65536 + 32768) / desktop.size.x);
	move.mi.dy = LONG((int64_t(point.y - desktop.position.y) * 65536 + 32768) / desktop.size.y);
	std::vector<INPUT> events;
	events.reserve(1 + buttons.size() + keys.size() * 2);
	if (start) append_keys(events, keys, true);
	events.push_back(move);
	events.insert(events.end(), buttons.begin(), buttons.end());
	if (end) append_keys(events, keys, false);
	return send_events(hwnd, events, start, end);
}

String title_of(HWND hwnd) {
	wchar_t title[1024];
	return GetWindowTextW(hwnd, title, 1024) ? String(title).replace("\n", " ").replace("\r", " ") : String();
}

BOOL CALLBACK collect_window(HWND hwnd, LPARAM data) {
	DWORD cloaked = 0;
	if (!IsWindowVisible(hwnd) || !external_window(hwnd)) return TRUE;
	DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked, sizeof(cloaked));
	if (cloaked) return TRUE;
	String title = title_of(hwnd);
	if (title.is_empty()) return TRUE;

	DWORD pid = 0;
	GetWindowThreadProcessId(hwnd, &pid);
	String line = String::num_int64(reinterpret_cast<int64_t>(hwnd)) + "  ";
	if (HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid)) {
		wchar_t path[MAX_PATH];
		DWORD size = MAX_PATH;
		if (QueryFullProcessImageNameW(process, 0, path, &size)) line += String(path).get_file().get_basename() + " | ";
		CloseHandle(process);
	}
	line += title;
	if (hwnd == GetForegroundWindow()) line += " [active]";
	if (IsIconic(hwnd)) line += " [minimized]";
	reinterpret_cast<PackedStringArray *>(data)->append(line);
	return TRUE;
}
} // namespace

PackedStringArray NativeOS::list_windows() {
	PackedStringArray windows;
	EnumWindows(collect_window, reinterpret_cast<LPARAM>(&windows));
	return windows;
}

int64_t NativeOS::foreground_window() {
	return reinterpret_cast<int64_t>(GetForegroundWindow());
}

String NativeOS::window_title(int64_t window) {
	return title_of(reinterpret_cast<HWND>(window));
}

bool NativeOS::focus_window(int64_t window) {
	HWND hwnd = reinterpret_cast<HWND>(window);
	if (!external_window(hwnd) || !IsWindowVisible(hwnd) || GetAncestor(hwnd, GA_ROOT) != hwnd) return false;
	if (IsIconic(hwnd)) ShowWindowAsync(hwnd, SW_RESTORE);
	return GetForegroundWindow() == hwnd || SetForegroundWindow(hwnd);
}

Rect2i NativeOS::window_rect(int64_t window) {
	HWND hwnd = reinterpret_cast<HWND>(window);
	if (!hwnd || !IsWindowVisible(hwnd) || IsIconic(hwnd)) return {};
	RECT rect;
	if (FAILED(DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, &rect, sizeof(rect)))) return {};
	return Rect2i(rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top);
}

String NativeOS::mouse_move(const Vector2i &point) {
	return send_mouse(point, {}, {});
}

String NativeOS::mouse_click(const Vector2i &point, const String &mouse, const PackedInt32Array &keys) {
	INPUT down;
	if (mouse == "left") down = mouse_input(MOUSEEVENTF_LEFTDOWN);
	else if (mouse == "right") down = mouse_input(MOUSEEVENTF_RIGHTDOWN);
	else if (mouse == "wheel") down = mouse_input(MOUSEEVENTF_MIDDLEDOWN);
	else if (mouse == "back") down = mouse_input(MOUSEEVENTF_XDOWN, XBUTTON1);
	else if (mouse == "forward") down = mouse_input(MOUSEEVENTF_XDOWN, XBUTTON2);
	else return "Invalid mouse value";
	return send_mouse(point, keys, {down, up(down)});
}

String NativeOS::mouse_double_click(const Vector2i &point) {
	auto down = mouse_input(MOUSEEVENTF_LEFTDOWN);
	return send_mouse(point, {}, {down, up(down), down, up(down)});
}

String NativeOS::mouse_scroll(const Vector2i &point, int scroll_x, int scroll_y, const PackedInt32Array &keys) {
	std::vector<INPUT> events;
	if (scroll_x) events.push_back(mouse_input(MOUSEEVENTF_HWHEEL, scroll_x * WHEEL_DELTA));
	if (scroll_y) events.push_back(mouse_input(MOUSEEVENTF_WHEEL, -scroll_y * WHEEL_DELTA));
	return send_mouse(point, keys, events);
}

String NativeOS::mouse_drag(const Vector2i &point, const PackedInt32Array &keys, bool start, bool end) {
	std::vector<INPUT> events;
	if (start) events.push_back(mouse_input(MOUSEEVENTF_LEFTDOWN));
	if (end) events.push_back(mouse_input(MOUSEEVENTF_LEFTUP));
	return send_mouse(point, keys, events, start, end);
}

String NativeOS::keypress(const PackedInt32Array &keys) {
	HWND hwnd = GetForegroundWindow();
	if (!external_window(hwnd)) return "Focus an external application first";
	std::vector<INPUT> events;
	events.reserve(keys.size() * 2);
	append_keys(events, keys, true);
	append_keys(events, keys, false);
	return send_events(hwnd, events);
}

String NativeOS::type_text(const String &text, bool start, bool end) {
	HWND hwnd = GetForegroundWindow();
	if (!external_window(hwnd)) return "Focus an external application first";
	auto units = text.utf16();
	std::vector<INPUT> events;
	events.reserve(units.length() * 2);
	for (int i = 0; i < units.length(); ++i) {
		auto down = key_input(units[i], true);
		events.push_back(down);
		events.push_back(up(down));
	}
	return send_events(hwnd, events, start, end);
}

void NativeOS::release_inputs() {
	action_focus = nullptr;
	while (!held.empty()) {
		SendInput(1, &held.back(), sizeof(INPUT));
		held.pop_back();
	}
}
#else
PackedStringArray NativeOS::list_windows() { return {}; }
int64_t NativeOS::foreground_window() { return {}; }
String NativeOS::window_title(int64_t) { return {}; }
bool NativeOS::focus_window(int64_t) { return {}; }
Rect2i NativeOS::window_rect(int64_t) { return {}; }
String NativeOS::mouse_move(const Vector2i &) { return "Windows only"; }
String NativeOS::mouse_click(const Vector2i &, const String &, const PackedInt32Array &) { return "Windows only"; }
String NativeOS::mouse_double_click(const Vector2i &) { return "Windows only"; }
String NativeOS::mouse_scroll(const Vector2i &, int, int, const PackedInt32Array &) { return "Windows only"; }
String NativeOS::mouse_drag(const Vector2i &, const PackedInt32Array &, bool, bool) { return "Windows only"; }
String NativeOS::keypress(const PackedInt32Array &) { return "Windows only"; }
String NativeOS::type_text(const String &, bool, bool) { return "Windows only"; }
void NativeOS::release_inputs() {}
#endif
