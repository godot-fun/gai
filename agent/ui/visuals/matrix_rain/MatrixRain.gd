class_name MatrixRain
extends VisualEffect

## Event-driven code rain. Reasoning accelerates the fall, tools reserve highlighted
## columns, and answer text falls as slower reply glyphs behind the green rain.
##
## Frames never loop over per-glyph text. The CPU simulates one head per green column:
## [member rain_multimesh] carries one quad per column and [MatrixRain.gdshader] paints its trail
## glyphs from a shared [GlyphAtlas]. Each model sentence is rasterized once into a thin texture
## when it spawns, so a whole reply rain costs one textured quad per frame instead of one
## [method CanvasItem.draw_string] per character. Only short tool labels stay live text.

const RAIN_SHADER: Shader = preload("res://agent/ui/visuals/matrix_rain/MatrixRain.gdshader")
const MIN_COLUMN_STEP := 22.0
const MAX_COLUMNS := 112
const MAX_TRAIL_LENGTH := 40
const MIN_TRAIL_LENGTH := 16
const MAX_REPLY_RAINS := 64
## Outer green columns stay the fastest layer; reply glyphs from the model stay slower and behind.
const MIN_COLUMN_SPEED := 300.0
const MAX_COLUMN_SPEED := 560.0
const MIN_REPLY_RAIN_SPEED := 100.0
const MAX_REPLY_RAIN_SPEED := 300.0
## Character count at which a reply sentence falls at [constant MAX_REPLY_RAIN_SPEED]; longer
## sentences keep that speed so a long reply does not crawl down the screen for many seconds.
const REPLY_RAIN_FULL_SPEED_LENGTH := 48.0
const END_DROP_SECONDS := 0.55
const END_DROP_MIN_SPEED := 1200.0
const ATLAS_GRID := 16
const ATLAS_CELL := 24
const ATLAS_FONT_SIZE := 13
const ATLAS_SEED := 5197
## Reply glyphs use the plain UI label scale, stacked one glyph per cell like the original rain.
const REPLY_CELL := 22
## Upper bound for [member reply_cell_cache]; extra distinct characters rasterize uncached.
const MAX_REPLY_CELLS := 2048
const DARK_INTENSITY := 1.0
const LIGHT_INTENSITY := 0.9
## Floats per instance in [member MultiMesh.buffer]: Transform2D (8), color (4), custom (4).
const INSTANCE_STRIDE := 16

enum ToolState { NONE, RUNNING, SUCCESS, FAILED }

## Rasterizing the atlas stalls the main thread for tens of milliseconds and [VisualControl]
## builds a fresh effect per run, so every instance shares one texture.
static var shared_glyph_texture: ImageTexture
## Rasterized reply cells keyed by character. Model text repeats characters heavily, so a
## sentence usually copies cached cells instead of rasterizing every glyph again.
static var reply_cell_cache: Dictionary[String, Image] = {}


class RainColumn extends RefCounted:
	var x: float = 0.0
	var head_y: float = 0.0
	var speed: float = 0.0
	var length: int = 0
	var step_y: float = 0.0
	var random_seed: int = 0
	var cycle: int = 0
	var tool_id: String = ""
	var tool_label: String = ""
	var tool_state: ToolState = ToolState.NONE
	var highlight: float = 0.0
	var release_pending: bool = false


class ReplyGlyph extends RefCounted:
	var text: String = ""
	var x: float = 0.0
	var y: float = 0.0
	var speed: float = 0.0
	var releases_rain_slot: bool = false
	var rain_id: int = 0


## One baked sentence falling as a single rigid column. [member glyphs] keeps the live glyphs in
## text order, so the first entry is the lowest glyph and leaves the screen first.
class ReplyRain extends RefCounted:
	var texture: ImageTexture
	var cell: int = REPLY_CELL
	var x: float = 0.0
	var glyphs: Array[ReplyGlyph] = []


var columns: Array[RainColumn] = []
var elapsed: float = 0.0
var reasoning_energy: float = 0.0
var layout_width: float = -1.0
var reply_glyphs: Array[ReplyGlyph] = []
var reply_rains: Dictionary[int, ReplyRain] = {}
var reply_sentence_index: int = 0
var active_reply_rain_count: int = 0
var matrix_color: Color = ThemeColor.promote(Color("42f58d").lerp(ThemeColor.accent_theme_color(), 0.34))
var rain: MultiMeshInstance2D
var rain_multimesh: MultiMesh
var rain_material: ShaderMaterial
var glyph_texture: ImageTexture
var instance_buffer := PackedFloat32Array()
var column_width: float = MIN_COLUMN_STEP


func _ready() -> void:
	super._ready()
	create_rain_renderer()
	gdf.events.theme_changed.connect(sync_palette)
	gdf.events.theme_color_changed.connect(sync_palette)
	sync_palette()
	pass


func fade_out_seconds() -> float:
	return 0.5
	pass


func create_rain_renderer() -> void:
	rain_multimesh = MultiMesh.new()
	rain_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	rain_multimesh.use_colors = true
	rain_multimesh.use_custom_data = true
	rain_multimesh.mesh = column_mesh()
	rain_multimesh.instance_count = MAX_COLUMNS
	instance_buffer.resize(MAX_COLUMNS * INSTANCE_STRIDE)
	if shared_glyph_texture == null:
		shared_glyph_texture = ImageTexture.create_from_image(GlyphAtlas.build(Fonts.medium(), RandomUtils.RANDOM_STRING_CHARS, ATLAS_GRID, ATLAS_CELL, ATLAS_FONT_SIZE, ATLAS_SEED))
	glyph_texture = shared_glyph_texture
	rain_material = ShaderMaterial.new()
	rain_material.shader = RAIN_SHADER
	rain_material.set_shader_parameter("glyph_atlas", glyph_texture)
	rain_material.set_shader_parameter("atlas_grid", float(ATLAS_GRID))
	rain = MultiMeshInstance2D.new()
	rain.name = "MatrixRainColumns"
	rain.multimesh = rain_multimesh
	rain.material = rain_material
	# Rain draws after parent _draw, so the fast green layer stays outside the model reply text.
	add_child(rain)
	pass


## Explicit 2D quad: local y -0.5 is the top edge with UV.y 0, so a column's head sits on UV.y 0
## and its trail grows upward toward UV.y 1.
static func column_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
	pass


func on_agent_start(_session_id: int) -> void:
	reasoning_energy = 0.28
	ensure_columns()
	queue_redraw()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	ensure_columns()
	for column: RainColumn in columns:
		var column_exit_y := size.y + float(column.length) * column.step_y + 48.0
		column.speed = maxf(END_DROP_MIN_SPEED, (column_exit_y - column.head_y) / END_DROP_SECONDS)
	# A reply rain is one rigid texture, so its glyphs share the speed that clears its trailing
	# glyph inside [constant END_DROP_SECONDS].
	for rain: ReplyRain in reply_rains.values():
		if rain.glyphs.is_empty():
			continue
		var speed := maxf(END_DROP_MIN_SPEED, (size.y + 48.0 - rain.glyphs[rain.glyphs.size() - 1].y) / END_DROP_SECONDS)
		for reply_glyph: ReplyGlyph in rain.glyphs:
			reply_glyph.speed = speed
	reasoning_energy = 1.0 if StringUtils.is_not_blank(error_message) else 0.72
	queue_redraw()
	if not is_inside_tree():
		return
	while RuntimeManager.runtimes.is_empty():
		var all_columns_exited := true
		for column: RainColumn in columns:
			var tail_y := column.head_y - float(column.length - 1) * column.step_y
			if tail_y <= size.y:
				all_columns_exited = false
				break
		if all_columns_exited and reply_glyphs.is_empty():
			break
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	reasoning_energy = maxf(reasoning_energy, 0.52)
	pass


func on_turn_end(_session_id: int) -> void:
	reasoning_energy = minf(reasoning_energy, 0.32)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_energy = minf(1.0, reasoning_energy + 0.08 + float(chunk.length()) / 220.0)
	queue_redraw()
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	ensure_columns()
	var column_index := find_tool_column(tool_call_id)
	if column_index < 0:
		return
	var column := columns[column_index]
	column.tool_id = tool_call_id
	column.tool_label = compact_tool_name(tool_name)
	column.tool_state = ToolState.RUNNING
	column.highlight = 1.0
	column.release_pending = false
	column.head_y = -column.step_y
	reasoning_energy = 1.0
	queue_redraw()
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var column_index := find_active_tool_column(tool_call_id)
	if column_index < 0:
		return
	var column := columns[column_index]
	column.tool_state = ToolState.FAILED if result.is_error else ToolState.SUCCESS
	column.highlight = 1.0
	column.release_pending = true
	queue_redraw()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	ensure_columns()
	elapsed += delta
	if not RuntimeManager.runtimes.is_empty():
		offer_next_sentence()
	reasoning_energy = move_toward(reasoning_energy, 0.12, delta * 0.48)
	for column: RainColumn in columns:
		column.head_y += column.speed * delta
		var wrap_height := size.y + float(column.length) * column.step_y
		if not RuntimeManager.runtimes.is_empty() and column.head_y > wrap_height:
			if column.release_pending:
				clear_tool_column(column)
			column.head_y = -float(column.length) * column.step_y
			column.cycle += 1
		var state := column.tool_state
		if state == ToolState.SUCCESS or state == ToolState.FAILED:
			column.highlight = move_toward(column.highlight, 0.72, delta * 0.72)
	for index in range(reply_glyphs.size() - 1, -1, -1):
		var reply_glyph := reply_glyphs[index]
		reply_glyph.y += reply_glyph.speed * delta
		if reply_glyph.y > size.y + 32.0:
			if reply_glyph.releases_rain_slot:
				active_reply_rain_count = maxi(active_reply_rain_count - 1, 0)
			reply_glyphs.remove_at(index)
			drop_reply_glyph(reply_glyph)
	update_instances()
	apply_shader_state()
	queue_redraw()
	pass


## Packs every column into one MultiMesh buffer: the transform carries the trail quad and the
## custom data feeds the shader's cell count, highlight, seed, and tool state.
func update_instances() -> void:
	if rain_multimesh == null or instance_buffer.is_empty():
		return
	for index in range(MAX_COLUMNS):
		var offset := index * INSTANCE_STRIDE
		if index >= columns.size():
			hide_instance(offset)
			continue
		var column := columns[index]
		var state := column.tool_state
		var tint := matrix_color if state == ToolState.NONE else tool_color(state)
		var height := float(column.length) * column.step_y
		var origin := Vector2(column.x, column.head_y - float(column.length - 1) * column.step_y * 0.5)
		instance_buffer[offset] = column_width
		instance_buffer[offset + 1] = 0.0
		instance_buffer[offset + 2] = 0.0
		instance_buffer[offset + 3] = origin.x
		instance_buffer[offset + 4] = 0.0
		instance_buffer[offset + 5] = height
		instance_buffer[offset + 6] = 0.0
		instance_buffer[offset + 7] = origin.y
		instance_buffer[offset + 8] = tint.r
		instance_buffer[offset + 9] = tint.g
		instance_buffer[offset + 10] = tint.b
		instance_buffer[offset + 11] = 1.0
		instance_buffer[offset + 12] = float(column.length)
		instance_buffer[offset + 13] = column.highlight
		# A bounded, well-spread seed keeps the shader hash stable across float precision.
		instance_buffer[offset + 14] = fposmod(float(column.random_seed + column.cycle * 131) * 0.6180339887498949, 1.0)
		instance_buffer[offset + 15] = float(state)
	rain_multimesh.buffer = instance_buffer
	pass


func hide_instance(offset: int) -> void:
	for slot: int in range(INSTANCE_STRIDE):
		instance_buffer[offset + slot] = 0.0
	pass


func apply_shader_state() -> void:
	if rain_material == null:
		return
	rain_material.set_shader_parameter("flicker_time", elapsed)
	rain_material.set_shader_parameter("energy", reasoning_energy)
	rain_material.set_shader_parameter("column_width", column_width)
	pass


func sync_palette() -> void:
	matrix_color = ThemeColor.promote(Color("42f58d").lerp(ThemeColor.accent_theme_color(), 0.34))
	if rain_material != null:
		var dark := ThemeColor.is_dark_theme()
		rain_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
		rain_material.set_shader_parameter("intensity", DARK_INTENSITY if dark else LIGHT_INTENSITY)
	pass


func clear_tool_column(column: RainColumn) -> void:
	column.tool_id = ""
	column.tool_label = ""
	column.tool_state = ToolState.NONE
	column.highlight = 0.0
	column.release_pending = false
	pass


func offer_next_sentence() -> bool:
	if active_reply_rain_count >= MAX_REPLY_RAINS:
		return false
	var sentence := ChatEntryCursor.take_next_sentence().text
	if sentence.is_empty():
		return false
	ingest_sentence(sentence)
	return true


func ingest_sentence(sentence: String) -> void:
	spawn_reply_rain(sentence)
	queue_redraw()
	pass


func spawn_reply_rain(sentence: String) -> void:
	var characters := sentence.replace(" ", "").replace("\t", "").replace("\n", "").replace("\r", "")
	if characters.is_empty():
		return
	reply_sentence_index += 1
	var spacing := maxf(MIN_COLUMN_STEP, size.x / float(maxi(columns.size(), 1)))
	var first_slot: int = (reply_sentence_index * 11) % maxi(columns.size(), 1)
	var rain_speed := reply_rain_speed(characters.length())
	var cell := reply_cell_size()
	var rain := ReplyRain.new()
	rain.x = (float(first_slot) + 0.5) * spacing
	rain.cell = cell
	rain.texture = build_reply_texture(characters, cell)
	reply_rains[reply_sentence_index] = rain
	for character_index: int in range(characters.length()):
		if character_index == 0:
			active_reply_rain_count += 1
		var reply_glyph := ReplyGlyph.new()
		reply_glyph.text = characters.substr(character_index, 1)
		reply_glyph.x = rain.x
		reply_glyph.y = -36.0 - float(character_index * cell)
		reply_glyph.speed = rain_speed
		reply_glyph.releases_rain_slot = character_index == characters.length() - 1
		reply_glyph.rain_id = reply_sentence_index
		reply_glyphs.append(reply_glyph)
		rain.glyphs.append(reply_glyph)
	pass


func drop_reply_glyph(reply_glyph: ReplyGlyph) -> void:
	var rain := reply_rains.get(reply_glyph.rain_id) as ReplyRain
	if rain == null:
		return
	rain.glyphs.erase(reply_glyph)
	if rain.glyphs.is_empty():
		reply_rains.erase(reply_glyph.rain_id)
	pass


## Bakes one sentence into a thin column texture: rows run upward, so row 0 holds the last
## character and the lowest visible glyph stays on the texture's last row.
static func build_reply_texture(text: String, cell: int = REPLY_CELL) -> ImageTexture:
	var image := Image.create_empty(cell, cell * text.length(), false, Image.FORMAT_RGBA8)
	for index in range(text.length()):
		var glyph := reply_glyph_cell(text.substr(index, 1), cell)
		image.blit_rect(glyph, Rect2i(Vector2i.ZERO, glyph.get_size()), Vector2i(0, (text.length() - 1 - index) * cell))
	return ImageTexture.create_from_image(image)
	pass


## One glyph cell per sentence row. Follows the UI scale so larger label text still fits its cell.
static func reply_cell_size() -> int:
	return maxi(REPLY_CELL, ceili(Fonts.semibold().get_height(Typography.label_small)) + 4)
	pass


## Rasterizes one character into a square cell and caches it, because model text repeats
## characters heavily and a sentence usually copies cached cells instead of shaping again.
static func reply_glyph_cell(character: String, cell: int = REPLY_CELL) -> Image:
	var key := "%d|%s" % [cell, character]
	if reply_cell_cache.has(key):
		return reply_cell_cache[key]
	var font_size := Typography.label_small
	var image := Image.create_empty(cell, cell, false, Image.FORMAT_RGBA8)
	var text_server := TextServerManager.get_primary_interface()
	var glyph := GlyphAtlas.render_glyph(Fonts.semibold(), character, text_server, Vector2i(font_size, 0), font_size)
	if not glyph.is_empty():
		var page := text_server.font_get_texture_image(glyph["rid"], Vector2i(font_size, 0), glyph["page"])
		if page != null and page.get_format() != Image.FORMAT_RGBA8:
			# Never convert the text server's live page in place; later glyph uploads would fail.
			page = page.duplicate()
			page.convert(Image.FORMAT_RGBA8)
		var uv: Rect2 = glyph["uv"]
		var source := Rect2i(Vector2i(uv.position), Vector2i(ceili(uv.size.x), ceili(uv.size.y)))
		source = source.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
		if source.size.x > 0 and source.size.y > 0:
			image.blit_rect(page, source, (Vector2i(cell, cell) - source.size) / 2)
	if reply_cell_cache.size() < MAX_REPLY_CELLS:
		reply_cell_cache[key] = image
	return image
	pass


## Longer model sentences fall faster; short ones crawl. Ease-in keeps brief replies clearly slow.
static func reply_rain_speed(character_count: int) -> float:
	var length_factor := clampf(float(character_count) / REPLY_RAIN_FULL_SPEED_LENGTH, 0.0, 1.0)
	length_factor = length_factor * length_factor
	var base_speed := lerpf(MIN_REPLY_RAIN_SPEED, MAX_REPLY_RAIN_SPEED, length_factor)
	return clampf(base_speed * randf_range(0.92, 1.08), MIN_REPLY_RAIN_SPEED, MAX_REPLY_RAIN_SPEED)


func ensure_columns() -> void:
	if size.x < 1.0 or is_equal_approx(layout_width, size.x):
		return
	layout_width = size.x
	columns.clear()
	var count := clampi(floori(size.x / MIN_COLUMN_STEP), 12, MAX_COLUMNS)
	column_width = size.x / float(count)
	for index in range(count):
		var random_seed := index * 7919 + 104729
		var column := RainColumn.new()
		column.x = (float(index) + 0.5) * column_width
		column.head_y = -float(random_seed % 900)
		var speed_t := float(random_seed % 1000) / 999.0
		column.speed = lerpf(MIN_COLUMN_SPEED, MAX_COLUMN_SPEED, speed_t)
		# Faster outer columns keep a longer green trail so the near rain reads denser.
		column.length = MIN_TRAIL_LENGTH + int(round(speed_t * float(MAX_TRAIL_LENGTH - MIN_TRAIL_LENGTH)))
		column.step_y = 18.0 + float(random_seed % 4)
		column.random_seed = random_seed
		columns.append(column)
	update_instances()
	apply_shader_state()
	pass


func find_tool_column(tool_call_id: String) -> int:
	if columns.is_empty():
		return -1
	var hash_value: int = tool_call_id.hash()
	var preferred: int = absi(hash_value) % columns.size()
	for offset: int in range(columns.size()):
		var index: int = (preferred + offset * 7) % columns.size()
		if columns[index].tool_id.is_empty():
			return index
	return preferred


func find_active_tool_column(tool_call_id: String) -> int:
	for index: int in range(columns.size()):
		if columns[index].tool_id == tool_call_id:
			return index
	return -1


func _draw() -> void:
	if size.x < 160.0 or size.y < 140.0:
		return
	# Rain overlays the chat surface, so paint no full-rect wash: a translucent film over the
	# whole effect reads as a blur layer on the content below even without a blur shader.
	# Model reply glyphs sit behind the outer green rain so the fast layer stays classic Matrix.
	draw_reply_rains()
	for column: RainColumn in columns:
		if column.tool_state != ToolState.NONE:
			draw_tool_label(column)
	pass


## One textured quad per live sentence. Live glyphs always form the texture's top rows because
## they fall in text order, so the rect only has to shrink as the lowest glyphs leave the screen.
func draw_reply_rains() -> void:
	if reply_rains.is_empty():
		return
	var accent := ThemeColor.accent_theme_color()
	for rain: ReplyRain in reply_rains.values():
		if rain.texture == null or rain.glyphs.is_empty():
			continue
		var top_y: float = rain.glyphs[rain.glyphs.size() - 1].y
		var bottom_y: float = rain.glyphs[0].y
		if bottom_y < -float(rain.cell) or top_y > size.y + float(rain.cell):
			continue
		var height := bottom_y - top_y + float(rain.cell)
		var region := Rect2(0.0, 0.0, float(rain.cell), height)
		draw_texture_rect_region(rain.texture, Rect2(rain.x - float(rain.cell) * 0.5, top_y - float(rain.cell) * 0.5, float(rain.cell), height), region, Color(accent, 0.72))
	pass


func draw_tool_label(column: RainColumn) -> void:
	if column.tool_label.is_empty():
		return
	var label_y := column.head_y - float(column.length) * column.step_y - 5.0
	var color := tool_color(column.tool_state)
	draw_centered_text(Vector2(column.x, label_y), column.tool_label, Fonts.semibold(), Typography.label_small, Color(color, 0.45 + column.highlight * 0.5))
	pass


static func tool_color(state: ToolState) -> Color:
	match state:
		ToolState.SUCCESS:
			return Colors.success
		ToolState.FAILED:
			return Colors.error
	return ThemeColor.accent_theme_color()


static func compact_tool_name(tool_name: String) -> String:
	var label := ToolVisualDisplay.upper_name(tool_name)
	if label.length() > 10:
		label = label.left(10)
	return label
