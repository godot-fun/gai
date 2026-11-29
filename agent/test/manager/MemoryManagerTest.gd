extends RefCounted

## The app's `.memory/` folder as the index source: one summary per Markdown file, ordered, with its
## front-matter description as the row. The rendering lives in the context tests.

const TEMP_MEMORY_ROOT := "user://memory_manager_test/files"


## The folder is written on first run, not shipped: every template must therefore be valid memory the
## generated index can read the moment it lands.
static func default_file_templates_declare_front_matter_test() -> void:
	assert(MemoryTemplate.FILES.size() >= 5)
	for file_name: String in MemoryTemplate.FILES:
		var text: String = MemoryTemplate.FILES[file_name]
		assert(MarkdownFrontMatter.read_value(text, "name") == file_name.get_basename())
		assert(StringUtils.is_not_blank(MarkdownFrontMatter.read_value(text, "description")))
		assert(text.contains("\n# "))
	pass


## A fresh install gets every blank file, in the familiar order, each one readable as an index row.
static func ensure_memory_files_fills_a_fresh_folder_test() -> void:
	var root := prepare_temp_root()
	MemoryManager.ensure_memory_files(root)
	var summaries := MemoryManager.get_summaries(root)
	assert(summaries.size() == MemoryTemplate.FILES.size())
	# `user` leads the template order: the rules that shape every turn come before the live task.
	assert(summaries[0].name == "user")
	for summary: MemorySummary in summaries:
		assert(FileAccess.file_exists(summary.path))
		assert(StringUtils.is_not_blank(summary.description))
	cleanup_temp_root(root)
	pass


## Once the folder holds a file, the app never touches it again: a file it did not write survives, one
## the user deleted stays deleted, and an edited template is not restored over the edit.
static func ensure_memory_files_keeps_existing_files_test() -> void:
	var root := prepare_temp_root()
	FileUtils.write_string_to_file(root.path_join("focus.md"), "---\nname: focus\ndescription: Mine.\n---\n\n# Focus\n")
	FileUtils.write_string_to_file(root.path_join("scratch.md"), "---\nname: scratch\ndescription: Added by hand.\n---\n")
	MemoryManager.ensure_memory_files(root)
	var summaries := MemoryManager.get_summaries(root)
	assert(summaries.size() == 2)
	assert(summaries[0].description == "Mine.")
	assert(summaries[1].name == "scratch")
	# A folder with no file at all is a fresh install again, so it fills up.
	FileUtils.delete_file_or_directory(root.path_join("focus.md"))
	FileUtils.delete_file_or_directory(root.path_join("scratch.md"))
	MemoryManager.ensure_memory_files(root)
	assert(MemoryManager.get_summaries(root).size() == MemoryTemplate.FILES.size())
	cleanup_temp_root(root)
	pass


## The template order is the index order — the rules that shape every turn first, the situational files
## after it — whatever order the folder lists them in, and a file the templates do not name follows them.
static func summaries_follow_the_template_order_test() -> void:
	var root := prepare_temp_root()
	for file_name: String in MemoryTemplate.FILES:
		FileUtils.write_string_to_file(root.path_join(file_name), MemoryTemplate.FILES[file_name])
	FileUtils.write_string_to_file(root.path_join("agenda.md"), "---\nname: agenda\ndescription: Added by hand.\n---\n")
	var expected: Array[String] = []
	for file_name: String in MemoryTemplate.FILES:
		expected.append(file_name.get_basename())
	expected.append("agenda")
	var names: Array[String] = []
	for summary: MemorySummary in MemoryManager.get_summaries(root):
		names.append(summary.name)
	assert(names == expected)
	cleanup_temp_root(root)
	pass


## A file without front matter is still memory, named after itself, and a missing file yields nothing so
## the caller can skip it.
static func load_summary_falls_back_to_the_file_name_test() -> void:
	var root := prepare_temp_root()
	var path := root.path_join("scratch.md")
	FileUtils.write_string_to_file(path, "# Scratch\n\nBody.\n")
	var summary := MemoryManager.load_summary(path)
	assert(summary.name == "scratch")
	assert(StringUtils.is_blank(summary.description))
	assert(summary.path == path)
	assert(MemoryManager.load_summary(root.path_join("absent.md")) == null)
	cleanup_temp_root(root)
	pass


## A Markdown file dropped into a running folder becomes memory with the name and row its front matter
## declares — no catalog anywhere has to be edited.
static func added_file_shows_up_with_its_front_matter_test() -> void:
	var root := prepare_temp_root()
	MemoryManager.ensure_memory_files(root)
	FileUtils.write_string_to_file(root.path_join("agenda.md"), "---\nname: agenda\ndescription: Records what comes next.\n---\n\n# Agenda\n")
	var summaries := MemoryManager.get_summaries(root)
	assert(summaries.size() == MemoryTemplate.FILES.size() + 1)
	assert(summaries[summaries.size() - 1].name == "agenda")
	assert(summaries[summaries.size() - 1].description == "Records what comes next.")
	cleanup_temp_root(root)
	pass


static func prepare_temp_root() -> String:
	var root := ProjectSettings.globalize_path(TEMP_MEMORY_ROOT)
	FileUtils.delete_file_or_directory(root)
	DirAccess.make_dir_recursive_absolute(root)
	return root


static func cleanup_temp_root(root: String) -> void:
	FileUtils.delete_file_or_directory(root)
	pass
