class_name AsciiCloudBanner
extends VisualEffect

## Full-screen GPU ASCII cloud inspired by statico/cool-web-fx. The CPU only updates four
## uniforms; cell layout, concentric arcs, travelling wave, shimmer and glyph strokes are
## evaluated per pixel in [AsciiCloudBanner.gdshader], avoiding per-frame strings and font shaping.

const CLOUD_SHADER: Shader = preload("res://agent/views/visuals/ascii_cloud_banner/AsciiCloudBanner.gdshader")
const RAMP := " .:-=+xX#8@"
const ATLAS_FONT_SIZE := 20
const ATLAS_CELL_SIZE := Vector2i(24, 28)
const ATLAS_COLUMNS := 16
const ATLAS_ROWS := 16
const MAX_GLYPHS := ATLAS_COLUMNS * ATLAS_ROWS
const MAX_DISPLAY_CHARACTERS := 512
const MONO_FONT_NAMES: Array[String] = ["JetBrains Mono", "Cascadia Mono", "Consolas", "SF Mono", "Menlo", "DejaVu Sans Mono", "monospace"]

var surface: ColorRect
var cloud_material: ShaderMaterial
var atlas_font: Font
var atlas_image: Image
var atlas_texture: ImageTexture
var text_image: Image
var text_map_texture: ImageTexture
var pending_glyphs := PackedStringArray()
var font_page_cache: Dictionary = {}
var display_text := "..."
var glyph_slots: Dictionary[String, int] = {" ": 0}
var glyph_characters := PackedStringArray([" "])
var grid_columns := 0.0
var active_session_id := 0
var run_entry_start := 0
var answer_dirty := false
var elapsed := 0.0
var event_energy := 0.0
var completion_fade := 1.0


func _ready() -> void:
	super._ready()
	cloud_material = ShaderMaterial.new()
	cloud_material.shader = CLOUD_SHADER
	build_glyph_atlas()
	rebuild_text_assets()
	surface = ColorRect.new()
	surface.name = "AsciiCloudShaderSurface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.material = cloud_material
	add_child(surface)
	update_resolution()
	update_theme_presentation()
	apply_shader_state()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_theme_color_changed() -> void:
	update_theme_presentation()
	pass


func on_resized() -> void:
	update_resolution()
	pass


func build_glyph_atlas() -> void:
	atlas_font = SystemFont.new()
	atlas_font.font_names = PackedStringArray(MONO_FONT_NAMES)
	atlas_font.fallbacks = [Fonts.regular()]
	atlas_image = Image.create_empty(ATLAS_CELL_SIZE.x * ATLAS_COLUMNS, ATLAS_CELL_SIZE.y * ATLAS_ROWS, false, Image.FORMAT_RGBA8)
	atlas_texture = ImageTexture.create_from_image(atlas_image)
	cloud_material.set_shader_parameter("glyph_atlas", atlas_texture)
	cloud_material.set_shader_parameter("atlas_size", Vector2(atlas_image.get_size()))
	cloud_material.set_shader_parameter("atlas_cell_size", Vector2(ATLAS_CELL_SIZE))
	pass


func ingest_sentence(sentence: String, rebuild: bool = true) -> void:
	var normalized := sentence.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if normalized.is_empty():
		return
	display_text = (display_text + " " + normalized).right(MAX_DISPLAY_CHARACTERS)
	if rebuild:
		rebuild_text_assets()
	pass


## The shared cursor already holds the persisted agent body, including the tail that is not a
## finished sentence yet. Repeating that text is what fills the cloud.
func apply_latest_answer() -> void:
	answer_dirty = false
	var answer := ChatEntryCursor.latest_entry_text(active_session_id, run_entry_start, ChatEntry.KIND_AGENT)
	if StringUtils.is_blank(answer):
		return
	var normalized := answer.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(MAX_DISPLAY_CHARACTERS)
	if normalized == display_text:
		return
	display_text = normalized
	rebuild_text_assets()
	pass


func rebuild_text_assets() -> void:
	if cloud_material == null or atlas_image == null:
		return
	var source := display_text if not display_text.is_empty() else "."
	if text_image == null:
		text_image = Image.create_empty(MAX_DISPLAY_CHARACTERS, 1, false, Image.FORMAT_R8)
	for index in range(MAX_DISPLAY_CHARACTERS):
		var character := source.substr(index % source.length(), 1)
		queue_glyph(character)
		var slot: int = int(glyph_slots.get(character, 0))
		text_image.set_pixel(index, 0, Color(float(slot) / 255.0, 0.0, 0.0))
	if text_map_texture == null:
		text_map_texture = ImageTexture.create_from_image(text_image)
	else:
		text_map_texture.update(text_image)
	cloud_material.set_shader_parameter("text_map", text_map_texture)
	cloud_material.set_shader_parameter("text_length", float(MAX_DISPLAY_CHARACTERS))
	pass


func queue_glyph(character: String) -> void:
	if glyph_slots.has(character) or glyph_characters.size() >= MAX_GLYPHS or character.strip_edges().is_empty():
		return
	glyph_slots[character] = glyph_characters.size()
	glyph_characters.append(character)
	pending_glyphs.append(character)
	pass


## Copy one already-rasterized font glyph into the atlas. A refresh must not redraw the whole set.
func rasterize_one_glyph() -> void:
	if pending_glyphs.is_empty() or atlas_image == null or atlas_font == null:
		return
	var character := pending_glyphs[0]
	pending_glyphs = pending_glyphs.slice(1)
	var code := character.unicode_at(0)
	var face := atlas_font
	if not face.has_char(code):
		for fallback in atlas_font.fallbacks:
			if fallback is Font and (fallback as Font).has_char(code):
				face = fallback
				break
	face.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, ATLAS_FONT_SIZE)
	var text_server := TextServerManager.get_primary_interface()
	var font_size := Vector2i(ATLAS_FONT_SIZE, 0)
	var font_rid := RID()
	var glyph := 0
	var texture_index := -1
	for rid in face.get_rids():
		var candidate := text_server.font_get_glyph_index(rid, ATLAS_FONT_SIZE, code, 0)
		text_server.font_render_glyph(rid, font_size, candidate)
		var page_index := text_server.font_get_glyph_texture_idx(rid, font_size, candidate)
		if page_index < 0:
			continue
		font_rid = rid
		glyph = candidate
		texture_index = page_index
		break
	if texture_index < 0:
		return
	var page := font_page(text_server, font_rid, font_size, texture_index)
	if page == null:
		return
	var uv: Rect2 = text_server.font_get_glyph_uv_rect(font_rid, font_size, glyph)
	var src_rect := Rect2i(Vector2i(uv.position), Vector2i(ceili(uv.size.x), ceili(uv.size.y)))
	src_rect = src_rect.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
	if src_rect.size.x <= 0 or src_rect.size.y <= 0:
		return
	var slot: int = int(glyph_slots[character])
	var origin := Vector2i((slot % ATLAS_COLUMNS) * ATLAS_CELL_SIZE.x, (slot / ATLAS_COLUMNS) * ATLAS_CELL_SIZE.y)
	var dest := origin + Vector2i((ATLAS_CELL_SIZE.x - src_rect.size.x) / 2, (ATLAS_CELL_SIZE.y - src_rect.size.y) / 2)
	atlas_image.blit_rect(page, src_rect, dest)
	atlas_texture.update(atlas_image)
	pass


func font_page(text_server: TextServer, font_rid: RID, font_size: Vector2i, texture_index: int) -> Image:
	if texture_index < 0:
		return null
	var key := "%s:%s:%s" % [font_rid.get_id(), font_size, texture_index]
	if font_page_cache.has(key):
		return font_page_cache[key]
	var page: Image = text_server.font_get_texture_image(font_rid, font_size, texture_index)
	if page == null:
		return null
	if page.get_format() != Image.FORMAT_RGBA8:
		page.convert(Image.FORMAT_RGBA8)
	font_page_cache[key] = page
	return page


func update_resolution() -> void:
	if cloud_material == null or size.x < 2.0:
		return
	cloud_material.set_shader_parameter("resolution", size)
	var base_scale := clampf(minf(size.x / 120.0, size.y / 60.0), 12.0, 18.0) / 16.0
	var columns := maxf(floorf(size.x / (9.6 * base_scale)), 1.0)
	if grid_columns == 0.0 or absf(columns - grid_columns) >= 4.0:
		grid_columns = columns
		cloud_material.set_shader_parameter("grid_columns", grid_columns)
	pass


func update_theme_presentation() -> void:
	if cloud_material == null:
		return
	var accent := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	cloud_material.set_shader_parameter("ink_color", accent)
	cloud_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	event_energy = 0.7
	completion_fade = 1.0
	active_session_id = _session_id
	var session := AgentSessionStore.load_session(_session_id)
	run_entry_start = session.chat_entries.size() if session != null else 0
	display_text = "..."
	answer_dirty = false
	rebuild_text_assets()
	apply_shader_state()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	event_energy = 1.8 if StringUtils.is_not_blank(error_message) else 1.2
	if not is_inside_tree():
		apply_shader_state()
		return
	var tween := create_tween()
	tween.tween_method(set_completion_fade, 1.0, 0.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tween.finished
	pass


func set_completion_fade(value: float) -> void:
	completion_fade = value
	apply_shader_state()
	pass


func on_turn_start(_session_id: int) -> void:
	event_energy = maxf(event_energy, 0.85)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var gain := 0.12 if stream_kind == OpenAiClient.STREAM_KIND_REASONING else 0.07
	event_energy = minf(1.6, event_energy + gain + float(chunk.length()) / 900.0)
	if stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
		active_session_id = _session_id
		answer_dirty = true
	pass


func on_message_complete(session_id: int, _usage: OpenAiUsage) -> void:
	active_session_id = session_id
	apply_latest_answer()
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	event_energy = 1.6
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	rasterize_one_glyph()
	elapsed += delta
	if answer_dirty:
		apply_latest_answer()
	event_energy = move_toward(event_energy, 0.0, delta * 0.38)
	apply_shader_state()
	pass


func apply_shader_state() -> void:
	if cloud_material == null:
		return
	cloud_material.set_shader_parameter("elapsed", elapsed)
	cloud_material.set_shader_parameter("event_energy", event_energy)
	cloud_material.set_shader_parameter("completion_fade", completion_fade)
	pass
