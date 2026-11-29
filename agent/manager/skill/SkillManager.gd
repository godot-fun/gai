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
	var text := FileUtils.read_file_to_string(path)
	var name := read_skill_name(text)
	if name.is_empty():
		name = fallback_name.strip_edges()
	if name.is_empty():
		return null
	var skill_folder := folder if StringUtils.is_not_blank(folder) else path.get_base_dir()
	return SkillSummary.new(name, read_skill_description(text), skill_folder, source)


## The lines between the first two `---` of a `SKILL.md` text — the only part the index reads. Empty when
## the text does not open with the delimiter, so a plain document behaves like one without front matter.
static func front_matter_lines(text: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var document := FileUtils.normalize_line_endings_to_lf(text).split(FileUtils.NEWLINE_LF)
	if document.is_empty() or document[0].strip_edges() != FRONT_MATTER_DELIMITER:
		return lines
	for index in range(1, document.size()):
		# The first line is the opening delimiter, so anything later that matches it closes the block.
		if document[index].strip_edges() == FRONT_MATTER_DELIMITER:
			break
		lines.append(document[index])
	return lines


## The `name` a `SKILL.md` declares, or empty when it declares none.
static func read_skill_name(text: String) -> String:
	for line: String in front_matter_lines(text):
		var separator := line.find(":")
		if separator > 0 and line.substr(0, separator).strip_edges() == "name":
			return line.substr(separator + 1).strip_edges()
	return StringUtils.EMPTY


## The whole `description` a `SKILL.md` declares: the prompt index keeps every trigger word, and a popup
## row takes only its first sentence. A folded (`>-`) or literal (`|`) description is joined onto one
## line, because both want a single row. Empty when the file declares none.
static func read_skill_description(text: String) -> String:
	var lines := front_matter_lines(text)
	for index in lines.size():
		var separator := lines[index].find(":")
		if separator <= 0 or lines[index].substr(0, separator).strip_edges() != "description":
			continue
		var value := lines[index].substr(separator + 1).strip_edges()
		if not BLOCK_SCALAR_MARKS.has(value):
			return value
		var block: Array[String] = []
		var next := index + 1
		# An indented line continues the block — indented blank lines inside it included — and the first
		# line that is neither blank nor indented (the closing delimiter or the next key) ends it.
		while next < lines.size() and (
			lines[next].is_empty()
			or lines[next].begins_with(" ")
			or lines[next].begins_with("\t")
		):
			block.append(lines[next].strip_edges())
			next += 1
		return " ".join(PackedStringArray(block)).strip_edges()
	return StringUtils.EMPTY
