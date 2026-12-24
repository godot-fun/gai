class_name MarkdownParseResult
extends RefCounted


var bbcode: String = ""
var code_blocks: Array[String] = []
var images: Array[MarkdownImage] = []


## Reserve the list marker, quote bar or table padding around the images of one block.
func set_image_layout(start: int, inset: int, columns: int = 1) -> void:
	for index in range(start, images.size()):
		images[index].inset = inset
		images[index].columns = columns
	pass


class MarkdownImage extends RefCounted:
	var alt_text: String
	var image_url: String
	var inset := 0
	var columns := 1
	var preferred_width := 0

	func _init(p_alt_text: String, p_image_url: String) -> void:
		alt_text = p_alt_text
		image_url = p_image_url
		pass
