extends RefCounted

## Shared raster cache for vertical model replies. The animation keeps only the baked
## texture and its live row range, never font pages or per-glyph draw commands.
const REPLY_CELL := 22
const MAX_REPLY_CELLS := 2048

## Keyed by code point, cell width and font size. Different UI scales can share a cell width.
static var reply_cell_cache: Dictionary[Vector3i, Image] = {}


## Hold all hits for this sentence locally so eviction cannot invalidate a row during assembly.
static func build_reply_texture(text: String, cell: int = REPLY_CELL) -> ImageTexture:
	if text.is_empty():
		return null
	var font_size := Typography.label_small
	var cells: Dictionary[Vector3i, Image] = {}
	var pending: Dictionary[Vector3i, GlyphAtlas.Glyph] = {}
	var context: GlyphAtlas.GlyphContext
	for i in text.length():
		var key := Vector3i(text.unicode_at(i), cell, font_size)
		if cells.has(key) or pending.has(key):
			continue
		if reply_cell_cache.has(key):
			cells[key] = reply_cell_cache[key]
			continue
		if context == null:
			context = GlyphAtlas.GlyphContext.new(Fonts.semibold(), font_size)
		pending[key] = context.render_glyph(text.substr(i, 1))
	for key in pending:
		cells[key] = compose_reply_cell(key, context, pending[key])
	var image := Image.create_empty(cell, cell * text.length(), false, Image.FORMAT_RGBA8)
	var source := Rect2i(0, 0, cell, cell)
	for i in text.length():
		var key := Vector3i(text.unicode_at(i), cell, font_size)
		image.blit_rect(cells[key], source, Vector2i(0, (text.length() - 1 - i) * cell))
	return ImageTexture.create_from_image(image)


## One glyph cell per sentence row. Follows the UI scale so larger label text still fits its cell.
static func reply_cell_size() -> int:
	return maxi(REPLY_CELL, ceili(Fonts.semibold().get_height(Typography.label_small)) + 4)


## Rasterizes one character into a square cell and caches it, for callers outside a sentence batch.
static func reply_glyph_cell(character: String, cell: int = REPLY_CELL) -> Image:
	if character.is_empty():
		return Image.create_empty(cell, cell, false, Image.FORMAT_RGBA8)
	var key := Vector3i(character.unicode_at(0), cell, Typography.label_small)
	if reply_cell_cache.has(key):
		return reply_cell_cache[key]
	var context := GlyphAtlas.GlyphContext.new(Fonts.semibold(), key.z)
	return compose_reply_cell(key, context, context.render_glyph(character))


static func compose_reply_cell(key: Vector3i, context: GlyphAtlas.GlyphContext, glyph: GlyphAtlas.Glyph) -> Image:
	var cell := key.y
	var image := Image.create_empty(cell, cell, false, Image.FORMAT_RGBA8)
	context.blit_glyph(image, glyph, Vector2i.ZERO, cell)
	# Drop the oldest quarter in insertion order, keeping cache hits free of bookkeeping.
	if reply_cell_cache.size() >= MAX_REPLY_CELLS:
		var keys := reply_cell_cache.keys()
		for i in range(MAX_REPLY_CELLS / 4):
			reply_cell_cache.erase(keys[i])
	reply_cell_cache[key] = image
	return image
