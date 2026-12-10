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
	## Version the installer recorded for this runtime. Optional: a manifest written before this field
	## existed just leaves it empty and [method get_runtime_version] probes the executable instead.
	var version: String = ""
	pass


## Probed versions, keyed by runtime name. A probe starts a subprocess, so a runtime is asked at most once
## per process; an answer that cannot be parsed caches the empty string rather than retrying forever.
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
	# A manifest may name the binary without its extension (`…/node/node`), which `CreateProcess` tolerates
	# but `FileAccess` and a reader of the prompt do not — the prompt would name a path that does not exist.
	if bin.get_extension() != "exe" and FileAccess.file_exists(bin + ".exe"):
		return bin + ".exe"
	return bin


## Installed version of a runtime: the manifest's own `version` field when the installer recorded it,
## otherwise one cached `--version` probe of the executable. Empty when the runtime is unknown, is not
## installed, or answers with something that carries no version number.
##
## The version is what decides which language features an agent may use — a wrong guess surfaces as a parse
## error in the written script rather than as a missing file, so it belongs in the prompt next to the path.
static func get_runtime_version(runtime: String) -> String:
	var entry: Entry = read_entries().get(runtime, null)
	if entry != null and not entry.version.is_empty():
		return entry.version
	if version_cache.has(runtime):
		return version_cache[runtime]

	var version := StringUtils.EMPTY
	var bin := get_runtime_bin(runtime)
	if not bin.is_empty():
		# Silent: the prompt reports the result, so the probe's own command line and banner are noise.
		# ffmpeg is the odd one out with a single-dash flag.
		var args := PackedStringArray([bin, "-version" if runtime == "ffmpeg" else "--version"])
		var result := OSUtils.execute(args, false)
		if result.exit_code == 0:
			version = parse_version(result.output.build_string())
	version_cache[runtime] = version
	return version


## Picks the version out of a CLI banner so every runtime reads the same way side by side:
## `Python 3.14.7` → `3.14`, `v24.22.0` → `24.22`, `4.8.rc3.official.3977c58c2` → `4.8`. Each
## whitespace-separated word is reduced to its leading digits and dots, and only a dotted number counts, so
## banner words and copyright years never reach the prompt.
##
## Only major and minor survive, whatever follows them: language features and stdlib changes follow `3.14`,
## not `3.14.7`, and a release stage like `4.8.rc3` does not change what the agent may write either — so a
## patch or a prerelease suffix would only make the prompt change on reinstall without changing any answer.
## A manifest `version` bypasses this entirely, for a runtime whose banner carries no usable version at all.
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
