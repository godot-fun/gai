class_name MarkdownParseResult
extends RefCounted


## Each occurrence has its own space, even when two occurrences share a texture.
class InlineImage:
	var url: String
	var alt_text: String
	var icon: Texture2D
	var key: String
	var inset := 0
	var width_share := 1.0

	func _init(source: String, description: String) -> void:
		url = source
		alt_text = description
		pass


var bbcode: String = ""
var code_blocks: Array[String] = []
## Keyed by outer paragraph, independent of wrapping inside the block.
var backgrounds: Dictionary[int, StyleBoxFlat] = {}
var images: Array[InlineImage] = []
var image_urls: Array[String]:
	get:
		var urls: Array[String] = []
		for image in images:
			if image.icon == null:
				urls.append(image.url)
		return urls


## Render small UI glyphs through the same ordered image stream, without a
## media request. A key lets the label replace a copy glyph in place.
func add_icon(path: String, color: Color, key: String = "") -> String:
	var image := InlineImage.new(path, "")
	image.icon = IconStyle.tinted(path, color)
	image.key = key
	images.append(image)
	return "[img]%s[/img]" % path


## Leave space outside a panel without adding a newline to the selected text.
func space_block(content: String, paragraph: int, top: int, bottom: int) -> String:
	if top == 0 and bottom == 0:
		return content
	if backgrounds.has(paragraph):
		var panel := backgrounds[paragraph].duplicate() as StyleBoxFlat
		panel.expand_margin_top -= top
		panel.expand_margin_bottom -= bottom
		backgrounds[paragraph] = panel
	return "[table=1][cell shrink=false expand=1 padding=0,%d,0,%d]%s[/cell][/table]" % [top, bottom, content]


func inset_images(first: int, inset: int) -> void:
	for index in range(first, images.size()):
		images[index].inset = inset
	pass
