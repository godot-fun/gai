class_name SkillManager
extends Object

## Skill index for `.agents/skills`: one [SkillSummary] per skill folder, parsed from its `SKILL.md`
## front matter. Two roots are scanned — the open workspace first, then the app dir — so a workspace
## skill shadows its same-named built-in one while built-in skills stay available in every workspace.
## Pure data — matching, ordering for a popup, and prompt text live elsewhere.

const SKILL_DIR := ".agents/skills"
const SKILL_FILE := "SKILL.md"
const FRONT_MATTER_DELIMITER := "---"
## YAML marks that make `description` continue on the following indented lines.
const BLOCK_SCALAR_MARKS: Array[String] = [">", ">-", ">+", "|", "|-", "|+"]
## Front matter is a handful of lines; the cap only keeps a malformed file without a closing delimiter
## from being read to the end.
const MAX_FRONT_MATTER_LINES := 200


## One scanned root: [member folder] is its `.agents/skills` directory and [member source] the layer
## its skills belong to. An earlier root wins on a duplicate skill name.
class SkillRoot:
	var folder: String = ""
	var source: String = SkillSummary.SOURCE_WORKSPACE

	func _init(root_folder: String = "", root_source: String = SkillSummary.SOURCE_WORKSPACE) -> void:
		folder = root_folder
		source = root_source
	pass


## Cached summaries sorted by name, plus the disk state they were read from.
static var summaries: Array[SkillSummary] = []
static var loaded_signature: String = ""


## Skill summaries sorted by name. Rescans when a skill root or the skill folders on disk changed, so a
## skill added, renamed, edited, or shadowed while the app runs appears on the next completion request
## without any file-system watcher.
static func get_summaries() -> Array[SkillSummary]:
	var roots := resolve_roots()
	if is_stale(roots):
		load_summaries(roots)
	return summaries


## Roots in lookup order: the open workspace, then the app dir. A workspace that *is* the app dir
## (normal while developing the app itself) collapses to one root so nothing is scanned twice.
static func resolve_roots() -> Array[SkillRoot]:
	var workspace_root := SkillRoot.new(Workspace.resolve_workspace_path(SKILL_DIR), SkillSummary.SOURCE_WORKSPACE)
	var roots: Array[SkillRoot] = [workspace_root]
	var builtin_folder := Workspace.get_app_dir().path_join(SKILL_DIR)
	if not FileUtils.is_same_path(builtin_folder, workspace_root.folder):
		roots.append(SkillRoot.new(builtin_folder, SkillSummary.SOURCE_BUILTIN))
	return roots


static func skill_root(folder: String, source: String = SkillSummary.SOURCE_WORKSPACE) -> SkillRoot:
	return SkillRoot.new(FileUtils.normalize_path(folder), source)


## True when the cached index no longer matches the disk. Extracted so tests can point it at a
## temporary folder instead of the workspace.
static func is_stale(roots: Array[SkillRoot]) -> bool:
	return build_signature(roots) != loaded_signature


## Cheap disk fingerprint: each root path, its layer, its skill folder names, and each `SKILL.md`
## mtime. Adding or renaming a folder changes the name list; editing a description changes its mtime.
## Godot reports mtime in whole seconds, so a second edit inside the same second is only noticed by a
## later change.
static func build_signature(roots: Array[SkillRoot]) -> String:
	var builder := StringBuilder.new()
	for root: SkillRoot in roots:
		builder.append(build_root_signature(root))
	return builder.build_joined("|")


static func build_root_signature(root: SkillRoot) -> String:
	# Directory listing order is not guaranteed, so sort to keep the fingerprint canonical.
	var sorted: Array[String] = FileUtils.get_all_directories_in_folder(root.folder)
	sorted.sort()
	var builder := StringBuilder.new()
	builder.append(StringUtils.format("{}:{}", root.folder, root.source))
	for folder: String in sorted:
		builder.append(StringUtils.format("{}:{}", folder.get_file(), FileAccess.get_modified_time(folder.path_join(SKILL_FILE))))
	return builder.build_joined(";")


## Rebuilds [member summaries] from [param roots] and caches their fingerprint. Earlier roots win, so
## a workspace skill hides the same-named built-in one instead of appearing twice.
static func load_summaries(roots: Array[SkillRoot]) -> void:
	loaded_signature = build_signature(roots)
	var merged: Dictionary[String, SkillSummary] = {}
	for root: SkillRoot in roots:
		for folder: String in FileUtils.get_all_directories_in_folder(root.folder):
			var summary := load_summary(folder.path_join(SKILL_FILE), folder.get_file(), folder, root.source)
			if summary == null:
				continue
			var existing: SkillSummary = merged.get(summary.name, null)
			if existing != null:
				Log.info(
					"skill shadowed name:[{}] kept:[{}] folder:[{}] ignored:[{}] folder:[{}]",
					summary.name,
					existing.source,
					existing.folder,
					summary.source,
					summary.folder,
				)
				continue
			merged[summary.name] = summary
	summaries.clear()
	for summary: SkillSummary in merged.values():
		summaries.append(summary)
	summaries.sort_custom(func(a: SkillSummary, b: SkillSummary) -> bool: return a.name < b.name)
	pass


## The folder the skill was actually loaded from — the workspace copy when it shadows a built-in one.
## Empty when the skill is unknown, so callers can fall back to app-relative paths.
static func resolve_skill_folder(skill_name: String) -> String:
	for summary: SkillSummary in get_summaries():
		if summary.name == skill_name or summary.folder.get_file() == skill_name:
			return summary.folder
	return StringUtils.EMPTY


## A skill folder without readable front matter still shows up, named after its folder.
## Returns null when neither the file nor the folder name yields a usable name.
static func load_summary(path: String, fallback_name: String, folder: String = "", source: String = SkillSummary.SOURCE_WORKSPACE) -> SkillSummary:
	if not FileAccess.file_exists(path):
		return null
	var front_matter := read_front_matter(path)
	var name := String(front_matter.get("name", "")).strip_edges()
	if name.is_empty():
		name = fallback_name
	if name.is_empty():
		return null
	var skill_folder := folder if StringUtils.is_not_blank(folder) else path.get_base_dir()
	return SkillSummary.new(name, String(front_matter.get("description", "")).strip_edges(), skill_folder, source)


## Front matter of a `SKILL.md`, read line by line and stopped at the closing `---`: the body runs to
## several kilobytes and the index never looks at it. Empty for an unreadable file or a file that does
## not open with the delimiter, so a plain document behaves like one without front matter.
static func read_front_matter(path: String) -> Dictionary[String, String]:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var lines := PackedStringArray()
	while not file.eof_reached() and lines.size() <= MAX_FRONT_MATTER_LINES:
		var line := file.get_line().trim_suffix("\r")
		if lines.is_empty() and line.strip_edges() != FRONT_MATTER_DELIMITER:
			break
		lines.append(line)
		# The first line is the opening delimiter, so anything later that matches it closes the block.
		if lines.size() > 1 and line.strip_edges() == FRONT_MATTER_DELIMITER:
			break
	file.close()
	return parse_front_matter_lines(lines)


## Reads the `key: value` pairs between the first two `---` lines. Folded (`>-`) and literal (`|`)
## block scalars are joined into one line: rows are single-line only.
static func parse_front_matter(text: String) -> Dictionary[String, String]:
	return parse_front_matter_lines(FileUtils.normalize_line_endings_to_lf(text).split(FileUtils.NEWLINE_LF))


static func parse_front_matter_lines(lines: PackedStringArray) -> Dictionary[String, String]:
	var front_matter: Dictionary[String, String] = {}
	if lines.is_empty() or lines[0].strip_edges() != FRONT_MATTER_DELIMITER:
		return front_matter
	var index := 1
	while index < lines.size() and lines[index].strip_edges() != FRONT_MATTER_DELIMITER:
		var separator := lines[index].find(":")
		if separator <= 0:
			index += 1
			continue
		var key := lines[index].substr(0, separator).strip_edges()
		var value := lines[index].substr(separator + 1).strip_edges()
		index += 1
		if value in BLOCK_SCALAR_MARKS:
			var block: Array[String] = []
			while index < lines.size() and is_block_scalar_line(lines[index]):
				block.append(lines[index].strip_edges())
				index += 1
			value = " ".join(PackedStringArray(block)).strip_edges()
		front_matter[key] = value
	return front_matter


## Block scalar continuation: an indented line, including the indented blank lines inside it.
static func is_block_scalar_line(line: String) -> bool:
	return line.is_empty() or line.begins_with(" ") or line.begins_with("\t")


## First sentence only: that is the one-line summary a popup row shows. Widths belong to the popup,
## which ellipsizes rows that do not fit, so nothing is cut by character count here.
static func first_sentence(description: String) -> String:
	var sentence_end := description.find(". ")
	return description.substr(0, sentence_end) if sentence_end > 0 else description
