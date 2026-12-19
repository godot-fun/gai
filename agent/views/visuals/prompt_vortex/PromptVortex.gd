class_name PromptVortex
extends VisualEffect

## A typographic vortex inspired by the Midjourney prompt wall (https://www.midjourney.com/home).
## Each sentence follows a logarithmic spiral into a quiet eye around the GAI wordmark.
## The shader moves the rows together with their glyphs, keeping the text intact as it turns.

const VORTEX_SHADER: Shader = preload("res://agent/views/visuals/prompt_vortex/PromptVortex.gdshader")

## Fixed-resolution source strips keep their shape through window resizes. One spare strip holds
## the outgoing sentence for the duration of a crossfade.
const STRIP_WIDTH := 2048
const STRIP_HEIGHT := 36
const FONT_SIZE := 26
const STRIP_PADDING := STRIP_HEIGHT
const LOGO_FADE_PER_MS := 0.0005
const SENTENCE_INTERVAL_SECONDS := 0.3
const MAX_MOTION_STEP := 1.0 / 20.0
const MAX_PENDING_SENTENCES := 48
const MAX_SENTENCE_BUFFER := 4000

## The original /imagine prompts fill the spiral until the run supplies its own text.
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

## A small, resolution-independent dot matrix in the eye of the vortex.
const LOGO_LINES: Array[String] = [
	"  #####    ###    ######",
	" ######   #####   ######",
	"##       ##   ##    ##  ",
	"##       ##   ##    ##  ",
	"##  ###  #######    ##  ",
	"##  ###  #######    ##  ",
	"##   ##  ##   ##    ##  ",
	" ######  ##   ##  ######",
	"  ####   ##   ##  ######",
]


## Shape full lines so fallback fonts keep their natural advances, including full-width CJK.
## The draw list is cached between sentence arrivals. Only the new line needs shaping.
class WallPainter extends Control:
	var lines: Array[TextLine] = []

	func set_line(index: int, text: String) -> float:
		var line := TextLine.new()
		line.add_string(text.strip_edges(), Fonts.code(), FONT_SIZE)
		line.width = STRIP_WIDTH - 2 * STRIP_PADDING
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lines[index] = line
		return minf(line.get_size().x + 2 * STRIP_PADDING, STRIP_WIDTH)

	func _draw() -> void:
		for index in lines.size():
			var line := lines[index]
			if line == null:
				continue
			var top := index * STRIP_HEIGHT + roundf((STRIP_HEIGHT - line.get_size().y) * 0.5)
			line.draw(get_canvas_item(), Vector2(STRIP_PADDING, top), Color.WHITE)
		pass


var surface: ColorRect
var vortex_material: ShaderMaterial
var wall_viewport: SubViewport
var wall_painter: WallPainter
var logo_mask_texture: ImageTexture
## Each entry stores the repeat width in pixels and the arrival time in seconds (-1 for a seed).
var row_info := PackedVector2Array()
var elapsed_ms := 0.0
var wall_sentences: Array[String] = []
var wall_write_index := 0
var sentence_buffers: Dictionary[int, String] = {}
var pending_sentences: Array[String] = []
var sentence_timer := 0.0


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
	on_resized()
	sync_theme_palette()
	apply_shader_state()
	pass


func on_resized() -> void:
	if vortex_material != null:
		vortex_material.set_shader_parameter("screen_px", size.max(Vector2.ONE))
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


## Each session keeps its own unfinished sentence. Scan only the new delta, since a long
## code block may go hundreds of updates without a single sentence ending.
func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or stream_kind != OpenAiClient.STREAM_KIND_CONTENT:
		return
	var tail: String = sentence_buffers.get(session_id, "")
	var start := 0
	for index in chunk.length():
		if not StringUtils.SENTENCE_ENDINGS.contains(chunk[index]):
			continue
		queue_sentence(tail + chunk.substr(start, index - start + 1))
		tail = ""
		start = index + 1
	sentence_buffers[session_id] = (tail + chunk.substr(start)).right(MAX_SENTENCE_BUFFER)
	pass


func on_message_complete(session_id: int, _usage: OpenAiUsage) -> void:
	queue_sentence(sentence_buffers.get(session_id, ""))
	sentence_buffers.erase(session_id)
	pass


func on_session_detached(session_id: int) -> void:
	sentence_buffers.erase(session_id)
	pass


func on_agent_start(_session_id: int) -> void:
	reset_vortex()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	var step := clampf(delta, 0.0, MAX_MOTION_STEP)
	advance(step)
	pump_transcript(step)
	pass


func advance(delta: float) -> void:
	elapsed_ms += maxf(delta, 0.0) * 1000.0
	apply_shader_state()
	pass


func reset_vortex() -> void:
	elapsed_ms = 0.0
	sentence_timer = 0.0
	sentence_buffers.clear()
	pending_sentences.clear()
	wall_write_index = 0
	if not wall_sentences.is_empty():
		wall_sentences.clear()
		if wall_painter != null:
			seed_wall()
	apply_shader_state()
	pass


## Keep the most recent answers visible if the model writes faster than the wall can update.
func queue_sentence(text: String) -> void:
	var sentence := text.strip_edges()
	if sentence.is_empty():
		return
	if pending_sentences.size() >= MAX_PENDING_SENTENCES:
		pending_sentences.pop_front()
	pending_sentences.append(sentence.left(MAX_SENTENCE_BUFFER))
	pass


## One swap at a time lets a single spare strip cover even a burst of new sentences.
func pump_transcript(delta: float) -> void:
	sentence_timer += maxf(delta, 0.0)
	if sentence_timer < SENTENCE_INTERVAL_SECONDS or pending_sentences.is_empty():
		return
	sentence_timer = 0.0
	append_wall_sentence(pending_sentences.pop_front())
	pass


func append_wall_sentence(sentence: String) -> bool:
	var line := sentence.replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	if StringUtils.is_blank(line):
		return false
	var index := wall_sentences.size()
	if index < ART_LINES.size():
		wall_sentences.append(line)
	else:
		index = wall_write_index
		wall_sentences[index] = line
		wall_write_index = (index + 1) % wall_sentences.size()
	if wall_painter != null:
		var spare := ART_LINES.size()
		wall_painter.lines[spare] = wall_painter.lines[index]
		row_info[spare] = row_info[index]
		row_info[index] = Vector2(wall_painter.set_line(index, line), elapsed_ms * 0.001)
		refresh_wall()
	return true


func wall_line(row_index: int) -> String:
	if row_index >= 0 and row_index < wall_sentences.size():
		return wall_sentences[row_index]
	return ART_LINES[row_index % ART_LINES.size()]


func apply_shader_state() -> void:
	if vortex_material == null:
		return
	vortex_material.set_shader_parameter("elapsed_ms", elapsed_ms)
	vortex_material.set_shader_parameter("logo_fade", logo_fade_for(elapsed_ms))
	pass


func build_textures() -> void:
	var strips := ART_LINES.size() + 1
	wall_viewport = SubViewport.new()
	wall_viewport.name = "PromptVortexWall"
	wall_viewport.disable_3d = true
	wall_viewport.transparent_bg = true
	wall_viewport.size = Vector2i(STRIP_WIDTH, strips * STRIP_HEIGHT)
	add_child(wall_viewport)
	wall_painter = WallPainter.new()
	wall_painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wall_painter.size = Vector2(wall_viewport.size)
	wall_painter.lines.resize(strips)
	wall_viewport.add_child(wall_painter)
	row_info.resize(strips)
	seed_wall()
	logo_mask_texture = ImageTexture.create_from_image(logo_mask_image())
	vortex_material.set_shader_parameter("wall_texture", wall_viewport.get_texture())
	vortex_material.set_shader_parameter("logo_mask", logo_mask_texture)
	vortex_material.set_shader_parameter("swap_seconds", SENTENCE_INTERVAL_SECONDS)
	pass


func seed_wall() -> void:
	for index in ART_LINES.size():
		row_info[index] = Vector2(wall_painter.set_line(index, wall_line(index)), -1.0)
	wall_painter.lines[ART_LINES.size()] = null
	row_info[ART_LINES.size()] = Vector2.ZERO
	refresh_wall()
	pass


func refresh_wall() -> void:
	vortex_material.set_shader_parameter("row_info", row_info)
	wall_painter.queue_redraw()
	wall_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func sync_theme_palette() -> void:
	if vortex_material == null:
		return
	var accent := ThemeColor.accent_theme_color()
	var direction := 1.0 if accent.h > 0.4 and accent.h < 0.71 else -1.0
	vortex_material.set_shader_parameter("ink_color", VisualColor.appearance_color(accent, 0.218 * direction, 0.65, 0.98))
	vortex_material.set_shader_parameter("body_color", VisualColor.appearance_color(accent, 0.113 * direction, 0.90))
	vortex_material.set_shader_parameter("logo_color", VisualColor.appearance_color(accent))
	vortex_material.set_shader_parameter("peak_color", Colors.primary_text)
	vortex_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	pass


static func logo_mask_image() -> Image:
	var image := Image.create_empty(LOGO_LINES[0].length(), LOGO_LINES.size(), false, Image.FORMAT_R8)
	image.fill(Color.BLACK)
	for row in LOGO_LINES.size():
		for column in LOGO_LINES[row].length():
			if LOGO_LINES[row][column] == "#":
				image.set_pixel(column, row, Color.WHITE)
	return image


## Ease the wordmark in over the first two seconds.
static func logo_fade_for(time_ms: float) -> float:
	var progress := clampf(time_ms * LOGO_FADE_PER_MS, 0.0, 1.0)
	return 1.0 - (1.0 - progress) * (1.0 - progress)
