class_name MarkdownParseResult
extends RefCounted


## Each occurrence has its own space, even when two occurrences share a texture.
class InlineImage:
	var url: String
	var alt_text: String
	var inset := 0
	var width_share := 1.0

	func _init(source: String, description: String) -> void:
		url = source
		alt_text = description
		pass


var bbcode: String = ""
var code_blocks: Array[String] = []
## Outer RichTextLabel paragraphs, independent of line wrapping or the number of lines inside a fence.
var code_paragraphs := PackedInt32Array()
var images: Array[InlineImage] = []
var image_urls: Array[String]:
	get:
		var urls: Array[String] = []
		for image in images:
			urls.append(image.url)
		return urls


func inset_images(first: int, inset: int) -> void:
	for index in range(first, images.size()):
		images[index].inset = inset
	pass
