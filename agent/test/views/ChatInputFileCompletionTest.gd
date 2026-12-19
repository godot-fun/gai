extends RefCounted

## The provider's path type, aliased so the fixtures below read as the paths they describe.
const MentionPath := ChatInputFileCompletion.MentionPath

## `@file` behavior: mention bounds, row text, matching order and the workspace scan. The popup flow
## (accept replaces the token, folder drills in) lives in ChatInputCompletionTest.


func mention_start_test() -> void:
	assert(ChatInputFileCompletion.mention_start("@") == 0)
	assert(ChatInputFileCompletion.mention_start("@agent/views") == 0)
	assert(ChatInputFileCompletion.mention_start("read @agent/views") == 5)
	assert(ChatInputFileCompletion.mention_start("read (@agent/views") == 6)
	# Chinese is typed without a blank before the reference, and CJK punctuation opens it too.
	assert(ChatInputFileCompletion.mention_start("请看@agent/") == 2)
	assert(ChatInputFileCompletion.mention_start("请看（@agent/") == 3)
	# A CJK path keeps its `@`, an ASCII word keeps its own, and `/skill` is the other provider.
	assert(ChatInputFileCompletion.mention_start("mail@example.com") == -1)
	assert(ChatInputFileCompletion.mention_start("@文档/笔记.md") == 0)
	assert(ChatInputFileCompletion.mention_start("") == -1)
	assert(ChatInputFileCompletion.mention_start("/skill") == -1)
	pass


## Token ends live on the provider base, shared with `/skill`.
func token_end_test() -> void:
	assert(ChatInputCompletionProvider.token_end("@agent/views", 3) == 12)
	assert(ChatInputCompletionProvider.token_end("@agent/views 请看", 3) == 12)
	assert(ChatInputCompletionProvider.token_end("(@a)", 2) == 3)
	assert(ChatInputCompletionProvider.token_end("@a，b", 2) == 2)
	pass


func matching_entries_test() -> void:
	var entries: Array[MentionPath] = [
		MentionPath.folder("agent/"),
		MentionPath.folder("agent/views/"),
		MentionPath.file("agent/views/ChatInputAttachment.gd"),
		MentionPath.folder("docs/"),
		MentionPath.file("docs/notes.md"),
	]
	assert(ChatInputFileCompletion.matching_entries(entries, "").size() == 5)
	# The folder the token already names leads its own level, so it stays selectable instead of only
	# being drilled through.
	var agent_rows: Array[MentionPath] = ChatInputFileCompletion.matching_entries(entries, "agent/")
	assert(agent_rows.size() == 3)
	assert(agent_rows[0].path == "agent/")
	assert(agent_rows[1].path == "agent/views/")
	assert(agent_rows[2].path == "agent/views/ChatInputAttachment.gd")
	# The folder name matches first, then the file that only contains the query in its path.
	var views: Array[MentionPath] = ChatInputFileCompletion.matching_entries(entries, "views")
	assert(views.size() == 2)
	assert(views[0].path == "agent/views/")
	assert(views[1].path == "agent/views/ChatInputAttachment.gd")
	assert(ChatInputFileCompletion.matching_entries(entries, "views/chat")[0].path == "agent/views/ChatInputAttachment.gd")
	assert(ChatInputFileCompletion.matching_entries(entries, "notes")[0].path == "docs/notes.md")
	# A typed Windows separator is the same query as a slash, and the shallower folder wins.
	assert(ChatInputFileCompletion.matching_entries(entries, "agent\\views")[0].path == "agent/views/")
	# A fully typed path is still a row, so it can be accepted rather than vanishing from the list.
	assert(ChatInputFileCompletion.matching_entries(entries, "agent/views/")[0].path == "agent/views/")
	assert(ChatInputFileCompletion.matching_entries(entries, "docs/notes.md")[0].path == "docs/notes.md")
	# Matching folds case without lower-casing the rows; the spelling stays whatever the disk has.
	assert(ChatInputFileCompletion.matching_entries(entries, "AGENT/VIEWS/")[0].path == "agent/views/")
	assert(ChatInputFileCompletion.matching_entries(entries, "NOTES")[0].path == "docs/notes.md")
	assert(ChatInputFileCompletion.matching_entries(entries, "missing").is_empty())
	assert(ChatInputFileCompletion.matching_entries(entries, "", 1).size() == 1)
	# Inside one bucket the shallower path comes first, so a file at the workspace top beats a nested namesake.
	var nested: Array[MentionPath] = [
		MentionPath.file("docs/notes.md"),
		MentionPath.file("notes.md"),
	]
	assert(ChatInputFileCompletion.matching_entries(nested, "notes")[0].path == "notes.md")
	pass


func display_text_test() -> void:
	assert(ChatInputFileCompletion.build_display_text(MentionPath.file("notes.md")) == "notes.md")
	assert(ChatInputFileCompletion.build_display_text(MentionPath.folder("agent/views/"))
		== "views/" + ChatInputFileCompletion.DISPLAY_SEPARATOR + "agent/")
	assert(ChatInputFileCompletion.build_display_text(MentionPath.file("agent/views/ChatInputAttachment.gd"))
		== "ChatInputAttachment.gd" + ChatInputFileCompletion.DISPLAY_SEPARATOR + "agent/views/")
	pass


## A child folder drills (no trailing blank, so the mention stays live), the folder the token already
## names becomes a folder link, and a file always becomes a file link — both links close the mention.
func insert_text_test() -> void:
	var completion := ChatInputFileCompletion.new()
	completion.indexed_workspace = "C:/repo"
	assert(completion.build_insert_text(MentionPath.folder("agent/views/"), "agent") == "@agent/views/")
	assert(completion.build_insert_text(MentionPath.folder("agent/views/"), "agent\\views/") == "[views/](<C:/repo/agent/views/>) ")
	assert(completion.build_insert_text(MentionPath.folder("agent/views/"), "agent/views") == "@agent/views/")
	# The query folds case, the inserted text keeps the spelling the index has.
	assert(completion.build_insert_text(MentionPath.folder("Agent/Views/"), "agent") == "@Agent/Views/")
	assert(completion.build_insert_text(MentionPath.folder("Agent/Views/"), "agent/views/") == "[Views/](<C:/repo/Agent/Views/>) ")
	assert(completion.build_insert_text(MentionPath.file("agent/views/ChatInputAttachment.gd"), "agent/views")
		== "[ChatInputAttachment.gd](<C:/repo/agent/views/ChatInputAttachment.gd>) ")
	pass


## The index is what the popup lists: relative paths with `/`, folders suffixed, noise folders dropped,
## and a stable alphabetical order.
func refresh_index_test() -> void:
	var workspace := make_scratch_workspace("scan")
	write_file(workspace.path_join("docs/notes.md"))
	# An empty folder is still a row: the walk collects folders, not just the paths of files.
	DirAccess.make_dir_recursive_absolute(workspace.path_join("output/images"))
	var scanned: Array[MentionPath] = await indexed_entries(workspace)
	var paths: Array[String] = []
	for scanned_entry: MentionPath in scanned:
		paths.append(scanned_entry.path)
	assert(paths == ["docs/", "docs/notes.md", "notes.md", "output/", "output/images/"], str(paths))
	assert(scanned[0].dir)
	assert(not scanned[1].dir)
	# Folders from [method GitIgnore.search_ignore_rules] are pruned with their subtree: `.git/` and
	# `node_modules/` come from the built-in blocks, `target/` is a build folder the old hand-written
	# list never knew about.
	for ignored: String in [".git/objects", "node_modules/pkg", "target/debug"]:
		DirAccess.make_dir_recursive_absolute(workspace.path_join(ignored))
		write_file(workspace.path_join(ignored + "/dropped.txt"))
	var rescan: Array[String] = []
	for scanned_entry: MentionPath in await indexed_entries(workspace):
		rescan.append(scanned_entry.path)
	assert(rescan == paths, str(rescan))
	pass


func refresh_index_empty_workspace_test() -> void:
	var prior_workspace := Workspace.get_workspace_dir()
	var workspace := FileUtils.normalize_path("user://chat_input_file_completion/empty")
	DirAccess.make_dir_recursive_absolute(workspace)
	assert((await indexed_entries(workspace)).is_empty())
	Workspace.set_workspace_dir(prior_workspace)
	pass


func indexed_entries(workspace: String) -> Array[MentionPath]:
	var prior_workspace := Workspace.get_workspace_dir()
	assert(Workspace.set_workspace_dir(workspace))
	var completion := ChatInputFileCompletion.new()
	await completion.async_refresh_index()
	var indexed := completion.entries
	Workspace.set_workspace_dir(prior_workspace)
	return indexed


func make_scratch_workspace(name: String) -> String:
	var workspace := FileUtils.normalize_path("user://chat_input_file_completion/" + name)
	# The folder is reused across runs, so start from empty: a leftover file would fail the exact list.
	FileUtils.delete_file_or_directory(workspace)
	DirAccess.make_dir_recursive_absolute(workspace.path_join("docs"))
	write_file(workspace.path_join("notes.md"))
	return workspace


func write_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("x")
	file.close()
	pass
