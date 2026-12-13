## FileUtils — file read, write, and directory helpers.


## Recursive walk shared by the migration summary and the copy progress.
static func get_file_count_and_size_test() -> void:
	var root := ProjectSettings.globalize_path("user://fileutils_stats_" + str(TimeUtils.now()) + "_" + str(randi()))
	DirAccess.make_dir_recursive_absolute(root.path_join("cloud/config"))
	assert(FileUtils.write_string_to_file(root.path_join("cloud/note.md"), "hello") == OK)
	assert(FileUtils.write_string_to_file(root.path_join("cloud/config/setting.config"), "abc") == OK)
	var stats := FileUtils.get_file_count_and_size(root.path_join("cloud"))
	assert(stats.key == 2)
	assert(stats.value == 8)
	# Missing folders are reported as empty instead of failing.
	var missing := FileUtils.get_file_count_and_size(root.path_join("absent"))
	assert(missing.key == 0)
	assert(missing.value == 0)
	FileUtils.delete_file_or_directory(root)
	pass


func humanize_bytes_test() -> void:
	assert(FileUtils.humanize_bytes(-1) == "0 B")
	assert(FileUtils.humanize_bytes(512) == "512 B")
	assert(FileUtils.humanize_bytes(FileUtils.BYTES_PER_KB) == "1.00 KiB")
	assert(FileUtils.humanize_bytes(FileUtils.BYTES_PER_KB + FileUtils.BYTES_PER_KB / 2) == "1.50 KiB")
	assert(FileUtils.humanize_bytes(FileUtils.BYTES_PER_MB) == "1.00 MiB")
	assert(FileUtils.humanize_bytes(FileUtils.BYTES_PER_GB) == "1.00 GiB")
	pass


func FileUtils_globalize_writable_path_test() -> void:
	var abs_user := FileUtils.globalize_writable_path("user://fileutils_abs_test.txt")
	assert(not abs_user.begins_with("user://"))
	assert(abs_user == ProjectSettings.globalize_path("user://fileutils_abs_test.txt"))
	assert(FileUtils.globalize_writable_path("C:/tmp/a.wav") == "C:/tmp/a.wav")

	var root := ProjectSettings.globalize_path("user://fileutils_parent_" + str(TimeUtils.now()) + "_" + str(randi()))
	var file_path := root.path_join("nested/out.txt")
	assert(not DirAccess.dir_exists_absolute(file_path.get_base_dir()))
	var prepared := FileUtils.globalize_writable_path(file_path)
	assert(prepared == file_path)
	assert(DirAccess.dir_exists_absolute(file_path.get_base_dir()))
	FileUtils.delete_file_or_directory(root)
	pass


func FileUtils_read_write_test() -> void:
	var path: String = "./zfoo_test_temp.txt"
	var content: String = "hello godot!"
	assert(FileUtils.write_string_to_file(path, content) == OK)
	var read_content := FileUtils.read_file_to_string(path)
	assert(content == read_content)
	FileUtils.delete_file_or_directory(path)
	pass


func FileUtils_write_byte_array_to_file_test() -> void:
	var path := "user://fileutils_bytes/nested/data.bin"
	var bytes := PackedByteArray([0x61, 0x00, 0x62])
	assert(FileUtils.write_byte_array_to_file(path, bytes) == OK)
	assert(FileUtils.read_file_to_byte_array(path) == bytes)
	FileUtils.delete_file_or_directory(ProjectSettings.globalize_path("user://fileutils_bytes"))
	pass


func is_relative_to_test() -> void:
	assert(FileUtils.is_relative_to("C:/workspace", "C:/workspace"))
	assert(FileUtils.is_relative_to("C:/workspace/src/main.gd", "C:/workspace"))
	assert(FileUtils.is_relative_to(r"C:\workspace\src\main.gd", "C:/workspace/"))
	assert(not FileUtils.is_relative_to("C:/workspace/../secret.txt", "C:/workspace"))
	assert(not FileUtils.is_relative_to("C:/workspace-other/file.txt", "C:/workspace"))
	assert(not FileUtils.is_relative_to("", "C:/workspace"))
	assert(not FileUtils.is_relative_to("C:/workspace", ""))
	pass


func exists_test() -> void:
	var root := ProjectSettings.globalize_path("user://fileutils_exists_test")
	var file_path := root.path_join("note.txt")
	assert(DirAccess.make_dir_recursive_absolute(root) == OK)
	assert(FileUtils.write_string_to_file(file_path, "note") == OK)
	assert(FileUtils.exists(root))
	assert(FileUtils.exists(file_path))
	assert(not FileUtils.exists(root.path_join("missing")))
	FileUtils.delete_file_or_directory(root)
	pass


func copy_test() -> void:
	var root := ProjectSettings.globalize_path("user://fileutils_copy_test")
	var source := root.path_join("source")
	var target := root.path_join("target")
	assert(DirAccess.make_dir_recursive_absolute(source.path_join("nested")) == OK)
	assert(FileUtils.write_string_to_file(source.path_join("one.txt"), "one") == OK)
	assert(FileUtils.write_string_to_file(source.path_join("nested/two.txt"), "two") == OK)
	assert(FileUtils.copy(source, target) == OK)
	assert(FileUtils.read_file_to_string(target.path_join("one.txt")) == "one")
	assert(FileUtils.read_file_to_string(target.path_join("nested/two.txt")) == "two")
	assert(FileUtils.copy(source, source.path_join("child")) == ERR_INVALID_PARAMETER)
	assert(FileUtils.copy(root.path_join("missing"), target.path_join("missing")) == ERR_FILE_NOT_FOUND)
	FileUtils.delete_file_or_directory(root)
	pass


func is_valid_file_name_test() -> void:
	assert(FileUtils.is_valid_file_name("note.md"))
	assert(FileUtils.is_valid_file_name("新建文件夹"))
	assert(not FileUtils.is_valid_file_name(""))
	assert(not FileUtils.is_valid_file_name("."))
	assert(not FileUtils.is_valid_file_name(".."))
	assert(not FileUtils.is_valid_file_name("../note.md"))
	assert(not FileUtils.is_valid_file_name("bad:name"))
	pass


func read_file_to_string_rejects_nul_test() -> void:
	var path := ProjectSettings.globalize_path("user://fileutils_nul_test.bin")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(PackedByteArray([0x61, 0x00, 0x62]))
	file = null
	assert(FileUtils.read_file_to_string(path) == StringUtils.EMPTY)
	assert(FileUtils.read_file_to_lines(path).is_empty())
	FileUtils.delete_file_or_directory(path)
	pass


func get_all_directories_in_folder_test() -> void:
	var root := create_fixture_tree()
	var top := relative_paths(root, FileUtils.get_all_directories_in_folder(root, false))
	top.sort()
	assert(top.has("src"))
	assert(top.has(".git"))
	assert(not top.has("src/nested"))
	var all := relative_paths(root, FileUtils.get_all_directories_in_folder(root, true))
	all.sort()
	assert(all.has("src/nested"))
	assert(all.has(".git/objects"))
	remove_fixture_tree(root)
	pass


func delete_file_or_directory_test() -> void:
	var root := create_fixture_tree()
	var file_path := root.path_join("src/nested/file.txt")
	assert(FileUtils.write_string_to_file(file_path, "content") == OK)
	assert(FileUtils.delete_file_or_directory(file_path) == OK)
	assert(not FileAccess.file_exists(file_path))
	assert(FileUtils.delete_file_or_directory(root) == OK)
	assert(not DirAccess.dir_exists_absolute(root))
	assert(FileUtils.delete_file_or_directory(root) == ERR_FILE_NOT_FOUND)
	pass


func cleanup_cache_folder_trims_oldest_files_test() -> void:
	var cache_dir := ProjectSettings.globalize_path("user://fileutils_cache_trim_" + str(TimeUtils.now()) + "_" + str(randi()))
	assert(DirAccess.make_dir_recursive_absolute(cache_dir) == OK)
	var oldest_path := cache_dir.path_join("oldest.bin")
	var middle_path := cache_dir.path_join("middle.bin")
	var newest_path := cache_dir.path_join("newest.bin")
	var file_paths: Array[String] = [oldest_path, middle_path, newest_path]
	for index in file_paths.size():
		var file_path := file_paths[index]
		var file := FileAccess.open(file_path, FileAccess.WRITE)
		assert(file != null)
		file.store_buffer(PackedByteArray([1, 2, 3, 4]))
		file = null
		if index < file_paths.size() - 1:
			await gdf.gdf_node.get_tree().create_timer(1.1).timeout
	FileUtils.cleanup_cache_folder(cache_dir, 8)
	assert(not FileAccess.file_exists(oldest_path))
	assert(not FileAccess.file_exists(middle_path))
	assert(FileAccess.file_exists(newest_path))
	FileUtils.delete_file_or_directory(cache_dir)
	pass


static func relative_paths(search_root: String, paths: Array[String]) -> Array[String]:
	var relative: Array[String] = []
	var root := search_root.replace("\\", "/").rstrip("/")
	for path in paths:
		var normalized_path := path.replace("\\", "/")
		relative.append(normalized_path.substr(root.length() + 1))
	return relative


static func create_fixture_tree() -> String:
	var root := ProjectSettings.globalize_path("user://fileutils_dirs_" + str(TimeUtils.now()) + "_" + str(randi()))
	DirAccess.make_dir_recursive_absolute(root.path_join("src/nested"))
	DirAccess.make_dir_recursive_absolute(root.path_join(".git/objects"))
	return root


static func remove_fixture_tree(root: String) -> void:
	FileUtils.delete_file_or_directory(root)
	pass


static func normalize_path_test() -> void:
	assert(FileUtils.normalize_path(r" C:\workspace\project\..\project\ ") == "C:/workspace/project")
	assert(FileUtils.normalize_path(StringUtils.EMPTY) == StringUtils.EMPTY)
	assert(FileUtils.normalize_path("res://zfoo/../zfoo") == FileUtils.get_project_root_path().path_join("zfoo").replace("\\", "/").simplify_path())
	pass


static func text_contains_path_test() -> void:
	assert(FileUtils.text_contains_path("Read image: C:\\workspace\\image.png", "C:/workspace/image.png"))
	assert(FileUtils.text_contains_path("Read image: C:/workspace/image.png", "c:/WORKSPACE/IMAGE.PNG") == OSUtils.is_windows())
	assert(not FileUtils.text_contains_path("Read image: C:/workspace/other.png", "C:/workspace/image.png"))
	assert(not FileUtils.text_contains_path(StringUtils.EMPTY, "C:/workspace/image.png"))
	assert(not FileUtils.text_contains_path("Read image: C:/workspace/image.png", StringUtils.EMPTY))
	assert(FileUtils.text_contains_path("Read image: C:/workspace/image.png", "  C:/workspace/image.png\n"))
	pass
