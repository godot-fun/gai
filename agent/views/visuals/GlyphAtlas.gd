class_name GlyphAtlas
extends Object

## Rasterizes characters for shader atlases, reply textures and text placement.
class Glyph extends RefCounted:
	var rid: RID
	var index: int
	var page: int
	var uv: Rect2


## Render every glyph before reading pages. Later glyph uploads can change the live font page.
class GlyphContext extends RefCounted:
	var server := TextServerManager.get_primary_interface()
	var size_key: Vector2i
	var faces: Array[Font] = []
	var face_rids: Array[Array] = []
	var pages: Dictionary[String, Image] = {}

	func _init(font: Font, font_size: int) -> void:
		size_key = Vector2i(font_size, 0)
		faces.append(font)
		for fallback: Variant in font.fallbacks:
			if fallback is Font:
				faces.append(fallback)
		for face in faces:
			face_rids.append(face.get_rids())
		pass

	func render_glyph(character: String) -> Glyph:
		if character.is_empty():
			return null
		var code := character.unicode_at(0)
		for i in faces.size():
			var face := faces[i]
			if not face.has_char(code):
				continue
			face.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, size_key.x)
			for rid: RID in face_rids[i]:
				var index := server.font_get_glyph_index(rid, size_key.x, code, 0)
				if index == 0:
					continue
				server.font_render_glyph(rid, size_key, index)
				var page := server.font_get_glyph_texture_idx(rid, size_key, index)
				if page < 0:
					continue
				var glyph := Glyph.new()
				glyph.rid = rid
				glyph.index = index
				glyph.page = page
				glyph.uv = server.font_get_glyph_uv_rect(rid, size_key, index)
				return glyph
		return null

	func get_font_page(glyph: Glyph) -> Image:
		var key := "%d:%d" % [glyph.rid.get_id(), glyph.page]
		if not pages.has(key):
			var page := server.font_get_texture_image(glyph.rid, size_key, glyph.page)
			if page != null and page.get_format() != Image.FORMAT_RGBA8:
				# Converting the live page in place breaks subsequent font uploads.
				page = page.duplicate()
				page.convert(Image.FORMAT_RGBA8)
			pages[key] = page
		return pages[key]

	func blit_glyph(image: Image, glyph: Glyph, origin: Vector2i, cell: int) -> void:
		if glyph == null:
			return
		var page := get_font_page(glyph)
		if page == null:
			return
		var source := Rect2i(Vector2i(glyph.uv.position), Vector2i(glyph.uv.size.ceil()))
		source = source.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
		if source.has_area():
			image.blit_rect(page, source, origin + (Vector2i(cell, cell) - source.size) / 2)
		pass


static func render_glyph(font: Font, character: String, font_size: int) -> Glyph:
	return GlyphContext.new(font, font_size).render_glyph(character)


## Keep character order and seeded sampling stable across effect instances.
static func build(font: Font, characters: String, grid: int, cell: int, font_size: int, seed_value: int) -> Image:
	var image := Image.create_empty(grid * cell, grid * cell, false, Image.FORMAT_RGBA8)
	var context := GlyphContext.new(font, font_size)
	var glyphs: Array[Glyph] = []
	for character in characters:
		var glyph := context.render_glyph(character)
		if glyph != null:
			# Keep oversized glyphs inside their tile, preserving the original top-left crop.
			glyph.uv.size = glyph.uv.size.min(Vector2(cell, cell))
			glyphs.append(glyph)
	var picker := RandomNumberGenerator.new()
	picker.seed = seed_value
	for slot in range(grid * grid if not glyphs.is_empty() else 0):
		var glyph := glyphs[picker.randi() % glyphs.size()]
		var origin := Vector2i((slot % grid) * cell, (slot / grid) * cell)
		context.blit_glyph(image, glyph, origin, cell)
	image.generate_mipmaps()
	return image
