extends Object


func reapplies_added_modified_and_deleted_files_test() -> void:
	var workspace := "user://git_diff_reapply_test"
	reset_dir(workspace)
	assert(FileUtils.write_string_to_file(workspace.path_join("modified.txt"), "before") == OK)
	assert(FileUtils.write_string_to_file(workspace.path_join("deleted.txt"), "restore me") == OK)
	var cache_path := write_bundle([
		make_file("modified.txt", "modified.txt", "before", "after", GitDiffFile.STATUS_MODIFIED),
		make_file("", "nested/added.txt", "", "added", GitDiffFile.STATUS_ADDED),
		make_file("deleted.txt", "", "restore me", "", GitDiffFile.STATUS_DELETED),
	])

	assert(GitDiffManager.reapply_diff(cache_path, workspace) == OK)
	assert(FileUtils.read_file_to_string(workspace.path_join("modified.txt")) == "after")
	assert(FileUtils.read_file_to_string(workspace.path_join("nested/added.txt")) == "added")
	assert(not FileAccess.file_exists(workspace.path_join("deleted.txt")))
	reset_dir(workspace)
	DirAccess.remove_absolute(cache_path)
	pass


func changed_baseline_blocks_the_complete_reapply_test() -> void:
	var workspace := "user://git_diff_reapply_conflict_test"
	reset_dir(workspace)
	assert(FileUtils.write_string_to_file(workspace.path_join("first.txt"), "manual edit") == OK)
	assert(FileUtils.write_string_to_file(workspace.path_join("second.txt"), "before") == OK)
	var cache_path := write_bundle([
		make_file("first.txt", "first.txt", "before", "after", GitDiffFile.STATUS_MODIFIED),
		make_file("second.txt", "second.txt", "before", "after", GitDiffFile.STATUS_MODIFIED),
	])

	assert(GitDiffManager.reapply_diff(cache_path, workspace) == ERR_BUSY)
	assert(FileUtils.read_file_to_string(workspace.path_join("first.txt")) == "manual edit")
	assert(FileUtils.read_file_to_string(workspace.path_join("second.txt")) == "before")
	reset_dir(workspace)
	DirAccess.remove_absolute(cache_path)
	pass


static func make_file(old_path: String, new_path: String, old_text: String, new_text: String, status: String) -> GitDiffFile:
	var file := GitDiffFile.new()
	file.old_path = old_path
	file.new_path = new_path
	file.old_text = old_text
	file.new_text = new_text
	file.status = status
	file.new_exists = status != GitDiffFile.STATUS_DELETED
	file.new_hash = new_text.sha256_text()
	return file


static func write_bundle(files: Array[GitDiffFile]) -> String:
	var bundle := GitDiffManager.DiffBundle.new()
	bundle.files = files
	var path := "user://git_diff_reapply_%s.gaidiff" % IdUtils.uuid()
	assert(FileUtils.write_string_to_file(path, JsonUtils.object_to_json(bundle)) == OK)
	return path


static func reset_dir(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		FileUtils.delete_file_or_directory(path)
	DirAccess.make_dir_recursive_absolute(path)
	pass
