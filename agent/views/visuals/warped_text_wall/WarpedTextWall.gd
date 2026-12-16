class_name WarpedTextWall
extends VisualEffect

## Character-cell reconstruction of cool-web-fx's Nell wall. The CPU only builds a compact
## R8 character-index texture. The shader displaces source-cell lookup coordinates, then draws
## the chosen glyph from an atlas into the unchanged output cell, matching the canvas original.

const WALL_SHADER: Shader = preload("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gdshader")
const COLUMN_PITCH := 294.21875
const COLUMN_WIDTH := 283.828125
const COLUMN_PAD := 10.390625
const FONT_SIZE := 10
const LINE_HEIGHT := 13
const ATLAS_COLUMNS := 16
const ATLAS_ROWS := 16
const MAX_GLYPHS := ATLAS_COLUMNS * ATLAS_ROWS
## Streaming providers may emit many chunks in one frame. Character-map uploads are expensive
## CPU work; coalesce them while the GPU warp continues rendering every frame.
const STREAM_REBUILD_INTERVAL := 5.0


class AtlasPainter extends Control:
	var font: Font
	var cell_width := 6.0
	var glyphs := PackedStringArray()


	func _draw() -> void:
		if font == null:
			return
		for glyph_index in range(glyphs.size()):
			var column := glyph_index % ATLAS_COLUMNS
			var row := glyph_index / ATLAS_COLUMNS
			var glyph_position := Vector2(float(column) * cell_width, float(row + 1) * LINE_HEIGHT)
			draw_string(font, glyph_position, glyphs[glyph_index], HORIZONTAL_ALIGNMENT_LEFT, cell_width, FONT_SIZE, Color.WHITE)
		pass


var surface: ColorRect
var wall_material: ShaderMaterial
var atlas_viewport: SubViewport
var atlas_painter: AtlasPainter
var glyph_map_texture: ImageTexture
var elapsed := 0.0
var stream_text := ""
var presentation_size := Vector2i.ZERO
var source_revision := 0
var rendered_revision := -1
var rebuild_cooldown := 0.0
var char_width := 6.0
var wall_font: Font
var glyph_slots: Dictionary[String, int] = {}


func _ready() -> void:
	super._ready()
	wall_font = create_wall_font()
	char_width = maxf(wall_font.get_string_size("M".repeat(20), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x / 20.0, 1.0)
	build_atlas()
	wall_material = ShaderMaterial.new()
	wall_material.shader = WALL_SHADER
	surface = ColorRect.new()
	surface.name = "CharacterFlowField"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.material = wall_material
	add_child(surface)
	rebuild_presentation()
	pass


func on_resized() -> void:
	rebuild_presentation()
	pass


func build_atlas() -> void:
	atlas_viewport = SubViewport.new()
	atlas_viewport.name = "WarpedTextGlyphAtlas"
	atlas_viewport.disable_3d = true
	atlas_viewport.transparent_bg = true
	atlas_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	atlas_viewport.size = Vector2i(ceili(char_width * ATLAS_COLUMNS), LINE_HEIGHT * ATLAS_ROWS)
	add_child(atlas_viewport)
	atlas_painter = AtlasPainter.new()
	atlas_painter.font = wall_font
	atlas_painter.cell_width = char_width
	atlas_painter.glyphs = PackedStringArray([" "])
	atlas_painter.size = Vector2(atlas_viewport.size)
	atlas_viewport.add_child(atlas_painter)
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	stream_text = ""
	source_revision += 1
	rebuild_cooldown = 0.0
	rebuild_presentation()
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	if stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
		stream_text = (stream_text + chunk.replace("\n", " ")).right(4000)
		source_revision += 1
	pass


func on_message_complete(session_id: int, _usage: OpenAiUsage) -> void:
	# Prefer the persisted answer. It includes any final content that a provider did not emit as
	# an ordinary content delta and keeps the wall faithful to the actual chat bubble.
	var answer := ChatEntryCursor.latest_entry_text(session_id, 0, ChatEntry.KIND_AGENT)
	if StringUtils.is_not_blank(answer):
		stream_text = answer.right(4000)
		source_revision += 1
		rebuild_cooldown = 0.0
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += maxf(delta, 0.0)
	rebuild_cooldown = maxf(0.0, rebuild_cooldown - maxf(delta, 0.0))
	if rendered_revision != source_revision and rebuild_cooldown <= 0.0:
		rebuild_character_map()
		rebuild_cooldown = STREAM_REBUILD_INTERVAL
	apply_shader_state()
	pass


func rebuild_presentation() -> void:
	if wall_material == null or size.x < 2.0 or size.y < 2.0:
		return
	var resolution := Vector2i(maxi(2, roundi(size.x)), maxi(2, roundi(size.y)))
	if resolution == presentation_size and rendered_revision == source_revision:
		return
	presentation_size = resolution
	rebuild_character_map()
	wall_material.set_shader_parameter("resolution", Vector2(resolution))
	wall_material.set_shader_parameter("glyph_atlas", atlas_viewport.get_texture())
	wall_material.set_shader_parameter("atlas_size", Vector2(atlas_viewport.size))
	wall_material.set_shader_parameter("cell_size", Vector2(char_width, float(LINE_HEIGHT)))
	wall_material.set_shader_parameter("grid_origin_x", fposmod(COLUMN_PAD, char_width) - char_width)
	apply_shader_state()
	pass


func rebuild_character_map() -> void:
	if presentation_size == Vector2i.ZERO:
		return
	# Extra source rows and columns let displaced cells sample beyond the visible bottom/edges.
	var grid_size := Vector2i(ceili(float(presentation_size.x + 1240) / char_width), ceili(float(presentation_size.y + 1560) / LINE_HEIGHT))
	var pixels := PackedByteArray()
	pixels.resize(grid_size.x * grid_size.y)
	pixels.fill(0)
	# Never invent display copy: every visible glyph must come from the model's answer stream or
	# the final persisted agent entry read through ChatEntryCursor.
	var text := stream_text.replace("\t", " ").replace("\n", " ").strip_edges()
	rebuild_glyph_atlas(text)
	var words := text.split(" ", false)
	var column_count := ceili(float(grid_size.x) * char_width / COLUMN_PITCH) + 2
	var max_chars := maxi(1, floori(COLUMN_WIDTH / char_width))
	# All columns are anchored to the same model answer. Wrap and resolve Unicode glyph slots once,
	# then copy the compact byte rows instead of repeating String work for every column.
	var lines := wrapped_lines(words, 0, max_chars, grid_size.y)
	var encoded_lines: Array[PackedByteArray] = []
	for line in lines:
		var encoded := PackedByteArray()
		encoded.resize(line.length())
		for character_index in range(line.length()):
			var character := line.substr(character_index, 1)
			encoded[character_index] = glyph_slots.get(character, 0)
		encoded_lines.append(encoded)
	for column_index in range(column_count):
		# Every column has an anchored beginning. A modulo based on the growing word count makes
		# all existing columns jump to another passage whenever a streamed word arrives.
		var left_cell := floori((float(column_index) * COLUMN_PITCH + COLUMN_PAD) / char_width)
		for row in range(mini(encoded_lines.size(), grid_size.y)):
			var encoded := encoded_lines[row]
			for character_index in range(encoded.size()):
				var target_x := left_cell + character_index
				if target_x < 0 or target_x >= grid_size.x:
					continue
				pixels[row * grid_size.x + target_x] = encoded[character_index]
	var image := Image.create_from_data(grid_size.x, grid_size.y, false, Image.FORMAT_R8, pixels)
	if glyph_map_texture == null:
		glyph_map_texture = ImageTexture.create_from_image(image)
	elif glyph_map_texture.get_width() == grid_size.x and glyph_map_texture.get_height() == grid_size.y:
		glyph_map_texture.update(image)
	else:
		glyph_map_texture.set_image(image)
	wall_material.set_shader_parameter("glyph_map", glyph_map_texture)
	wall_material.set_shader_parameter("glyph_map_size", Vector2(grid_size))
	rendered_revision = source_revision
	pass


func rebuild_glyph_atlas(text: String) -> void:
	var glyphs := PackedStringArray([" "])
	glyph_slots = {" ": 0}
	for index in range(text.length()):
		var character := text.substr(index, 1)
		if glyph_slots.has(character):
			continue
		if glyphs.size() >= MAX_GLYPHS:
			break
		glyph_slots[character] = glyphs.size()
		glyphs.append(character)
	if atlas_painter.glyphs == glyphs:
		return
	atlas_painter.glyphs = glyphs
	atlas_painter.queue_redraw()
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func apply_shader_state() -> void:
	if wall_material == null:
		return
	wall_material.set_shader_parameter("elapsed", elapsed)
	# Follow the user's accent while VisualColor keeps the same hue readable as neon on dark
	# surfaces and restrained ink on light chat bubbles. Only glyphs emit alpha.
	var accent := ThemeColor.accent_theme_color()
	wall_material.set_shader_parameter("ink_color", VisualColor.appearance_color(accent))
	wall_material.set_shader_parameter("ink_alpha", 0.72 if ThemeColor.is_dark_theme() else 0.58)
	pass


static func create_wall_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["SFMono-Regular", "Menlo", "Monaco", "Consolas", "Liberation Mono", "Courier New"])
	font.allow_system_fallback = true
	return font


static func wrapped_lines(words: PackedStringArray, start: int, max_chars: int, row_count: int) -> PackedStringArray:
	var lines := PackedStringArray()
	if words.is_empty():
		return lines
	var line := ""
	var word_index := start
	while lines.size() < row_count:
		var word := words[posmod(word_index, words.size())]
		word_index += 1
		var next := word if line.is_empty() else line + " " + word
		if next.length() > max_chars and not line.is_empty():
			lines.append(line)
			line = word
		else:
			line = next
	return lines


static func warp_falloff(y: float, height: float) -> float:
	var normalized := clampf(y / maxf(height - float(LINE_HEIGHT), 1.0), 0.0, 1.0)
	return normalized * normalized


static func warp_displacement(point: Vector2, time: float, surface_size: Vector2, energy: float = 1.0) -> Vector2:
	var span := maxf(surface_size.x, surface_size.y)
	var falloff := warp_falloff(point.y, surface_size.y)
	var swirl := 1.2 + 2.9 * absf(noise3(point.x / span * 3.0, point.y / span * 3.0 - time * 0.1, time * 0.03))
	var nx := (point.x / span - 0.5) * swirl * 2.0
	var ny := (point.y / span - 0.5) * swirl - time * 0.08
	var depth := time * 0.1
	var gain := lerpf(0.9, 1.08, clampf(energy, 0.0, 1.0))
	return Vector2(620.0 * noise3(nx + 31.7, ny, depth), 780.0 * noise3(nx, ny + 47.3, depth)) * falloff * gain


static func noise3(x: float, y: float, z: float) -> float:
	var cell := Vector3(floorf(x), floorf(y), floorf(z))
	var fraction := Vector3(x, y, z) - cell
	var smooth := fraction * fraction * (Vector3.ONE * 3.0 - fraction * 2.0)
	var x00 := lerpf(hash3(cell.x, cell.y, cell.z), hash3(cell.x + 1.0, cell.y, cell.z), smooth.x)
	var x10 := lerpf(hash3(cell.x, cell.y + 1.0, cell.z), hash3(cell.x + 1.0, cell.y + 1.0, cell.z), smooth.x)
	var x01 := lerpf(hash3(cell.x, cell.y, cell.z + 1.0), hash3(cell.x + 1.0, cell.y, cell.z + 1.0), smooth.x)
	var x11 := lerpf(hash3(cell.x, cell.y + 1.0, cell.z + 1.0), hash3(cell.x + 1.0, cell.y + 1.0, cell.z + 1.0), smooth.x)
	return lerpf(lerpf(x00, x10, smooth.y), lerpf(x01, x11, smooth.y), smooth.z)


static func hash3(x: float, y: float, z: float) -> float:
	return hash01(127.1 * x + 311.7 * y + 74.7 * z) * 2.0 - 1.0


static func hash01(value: float) -> float:
	return fposmod(sin(value) * 43758.5453123, 1.0)
