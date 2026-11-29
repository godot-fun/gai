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
	SkillManager.load_summaries(SkillManager.resolve_roots())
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
	SkillManager.load_summaries(SkillManager.resolve_roots())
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


## Deleting the folder is enough: the next [method SkillManager.get_summaries] sees a workspace root that
## differs from the cached temporary one and rescans by itself.
static func cleanup_temp_root(root: String) -> void:
	FileUtils.delete_file_or_directory(root)
	pass


static func signature_changes_when_a_skill_is_added_or_removed_test() -> void:
	var roots := single_temp_root(prepare_temp_root())
	var baseline := SkillManager.build_signature(roots)
	# Re-reading an unchanged folder must produce the same fingerprint, otherwise every keystroke reloads.
	assert(SkillManager.build_signature(roots) == baseline)
	write_skill(roots[0].folder, "gamma", "Third skill.")
	var grown := SkillManager.build_signature(roots)
	assert(grown != baseline)
	assert(grown.contains("gamma:"))
	FileUtils.delete_file_or_directory(roots[0].folder.path_join("alpha"))
	assert(SkillManager.build_signature(roots) != grown)
	cleanup_temp_root(roots[0].folder)
	pass


static func signature_changes_when_skill_file_appears_test() -> void:
	var roots := single_temp_root(prepare_temp_root())
	DirAccess.make_dir_recursive_absolute(roots[0].folder.path_join("delta"))
	var before := SkillManager.build_signature(roots)
	# A folder without SKILL.md has no mtime yet; writing it must invalidate the fingerprint.
	assert(before.contains("delta:0"))
	write_skill(roots[0].folder, "delta", "Late skill.")
	assert(SkillManager.build_signature(roots) != before)
	cleanup_temp_root(roots[0].folder)
	pass


static func index_rebuilds_when_the_disk_changed_test() -> void:
	var roots := single_temp_root(prepare_temp_root())
	assert(SkillManager.is_stale(roots))
	SkillManager.load_summaries(roots)
	assert(SkillManager.summaries.size() == 2)
	assert(SkillManager.summaries[0].name == "alpha")
	assert(not SkillManager.is_stale(roots))
	write_skill(roots[0].folder, "gamma", "Third skill.")
	assert(SkillManager.is_stale(roots))
	SkillManager.load_summaries(roots)
	assert(SkillManager.summaries.size() == 3)
	assert(SkillManager.summaries[2].name == "gamma")
	cleanup_temp_root(roots[0].folder)
	pass


# ---------------------------------------------------------------------------
# Layering — the open workspace's skills win, the app's own skills stay available
# ---------------------------------------------------------------------------

const TEMP_BUILTIN_ROOT := "user://skill_manager_test/builtin_skills"


static func single_temp_root(folder: String) -> Array[SkillManager.SkillRoot]:
	var roots: Array[SkillManager.SkillRoot] = [SkillManager.skill_root(folder)]
	return roots


## A workspace root and a built-in root, each carrying a `beta` copy plus one skill of its own.
static func prepare_layered_roots() -> Array[SkillManager.SkillRoot]:
	var workspace := prepare_temp_root()
	var builtin := ProjectSettings.globalize_path(TEMP_BUILTIN_ROOT)
	FileUtils.delete_file_or_directory(builtin)
	write_skill(builtin, "beta", "Built-in beta.")
	write_skill(builtin, "omega", "Built-in only skill.")
	var roots: Array[SkillManager.SkillRoot] = [
		SkillManager.skill_root(workspace, SkillSummary.SOURCE_WORKSPACE),
		SkillManager.skill_root(builtin, SkillSummary.SOURCE_BUILTIN),
	]
	return roots


static func workspace_skill_shadows_builtin_test() -> void:
	var roots := prepare_layered_roots()
	SkillManager.load_summaries(roots)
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
	assert(by_name["beta"].folder == roots[0].folder.path_join("beta"))
	assert(by_name["omega"].source == SkillSummary.SOURCE_BUILTIN)
	assert(by_name["omega"].description == "Built-in only skill.")
	for root: SkillManager.SkillRoot in roots:
		cleanup_temp_root(root.folder)
	pass


## Path resolution uses the same winning summary the popup shows, so a workspace copy is never replaced
## by the built-in one at execution time.
static func resolve_skill_folder_matches_the_winning_summary_test() -> void:
	var summaries := SkillManager.get_summaries()
	assert(summaries.size() > 0)
	var summary: SkillSummary = summaries[0]
	assert(SkillManager.resolve_skill_folder(summary.name) == summary.folder)
	assert(SkillManager.resolve_skill_folder(summary.folder.get_file()) == summary.folder)
	assert(SkillManager.resolve_skill_folder("missing_skill_name") == StringUtils.EMPTY)
	pass
