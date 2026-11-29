extends RefCounted

## Skill index only — front matter parsing, description trimming, and the shipped catalog.


static func parse_front_matter_plain_test() -> void:
	var text := "---\nname: audio-trim\ndescription: Trims silence.\n---\n\n# Audio Trim\n"
	var front_matter := SkillManager.parse_front_matter(text)
	assert(front_matter.get("name", "") == "audio-trim")
	assert(front_matter.get("description", "") == "Trims silence.")
	assert(not front_matter.has("# Audio Trim"))
	pass


static func parse_front_matter_block_scalar_test() -> void:
	var text := "---\nname: storyboard\ndescription: >-\n  Turns materials into a storyboard\n  with bilingual narration.\n---\n"
	var front_matter := SkillManager.parse_front_matter(text)
	assert(front_matter.get("name", "") == "storyboard")
	assert(front_matter.get("description", "") == "Turns materials into a storyboard with bilingual narration.")
	pass


static func parse_front_matter_without_header_test() -> void:
	assert(SkillManager.parse_front_matter("# Audio Trim\n\nBody.").is_empty())
	assert(SkillManager.parse_front_matter("").is_empty())
	pass


## Rows own the width: the popup ellipsizes what does not fit, so only the first sentence is taken here
## and a long sentence is handed over whole.
static func first_sentence_test() -> void:
	assert(SkillManager.first_sentence("Trims silence.") == "Trims silence.")
	assert(SkillManager.first_sentence("Short. Second sentence.") == "Short")
	assert(SkillManager.first_sentence("") == "")
	var long_sentence := "Trims leading and trailing silence from audio files using FFmpeg and keeps going far past any row width"
	assert(SkillManager.first_sentence(long_sentence) == long_sentence)
	assert(not SkillManager.first_sentence(long_sentence).ends_with("…"))
	pass


## Every shipped skill must survive parsing, otherwise the popup would silently lose summaries.
static func shipped_skills_load_test() -> void:
	SkillManager.load_summaries(SkillManager.find_skill_folders())
	var summaries := SkillManager.summaries
	assert(summaries.size() > 0)
	for summary: SkillSummary in summaries:
		assert(StringUtils.is_not_blank(summary.name))
		assert(StringUtils.is_not_blank(summary.description))
		assert(StringUtils.is_not_blank(summary.folder))
		assert(summary.source in [SkillSummary.SOURCE_WORKSPACE, SkillSummary.SOURCE_BUILTIN])
		assert(FileAccess.file_exists(summary.folder.path_join(SkillManager.SKILL_FILE)))
	pass


## The front matter is read line by line so the body is never loaded; it must still see exactly what the
## whole-file parser sees, or a folded description would silently lose its continuation lines.
static func read_front_matter_matches_the_whole_file_parse_test() -> void:
	SkillManager.load_summaries(SkillManager.find_skill_folders())
	var checked := 0
	for summary: SkillSummary in SkillManager.summaries:
		var path := summary.folder.path_join(SkillManager.SKILL_FILE)
		assert(SkillManager.read_front_matter(path) == SkillManager.parse_front_matter(FileUtils.read_file_to_string(path)))
		checked += 1
	assert(checked > 30)
	pass


static func read_front_matter_handles_crlf_and_missing_files_test() -> void:
	var root := prepare_temp_root()
	var crlf := root.path_join("crlf")
	DirAccess.make_dir_recursive_absolute(crlf)
	FileUtils.write_string_to_file(crlf.path_join(SkillManager.SKILL_FILE), "---\r\nname: crlf\r\ndescription: >-\r\n  Folded description\r\n  across lines.\r\n---\r\n\r\n# Body\r\n")
	var front_matter := SkillManager.read_front_matter(crlf.path_join(SkillManager.SKILL_FILE))
	assert(front_matter.get("name", "") == "crlf")
	assert(front_matter.get("description", "") == "Folded description across lines.")
	# A missing file and a file that does not open with the delimiter both read as "no front matter".
	assert(SkillManager.read_front_matter(root.path_join("absent").path_join(SkillManager.SKILL_FILE)).is_empty())
	var plain := root.path_join("plain")
	DirAccess.make_dir_recursive_absolute(plain)
	FileUtils.write_string_to_file(plain.path_join(SkillManager.SKILL_FILE), "# No front matter\n\nBody.\n")
	assert(SkillManager.read_front_matter(plain.path_join(SkillManager.SKILL_FILE)).is_empty())
	cleanup_temp_root(root)
	pass


## The prompt index needs the whole description — the trigger words after the first sentence are what
## make a skill match — while a popup row trims it; both live off the same field.
static func descriptions_are_kept_whole_test() -> void:
	var multi_sentence := 0
	var with_triggers := 0
	for summary: SkillSummary in SkillManager.get_summaries():
		if summary.description.contains(". "):
			multi_sentence += 1
		if summary.description.contains("Use when") or summary.description.contains("Triggers:"):
			with_triggers += 1
		# The row text is derived, never stored.
		assert(SkillManager.first_sentence(summary.description).length() <= summary.description.length())
	assert(multi_sentence > 10)
	assert(with_triggers > 20)
	pass


static func summaries_are_sorted_by_name_test() -> void:
	var names: Array[String] = []
	for summary: SkillSummary in SkillManager.get_summaries():
		names.append(summary.name)
	var expected := names.duplicate()
	expected.sort()
	assert(names == expected)
	pass


# ---------------------------------------------------------------------------
# Disk fingerprint — the cache must notice skills added or edited while the app runs
# ---------------------------------------------------------------------------

const TEMP_SKILL_ROOT := "user://skill_manager_test/skills"


## Two skills on disk, isolated from the workspace so tests never touch `.agents/skills`.
static func prepare_temp_root() -> String:
	var root := ProjectSettings.globalize_path(TEMP_SKILL_ROOT)
	FileUtils.delete_file_or_directory(root)
	write_skill(root, "alpha", "First skill.")
	write_skill(root, "beta", "Second skill.")
	return root


static func write_skill(root: String, folder: String, description: String) -> void:
	var path := root.path_join(folder).path_join(SkillManager.SKILL_FILE)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileUtils.write_string_to_file(path, "---\nname: %s\ndescription: %s\n---\n" % [folder, description])
	pass


## Deleting the folder is enough: the next [method SkillManager.get_summaries] sees a workspace folder that
## differs from the cached temporary one and rescans by itself.
static func cleanup_temp_root(root: String) -> void:
	FileUtils.delete_file_or_directory(root)
	pass


## Whether the cached index still matches [param folders] on disk — the check [method
## SkillManager.get_summaries] makes, spelled out here so it can be pointed at a temporary folder.
static func is_stale(folders: Dictionary[String, String]) -> bool:
	return SkillManager.build_folder_signature(folders) != SkillManager.summaries_signature


## One temporary folder, labelled with the workspace layer.
static func single_temp_folder(folder: String) -> Dictionary[String, String]:
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = folder
	return folders


static func signature_changes_when_a_skill_is_added_or_removed_test() -> void:
	var folder := prepare_temp_root()
	var folders := single_temp_folder(folder)
	var baseline := SkillManager.build_folder_signature(folders)
	# Re-reading an unchanged folder must produce the same fingerprint, otherwise every keystroke reloads.
	assert(SkillManager.build_folder_signature(folders) == baseline)
	write_skill(folder, "gamma", "Third skill.")
	var grown := SkillManager.build_folder_signature(folders)
	assert(grown != baseline)
	assert(grown.contains("gamma:"))
	FileUtils.delete_file_or_directory(folder.path_join("alpha"))
	assert(SkillManager.build_folder_signature(folders) != grown)
	cleanup_temp_root(folder)
	pass


static func signature_changes_when_skill_file_appears_test() -> void:
	var folder := prepare_temp_root()
	var folders := single_temp_folder(folder)
	DirAccess.make_dir_recursive_absolute(folder.path_join("delta"))
	var before := SkillManager.build_folder_signature(folders)
	# A folder without SKILL.md has no mtime yet; writing it must invalidate the fingerprint.
	assert(before.contains("delta:0"))
	write_skill(folder, "delta", "Late skill.")
	assert(SkillManager.build_folder_signature(folders) != before)
	cleanup_temp_root(folder)
	pass


static func index_rebuilds_when_the_disk_changed_test() -> void:
	var folder := prepare_temp_root()
	var folders := single_temp_folder(folder)
	assert(is_stale(folders))
	SkillManager.load_summaries(folders)
	assert(SkillManager.summaries.size() == 2)
	assert(SkillManager.summaries[0].name == "alpha")
	assert(not is_stale(folders))
	write_skill(folder, "gamma", "Third skill.")
	assert(is_stale(folders))
	SkillManager.load_summaries(folders)
	assert(SkillManager.summaries.size() == 3)
	assert(SkillManager.summaries[2].name == "gamma")
	cleanup_temp_root(folder)
	pass


# ---------------------------------------------------------------------------
# Layering — the open workspace's skills win, the app's own skills stay available
# ---------------------------------------------------------------------------

const TEMP_BUILTIN_ROOT := "user://skill_manager_test/builtin_skills"


## A workspace folder and a built-in folder, each carrying a `beta` copy plus one skill of its own.
static func prepare_layered_folders() -> Dictionary[String, String]:
	var builtin := ProjectSettings.globalize_path(TEMP_BUILTIN_ROOT)
	FileUtils.delete_file_or_directory(builtin)
	write_skill(builtin, "beta", "Built-in beta.")
	write_skill(builtin, "omega", "Built-in only skill.")
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = prepare_temp_root()
	folders[SkillSummary.SOURCE_BUILTIN] = builtin
	return folders


static func workspace_skill_shadows_builtin_test() -> void:
	var folders := prepare_layered_folders()
	SkillManager.load_summaries(folders)
	var by_name: Dictionary[String, SkillSummary] = {}
	for summary: SkillSummary in SkillManager.summaries:
		by_name[summary.name] = summary
	# Workspace skills first, the shadowed built-in duplicate dropped, built-in-only skills kept.
	assert(by_name.has("alpha"))
	assert(by_name.has("beta"))
	assert(by_name.has("omega"))
	assert(by_name.size() == 3)
	assert(by_name["beta"].source == SkillSummary.SOURCE_WORKSPACE)
	assert(by_name["beta"].description == "Second skill.")
	assert(by_name["beta"].folder == folders[SkillSummary.SOURCE_WORKSPACE].path_join("beta"))
	assert(by_name["omega"].source == SkillSummary.SOURCE_BUILTIN)
	assert(by_name["omega"].description == "Built-in only skill.")
	for folder: String in folders.values():
		cleanup_temp_root(folder)
	pass

