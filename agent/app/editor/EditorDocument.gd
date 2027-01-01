class_name EditorDocument
extends RefCounted

## One file open in the editor. Text files own a buffer; view-only files only use [member path].

enum Kind { TEXT, IMAGE, MODEL_3D, VIDEO }

const SAMPLE_BYTES: int = 8192

var path: String = ""
var text: String = ""
var saved_text: String = ""
var kind: Kind = Kind.TEXT


func is_dirty() -> bool:
	return is_text() and text != saved_text


func is_text() -> bool:
	return kind == Kind.TEXT


func refresh_kind() -> void:
	match FileColors.category_for_path(path):
		FileColors.Category.IMAGE:
			kind = Kind.IMAGE
		FileColors.Category.MODEL_3D:
			kind = Kind.MODEL_3D
		FileColors.Category.VIDEO:
			kind = Kind.VIDEO
		_:
			kind = Kind.TEXT
	if not is_text():
		text = ""
		saved_text = ""
	pass


func file_name() -> String:
	return path.get_file()


func save() -> Error:
	if not is_text():
		return OK
	var error := FileUtils.write_string_to_file(path, text)
	if error != OK:
		return error
	saved_text = text
	return OK


static func same_path(a: String, b: String) -> bool:
	var left := FileUtils.normalize_path(a)
	var right := FileUtils.normalize_path(b)
	if OSUtils.is_windows():
		return left.to_lower() == right.to_lower()
	return left == right


static func read(file_path: String) -> EditorDocument:
	var normalized := FileUtils.normalize_path(file_path)
	if not can_open(normalized):
		return null
	var file := EditorDocument.new()
	file.path = normalized
	file.refresh_kind()
	if file.is_text():
		file.text = FileUtils.read_file_to_string(normalized)
		file.saved_text = file.text
	return file


## Media views only accept formats supported by their loaders. Other files require a text-like sample.
static func can_open(file_path: String) -> bool:
	var normalized := FileUtils.normalize_path(file_path)
	if normalized.is_empty() or not FileAccess.file_exists(normalized) or DirAccess.dir_exists_absolute(normalized):
		return false
	var category := FileColors.category_for_path(normalized)
	if category == FileColors.Category.IMAGE:
		return true
	if category == FileColors.Category.MODEL_3D:
		return Model3DHelper.is_model_path(normalized)
	if category == FileColors.Category.VIDEO:
		return VideoHelper.can_play(normalized)
	if category == FileColors.Category.AUDIO:
		return false
	return not contains_nul(normalized)


static func contains_nul(file_path: String) -> bool:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return true
	var length := mini(file.get_length(), SAMPLE_BYTES)
	return length > 0 and file.get_buffer(length).find(0) >= 0
