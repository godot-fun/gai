class_name DependencyManifest
extends RefCounted

## The app's own toolchain: `.dependency/manifest.json` under [method Workspace.get_app_dir]. An opened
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
	## Written by the installer; empty means [method get_runtime_version] probes instead.
	var version: String = ""
	pass


## Probed versions, keyed by runtime name. Each probe is a subprocess, so it runs once per process.
static var version_cache: Dictionary[String, String] = {}


static func manifest_path() -> String:
	return Workspace.get_app_dir().path_join(MANIFEST_REL_PATH)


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


static func is_populated(runtime: String) -> bool:
	var entry: Entry = read_entries().get(runtime, null)
	return entry != null and entry.populated and not entry.bin.is_empty()


## Absolute executable of a runtime, named either `python` or by the path a CLI template uses:
## `.dependency/<name>/…` keeps the file the folder ships when it exists (a tool venv such as
## `.dependency/rembg/.venv/Scripts/python.exe`) and otherwise falls back to that runtime's manifest `bin`
## (`python` → `python.exe`). Empty, with the reason logged, when the runtime is unknown or not installed.
static func get_runtime_bin(runtime: String) -> String:
	var normalized := runtime.replace("\\", "/")
	if normalized.begins_with(DEPENDENCY_DIR + "/"):
		var shipped := FileUtils.normalize_path(Workspace.get_app_dir().path_join(normalized))
		if FileAccess.file_exists(shipped):
			return shipped
		normalized = normalized.trim_prefix(DEPENDENCY_DIR + "/").split("/")[0]

	var entry: Entry = read_entries().get(normalized, null)
	if entry == null:
		Log.error("manifest entry missing runtime:[{}] manifest:[{}]", normalized, manifest_path())
		return StringUtils.EMPTY
	if not entry.populated or entry.bin.is_empty():
		Log.error("runtime not installed runtime:[{}] populated:[{}] bin:[{}]", normalized, entry.populated, entry.bin)
		return StringUtils.EMPTY
	var bin := FileUtils.normalize_path(Workspace.get_app_dir().path_join(entry.bin))
	# A manifest may name the binary without its extension; the prompt must still name a file that exists.
	if bin.get_extension() != "exe" and FileAccess.file_exists(bin + ".exe"):
		return bin + ".exe"
	return bin


## Installed version of a runtime: the manifest `version` when the installer recorded it, otherwise one cached
## `--version` probe. Empty when the runtime is missing or answers without a version number.
static func get_runtime_version(runtime: String) -> String:
	var entry: Entry = read_entries().get(runtime, null)
	if entry != null and not entry.version.is_empty():
		return entry.version
	if version_cache.has(runtime):
		return version_cache[runtime]

	var version := StringUtils.EMPTY
	var bin := get_runtime_bin(runtime)
	if not bin.is_empty():
		# Silent: the prompt reports the result. ffmpeg is the odd one out with a single-dash flag.
		var args := PackedStringArray([bin, "-version" if runtime == "ffmpeg" else "--version"])
		var result := OSUtils.execute(args, false)
		if result.exit_code == 0:
			version = parse_version(result.output.build_string())
	version_cache[runtime] = version
	return version


## Version from a CLI banner, major.minor only: `Python 3.14.7` → `3.14`, `4.8.rc3.official.…` → `4.8`.
## Patch and prerelease stage change nothing the agent may write, so they stay out.
static func parse_version(output: String) -> String:
	for line: String in output.split("\n"):
		for word: String in line.strip_edges().split(" ", false):
			var start := 0
			while start < word.length() and not word[start].is_valid_int():
				start += 1
			var end := word.length()
			while end > start and not word[end - 1].is_valid_int():
				end -= 1
			var parts := word.substr(start, end - start).split(".")
			if parts.size() < 2 or not parts[0].is_valid_int():
				continue
			return StringUtils.format("{}.{}", parts[0], parts[1])
	return StringUtils.EMPTY
