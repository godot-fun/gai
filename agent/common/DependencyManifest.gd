class_name DependencyManifest
extends RefCounted

## The app's own toolchain: `.dependency/manifest.json` under [method Workspace.get_home_dir]. An opened
## workspace is just code, so this is the only place a runtime lives and only the app's own skills rely
## on it. Rows are keyed by runtime name — `python`, `node`, `ffmpeg`, … Do not instantiate.

const DEPENDENCY_DIR := ".dependency"
const MANIFEST_REL_PATH := ".dependency/manifest.json"
const SKILL_DEPENDENCY_MANAGER_PATH := ".agents/skills/dependency-manager.md"
const PYTHON := "python"
const PYTHON_INSTALL_PROMPT := (
	"The required Python runtime is not installed. Read and follow the dependency setup "
	+ "instructions in " + SKILL_DEPENDENCY_MANAGER_PATH + " and install the Python runtime."
)


class Entry:
	var populated: bool = false
	var bin: String = ""
	pass


static func manifest_path() -> String:
	return Workspace.get_home_dir().path_join(MANIFEST_REL_PATH)


## Rows keyed by runtime name. Read on every call because the file is small and the agent may install a
## runtime in the middle of a session; a build without a manifest simply yields no rows.
static func read_entries() -> Dictionary[String, Entry]:
	var entries: Dictionary[String, Entry] = {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path()))
	if typeof(data) != TYPE_DICTIONARY:
		return entries
	for runtime: Variant in data.keys():
		if data[runtime] is Dictionary:
			var entry: Entry = JsonUtils.dict_to_object(data[runtime], Entry)
			if entry != null:
				entries[str(runtime)] = entry
	return entries


## Row of [param runtime]; null when the manifest does not declare it.
static func find_entry(runtime: String) -> Entry:
	return read_entries().get(runtime, null)


static func is_populated(runtime: String) -> bool:
	var entry := find_entry(runtime)
	return entry != null and entry.populated and not entry.bin.is_empty()


## Absolute executable of a runtime, named either `python` or by the path a CLI template uses:
## `.dependency/<name>/…` keeps the file the folder ships when it exists (a tool venv such as
## `.dependency/rembg/.venv/Scripts/python.exe`) and otherwise falls back to that runtime's manifest `bin`
## (`python` → `python.exe`). Empty, with the reason logged, when the runtime is unknown or not installed.
static func get_runtime_bin(runtime: String) -> String:
	var normalized := runtime.replace("\\", "/")
	if normalized.begins_with(DEPENDENCY_DIR + "/"):
		var shipped := FileUtils.normalize_path(Workspace.get_home_dir().path_join(normalized))
		if FileAccess.file_exists(shipped):
			return shipped
		normalized = normalized.trim_prefix(DEPENDENCY_DIR + "/").split("/")[0]

	var entry := find_entry(normalized)
	if entry == null:
		Log.error("manifest entry missing runtime:[{}] manifest:[{}]", normalized, manifest_path())
		return StringUtils.EMPTY
	if not entry.populated or entry.bin.is_empty():
		Log.error("runtime not installed runtime:[{}] populated:[{}] bin:[{}]", normalized, entry.populated, entry.bin)
		return StringUtils.EMPTY
	return FileUtils.normalize_path(Workspace.get_home_dir().path_join(entry.bin))
