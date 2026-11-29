class_name SkillManager
extends Object

## Skill index for `.agents/skills`: one [SkillSummary] per skill folder, parsed from its `SKILL.md`
## front matter. Two folders are scanned — the open workspace first, then the app dir, each one a
## [constant SkillSummary.SOURCE_WORKSPACE] / [constant SkillSummary.SOURCE_BUILTIN] key to its
## `.agents/skills` folder — so a workspace skill shadows its same-named built-in one while built-in
## skills stay available in every workspace.
## Pure data — matching, ordering for a popup, and prompt text live elsewhere.

const SKILL_DIR := ".agents/skills"
const SKILL_FILE := "SKILL.md"
const FRONT_MATTER_DELIMITER := "---"
## YAML marks that make `description` continue on the following indented lines.
const BLOCK_SCALAR_MARKS: Array[String] = [">", ">-", ">+", "|", "|-", "|+"]
## Front matter is a handful of lines; the cap only keeps a malformed file without a closing delimiter
## from being read to the end.
const MAX_FRONT_MATTER_LINES := 200


## Cached summaries sorted by name, plus the disk state they were read from.
static var summaries: Array[SkillSummary] = []
## Disk fingerprint the cached [member summaries] were parsed from — see [method build_folder_signature].
static var summaries_signature: String = ""


## Skill summaries sorted by name. Rescans when a scan folder or the skill folders on disk changed, so a
## skill added, renamed, edited, or shadowed while the app runs appears on the next completion request
## without any file-system watcher.
static func get_summaries() -> Array[SkillSummary]:
	var folders := find_skill_folders()
	if build_folder_signature(folders) != summaries_signature:
		load_summaries(folders)
	return summaries


## Scan folders in lookup order, keyed by layer: a [constant SkillSummary.SOURCE_WORKSPACE] /
## [constant SkillSummary.SOURCE_BUILTIN] key maps to the `.agents/skills` folder that layer is scanned
## from. Insertion order is priority, so an earlier folder wins on a duplicate skill name, and the key
## keeps one layer from being listed twice. The open workspace comes first, then the app dir; a workspace
## that *is* the app dir (normal while developing the app itself) collapses to one folder so nothing is
## scanned twice.
static func find_skill_folders() -> Dictionary[String, String]:
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = Workspace.resolve_workspace_path(SKILL_DIR)
	var builtin_folder := Workspace.get_app_dir().path_join(SKILL_DIR)
	if not FileUtils.is_same_path(builtin_folder, folders[SkillSummary.SOURCE_WORKSPACE]):
		folders[SkillSummary.SOURCE_BUILTIN] = builtin_folder
	return folders


## Cheap disk fingerprint: each scan folder path, its layer, its skill folder names, and each `SKILL.md`
## mtime. Adding or renaming a folder changes the name list; editing a description changes its mtime.
## Godot reports mtime in whole seconds, so a second edit inside the same second is only noticed by a
## later change.
static func build_folder_signature(folders: Dictionary[String, String]) -> String:
	var builder := StringBuilder.new()
	for source: String in folders:
		var folder: String = folders[source]
		# Directory listing order is not guaranteed, so sort to keep the fingerprint canonical.
		var sorted: Array[String] = FileUtils.get_all_directories_in_folder(folder)
		sorted.sort()
		var layer := StringBuilder.new()
		layer.append(StringUtils.format("{}:{}", folder, source))
		for skill_folder: String in sorted:
			layer.append(StringUtils.format("{}:{}", skill_folder.get_file(), FileAccess.get_modified_time(skill_folder.path_join(SKILL_FILE))))
		builder.append(layer.build_joined(";"))
	return builder.build_joined("|")


## Rebuilds [member summaries] from [param folders] and caches their fingerprint. Earlier folders win,
## so a workspace skill hides the same-named built-in one instead of appearing twice.
static func load_summaries(folders: Dictionary[String, String]) -> void:
	summaries_signature = build_folder_signature(folders)
	var merged: Dictionary[String, SkillSummary] = {}
	for source: String in folders:
		var folder: String = folders[source]
		for skill_folder: String in FileUtils.get_all_directories_in_folder(folder):
			var summary := load_summary(skill_folder.path_join(SKILL_FILE), skill_folder.get_file(), skill_folder, source)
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
