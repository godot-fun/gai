extends RefCounted

## Shared raster cache for vertical model replies. The animation keeps only the baked
## texture and its live row range, never font pages or per-glyph draw commands.
const REPLY_CELL := 22
const MAX_REPLY_CELLS := 2048

## Rasterized reply cells per cell size, keyed by character. Model text repeats characters
## heavily, so a sentence usually copies cached cells instead of rasterizing every glyph again.
static var reply_cell_cache: Dictionary[int, Dictionary] = {}
static var reply_cell_count: int = 0


## Bakes one sentence into a thin column texture: rows run upward, so row 0 holds the last
## character and the lowest visible glyph stays on the texture's last row.
##
## Rasterize all missing characters before sharing one copy per font page. Rendering a
## glyph rewrites the live page, so copying it per character would duplicate the whole page (a
## multi-millisecond hitch for the first sentence that uses many new characters).
static func build_reply_texture(text: String, cell: int = REPLY_CELL) -> ImageTexture:
	if text.is_empty():
		return null
	var image := Image.create_empty(cell, cell * text.length(), false, Image.FORMAT_RGBA8)
	var built: Dictionary[String, Image] = {}
	var pending: Dictionary[String, Dictionary] = {}
	for index in range(text.length()):
		var character := text.substr(index, 1)
		if cached_reply_cell(character, cell) != null or pending.has(character):
			continue
		pending[character] = render_reply_glyph(character)
	var pages: Dictionary[String, Image] = {}
	for character: String in pending:
		var cell_image := compose_reply_cell(cell, pending[character], pages)
		built[character] = cell_image
		store_reply_cell(character, cell, cell_image)
	for index in range(text.length()):
		var character := text.substr(index, 1)
		var glyph: Image = built[character] if built.has(character) else cached_reply_cell(character, cell)
		image.blit_rect(glyph, Rect2i(Vector2i.ZERO, glyph.get_size()), Vector2i(0, (text.length() - 1 - index) * cell))
	return ImageTexture.create_from_image(image)


## One glyph cell per sentence row. Follows the UI scale so larger label text still fits its cell.
static func reply_cell_size() -> int:
	return maxi(REPLY_CELL, ceili(Fonts.semibold().get_height(Typography.label_small)) + 4)


## Rasterizes one character into a square cell and caches it, for callers outside a sentence batch.
static func reply_glyph_cell(character: String, cell: int = REPLY_CELL) -> Image:
	var cached := cached_reply_cell(character, cell)
	if cached != null:
		return cached
	var pages: Dictionary[String, Image] = {}
	var cell_image := compose_reply_cell(cell, render_reply_glyph(character), pages)
	store_reply_cell(character, cell, cell_image)
	return cell_image


static func cached_reply_cell(character: String, cell: int) -> Image:
	if not reply_cell_cache.has(cell):
		return null
	var bucket: Dictionary = reply_cell_cache[cell]
	return bucket.get(character)


static func store_reply_cell(character: String, cell: int, cell_image: Image) -> void:
	if reply_cell_count >= MAX_REPLY_CELLS:
		return
	if not reply_cell_cache.has(cell):
		reply_cell_cache[cell] = {}
	var bucket: Dictionary = reply_cell_cache[cell]
	if bucket.has(character):
		return
	bucket[character] = cell_image
	reply_cell_count += 1
	pass


## Shaping metrics make the text server rasterize [param character] into its page and report where.
static func render_reply_glyph(character: String) -> Dictionary:
	var font_size := Typography.label_small
	return GlyphAtlas.render_glyph(Fonts.semibold(), character, TextServerManager.get_primary_interface(), Vector2i(font_size, 0), font_size)


## Copies one already-rasterized glyph into a fresh cell. [param pages] caches converted font pages
## for the current batch; only pass it while no further glyphs will be rendered.
static func compose_reply_cell(cell: int, glyph: Dictionary, pages: Dictionary[String, Image]) -> Image:
	var image := Image.create_empty(cell, cell, false, Image.FORMAT_RGBA8)
	if glyph.is_empty():
		return image
	var page := reply_font_page(glyph, pages)
	if page == null:
		return image
	var uv: Rect2 = glyph["uv"]
	var source := Rect2i(Vector2i(uv.position), Vector2i(ceili(uv.size.x), ceili(uv.size.y)))
	source = source.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
	if source.size.x > 0 and source.size.y > 0:
		image.blit_rect(page, source, (Vector2i(cell, cell) - source.size) / 2)
	return image


static func reply_font_page(glyph: Dictionary, pages: Dictionary[String, Image]) -> Image:
	var font_size := Typography.label_small
	var size_key := Vector2i(font_size, 0)
	var rid: RID = glyph["rid"]
	var page_index: int = glyph["page"]
	if page_index < 0:
		return null
	var key := "%d:%d" % [rid.get_id(), page_index]
	if pages.has(key):
		return pages[key]
	var page := TextServerManager.get_primary_interface().font_get_texture_image(rid, size_key, page_index)
	if page == null:
		return null
	if page.get_format() != Image.FORMAT_RGBA8:
		# Never convert the text server's live page in place; later glyph uploads would fail.
		page = page.duplicate()
		page.convert(Image.FORMAT_RGBA8)
	pages[key] = page
	return page
