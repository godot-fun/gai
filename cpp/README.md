# C++ (godot-cpp)

GAI supports [godot-cpp](https://github.com/godotengine/godot-cpp) GDExtensions for Godot 4.8. Native classes live under `cpp/` and are loaded through `gai_cpp.gdextension`.

## Layout

```
cpp/
├── SConstruct              # Build entry (SCons)
├── methods.py              # SCons helpers
├── gai_cpp.gdextension     # Godot loader (not under addons/)
├── src/                    # C++ sources (ignored by Godot via .gdignore)
│   ├── summator.*
│   ├── global_hotkey.*
│   ├── native_os.*
│   └── register_types.*
└── bin/<platform>/         # Built shared libraries
```

Upstream godot-cpp is cloned to `.dependency/godot-cpp/` (same isolation model as other toolchains under `.dependency/`). That directory is gitignored; each machine clones it locally.

## Key files

These are the pieces that wire godot-cpp into this Godot project. Business classes (`Summator`, `GlobalHotkey`, `NativeOS`) sit under `src/` and are secondary to this bootstrap chain.

| File | Role |
| --- | --- |
| [`.godot/extension_list.cfg`](../.godot/extension_list.cfg) | Tells Godot **which** `.gdextension` files to load at startup. One line: `res://cpp/gai_cpp.gdextension`. Committed so headless/CI work without opening the editor first. |
| [`cpp/gai_cpp.gdextension`](gai_cpp.gdextension) | GDExtension manifest: `entry_symbol`, Godot version, and **per-platform library paths** under `bin/`. Godot reads this; it does not compile anything. |
| [`cpp/SConstruct`](SConstruct) | SCons build entry. Points at `../.dependency/godot-cpp`, sets `api_version=4.8`, compiles `src/*.cpp`, writes `bin/<platform>/gai_cpp.*.dll\|so\|dylib`. |
| [`cpp/src/register_types.cpp`](src/register_types.cpp) | C++ entry matching `entry_symbol` (`gai_cpp_library_init`). Registers classes with `ClassDB`, creates/destroys the `GlobalHotkey` and `NativeOS` Engine singletons on init/terminate. |
| [`.dependency/godot-cpp/`](../.dependency/godot-cpp/) | Upstream bindings (not in git). Headers + static lib your extension links against. Clone once per machine. |
| [`cpp/bin/<platform>/…`](bin/) | Built shared library that `[libraries]` in the `.gdextension` file points to. Without a matching binary, native classes never appear in GDScript. |

Load order at runtime:

```text
extension_list.cfg
  → gai_cpp.gdextension
    → bin/.../gai_cpp.*.dll (entry: gai_cpp_library_init)
      → register_types.cpp registers Summator / GlobalHotkey / NativeOS
```

Build order when developing C++:

```text
.dependency/godot-cpp  (+ VS / clang)
  → scons in cpp/ (SConstruct)
    → updates bin/
      → restart Godot (or rely on reloadable) to pick up the new library
```

## Prerequisites

- Godot **4.8+** (matches `compatibility_minimum` and `api_version=4.8`)
- Visual Studio C++ toolset (Windows), or clang / gcc on other platforms
- Default Python at `.dependency/python/` (manifest entry `python`)
- SCons at `.dependency/scons/` — its `.venv` is created from `.dependency/python/`, not host Python
- godot-cpp under `.dependency/godot-cpp/`

Always invoke the SCons binary under `.dependency/scons/.venv/` (see Build). Do not use a system `scons` or a venv based on host `python` / `py`.

```bash
# If scons is missing: create the venv with default python, then install scons
.dependency\python\python.exe -m venv .dependency\scons\.venv
.dependency\scons\.venv\Scripts\python.exe -m pip install scons

# godot-cpp: master + api_version=4.8 (see Build). Depth-1 clone is enough to compile.
git clone --depth 1 https://github.com/godotengine/godot-cpp.git .dependency/godot-cpp
```

## Build

From `cpp/`, in a Visual Studio Developer shell (or after `vcvars64.bat`):

```bash
cd cpp
..\.dependency\scons\.venv\Scripts\scons.exe api_version=4.8 target=template_debug
```

Release (needed for exported games; debug DLL alone is not enough):

```bash
..\.dependency\scons\.venv\Scripts\scons.exe api_version=4.8 target=template_release
```

The Windows **debug** DLL under `cpp/bin/windows/` is committed so a fresh clone can run/tests without compiling. After changing C++ sources, rebuild and commit the updated DLL when you want others to pick it up without building.

## Loading the extension

`.godot/extension_list.cfg` lists `res://cpp/gai_cpp.gdextension` and **is committed**. Headless runs and CI need that file; opening the project in the editor also regenerates it.

Without a matching binary for the current platform/target, Godot logs a GDExtension load error and native classes are missing.

## Usage

Native types are registered by the extension. `GlobalHotkey` and `NativeOS` are **Engine singletons** (use `GlobalHotkey.method(...)` / `NativeOS.method(...)`, do not `.new()`). `Summator` is a normal `RefCounted` class.

### Summator

```gdscript
var s := Summator.new()
s.add(10)
s.add(20)
print(s.get_total())  # 30
s.reset()
```

### GlobalHotkey (Windows)

OS-level hotkeys that fire even when the Godot window is in the background. Register and cancel at any time:

| Method / signal | Role |
| --- | --- |
| `register_hotkey(id, key, modifiers) -> bool` | Add or **replace** binding for `id` |
| `unregister_hotkey(id) -> bool` | Cancel one binding |
| `unregister_all()` | Cancel every binding |
| `is_registered(id) -> bool` | Query one id |
| `get_registered_ids() -> PackedInt32Array` | All registered ids |
| `is_key_supported(key) -> bool` | Whether `key` maps to a Windows VK |
| `hotkey_pressed(id)` | Signal on the main thread when the combo is pressed |
| `hotkey_released(id)` | Signal when the primary key or a required modifier is released (`GetAsyncKeyState` poll) |
| `is_hotkey_held(id)` | True between pressed and released |

```gdscript
func _ready() -> void:
	GlobalHotkey.hotkey_pressed.connect(on_hotkey_pressed)
	GlobalHotkey.hotkey_released.connect(on_hotkey_released)
	# id, key, modifiers (KEY_MASK_* OR-ed together)
	if not GlobalHotkey.is_key_supported(KEY_Z):
		return
	GlobalHotkey.register_hotkey(1, KEY_Z, KEY_MASK_CTRL | KEY_MASK_ALT)
	pass

func on_hotkey_pressed(id: int) -> void:
	if id == 1:
		print("hold start")
	pass

func on_hotkey_released(id: int) -> void:
	if id == 1:
		print("hold end")
	pass

func _exit_tree() -> void:
	GlobalHotkey.unregister_hotkey(1)
	# or: GlobalHotkey.unregister_all()
	pass
```

Notes:

- `register_hotkey` with an existing `id` replaces that binding.
- Returns `false` if the key has no Windows VK (same gaps as Godot's `KeyMappingWindows::vk_map`, e.g. shifted punctuation like `KEY_EXCLAM`) or the OS rejects the combo (often already taken).
- Auto-repeat is suppressed (`MOD_NOREPEAT`). Press is from `RegisterHotKey`; release is detected each frame with `GetAsyncKeyState` (Win32 has no hotkey key-up message).
- **Linux / macOS:** not implemented yet; `register_hotkey` returns false.

### NativeOS (Windows)

Native OS helpers for the foreground app while Godot is unfocused:

| Method | Role |
| --- | --- |
| `paste_clipboard()` | Synthesize Ctrl+V into the foreground window (after clipboard set) |
| `apply_title_bar_dark_mode(window_id, dark_mode)` | Windows DWM immersive dark title bar; returns `bool` |
| `set_browser_window_visible(process_id, visible, activate = true)` | Hide or show Camoufox windows under the server PID. Showing requests the foreground for one window. The count excludes focus-only changes. |
| `focus_browser_window(process_id)` | Request the foreground for a visible, activatable Camoufox window. Returns false if none is ready or Windows denies activation. |
| `restore_browser_window(process_id)` | Restore one minimized browser window and request the foreground. Returns true once a restore is requested, even if Windows denies activation. |
| `drag_files(paths)` | Start a native OLE `CF_HDROP` file drag and block until drop/cancel; returns whether copied |

```gdscript
DisplayServer.clipboard_set("hello")
NativeOS.paste_clipboard()
```

Notes:

- `paste_clipboard` uses Win32 `SendInput` (Ctrl+V). Put text on the clipboard first (`DisplayServer.clipboard_set`).
- Pass the web server PID to the browser helpers on the main thread. With internal window control, Camoufox restores its own styles and visibility. Godot then calls `focus_browser_window` while it still has focus.
- The native fallback masks new windows with a WinEvent hook while hidden. On show, it skips untitled Firefox helpers and synchronously shows or restores one target before asking Windows for the foreground. Pass `activate = false` for background synchronization.
- **Linux / macOS:** `paste_clipboard` and the browser window helpers are not implemented and return a no-op.

### Desktop automation (Windows)

Rebuild the debug DLL with the repository SCons command above when changing native bindings.

- Godot captures the full monitor under the pointer. Map preview coordinates through the
  captured monitor rectangle, including the desktop offset.
- `send_screen_input(action)` checks focus within a single drag or text input. Pointer positions
  may be anywhere on the captured monitor. Keyboard input goes to the focused external application.
  Always call `release_inputs()` on batch exit.
- Other platforms expose inert methods. The agent only registers `computer` on Windows.

## Test

From the repository root:

```bash
godot --headless --path . res://test/cpp/CppTest.tscn
```

Covers `Summator`, `GlobalHotkey` registration and key mapping, and `NativeOS` file drag, title bar, and browser window checks. The headless browser tests use invalid or unrelated process IDs and leave desktop windows untouched.
