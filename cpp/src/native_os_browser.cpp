#include "native_os.h"

#ifdef _WIN32
#include <godot_cpp/classes/display_server.hpp>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/scene_tree.hpp>
#include <godot_cpp/classes/thread.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>

#include <windows.h>
#include <tlhelp32.h>

#include <optional>
#include <unordered_map>

namespace {
using Parents = std::unordered_map<DWORD, DWORD>;

Parents snapshot_parents() {
	Parents parents;
	HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
	if (snapshot != INVALID_HANDLE_VALUE) {
		PROCESSENTRY32W entry = {};
		entry.dwSize = sizeof(entry);
		for (BOOL ok = Process32FirstW(snapshot, &entry); ok; ok = Process32NextW(snapshot, &entry)) {
			parents.emplace(entry.th32ProcessID, entry.th32ParentProcessID);
		}
		CloseHandle(snapshot);
	}
	return parents;
}

// The server may be npm or Node. Bound the walk in case recycled PIDs form a cycle.
bool belongs_to_server(DWORD pid, DWORD server, const Parents &parents) {
	for (size_t hops = 0; pid && pid != server && hops < parents.size(); ++hops) {
		const auto it = parents.find(pid);
		if (it == parents.end()) {
			break;
		}
		pid = it->second;
	}
	return pid == server;
}

DWORD browser_pid(HWND hwnd) {
	wchar_t name[64] = {};
	DWORD pid = 0;
	if (GetClassNameW(hwnd, name, 64) && lstrcmpW(name, L"MozillaWindowClass") == 0) {
		GetWindowThreadProcessId(hwnd, &pid);
	}
	return pid;
}

// Firefox can show an existing pooled window during clicks. Keep it unpaintable
// until the toolbar explicitly restores it, even while SW_HIDE is queued.
void mask_window(HWND hwnd) {
	HRGN empty = CreateRectRgn(0, 0, 0, 0);
	if (empty && !SetWindowRgn(hwnd, empty, FALSE)) {
		DeleteObject(empty);
	}
}

enum class WindowAction { Hide, Show, ShowInactive, Focus, Restore };

struct WindowScan {
	DWORD server;
	WindowAction action;
	std::optional<Parents> parents;
	HWND target = nullptr;
	int changed = 0;

	bool focus_only() const {
		return action == WindowAction::Focus || action == WindowAction::Restore;
	}

	bool matches(HWND hwnd) {
		if (action == WindowAction::Restore && !IsIconic(hwnd)) {
			return false;
		}
		if (focus_only() && !IsWindowVisible(hwnd)) {
			return false;
		}
		const DWORD pid = browser_pid(hwnd);
		if (!pid) {
			return false;
		}
		// The internal controller may leave a masked window visible during startup.
		if (focus_only() && ((GetWindowLongW(hwnd, GWL_EXSTYLE) & WS_EX_NOACTIVATE) || !GetWindowTextLengthW(hwnd))) {
			return false;
		}
		// Failed restore checks and early focus retries usually stop above. Only walk
		// the process tree for a candidate, sharing one snapshot for the whole scan.
		if (pid == server) {
			return true;
		}
		if (!parents) {
			parents = snapshot_parents();
		}
		return belongs_to_server(pid, server, *parents);
	}
};

BOOL CALLBACK visit_window(HWND hwnd, LPARAM data) {
	auto &scan = *reinterpret_cast<WindowScan *>(data);
	if (!scan.matches(hwnd)) {
		return TRUE;
	}
	if (scan.focus_only()) {
		scan.target = hwnd;
		return FALSE;
	}
	if (scan.action == WindowAction::Hide) {
		mask_window(hwnd);
		if (IsWindowVisible(hwnd) && ShowWindowAsync(hwnd, SW_HIDE)) {
			++scan.changed;
		}
		return TRUE;
	}

	SetWindowRgn(hwnd, nullptr, TRUE);
	// Unmask Firefox helpers too, but never explicitly show an untitled window.
	if (!GetWindowTextLengthW(hwnd)) {
		return TRUE;
	}
	if (scan.action == WindowAction::Show && !scan.target) {
		scan.target = hwnd;
	} else if ((IsIconic(hwnd) || !IsWindowVisible(hwnd)) && ShowWindowAsync(hwnd, SW_SHOWNOACTIVATE)) {
		++scan.changed;
	}
	return TRUE;
}

bool run_window_scan(WindowScan &scan) {
	EnumWindows(visit_window, reinterpret_cast<LPARAM>(&scan));
	const HWND hwnd = scan.target;
	if (!hwnd) {
		return false;
	}
	// Show one target synchronously and last so it can receive foreground activation.
	const bool minimized = IsIconic(hwnd);
	if (minimized || (scan.action == WindowAction::Show && !IsWindowVisible(hwnd))) {
		ShowWindow(hwnd, minimized ? SW_RESTORE : SW_SHOW);
		++scan.changed;
	}
	return GetForegroundWindow() == hwnd || SetForegroundWindow(hwnd);
}

// Installed and removed on Godot's main thread.
HWINEVENTHOOK window_hook = nullptr;
DWORD hidden_server = 0;

// Headless Godot has no Windows message loop. Peek dispatches pending WinEvents
// without consuming any queued application messages.
void pump_headless_events() {
	MSG message = {};
	PeekMessageW(&message, nullptr, 0, 0, PM_NOREMOVE);
}

void set_headless_pump(bool enabled) {
	auto *tree = Object::cast_to<SceneTree>(Engine::get_singleton()->get_main_loop());
	if (!tree || DisplayServer::get_singleton()->get_name() != "headless") {
		return;
	}
	const auto pump = callable_mp_static(&pump_headless_events);
	if (enabled) {
		tree->connect("process_frame", pump);
	} else if (tree->is_connected("process_frame", pump)) {
		tree->disconnect("process_frame", pump);
	}
}

void CALLBACK on_window_event(HWINEVENTHOOK hook, DWORD event, HWND hwnd, LONG object, LONG child, DWORD, DWORD) {
	if (hook != window_hook || object != OBJID_WINDOW || child != 0 || event == EVENT_OBJECT_DESTROY) {
		return;
	}
	const DWORD pid = browser_pid(hwnd);
	if (!pid || !belongs_to_server(pid, hidden_server, snapshot_parents())) {
		return;
	}
	mask_window(hwnd);
	if (event == EVENT_OBJECT_SHOW) {
		ShowWindowAsync(hwnd, SW_HIDE);
	}
}

} // namespace

void NativeOS::stop_browser_window_hook() {
	if (window_hook) {
		UnhookWinEvent(window_hook);
		window_hook = nullptr;
		hidden_server = 0;
		set_headless_pump(false);
	}
}
#endif

int NativeOS::set_browser_window_visible(int process_id, bool visible, bool activate) {
#ifdef _WIN32
	if (process_id <= 0) {
		return 0;
	}
	ERR_FAIL_COND_V(!Thread::is_main_thread(), 0);
	const auto server = static_cast<DWORD>(process_id);
	if (visible) {
		stop_browser_window_hook();
	} else {
		hidden_server = server;
		if (!window_hook) {
			window_hook = SetWinEventHook(EVENT_OBJECT_CREATE, EVENT_OBJECT_SHOW, nullptr, on_window_event,
					0, 0, WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
			if (window_hook) {
				set_headless_pump(true);
			}
		}
	}
	const auto show = activate ? WindowAction::Show : WindowAction::ShowInactive;
	WindowScan scan{ server, visible ? show : WindowAction::Hide };
	run_window_scan(scan);
	return scan.changed;
#else
	(void)process_id;
	(void)visible;
	(void)activate;
	return 0;
#endif
}

static bool request_browser_focus(int process_id, bool minimized_only) {
#ifdef _WIN32
	if (process_id <= 0) {
		return false;
	}
	ERR_FAIL_COND_V(!Thread::is_main_thread(), false);
	WindowScan scan{ static_cast<DWORD>(process_id), minimized_only ? WindowAction::Restore : WindowAction::Focus };
	const bool focused = run_window_scan(scan);
	// A restore consumes the toolbar click even if Windows denies foreground access.
	return minimized_only ? scan.target != nullptr : focused;
#else
	(void)process_id;
	(void)minimized_only;
	return false;
#endif
}

bool NativeOS::focus_browser_window(int process_id) {
	return request_browser_focus(process_id, false);
}

bool NativeOS::restore_browser_window(int process_id) {
	return request_browser_focus(process_id, true);
}
