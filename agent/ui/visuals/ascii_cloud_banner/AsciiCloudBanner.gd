class_name AsciiCloudBanner
extends VisualEffect

## Full-screen GPU ASCII cloud inspired by statico/cool-web-fx. The CPU only updates four
## uniforms; cell layout, concentric arcs, travelling wave, shimmer and glyph strokes are
## evaluated per pixel in [AsciiCloudBanner.gdshader], avoiding per-frame strings and font shaping.

const CLOUD_SHADER: Shader = preload("res://agent/ui/visuals/ascii_cloud_banner/AsciiCloudBanner.gdshader")
const RAMP := " .:-=+xX#8@"
const ATLAS_FONT_SIZE := 20
const ATLAS_CELL_SIZE := Vector2i(24, 28)
const ATLAS_COLUMNS := 16
const ATLAS_ROWS := 16
const MAX_GLYPHS := ATLAS_COLUMNS * ATLAS_ROWS
const MAX_DISPLAY_CHARACTERS := 512
## Chat content is deliberately decoupled from the frame loop. At most one atlas and one
## 512x1 index texture upload happen per batch, regardless of how many sentences arrived.
const CHAT_REFRESH_SECONDS := 5.0
const MAX_SENTENCES_PER_REFRESH := 64
const MONO_FONT_NAMES: Array[String] = ["JetBrains Mono", "Cascadia Mono", "Consolas", "SF Mono", "Menlo", "DejaVu Sans Mono", "monospace"]


class GlyphAtlasPainter extends Control:
	var font: Font
	var glyphs := PackedStringArray()


	func _draw() -> void:
		if font == null:
			return
		for index in range(glyphs.size()):
			var column := index % ATLAS_COLUMNS
			var row := index / ATLAS_COLUMNS
			var position := Vector2(float(column * ATLAS_CELL_SIZE.x), float(row * ATLAS_CELL_SIZE.y + ATLAS_FONT_SIZE + 2))
			draw_string(font, position, glyphs[index], HORIZONTAL_ALIGNMENT_CENTER, float(ATLAS_CELL_SIZE.x), ATLAS_FONT_SIZE, Color.WHITE)
		pass

var surface: ColorRect
var cloud_material: ShaderMaterial
var atlas_viewport: SubViewport
var atlas_painter: GlyphAtlasPainter
var text_map_texture: ImageTexture
var display_text := "..."
var chat_refresh_clock := 0.0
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
	resized.connect(update_resolution)
	gdf.events.theme_changed.connect(update_theme_presentation)
	gdf.events.theme_color_changed.connect(update_theme_presentation)
	update_resolution()
	update_theme_presentation()
	apply_shader_state()
	pass


## Create the atlas target once. It is updated only when [ChatEntryCursor] yields another
## completed model sentence, never on animation frames or viewport resizes.
func build_glyph_atlas() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(MONO_FONT_NAMES)
	font.fallbacks = [Fonts.regular()]
	atlas_viewport = SubViewport.new()
	atlas_viewport.name = "AsciiCloudGlyphAtlas"
	atlas_viewport.disable_3d = true
	atlas_viewport.transparent_bg = true
	atlas_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	atlas_viewport.size = Vector2i(ATLAS_CELL_SIZE.x * ATLAS_COLUMNS, ATLAS_CELL_SIZE.y * ATLAS_ROWS)
	add_child(atlas_viewport)
	atlas_painter = GlyphAtlasPainter.new()
	atlas_painter.font = font
	atlas_painter.size = Vector2(atlas_viewport.size)
	atlas_viewport.add_child(atlas_painter)
	cloud_material.set_shader_parameter("glyph_atlas", atlas_viewport.get_texture())
	cloud_material.set_shader_parameter("atlas_size", Vector2(atlas_viewport.size))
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


## Drain every complete transcript sentence currently available, then upload once. Skipped
## user/system entries still advance the shared cursor but never enter the cloud text.
func refresh_chat_text() -> int:
	var accepted := 0
	for _index in range(MAX_SENTENCES_PER_REFRESH):
		var sentence := ChatEntryCursor.take_next_sentence()
		if sentence.is_empty():
			break
		if sentence.entry == null or sentence.entry.kind != ChatEntry.KIND_AGENT:
			continue
		ingest_sentence(sentence.text, false)
		accepted += 1
	if accepted > 0:
		rebuild_text_assets()
	return accepted


func rebuild_text_assets() -> void:
	if atlas_painter == null or cloud_material == null:
		return
	var glyphs := PackedStringArray([" "])
	var slots: Dictionary[String, int] = {" ": 0}
	for index in range(display_text.length()):
		var character := display_text.substr(index, 1)
		if slots.has(character) or glyphs.size() >= MAX_GLYPHS:
			continue
		slots[character] = glyphs.size()
		glyphs.append(character)
	atlas_painter.glyphs = glyphs
	atlas_painter.queue_redraw()
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var image := Image.create_empty(MAX_DISPLAY_CHARACTERS, 1, false, Image.FORMAT_R8)
	image.fill(Color.BLACK)
	for index in range(display_text.length()):
		var character := display_text.substr(index, 1)
		var slot: int = slots.get(character, 0)
		image.set_pixel(index, 0, Color(float(slot) / 255.0, 0.0, 0.0))
	if text_map_texture == null:
		text_map_texture = ImageTexture.create_from_image(image)
	else:
		text_map_texture.update(image)
	cloud_material.set_shader_parameter("text_map", text_map_texture)
	cloud_material.set_shader_parameter("text_length", float(maxi(display_text.length(), 1)))
	pass


func update_resolution() -> void:
	if cloud_material != null:
		cloud_material.set_shader_parameter("resolution", size)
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
	display_text = "..."
	chat_refresh_clock = 0.0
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
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	event_energy = 1.6
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	chat_refresh_clock += delta
	if chat_refresh_clock >= CHAT_REFRESH_SECONDS:
		chat_refresh_clock = fmod(chat_refresh_clock, CHAT_REFRESH_SECONDS)
		refresh_chat_text()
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
