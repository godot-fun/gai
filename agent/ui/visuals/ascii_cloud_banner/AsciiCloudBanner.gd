class_name AsciiCloudBanner
extends VisualEffect

## Full-screen GPU ASCII cloud inspired by statico/cool-web-fx. The CPU only updates four
## uniforms; cell layout, concentric arcs, travelling wave, shimmer and glyph strokes are
## evaluated per pixel in [AsciiCloudBanner.gdshader], avoiding per-frame strings and font shaping.

const CLOUD_SHADER: Shader = preload("res://agent/ui/visuals/ascii_cloud_banner/AsciiCloudBanner.gdshader")
const RAMP := " .:-=+xX#8@"
const ATLAS_FONT_SIZE := 18
const ATLAS_LINE_HEIGHT := 24
const MONO_FONT_NAMES: Array[String] = ["JetBrains Mono", "Cascadia Mono", "Consolas", "SF Mono", "Menlo", "DejaVu Sans Mono", "monospace"]


class GlyphAtlasPainter extends Control:
	var font: Font
	var cell_width := 11.0


	func _draw() -> void:
		if font == null:
			return
		for index in range(RAMP.length()):
			var position := Vector2(float(index) * cell_width, float(ATLAS_FONT_SIZE))
			draw_string(font, position, RAMP.substr(index, 1), HORIZONTAL_ALIGNMENT_CENTER, cell_width, ATLAS_FONT_SIZE, Color.WHITE)
		pass

var surface: ColorRect
var cloud_material: ShaderMaterial
var atlas_viewport: SubViewport
var atlas_painter: GlyphAtlasPainter
var elapsed := 0.0
var event_energy := 0.0
var completion_fade := 1.0


func _ready() -> void:
	super._ready()
	cloud_material = ShaderMaterial.new()
	cloud_material.shader = CLOUD_SHADER
	build_glyph_atlas()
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


## Rasterize the real monospace ramp once. Animation remains entirely in the shader; unlike
## the former CPU renderer this atlas is never rebuilt per frame or per viewport size.
func build_glyph_atlas() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(MONO_FONT_NAMES)
	font.fallbacks = [Fonts.regular()]
	var sample_width := font.get_string_size("M".repeat(32), HORIZONTAL_ALIGNMENT_LEFT, -1, ATLAS_FONT_SIZE).x / 32.0
	var cell_width := maxf(ceilf(sample_width) + 2.0, 8.0)
	atlas_viewport = SubViewport.new()
	atlas_viewport.name = "AsciiCloudGlyphAtlas"
	atlas_viewport.disable_3d = true
	atlas_viewport.transparent_bg = true
	atlas_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	atlas_viewport.size = Vector2i(ceili(cell_width * float(RAMP.length())), ATLAS_LINE_HEIGHT)
	add_child(atlas_viewport)
	atlas_painter = GlyphAtlasPainter.new()
	atlas_painter.font = font
	atlas_painter.cell_width = cell_width
	atlas_painter.size = Vector2(atlas_viewport.size)
	atlas_viewport.add_child(atlas_painter)
	cloud_material.set_shader_parameter("glyph_atlas", atlas_viewport.get_texture())
	cloud_material.set_shader_parameter("atlas_size", Vector2(atlas_viewport.size))
	cloud_material.set_shader_parameter("atlas_cell_width", cell_width)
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
