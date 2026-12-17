#include "native_os.h"

#ifdef _WIN32
#include <godot_cpp/classes/display_server.hpp>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/scene_tree.hpp>
#include <godot_cpp/classes/thread.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>

#include <windows.h>
#include <tlhelp32.h>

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

struct WindowScan {
	DWORD server;
	bool visible;
	int changed = 0;
	Parents parents = snapshot_parents();
};

BOOL CALLBACK visit_window(HWND hwnd, LPARAM data) {
	auto &scan = *reinterpret_cast<WindowScan *>(data);
	const DWORD pid = browser_pid(hwnd);
	if (!pid || !belongs_to_server(pid, scan.server, scan.parents)) {
		return TRUE;
	}
	if (scan.visible) {
		SetWindowRgn(hwnd, nullptr, TRUE);
	} else {
		mask_window(hwnd);
	}
	// Firefox also owns untitled helper windows. Never explicitly show those.
	if (scan.visible && !GetWindowTextLengthW(hwnd)) {
		return TRUE;
	}
	if (scan.visible) {
		// A minimized window is still "visible", so it needs SW_RESTORE: SW_SHOWNOACTIVATE
		// would leave it on the taskbar.
		const bool shrunk = IsIconic(hwnd) != 0;
		if ((shrunk || !IsWindowVisible(hwnd)) && ShowWindowAsync(hwnd, shrunk ? SW_RESTORE : SW_SHOWNOACTIVATE)) {
			++scan.changed;
		}
		return TRUE;
	}
	if (IsWindowVisible(hwnd) && ShowWindowAsync(hwnd, SW_HIDE)) {
		++scan.changed;
	}
	return TRUE;
}

struct RestoreScan {
	DWORD server;
	HWND target = nullptr;
	Parents parents = snapshot_parents();
};

BOOL CALLBACK visit_restore(HWND hwnd, LPARAM data) {
	auto &scan = *reinterpret_cast<RestoreScan *>(data);
	const DWORD pid = browser_pid(hwnd);
	// Firefox also owns untitled helper windows; only titled ones are the browser window.
	if (!pid || !belongs_to_server(pid, scan.server, scan.parents) || !GetWindowTextLengthW(hwnd) || !IsIconic(hwnd)) {
		return TRUE;
	}
	SetWindowRgn(hwnd, nullptr, TRUE);
	// Synchronous: the following SetForegroundWindow needs the window restored already.
	ShowWindow(hwnd, SW_RESTORE);
	scan.target = hwnd;
	return FALSE;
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

int NativeOS::set_browser_window_visible(int process_id, bool visible) {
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
	WindowScan scan{ server, visible };
	EnumWindows(visit_window, reinterpret_cast<LPARAM>(&scan));
	return scan.changed;
#else
	(void)process_id;
	(void)visible;
	return 0;
#endif
}

bool NativeOS::restore_browser_window(int process_id) {
#ifdef _WIN32
	if (process_id <= 0) {
		return false;
	}
	ERR_FAIL_COND_V(!Thread::is_main_thread(), false);
	RestoreScan scan{ static_cast<DWORD>(process_id) };
	EnumWindows(visit_restore, reinterpret_cast<LPARAM>(&scan));
	if (scan.target == nullptr) {
		return false;
	}
	// The toolbar click happens while this process owns the foreground, so it may hand it over.
	if (GetForegroundWindow() != scan.target) {
		SetForegroundWindow(scan.target);
	}
	return true;
#else
	(void)process_id;
	return false;
#endif
}
