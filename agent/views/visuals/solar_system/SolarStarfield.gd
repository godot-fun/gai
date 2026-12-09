class_name SolarStarfield
extends Control

## Solar-system GPU glyph star field. It owns the one-shot glyph atlas, shader state, and
## continuous parallax while [SolarSystem] translates Agent events into the methods below.

const STAR_SHADER: Shader = preload("res://agent/views/visuals/solar_system/SolarStarfield.gdshader")
const GLYPHS: Array[String] = ["·", "∗", "⋆", "✦", "✧", "✶", "⁎", "⊹", "★"]
const LAYER_SPEEDS := Vector3(6.0, 12.0, 24.0)
const ATLAS_FONT_SIZE := 20
const ATLAS_CELL_SIZE := Vector2i(24, 28)
const GRID_CELL_SIZE := Vector2(18.0, 22.0)
const BASE_DENSITY := 0.026
const ACTIVITY_DECAY_PER_SECOND := 0.72
const COLOR_DECAY_PER_SECOND := 0.46
const FAILURE_DECAY_PER_SECOND := 1.8
const OFFSET_PERIOD := 4096.0


class GlyphAtlasPainter extends Control:
	var font: Font


	func _draw() -> void:
		if font == null:
			return
		for index in range(GLYPHS.size()):
			var glyph_position := Vector2(float(index * ATLAS_CELL_SIZE.x), float(ATLAS_FONT_SIZE + 2))
			draw_string(font, glyph_position, GLYPHS[index], HORIZONTAL_ALIGNMENT_CENTER, float(ATLAS_CELL_SIZE.x), ATLAS_FONT_SIZE, Color.WHITE)
		pass


var surface: ColorRect
var star_material: ShaderMaterial
var atlas_viewport: SubViewport
var activity: float = 0.0
var color_energy: float = 0.18
var failure_energy: float = 0.0
var running_tools: int = 0
var running: bool = false
var elapsed: float = 0.0
var layer_offsets := Vector3.ZERO
var presentation_strength: float = 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	star_material = ShaderMaterial.new()
	star_material.shader = STAR_SHADER
	build_glyph_atlas()
	surface = ColorRect.new()
	surface.name = "SolarStarfieldSurface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.material = star_material
	add_child(surface)
	resized.connect(update_resolution)
	AgentEvents.events.theme_changed.connect(sync_palette)
	AgentEvents.events.theme_color_changed.connect(sync_palette)
	update_resolution()
	sync_palette()
	apply_presentation_strength()
	apply_shader_state()
	pass


func build_glyph_atlas() -> void:
	atlas_viewport = SubViewport.new()
	atlas_viewport.name = "SolarStarfieldGlyphAtlas"
	atlas_viewport.disable_3d = true
	atlas_viewport.transparent_bg = true
	atlas_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	atlas_viewport.size = Vector2i(ATLAS_CELL_SIZE.x * GLYPHS.size(), ATLAS_CELL_SIZE.y)
	add_child(atlas_viewport)
	var painter := GlyphAtlasPainter.new()
	painter.font = Fonts.medium()
	painter.size = Vector2(atlas_viewport.size)
	atlas_viewport.add_child(painter)
	star_material.set_shader_parameter("glyph_atlas", atlas_viewport.get_texture())
	star_material.set_shader_parameter("atlas_size", Vector2(atlas_viewport.size))
	star_material.set_shader_parameter("atlas_cell_size", Vector2(ATLAS_CELL_SIZE))
	pass


func update_resolution() -> void:
	if star_material != null:
		star_material.set_shader_parameter("resolution", size)
		var grid_size := Vector2(maxf(floorf(size.x / GRID_CELL_SIZE.x), 1.0), maxf(floorf(size.y / GRID_CELL_SIZE.y), 1.0))
		star_material.set_shader_parameter("total_density", maxf(BASE_DENSITY, 20.0 / (grid_size.x * grid_size.y)))
	pass


func start_run() -> void:
	running = true
	activity = 0.2
	color_energy = 0.28
	failure_energy = 0.0
	running_tools = 0
	elapsed = 0.0
	layer_offsets = Vector3.ZERO
	apply_shader_state()
	pass


func stop_run(error_message: String) -> void:
	running = false
	running_tools = 0
	if StringUtils.is_not_blank(error_message):
		failure_energy = 1.0
	apply_shader_state()
	pass


func turn_started() -> void:
	activity = maxf(activity, 0.28)
	pass


func push_message(chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := clampf(float(chunk.length()) * 0.004, 0.02, 0.22)
	activity = minf(1.0, activity + energy)
	if stream_kind != OpenAiClient.STREAM_KIND_REASONING:
		color_energy = minf(1.0, color_energy + energy * 0.8)
	pass


func complete_message() -> void:
	activity = maxf(activity, 0.42)
	color_energy = maxf(color_energy, 0.55)
	pass


func tool_started() -> void:
	running_tools += 1
	activity = 1.0
	color_energy = 1.0
	pass


func tool_ended(failed: bool) -> void:
	running_tools = maxi(0, running_tools - 1)
	activity = maxf(activity, 0.62)
	if failed:
		failure_energy = 1.0
	pass


func set_presentation_strength(value: float) -> void:
	presentation_strength = clampf(value, 0.0, 1.0)
	apply_presentation_strength()
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	elapsed += safe_delta
	activity = move_toward(activity, 0.08 if running else 0.0, ACTIVITY_DECAY_PER_SECOND * safe_delta)
	color_energy = move_toward(color_energy, 0.18 if running else 0.0, COLOR_DECAY_PER_SECOND * safe_delta)
	failure_energy = move_toward(failure_energy, 0.0, FAILURE_DECAY_PER_SECOND * safe_delta)
	var speed_boost := 0.75 + activity * 0.75 + minf(float(running_tools), 2.0) * 0.20
	layer_offsets += LAYER_SPEEDS * speed_boost * safe_delta
	layer_offsets = Vector3(fmod(layer_offsets.x, OFFSET_PERIOD), fmod(layer_offsets.y, OFFSET_PERIOD), fmod(layer_offsets.z, OFFSET_PERIOD))
	apply_shader_state()
	pass


func apply_shader_state() -> void:
	if star_material == null:
		return
	star_material.set_shader_parameter("layer_offsets", layer_offsets)
	star_material.set_shader_parameter("effect_state", Vector4(activity, color_energy, failure_energy, elapsed))
	pass


func apply_presentation_strength() -> void:
	if star_material == null:
		return
	star_material.set_shader_parameter("presentation_strength", presentation_strength)
	pass


func sync_palette() -> void:
	if star_material == null:
		return
	star_material.set_shader_parameter("accent_color", VisualColor.appearance_color(ThemeColor.accent_theme_color()))
	star_material.set_shader_parameter("base_color", Color(0.88, 0.92, 0.96) if ThemeColor.is_dark_theme() else Colors.primary_text)
	star_material.set_shader_parameter("error_color", Colors.error)
	star_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	pass
