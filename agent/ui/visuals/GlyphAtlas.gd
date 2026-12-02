class_name GlyphAtlas
extends Object

## Rasterizes a small set of characters into one square glyph atlas for shader-driven effects.
##
## [MatrixRain] and [MatrixRain3D] scroll an ASCII/katakana atlas along their rain columns, so a
## glyph never becomes a per-frame [method CanvasItem.draw_string] call. Cells are square and the
## image is mipmapped, which keeps downscaled glyphs from shimmering and lets a shader sample a
## lower LOD as a cheap halo.


## Scatters [param characters] randomly over a [param grid] × [param grid] atlas of
## [param cell] × [param cell] tiles. The same [param seed_value] always yields the same layout,
## so every effect instance can share one cached texture.
static func build(font: Font, characters: String, grid: int, cell: int, font_size: int, seed_value: int) -> Image:
	var image := Image.create_empty(grid * cell, grid * cell, false, Image.FORMAT_RGBA8)
	var text_server := TextServerManager.get_primary_interface()
	var size_key := Vector2i(font_size, 0)
	var glyphs: Array[Dictionary] = []
	for index in range(characters.length()):
		var glyph := render_glyph(font, characters.substr(index, 1), text_server, size_key, font_size)
		if not glyph.is_empty():
			glyphs.append(glyph)
	# Every glyph renders before any font page is copied, because rendering later glyphs can still
	# write into a page fetched earlier.
	var pages: Dictionary[String, Image] = {}
	for glyph: Dictionary in glyphs:
		var rid: RID = glyph["rid"]
		var page_index: int = glyph["page"]
		var key := "%d:%d" % [rid.get_id(), page_index]
		if not pages.has(key):
			var page := text_server.font_get_texture_image(rid, size_key, page_index)
			if page != null and page.get_format() != Image.FORMAT_RGBA8:
				# The text server keeps this image as its live font page; converting it in place
				# would break later glyph uploads, so copy before changing the format.
				page = page.duplicate()
				page.convert(Image.FORMAT_RGBA8)
			pages[key] = page
		glyph["image"] = pages[key]
	var picker := RandomNumberGenerator.new()
	picker.seed = seed_value
	for slot in range(grid * grid if not glyphs.is_empty() else 0):
		var glyph := glyphs[picker.randi() % glyphs.size()]
		var page: Image = glyph["image"]
		if page == null:
			continue
		var uv: Rect2 = glyph["uv"]
		var source := Rect2i(Vector2i(uv.position), Vector2i(mini(ceili(uv.size.x), cell), mini(ceili(uv.size.y), cell)))
		source = source.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
		if source.size.x <= 0 or source.size.y <= 0:
			continue
		var origin := Vector2i((slot % grid) * cell, (slot / grid) * cell)
		image.blit_rect(page, source, origin + (Vector2i(cell, cell) - source.size) / 2)
	image.generate_mipmaps()
	return image
	pass


## Renders one character and reports the font page, glyph texture index, and UV rect needed to
## copy it out. Returns an empty dictionary when the font chain cannot rasterize [param character].
static func render_glyph(font: Font, character: String, text_server: TextServer, size_key: Vector2i, font_size: int) -> Dictionary:
	var code := character.unicode_at(0)
	var faces: Array[Font] = [font]
	for fallback: Variant in font.fallbacks:
		if fallback is Font:
			faces.append(fallback)
	for face: Font in faces:
		if not face.has_char(code):
			continue
		# Drawing metrics once makes the text server rasterize the glyph page before we read it.
		face.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		for rid: RID in face.get_rids():
			var glyph_index := text_server.font_get_glyph_index(rid, font_size, code, 0)
			if glyph_index == 0:
				continue
			text_server.font_render_glyph(rid, size_key, glyph_index)
			var page_index := text_server.font_get_glyph_texture_idx(rid, size_key, glyph_index)
			if page_index < 0:
				continue
			return {"rid": rid, "page": page_index, "uv": text_server.font_get_glyph_uv_rect(rid, size_key, glyph_index)}
	return {}
	pass
