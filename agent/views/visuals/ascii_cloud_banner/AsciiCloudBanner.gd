class_name AsciiCloudBanner
extends VisualEffect

## Flowing ASCII waves inspired by statico/cool-web-fx. Only new characters need CPU rasterization.
## The shader combines the running answer with a permanent density ramp.

const CLOUD_SHADER: Shader = preload("res://agent/views/visuals/ascii_cloud_banner/AsciiCloudBanner.gdshader")
const RAMP := " .:-=+xX#8@"
const ATLAS_FONT_SIZE := 20
const ATLAS_CELL_SIZE := Vector2i(24, 28)
const ATLAS_COLUMNS := 24
const ATLAS_ROWS := 24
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
var ready_slots := 1 # Slot zero is transparent.
var completion_tween: Tween
var display_text := ""
var text_offset := 0
var glyph_slots: Dictionary[String, int] = {" ": 0}
var glyph_characters := PackedStringArray([" "])
var pulse_start := -10.0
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
	for character in RAMP:
		queue_glyph(character)
	rasterize_batch(RAMP.length())
	cloud_material.set_shader_parameter("ramp_size", float(RAMP.length()))
	pass


func ingest_sentence(sentence: String, rebuild: bool = true) -> void:
	var normalized := sentence.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	if normalized.is_empty():
		return
	var combined := (display_text + " " + normalized).strip_edges()
	text_offset = (text_offset + maxi(0, combined.length() - MAX_DISPLAY_CHARACTERS)) % MAX_DISPLAY_CHARACTERS
	display_text = combined.right(MAX_DISPLAY_CHARACTERS)
	if rebuild:
		rebuild_text_assets()
	pass


## The shared cursor includes the unfinished tail of the streamed answer.
func apply_latest_answer() -> void:
	answer_dirty = false
	var answer := ChatEntryCursor.latest_entry_text(active_session_id, run_entry_start, ChatEntry.KIND_AGENT)
	if StringUtils.is_blank(answer):
		return
	update_answer(answer.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges())
	pass


## Keep the last window in a ring. Appending one character replaces only the oldest cell.
func update_answer(answer: String) -> void:
	var tail := answer.right(MAX_DISPLAY_CHARACTERS)
	var offset := maxi(0, answer.length() - MAX_DISPLAY_CHARACTERS) % MAX_DISPLAY_CHARACTERS
	if tail == display_text and offset == text_offset:
		return
	display_text = tail
	text_offset = offset
	rebuild_text_assets()
	pass


func rebuild_text_assets() -> void:
	if cloud_material == null or atlas_image == null:
		return
	var length := mini(display_text.length(), MAX_DISPLAY_CHARACTERS)
	if text_image == null:
		text_image = Image.create_empty(MAX_DISPLAY_CHARACTERS, 1, false, Image.FORMAT_RGF)
	if length == 0:
		text_image.fill(Color(-1.0, 0.0, 0.0))
	for character in display_text:
		if glyph_characters.size() == MAX_GLYPHS and not glyph_slots.has(character):
			compact_atlas()
		queue_glyph(character)
	for index in range(length):
		var character := display_text[index]
		var slot: int = glyph_slots.get(character, 0)
		var position_index := (text_offset + index) % MAX_DISPLAY_CHARACTERS
		# Red indexes the glyph, green timestamps its arrival for a brief crossfade.
		if text_image.get_pixel(position_index, 0).r != float(slot):
			text_image.set_pixel(position_index, 0, Color(float(slot), elapsed, 0.0))
	if text_map_texture == null:
		text_map_texture = ImageTexture.create_from_image(text_image)
	else:
		text_map_texture.update(text_image)
	cloud_material.set_shader_parameter("text_map", text_map_texture)
	cloud_material.set_shader_parameter("text_length", float(length))
	pass


func slot_origin(slot: int) -> Vector2i:
	return Vector2i(slot % ATLAS_COLUMNS, floori(float(slot) / ATLAS_COLUMNS)) * ATLAS_CELL_SIZE


## Preserve the ramp and any glyphs still in the live window. Retain slot order so
## pending characters stay together at the end, without re-rasterizing visible text.
func compact_atlas() -> void:
	var previous := atlas_image
	atlas_image = Image.create_empty(previous.get_width(), previous.get_height(), false, previous.get_format())
	var kept := PackedStringArray()
	var ready := 0
	for slot in glyph_characters.size():
		var character := glyph_characters[slot]
		if slot >= RAMP.length() and not display_text.contains(character):
			glyph_slots.erase(character)
			continue
		if slot < ready_slots:
			atlas_image.blit_rect(previous, Rect2i(slot_origin(slot), ATLAS_CELL_SIZE), slot_origin(kept.size()))
			ready += 1
		glyph_slots[character] = kept.size()
		kept.append(character)
	# Slot numbers changed, but the arrival time of each surviving letter did not.
	for index in MAX_DISPLAY_CHARACTERS:
		var entry := text_image.get_pixel(index, 0)
		if entry.r >= 0.0:
			entry.r = float(glyph_slots.get(glyph_characters[int(entry.r)], -1))
			text_image.set_pixel(index, 0, entry)
	glyph_characters = kept
	ready_slots = ready
	atlas_texture.update(atlas_image)
	cloud_material.set_shader_parameter("ready_slots", float(ready_slots))
	pass


func queue_glyph(character: String) -> void:
	if glyph_slots.has(character) or glyph_characters.size() >= MAX_GLYPHS or character.strip_edges().is_empty():
		return
	glyph_slots[character] = glyph_characters.size()
	glyph_characters.append(character)
	pass


## Upload once per batch, even when the first chunk contains many distinct characters.
func rasterize_batch(limit: int) -> void:
	if ready_slots >= glyph_characters.size():
		return
	for index in mini(limit, glyph_characters.size() - ready_slots):
		rasterize_one_glyph()
	atlas_texture.update(atlas_image)
	cloud_material.set_shader_parameter("ready_slots", float(ready_slots))
	pass


func rasterize_one_glyph() -> void:
	if ready_slots >= glyph_characters.size():
		return
	var slot := ready_slots
	var character := glyph_characters[slot]
	ready_slots += 1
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
		if candidate == 0:
			continue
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
	# Rendering a new glyph can change a previously read page.
	var page := text_server.font_get_texture_image(font_rid, font_size, texture_index)
	if page == null:
		return
	var uv: Rect2 = text_server.font_get_glyph_uv_rect(font_rid, font_size, glyph)
	var src_rect := Rect2i(Vector2i(uv.position), Vector2i(ceili(uv.size.x), ceili(uv.size.y)))
	src_rect = src_rect.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
	if src_rect.size.x <= 0 or src_rect.size.y <= 0:
		return
	var origin := slot_origin(slot)
	src_rect.size = src_rect.size.min(ATLAS_CELL_SIZE)
	var dest := origin + Vector2i(Vector2(ATLAS_CELL_SIZE - src_rect.size) * 0.5)
	if page.get_format() == Image.FORMAT_RGBA8:
		atlas_image.blit_rect(page, src_rect, dest)
	else:
		var tile := page.get_region(src_rect)
		tile.convert(Image.FORMAT_RGBA8)
		atlas_image.blit_rect(tile, Rect2i(Vector2i.ZERO, tile.get_size()), dest)
	pass


func update_resolution() -> void:
	if cloud_material == null or size.x < 2.0 or size.y < 2.0:
		return
	cloud_material.set_shader_parameter("resolution", size)
	pass


func update_theme_presentation() -> void:
	if cloud_material == null:
		return
	var base := ThemeColor.accent_theme_color()
	var accent := VisualColor.appearance_color(base)
	cloud_material.set_shader_parameter("ink_color", accent)
	cloud_material.set_shader_parameter("depth_color", VisualColor.appearance_color(base, 0.135, 0.71))
	cloud_material.set_shader_parameter("crest_color", VisualColor.appearance_color(base, 0.033, 0.46))
	cloud_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	pass


func on_agent_start(_session_id: int) -> void:
	if completion_tween != null and completion_tween.is_valid():
		completion_tween.kill()
	elapsed = 0.0
	pulse_start = 0.0
	event_energy = 0.7
	completion_fade = 1.0
	active_session_id = _session_id
	var session := AgentSessionStore.load_session(_session_id)
	run_entry_start = session.chat_entries.size() if session != null else 0
	display_text = ""
	text_offset = 0
	answer_dirty = false
	rebuild_text_assets()
	apply_shader_state()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	event_energy = 1.8 if StringUtils.is_not_blank(error_message) else 1.2
	if not is_inside_tree():
		apply_shader_state()
		return
	completion_tween = create_tween()
	completion_tween.tween_method(set_completion_fade, 1.0, 0.0, 0.58).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await completion_tween.finished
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
	pulse_start = elapsed
	event_energy = 1.6
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	if answer_dirty:
		apply_latest_answer()
	rasterize_batch(4)
	event_energy = move_toward(event_energy, 0.0, delta * 0.38)
	apply_shader_state()
	pass


func apply_shader_state() -> void:
	if cloud_material == null:
		return
	cloud_material.set_shader_parameter("elapsed", elapsed)
	cloud_material.set_shader_parameter("pulse_age", elapsed - pulse_start)
	cloud_material.set_shader_parameter("event_energy", event_energy)
	cloud_material.set_shader_parameter("completion_fade", completion_fade)
	pass
