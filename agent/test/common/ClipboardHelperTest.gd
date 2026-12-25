extends RefCounted

## FileDropList paths travel as comma-separated Base64 so Unicode survives the PowerShell probe.
func decode_file_paths_test() -> void:
	var first := Marshalls.utf8_to_base64("C:/tmp/notes.md")
	var second := Marshalls.utf8_to_base64("C:/中文 目录/fixture.txt")
	assert(ClipboardHelper.decode_file_paths("") == PackedStringArray())
	assert(ClipboardHelper.decode_file_paths(first) == PackedStringArray(["C:/tmp/notes.md"]))
	assert(ClipboardHelper.decode_file_paths(first + "," + second) == PackedStringArray(["C:/tmp/notes.md", "C:/中文 目录/fixture.txt"]))
	pass
