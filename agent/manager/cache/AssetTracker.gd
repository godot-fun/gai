class_name AssetTracker
extends Object

## Per-run report of the media the agent added or removed.
##
## Images, 3D models, and other assets are not something any diff can show: they are binary, and the
## agent's own checkpoint ignores them, so nothing in the code paths that watch edits ever sees them.
## This tracker watches the run lifecycle instead — it records the asset inventory when a run starts,
## compares it when the run stops, and appends a chat entry that names what appeared and disappeared.
##
## That start inventory lives in memory only and is shared by every session: they all edit the same
## workspace, so the first run to start takes the scan and the last run to leave reports. A run that
## outlives the application reports nothing, which is the honest answer when the starting inventory is
## unknown.

const CATEGORY_IMAGE := "image"
const CATEGORY_3D := "3d"
const CATEGORY_RESOURCE := "resource"

## Report order: images first, then 3D, then every other asset.
const CATEGORIES: Array[String] = [CATEGORY_IMAGE, CATEGORY_3D, CATEGORY_RESOURCE]

## Second field of every report record: which way the asset changed.
const ASSET_ADDED := "added"
const ASSET_REMOVED := "removed"

const IMAGE_EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "tga", "svg", "dds", "ktx", "ktx2", "exr", "hdr"]

const MODEL_EXTENSIONS: Array[String] = [
	"fbx", "gltf", "glb", "obj", "mtl", "dae", "blend", "blend1", "blend2", "3ds", "max", "ma", "mb", "c4d",
	"lxo", "lwo", "lws", "stl", "ply", "3mf", "amf", "x3d", "wrl", "smd", "md5mesh", "md5anim", "pc2", "bvh",
	"usd", "usda", "usdc", "usdz", "abc", "vdb", "bgeo", "las", "laz", "e57", "hip", "hiplc", "ztl", "zpr",
	"sbs", "sbsar", "skp", "step", "stp", "iges", "igs",
	]

const RESOURCE_EXTENSIONS: Array[String] = [
	"mp3", "wav", "ogg", "oga", "flac", "m4a", "aac", "opus", "wma", "aiff", "aif", "caf", "mid", "midi",
	"mp4", "mov", "webm", "ogv", "avi", "mkv", "m4v", "mpeg", "mpg", "wmv", "flv", "m2ts",
	"zip", "7z", "rar", "tar", "gz", "tgz",
	]

## File name extension to category, built once from the tables above.
static var extension_categories: Dictionary[String, String] = {}

## Assets found when the current group of runs started, relative path mapped to its category. Shared by
## every session because they all edit the same workspace; empty means no run captured it yet.
static var assets: Dictionary[String, String] = {}


static func _static_init() -> void:
	for extension: String in IMAGE_EXTENSIONS:
		extension_categories[extension] = CATEGORY_IMAGE
	for extension: String in MODEL_EXTENSIONS:
		extension_categories[extension] = CATEGORY_3D
	for extension: String in RESOURCE_EXTENSIONS:
		extension_categories[extension] = CATEGORY_RESOURCE
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.session_stop.connect(on_session_stop)
	pass


# ---------------------------------------------------------------------------
# Run lifecycle
# ---------------------------------------------------------------------------

## Records the inventory the coming run starts from. Runs of the group that are already in flight took
## that scan, so only the first one reads the workspace.
static func on_agent_start(_session_id: int) -> void:
	if not assets.is_empty():
		return
	assets = await async_scan()
	pass


## Reports what the group changed once the last run leaves, then forgets the inventory so the next
## starts from a fresh scan. It is dropped before the comparison is awaited, so a run starting meanwhile
## scans again instead of reusing an inventory that already belongs to a reported group.
## The entry is persisted here because the run's own save already happened before this notification.
static func on_session_stop(session_id: int, _error_message: String) -> void:
	if assets.is_empty() or RuntimeManager.has_running_sessions():
		return
	var before := assets
	assets = {}
	var report := await async_build_report(before)
	if StringUtils.is_blank(report):
		return
	var session := AgentSessionStore.load_session(session_id)
	if AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_ASSET_DIFF, ChatEntry.TITLE_ASSET_DIFF, report) == null:
		return
	AgentSessionManager.persist_session(session_id)
	pass


# ---------------------------------------------------------------------------
# Classification
# ---------------------------------------------------------------------------

## Category of one file name, or an empty string for files this tracker does not report.
## Godot's `.import` sidecars need no case of their own: the extension of `hero.png.import` is `import`,
## which is not a category.
static func classify(file_name: String) -> String:
	var lower := file_name.to_lower()
	# A compound suffix keeps its meaningful tail segment (Houdini's `.bgeo.sc`).
	if lower.ends_with(".bgeo.sc"):
		return CATEGORY_3D
	return extension_categories.get(lower.get_extension(), StringUtils.EMPTY)


## Generates the wildcard rules used to keep tracked binary assets and their Godot sidecars out of
## Agent shadow Git checkpoints. The extension tables above are the single source of truth.
static func build_resource_ignore_rules() -> String:
	var extensions: Array[String] = []
	for source: Array[String] in [IMAGE_EXTENSIONS, MODEL_EXTENSIONS, RESOURCE_EXTENSIONS]:
		for extension: String in source:
			if not extensions.has(extension):
				extensions.append(extension)
	# `bgeo.sc` is a compound suffix and is handled before [method String.get_extension].
	if not extensions.has("bgeo.sc"):
		extensions.append("bgeo.sc")
	var rules := PackedStringArray()
	for extension: String in extensions:
		rules.append("*." + extension)
		rules.append("*." + extension + ".import")
	return FileUtils.NEWLINE_LF.join(rules)


# ---------------------------------------------------------------------------
# Workspace scan
# ---------------------------------------------------------------------------

## Asset paths in the current workspace mapped to their category.
##
## The walk is hand-rolled on purpose: [method GlobUtils.glob] matches every skip rule against every file
## it sees (measured 3.5 s per sweep here), and a turn sweeps the workspace twice. Only two things decide
## what is looked at — the project's own ignore files, and the folders no sweep may descend into — and the
## ignore rules are matched only against the files that really are assets.
static func async_scan() -> Dictionary[String, String]:
	return await ExecutorHelper.async_execute_pooled(scan)


static func scan() -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	var skip := GlobUtils.GitIgnoreMatcher.from_lines(ignore_rules())
	walk_folder(FileUtils.normalize_path(Workspace.get_workspace_dir()), StringUtils.EMPTY, skip, found)
	return found


## The project's own ignore rules, read from [member GitIgnore.WORKSPACE_IGNORE_FILES]. The app keeps a
## merged list for its checkpoints, but those rules answer a different question — they hide media from Git —
## and using them here would drop the very files being looked for.
static func ignore_rules() -> Array[String]:
	var rules: Array[String] = []
	for file_name: String in GitIgnore.WORKSPACE_IGNORE_FILES:
		for line: String in FileUtils.read_file_to_string(Workspace.resolve_workspace_path(file_name)).split(FileUtils.NEWLINE_LF):
			var rule := line.strip_edges()
			if not rule.is_empty() and not rule.begins_with("#") and not rules.has(rule):
				rules.append(rule)
	return rules


static func walk_folder(folder: String, relative_prefix: String, skip: GlobUtils.GitIgnoreMatcher, found: Dictionary[String, String]) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		var category := classify(file_name)
		if category.is_empty():
			continue
		var relative_path := relative_prefix + file_name
		if skip.is_ignored(relative_path):
			continue
		found[relative_path] = category
	for dir_name: String in dir.get_directories():
		var relative_dir := relative_prefix + dir_name
		if not skip.may_enter_dir(relative_dir):
			continue
		walk_folder(folder.path_join(dir_name), relative_dir + "/", skip, found)
	pass


# ---------------------------------------------------------------------------
# Comparison and report
# ---------------------------------------------------------------------------

## Compares [param before] with the workspace as it stands now and formats the chat entry body: one
## `category<TAB>added-or-removed<TAB>path` record per asset, ordered by [constant CATEGORIES] and, inside
## one category, additions before removals and each group sorted by path.
static func async_build_report(before: Dictionary[String, String]) -> String:
	var current := await async_scan()
	var added: Array[String] = []
	var removed: Array[String] = []
	for path: String in current:
		if not before.has(path):
			added.append(path)
	for path: String in before:
		if not current.has(path):
			removed.append(path)
	added.sort()
	removed.sort()
	var records := PackedStringArray()
	for category: String in CATEGORIES:
		for path: String in added:
			if classify(path.get_file()) == category:
				records.append(category + "\t" + ASSET_ADDED + "\t" + path)
		for path: String in removed:
			if classify(path.get_file()) == category:
				records.append(category + "\t" + ASSET_REMOVED + "\t" + path)
	return FileUtils.NEWLINE_LF.join(records)
