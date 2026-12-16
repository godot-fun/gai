class_name PromptVortex
extends VisualEffect

## Midjourney homepage hero "prompt vortex" (effect credited to Midjourney, https://www.midjourney.com/home).
##
## A wall of text is rotated about the screen centre by an angle that grows as the radius
## shrinks, winding it into a slowly spinning vortex; the app's name, drawn as a figlet banner,
## fades up white at the eye of that vortex; the vortex runs through a CRT pass — barrel curvature
## easing in over three seconds, an RGB chroma split decaying over the first second, moving
## scanlines, a vignette, a brightness boost and an exp() soft clip.
##
## The wall starts as the site's /imagine prompts; the run's own answer text is cut into finished
## sentences ([ChatEntryCursor.parse_sentence]) and added below them one per tick, so the vortex
## only moves with the words being written — never with tool traffic — and the built-in prompts
## fill whatever the run does not reach.
##
## The prompt wall and the two wordmark layers are rendered once into textures as *coverage only*
## (white glyphs, transparent field), so a frame costs nothing but the shader:
## [PromptVortex.gdshader] reverses the pipeline per pixel, cell by cell.
##
## As an overlay the background stays fully transparent: the interface behind is untouched, and only
## the wall itself — swirling prompts and the wordmark — is painted on top of it, which is what lets
## the chat read through the vortex. The characters are opaque; nothing else covers the screen.

const VORTEX_SHADER: Shader = preload("res://agent/views/visuals/prompt_vortex/PromptVortex.gdshader")

## The site's hsl(220, 48%, 48%) prompt ink, lifted to the brightness the hero's soft-clip produced —
## it is painted straight over the interface now, so its own value is what the wall reads as.
const TEXT_COLOR := Color(0.235, 0.400, 0.760)
## Textures carry coverage only; the shader supplies the colors.
const COVERAGE_COLOR := Color(1.0, 1.0, 1.0)
const WORDMARK_EMBOLDEN := 1.6

## Line height is 1.3 character cells, exactly like the site's dense path.
const CELL_FONT_RATIO := 1.3
const LOGO_PADDING_CELLS := 1
## The wordmark fades in over the first two seconds: U = clamp(elapsed * 0.0005, 0, 1).
const LOGO_FADE_PER_MS := 0.0005
const MIN_PRESENTATION_SIZE := 8.0
const ADVANCE_SAMPLE_COLUMNS := 100
## One finished sentence reaches the wall per tick, so bursts of fast writing stay smooth.
const SENTENCE_INTERVAL_SECONDS := 0.3
const MAX_PENDING_SENTENCES := 48
const MAX_SENTENCE_BUFFER := 4000

## Dense wall of genuine Midjourney /imagine prompts, as shipped by the site. It seeds the vortex
## and gives way row by row to live transcript sentences.
const ART_LINES: Array[String] = [
	"/imagine close up, modern cowboy on a ranch, his eyes are filled with the cosmos, realistic",
	"    /imagine city areal perspective. streets glowing, concrete architecture, green roofs, people on the streets",
	"    /imagine the beginning of the universe by Monet",
	"    /imagine looking up a never ending staircase by Jean Giraud Moebius",
	"    /imagine abstract, cycle, organic, powerful, behance",
	"    /imagine gorgeous bouquet still life painting in the style of Odilon Redon and Henri Fantin-Latour",
	"    /imagine a warm sunny beach near an ocean full of pikachu's",
	"    /imagine 3d render of gold rings, geometric, circles, triangles, psychedelic, infinity pool, eccojams, vaporwave, oneohtrix point never, golden hour, glossy reflections and light rays, portals into other worlds",
	"    /imagine intricate jungle landscape by albrecht durer, henri rousseau, pieter brueghel the elder, mattisse",
	"    /imagine cyberpunk cat rabbit hacker, googles, anime style",
	"    /imagine banana with glasses dancing, ghibli style",
	"    /imagine corgis dancing in vibrant victorian dresses, Rococo style, in a large luxurious ballroom",
	"    /imagine A wise/meditating/fantasy wizard sitting in complex/intricate meadow with mountains/fields, painted by Japanese artist Koji Miromoto using detailed/hyperfine/lineart/print black paper ink techniques and exotic glowy psychedelic ink, autochrome colors/style. Stylized/detailed/textured, gradients, graduated colors, fine line details.",
	"    /imagine 1960s illustration of the beginning of life on Earth",
	"    /imagine commodore 1351 mouse. 80s sythwave style. hyper realistic",
	"    /imagine map of steampunk desert",
	"    /imagine francisco goya scene oil painting watercolor sci-fi science fiction cyberpunk time machine",
	"    /imagine Portrait of a cyber glitch sorceress causing video corruption with her magic",
	"    /imagine a realistic ancient temple, crumbling stone, vines, extreme detail, statues, octane render, volumetric fog, realistic lighting, reflections",
	"    /imagine giant red crystals in a desert with two suns",
	"    /imagine Robin Williams in the style of John Allison",
	"    /imagine standing in front of a castle",
	"    /imagine a professional photorealistic Portrait of an Astronaut by Peter Mohrbacher,Shaun Tan and Seb McKinnon,realistic eyes,realistic hair,,Beautiful Hit Tech costume and Helmet details,Beautiful dramatic dark moody lighting,Cinematographic Atmosphere,photorealism glossy magazine painting,Octane Render,Deep Color,8k Resolution,High Details,Flickr,DSLR,CGsociety,Artstation",
	"    /imagine Matter condensed from energy, life built upon matter, consciousness upon life",
	"    /imagine hyperreal swirling watercolors trapped in a soap bubble, 4k render",
	"    /imagine beautiful painting of clouds with sunrise, by john martin, Trending on artstation, pastel aesthetic",
	"    /imagine modern futuristic lampshade with art nouveau inspiration",
	"    /imagine photo shot on Leica IIIf with 50mm f/2 Summar; 1/50 sec; f/4",
	"    /imagine sharp alphabet typography by Walter Gropius",
	"    /imagine four dogs playing poker in a crowded room, by Malcolm Liepke and Lovis Corinth, oilpainting",
	"    /imagine invitation made with old paper written with cursive font pyrographic words in the center | red wax seal above in the top-left corner, cinematic light, artstation",
	"    /imagine aisle view of the festival street market in AlUla, many booths, seating areas, natural materials, cinematic shot",
	"    /imagine japanese temple, sakura, detailed oil painting, by Mateusz Urbanowicz",
	"    /imagine a stegosaurus drawn by John Singer Sargent",
	"    /imagine a mysterious forest with many fireflies, trees with large roots covered in moss, green vegetation, Studio Ghibli animation style, Japanese animation film background,",
	"    /imagine the universe in our ancestors eyes",
	"    /imagine The inside of a gothic cathedral that looks like a tropical alien utopian jungle rainforest, dramatic cinematic lighting",
	"    /imagine A hero stands alone, artstation, highly detailed, cinematic",
	"    /imagine symmetric texture repetition on a tree on a beautiful mountain landscape",
	"    /imagine midcentury luchador mask, risograph",
	"    /imagine ultra detailed line drawing, black and white and red, pen and ink, high tech cyberpunk geisha with headphones and sunglasses and VR goggles in style of Shohei Otomo",
	"    /imagine interior of master bedroom in victorian mansion, window, dan mindel cinematography, 35mm, movie scene, pitch black, realistic lighting, perspective shots, moody atmosphere, light coming from outside, HDRI",
	"    /imagine the alien robot queen holding a party at the dome castle in HQ Cloud City during a technicolor sunset",
	"    /imagine corporate memphis style, mural, pride month, white background, vector, characters waving pride flags, celebration",
	"    /imagine abstract painting of coral reef",
	"    /imagine a calico cat taking a nap on a kiwi",
	"    /imagine Dreamy landscape depiction inspired by the works of Katsushika Hokusai, trending on artstation",
	"    /imagine garden bridge over swan pond monet garden lillies and hanging trees art",
	"    /imagine green dragon roosting above its lair in the ruins of a fantasy medieval city",
	"    /imagine rainwater flowing through a complex system of ancient stone pipes and a gargoyle watching",
	"    /imagine butterflies flit in a sunlit field. Hiroshige Japanese woodblock print.",
	"    /imagine hourglass heart, liquid, grand canyon background, fleeting, ephemerality of time",
	"    /imagine miniature watermelon delicately balanced on fingertip",
	"    /imagine a phone held extremely close against an xray of a skeleton sitting on a sofa, side by side view",
	"    /imagine eclipse in a tiny keychain bottle, dangling around a walking woman's purse, dynamic pose, macro photography",
	"    /imagine peaceful prehistoric marine lagaxy life, adventure, bold outlines, bold colors, psychedelic swirls patterns",
	"    /imagine kid's back, low angle, staring up at mobius spaceship landing in ancient china",
	"    /imagine Jupiter sitting on a chair on Saturn",
	"    /imagine marble sculpture of an orange, museum gallery, exhibit",
	"    /imagine dancing female astronaut exploring a floating food planet, bold colors, bold outlines, tshirt design",
	"    /imagine dead tree and castle shaped like the silhouette of a skull, negative space",
	"    /imagine cute little acorn doll with glasses in the forest, tilt shift, intricate details, 8k, photoshoot, contrast, studio lighting",
	"    /imagine dolphin submarine pod flying in space, saturn background, bold outlines",
	"    /imagine zebra strips manga portraits",
	"    /imagine an illustration of a wooden magic wand with an aura of void around it, stars glitter subtly around it, closeup, fantasy card game art trending on artstation concept art by Jason Chan",
]

## "GAI" figlet banner (figlet's standard font) drawn at the eye of the vortex.
const LOGO_LINES: Array[String] = [
	"   ____        _      ___ ",
	"  / ___|      / \\    |_ _|",
	" | |  _      / _ \\    | | ",
	" | |_| |    / ___ \\   | | ",
	"  \\____|   /_/   \\_\\ |___|",
]

static var wordmark_bold_cache: Font

var surface: ColorRect
var vortex_material: ShaderMaterial
var wall_viewport: SubViewport
var wall_rows: Array[WallRowPainter] = []
var logo_viewport: SubViewport
var logo_painter: WordmarkPainter
var logo_bold_viewport: SubViewport
var logo_bold_painter: WordmarkPainter
var logo_mask_texture: ImageTexture
var elapsed_ms: float = 0.0
var presentation_size := Vector2i.ZERO
## Finished sentences of this run, one per wall row. Rows the run's words do not reach yet keep the
## built-in /imagine prompts, so the wall is never empty.
var wall_sentences: Array[String] = []
var wall_write_index: int = 0
## Streamed answer text waiting to be cut into sentences, and finished sentences waiting for a slot.
var sentence_buffer: String = ""
var pending_sentences: Array[String] = []
var sentence_timer: float = 0.0


## One row of the prompt wall, clipped to its own character cell. The shader copies one cell band
## per output character, so a neighbour's descenders must never bleed into that band.
##
## Glyphs are placed one cell at a time: a monospace advance is fractional (12.59 px at size 21),
## so a whole row drawn as one string drifts against the grid the shader samples.
class WallRowPainter extends Control:
	var line: String
	var font: Font
	var font_size: int
	var cell_width: float
	var column_count: int
	var ink_color: Color

	func _draw() -> void:
		for column in range(mini(line.length(), column_count)):
			var glyph := line[column]
			if glyph == " ":
				continue
			draw_cell_glyph(glyph, Vector2(float(column) * cell_width, size.y))
		pass

	## A monospace cell cannot hold a full-width glyph (CJK falls back to Noto Sans SC), so a wide
	## glyph is squeezed into its cell instead of bleeding over the neighbour the shader samples.
	func draw_cell_glyph(glyph: String, cell_origin: Vector2) -> void:
		if glyph.unicode_at(0) < 128:
			draw_char(font, cell_origin, glyph, font_size, ink_color)
			return
		var advance := font.get_char_size(glyph.unicode_at(0), font_size).x
		if advance <= cell_width * 1.05:
			draw_char(font, cell_origin, glyph, font_size, ink_color)
			return
		draw_set_transform(cell_origin, 0.0, Vector2(cell_width / advance, 1.0))
		draw_char(font, Vector2.ZERO, glyph, font_size, ink_color)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		pass


## One wordmark layer (regular or bold), cell-aligned with the wall and padded by one cell so the
## banner's strokes never reach the texture edge. Rows are deliberately not clipped: a figlet
## banner draws its underscores and pipes across the cell bands, exactly like the site's canvas.
class WordmarkPainter extends Control:
	var lines: Array[String]
	var font: Font
	var font_size: int
	var cell_width: float
	var padding_cells: int
	var ink_color: Color

	func _draw() -> void:
		var row_height := float(font_size)
		for row in range(lines.size()):
			var line := lines[row]
			var baseline := float(padding_cells + row + 1) * row_height
			for column in range(line.length()):
				var glyph := line[column]
				if glyph == " ":
					continue
				draw_char(font, Vector2(float(padding_cells + column) * cell_width, baseline), glyph, font_size, ink_color)
		pass


func _ready() -> void:
	super._ready()
	surface = ColorRect.new()
	surface.name = "PromptVortexSurface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vortex_material = ShaderMaterial.new()
	vortex_material.shader = VORTEX_SHADER
	surface.material = vortex_material
	add_child(surface)
	build_textures()
	rebuild_presentation()
	sync_theme_palette()
	pass


func on_theme_changed() -> void:
	sync_theme_palette()
	pass


func on_theme_color_changed() -> void:
	sync_theme_palette()
	pass


func fade_in_seconds() -> float:
	return 0.6


func fade_out_seconds() -> float:
	return 0.6


## Tool calls and reasoning stream nothing on the content channel, so the wall only ever moves with
## the words the run writes — never with tool traffic.
func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or stream_kind != OpenAiClient.STREAM_KIND_CONTENT:
		return
	collect_sentences(chunk)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	flush_sentence_buffer()
	pass


func on_agent_start(_session_id: int) -> void:
	reset_vortex()
	rebuild_presentation()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	if presentation_size != Vector2i(roundi(size.x), roundi(size.y)):
		rebuild_presentation()
	pump_transcript(delta)
	advance(delta)
	pass


## Advances the animation clock. The vortex never stops spinning, the wordmark fade does settle.
func advance(delta: float) -> void:
	elapsed_ms += maxf(delta, 0.0) * 1000.0
	apply_shader_state()
	pass


func reset_vortex() -> void:
	elapsed_ms = 0.0
	sentence_timer = 0.0
	sentence_buffer = ""
	pending_sentences.clear()
	apply_shader_state()
	pass


## Cuts streamed answer text into finished sentences with [ChatEntryCursor.parse_sentence], so the
## wall never shows half a sentence and an unfinished tail simply waits for the next chunk.
func collect_sentences(chunk: String) -> void:
	sentence_buffer += chunk
	while pending_sentences.size() < MAX_PENDING_SENTENCES:
		var parse := ChatEntryCursor.parse_sentence(sentence_buffer, 0)
		if parse.text.is_empty():
			break
		pending_sentences.append(parse.text)
		sentence_buffer = sentence_buffer.substr(parse.next_index)
	if sentence_buffer.length() > MAX_SENTENCE_BUFFER:
		sentence_buffer = sentence_buffer.substr(sentence_buffer.length() - MAX_SENTENCE_BUFFER)
	pass


## The last sentence of a message has no terminator yet; it still belongs on the wall.
func flush_sentence_buffer() -> void:
	var tail := sentence_buffer.strip_edges()
	sentence_buffer = ""
	if StringUtils.is_blank(tail) or pending_sentences.size() >= MAX_PENDING_SENTENCES:
		return
	pending_sentences.append(tail)
	pass


## Moves at most one queued sentence onto the wall per tick, so the swirl advances steadily.
func pump_transcript(delta: float) -> void:
	sentence_timer += maxf(delta, 0.0)
	if sentence_timer < SENTENCE_INTERVAL_SECONDS or pending_sentences.is_empty():
		return
	sentence_timer = 0.0
	var sentence: String = pending_sentences.pop_front()
	if not append_wall_sentence(sentence):
		return
	refresh_wall_rows()
	pass


## Adds one sentence to the wall: rows fill from the top first, then the newest sentence overwrites
## the oldest row in place, so a sentence only ever changes a single row.
func append_wall_sentence(sentence: String) -> bool:
	var line := sentence.replace("\n", " ").replace("\t", " ").strip_edges()
	if StringUtils.is_blank(line):
		return false
	if wall_sentences.size() < ART_LINES.size():
		wall_sentences.append(line)
		return true
	wall_sentences[wall_write_index] = line
	wall_write_index = (wall_write_index + 1) % wall_sentences.size()
	return true


## Text of one wall row: the run's own sentences first, the built-in prompts below them.
func wall_line(row_index: int) -> String:
	if row_index >= 0 and row_index < wall_sentences.size():
		return wall_sentences[row_index]
	return ART_LINES[row_index % ART_LINES.size()]


## Re-records the rows the transcripts moved on.
func refresh_wall_rows() -> void:
	for index in range(wall_rows.size()):
		var row := wall_rows[index]
		var line := wall_line(index)
		if row.line == line:
			continue
		row.line = line
		row.queue_redraw()
	arm_render_targets()
	pass


func apply_shader_state() -> void:
	if vortex_material == null:
		return
	vortex_material.set_shader_parameter("elapsed_ms", elapsed_ms)
	vortex_material.set_shader_parameter("logo_fade", logo_fade_for(elapsed_ms))
	pass


func build_textures() -> void:
	wall_viewport = create_viewport("PromptVortexWall", true)

	logo_viewport = create_viewport("PromptVortexWordmark", true)
	logo_painter = WordmarkPainter.new()
	logo_painter.name = "Wordmark"
	logo_viewport.add_child(logo_painter)

	logo_bold_viewport = create_viewport("PromptVortexWordmarkBold", true)
	logo_bold_painter = WordmarkPainter.new()
	logo_bold_painter.name = "WordmarkBold"
	logo_bold_viewport.add_child(logo_bold_painter)

	logo_mask_texture = ImageTexture.create_from_image(logo_mask_image())
	pass


func create_viewport(node_name: String, transparent: bool) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = node_name
	viewport.disable_3d = true
	viewport.transparent_bg = transparent
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	return viewport


## Lays the character grid out for the current surface size and re-renders the three textures.
func rebuild_presentation() -> void:
	if surface == null or size.x < MIN_PRESENTATION_SIZE or size.y < MIN_PRESENTATION_SIZE:
		return
	var resolution := Vector2i(roundi(size.x), roundi(size.y))
	var font := Fonts.code()
	var layout := wall_layout(resolution, font)
	var columns: int = layout["columns"]
	var rows: int = layout["rows"]
	var font_size: int = layout["font_size"]
	var cell_width: float = layout["cell_width"]
	var top: int = layout["top"]

	var wall_size := Vector2i(maxi(1, roundi(float(columns) * cell_width)), rows * font_size)
	wall_viewport.size = wall_size
	rebuild_wall_rows(font, font_size, cell_width, columns, wall_size)

	var logo_cells := logo_cell_count()
	var logo_origin := logo_origin_cell(columns, rows)
	var logo_size := Vector2i(maxi(1, roundi(float(logo_cells.x) * cell_width)), logo_cells.y * font_size)
	configure_wordmark(logo_painter, font, font_size, cell_width, logo_size)
	configure_wordmark(logo_bold_painter, wordmark_bold_font(), font_size, cell_width, logo_size)
	logo_viewport.size = logo_size
	logo_bold_viewport.size = logo_size

	vortex_material.set_shader_parameter("wall_texture", wall_viewport.get_texture())
	vortex_material.set_shader_parameter("logo_texture", logo_viewport.get_texture())
	vortex_material.set_shader_parameter("logo_bold_texture", logo_bold_viewport.get_texture())
	vortex_material.set_shader_parameter("logo_mask", logo_mask_texture)
	vortex_material.set_shader_parameter("screen_px", Vector2(resolution))
	vortex_material.set_shader_parameter("row_count", float(rows))
	vortex_material.set_shader_parameter("column_count", float(columns))
	vortex_material.set_shader_parameter("cell_px", Vector2(cell_width, float(font_size)))
	vortex_material.set_shader_parameter("text_top_px", float(top))
	vortex_material.set_shader_parameter("logo_origin_cell", Vector2(logo_origin))
	vortex_material.set_shader_parameter("logo_cell_count", Vector2(logo_cells))
	vortex_material.set_shader_parameter("logo_size_px", Vector2(logo_size))
	vortex_material.set_shader_parameter("ink_color", TEXT_COLOR)
	sync_theme_palette()
	presentation_size = resolution
	arm_render_targets()
	apply_shader_state()
	pass


## Keep the central GAI wordmark legible on light surfaces while following the user's accent color.
## [method VisualColor.appearance_color] turns bright accent colors into readable ink on light themes.
func sync_theme_palette() -> void:
	if vortex_material == null:
		return
	var logo_color := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	vortex_material.set_shader_parameter("logo_color", logo_color)
	pass


## One clipping row per prompt line, each exactly one character cell tall.
func rebuild_wall_rows(font: Font, font_size: int, cell_width: float, columns: int, wall_size: Vector2i) -> void:
	for row: WallRowPainter in wall_rows:
		wall_viewport.remove_child(row)
		row.queue_free()
	wall_rows.clear()
	for index in range(ART_LINES.size()):
		var row := WallRowPainter.new()
		row.name = "Row%d" % index
		row.line = wall_line(index)
		row.font = font
		row.font_size = font_size
		row.cell_width = cell_width
		row.column_count = columns
		row.ink_color = COVERAGE_COLOR
		row.clip_contents = true
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.position = Vector2(0.0, float(index) * float(font_size))
		row.size = Vector2(float(wall_size.x), float(font_size))
		wall_viewport.add_child(row)
		wall_rows.append(row)
	pass


func configure_wordmark(painter: WordmarkPainter, font: Font, font_size: int, cell_width: float, texture_size: Vector2i) -> void:
	painter.lines = LOGO_LINES
	painter.font = font
	painter.font_size = font_size
	painter.cell_width = cell_width
	painter.padding_cells = LOGO_PADDING_CELLS
	painter.ink_color = COVERAGE_COLOR
	painter.size = Vector2(texture_size)
	painter.queue_redraw()
	pass


func arm_render_targets() -> void:
	for viewport: SubViewport in [wall_viewport, logo_viewport, logo_bold_viewport]:
		if viewport == null:
			continue
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


## Character grid metrics for one resolution, mirroring the site's dense path.
static func wall_layout(resolution: Vector2i, font: Font) -> Dictionary:
	var rows := ART_LINES.size()
	var cell := floori(float(resolution.y) / float(rows))
	var font_size := maxi(1, roundi(float(cell) * CELL_FONT_RATIO))
	# The monospace advance is fractional (12.59 px at size 21), so measure a run of glyphs.
	var cell_width := maxf(font.get_string_size("M".repeat(ADVANCE_SAMPLE_COLUMNS), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / float(ADVANCE_SAMPLE_COLUMNS), 1.0)
	var columns := maxi(1, floori(float(resolution.x) / cell_width))
	var top := roundi(float(resolution.y - rows * font_size) * 0.5)
	return {"columns": columns, "rows": rows, "font_size": font_size, "cell_width": cell_width, "top": top}


## Top-left cell of the padded wordmark texture; the banner is centred on the character grid.
static func logo_origin_cell(columns: int, rows: int) -> Vector2i:
	var origin_x := maxi(0, roundi(float(columns - LOGO_LINES[0].length()) * 0.5)) - LOGO_PADDING_CELLS
	var origin_y := roundi(float(rows - LOGO_LINES.size()) * 0.5) - LOGO_PADDING_CELLS
	return Vector2i(origin_x, origin_y)


static func logo_cell_count() -> Vector2i:
	return Vector2i(LOGO_LINES[0].length() + LOGO_PADDING_CELLS * 2, LOGO_LINES.size() + LOGO_PADDING_CELLS * 2)


## Per-cell mask of the cells where the banner replaces the swirling character: every stroke cell
## and its horizontal neighbours, so the gaps inside the wordmark stay clear instead of noisy.
static func logo_mask_image() -> Image:
	var cells := logo_cell_count()
	var image := Image.create_empty(cells.x, cells.y, false, Image.FORMAT_R8)
	image.fill(Color(0.0, 0.0, 0.0))
	for row in range(LOGO_LINES.size()):
		var line := LOGO_LINES[row]
		for column in range(line.length()):
			if wordmark_cell_replaced(line, column):
				image.set_pixel(column + LOGO_PADDING_CELLS, row + LOGO_PADDING_CELLS, Color(1.0, 1.0, 1.0))
	return image


static func wordmark_cell_replaced(line: String, column: int) -> bool:
	if line.unicode_at(column) != 32:
		return true
	if column > 0 and line.unicode_at(column - 1) != 32:
		return true
	return column < line.length() - 1 and line.unicode_at(column + 1) != 32


## The wordmark rises out of the swirl over the first two seconds: easeOutQuad on a clamped ramp.
static func logo_fade_for(time_ms: float) -> float:
	var progress := clampf(time_ms * LOGO_FADE_PER_MS, 0.0, 1.0)
	return 1.0 - (1.0 - progress) * (1.0 - progress)


static func wordmark_bold_font() -> Font:
	if wordmark_bold_cache == null:
		var variation := FontVariation.new()
		variation.base_font = Fonts.code()
		variation.variation_embolden = WORDMARK_EMBOLDEN
		wordmark_bold_cache = variation
	return wordmark_bold_cache
