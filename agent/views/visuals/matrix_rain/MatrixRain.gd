class_name MatrixRain
extends VisualEffect

## Event-driven code rain. Reasoning accelerates the fall, tools reserve highlighted
## columns, and answer text falls as slower reply glyphs behind the green rain.
##
## Frames never loop over per-glyph text. The CPU simulates one head per green column:
## [member rain_multimesh] carries one quad per column and [MatrixRain.gdshader] paints its trail
## glyphs from a shared [GlyphAtlas]. Each model sentence is rasterized once into a thin texture
## when it spawns, so a whole reply rain costs one textured quad per frame instead of one
## [method CanvasItem.draw_string] per character. Only short tool labels stay live text, and they
## paint from [member tool_label_layer] so they stay on top of the shader rain.

const RAIN_SHADER: Shader = preload("res://agent/views/visuals/matrix_rain/MatrixRain.gdshader")
## Narrow columns pack the outer green rain densely: the count follows the width, and each column
## is only [constant MIN_COLUMN_STEP] wide, so a 1280 px window carries about 90 of them.
const MIN_COLUMN_STEP := 14.0
## Wide screens keep adding columns until the rain is dense enough to read as one curtain.
const MAX_COLUMNS := 200
const MAX_TRAIL_LENGTH := 40
const MIN_TRAIL_LENGTH := 16
const MAX_REPLY_RAINS := 64
## How many columns may carry tool feedback at once. Parallel tool calls used to light up one
## column each, so a whole turn could leave several bright columns on screen together.
const MAX_TOOL_COLUMNS := 3
## Highlight decay per second once a tool finishes: the column flashes, then falls back to the
## plain rain tint instead of staying at full brightness until its trail wraps off screen.
const TOOL_HIGHLIGHT_FADE := 1.1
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
## Longest sentence baked into one column texture. Longer text keeps its first characters, which
## bounds texture memory and keeps a pathological run-on sentence inside texture size limits.
const MAX_REPLY_CHARS := 256
## Upper bound for [member reply_cell_cache]; extra distinct characters rasterize uncached.
const MAX_REPLY_CELLS := 2048
## Floats per instance in [member MultiMesh.buffer]: Transform2D (8), color (4), custom (4).
const INSTANCE_STRIDE := 16

enum ToolState { NONE, RUNNING, SUCCESS, FAILED }

## Rasterizing the atlas stalls the main thread for tens of milliseconds and [VisualControl]
## builds a fresh effect per run, so every instance shares one texture.
static var shared_glyph_texture: ImageTexture
## Rasterized reply cells per cell size, keyed by character. Model text repeats characters
## heavily, so a sentence usually copies cached cells instead of rasterizing every glyph again.
static var reply_cell_cache: Dictionary[int, Dictionary] = {}
static var reply_cell_count: int = 0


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


## Tool labels live above the shader rain: a parent's [method CanvasItem._draw] runs before its
## children, so the labels need a layer added after [member rain].
class ToolLabelLayer extends Control:
	var effect: MatrixRain


	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pass


	func _draw() -> void:
		if effect == null:
			return
		var font := Fonts.semibold()
		var font_size := Typography.label_small
		for column: RainColumn in effect.columns:
			if column.tool_state == MatrixRain.ToolState.NONE or column.tool_label.is_empty():
				continue
			var y := column.head_y - float(column.length) * column.step_y - 5.0
			var color := MatrixRain.tool_color(column.tool_state)
			var width := font.get_string_size(column.tool_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			# Keep edge labels whole instead of letting the window border cut them in half.
			var x := clampf(column.x - width * 0.5, 4.0, maxf(size.x - width - 4.0, 4.0))
			# The label fades with the highlight, so finished tools stop leaving stale captions.
			draw_string(font, Vector2(x, y), column.tool_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, 0.95 * column.highlight))
		pass


## One baked sentence falling as a single rigid column. Characters never move on their own, so the
## whole sentence is one record: [member live] counts the characters still on screen and they are
## always the texture's top rows, because the lowest characters leave first.
class ReplyRain extends RefCounted:
	var texture: ImageTexture
	var text: String = ""
	var x: float = 0.0
	var cell: int = REPLY_CELL
	## Screen y of the first character; every later character sits one cell higher.
	var baseline_y: float = 0.0
	var speed: float = 0.0
	## Text index of the lowest character still on screen.
	var first_live: int = 0
	## Number of characters still on screen, ending at the last text character.
	var live: int = 0

	## Screen y of the highest live character.
	func top_y() -> float:
		return baseline_y - float(first_live + live - 1) * float(cell)

	## Screen y of the lowest live character.
	func bottom_y() -> float:
		return baseline_y - float(first_live) * float(cell)


var columns: Array[RainColumn] = []
var elapsed: float = 0.0
var reasoning_energy: float = 0.0
var layout_width: float = -1.0
var reply_rains: Dictionary[int, ReplyRain] = {}
var reply_sentence_index: int = 0
var active_reply_rain_count: int = 0
var matrix_color: Color = ThemeColor.promote(Color("42f58d").lerp(ThemeColor.accent_theme_color(), 0.34))
var rain: MultiMeshInstance2D
var tool_label_layer: ToolLabelLayer
var rain_multimesh: MultiMesh
var rain_material: ShaderMaterial
var glyph_texture: ImageTexture
var instance_buffer := PackedFloat32Array()
var column_width: float = MIN_COLUMN_STEP


func _ready() -> void:
	super._ready()
	create_rain_renderer()
	sync_palette()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func fade_out_seconds() -> float:
	return 0.5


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
	rain_material.set_shader_parameter("column_width", column_width)
	rain = MultiMeshInstance2D.new()
	rain.name = "MatrixRainColumns"
	rain.multimesh = rain_multimesh
	rain.material = rain_material
	# Rain draws after parent _draw, so the fast green layer stays outside the model reply text.
	add_child(rain)
	tool_label_layer = ToolLabelLayer.new()
	tool_label_layer.name = "MatrixRainToolLabels"
	tool_label_layer.effect = self
	add_child(tool_label_layer)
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
	# A reply rain is one rigid texture, so one speed has to clear its highest character inside
	# [constant END_DROP_SECONDS].
	for reply_rain: ReplyRain in reply_rains.values():
		if reply_rain.live <= 0:
			continue
		reply_rain.speed = maxf(END_DROP_MIN_SPEED, (size.y + 48.0 - reply_rain.top_y()) / END_DROP_SECONDS)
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
		if all_columns_exited and reply_rains.is_empty():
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
			# A finished tool only flashes. Parking the highlight near full brightness kept every
			# column from the last few seconds lit, which read as several bright streaks at once.
			column.highlight = move_toward(column.highlight, 0.0, delta * TOOL_HIGHLIGHT_FADE)
	advance_reply_rains(delta)
	update_instances()
	apply_shader_state()
	queue_redraw()
	if tool_label_layer != null:
		tool_label_layer.queue_redraw()
	pass


## Sentences move as one body, so this is O(rains) per frame: each rain advances its baseline and
## drops the characters that already passed the bottom edge.
func advance_reply_rains(delta: float) -> void:
	var limit := size.y + 32.0
	for rain_id: int in reply_rains.keys():
		var reply_rain: ReplyRain = reply_rains[rain_id]
		reply_rain.baseline_y += reply_rain.speed * delta
		var gone := ceili((reply_rain.baseline_y - limit) / float(reply_rain.cell)) - reply_rain.first_live
		if gone <= 0:
			continue
		var dropped := mini(gone, reply_rain.live)
		reply_rain.first_live += dropped
		reply_rain.live -= dropped
		if reply_rain.live <= 0:
			reply_rains.erase(rain_id)
			active_reply_rain_count = maxi(active_reply_rain_count - 1, 0)
	pass


## Packs every column into one MultiMesh buffer: the transform carries the trail quad and the
## custom data feeds the shader's cell count, highlight, seed, and tool state. The buffer is sized
## to the live column count in [method ensure_columns], so no hidden instances are uploaded.
func update_instances() -> void:
	if rain_multimesh == null or instance_buffer.is_empty():
		return
	for index in range(columns.size()):
		var offset := index * INSTANCE_STRIDE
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


func apply_shader_state() -> void:
	if rain_material == null:
		return
	rain_material.set_shader_parameter("flicker_time", elapsed)
	rain_material.set_shader_parameter("energy", reasoning_energy)
	pass


func sync_palette() -> void:
	matrix_color = ThemeColor.promote(Color("42f58d").lerp(ThemeColor.accent_theme_color(), 0.34))
	if rain_material != null:
		rain_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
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
	var characters := sentence.replace(" ", "").replace("\t", "").replace("\n", "").replace("\r", "").left(MAX_REPLY_CHARS)
	if characters.is_empty():
		return
	reply_sentence_index += 1
	var cell := reply_cell_size()
	# One sentence is one texture wide, so its slot grid must be at least that wide; the rain
	# columns themselves are narrower and would let two reply texts overlap.
	var spacing := maxf(float(cell), size.x / float(maxi(columns.size(), 1)))
	var first_slot: int = (reply_sentence_index * 11) % maxi(columns.size(), 1)
	var rain_speed := reply_rain_speed(characters.length())
	var reply_rain := ReplyRain.new()
	reply_rain.text = characters
	reply_rain.x = (float(first_slot) + 0.5) * spacing
	reply_rain.cell = cell
	reply_rain.texture = build_reply_texture(characters, cell)
	reply_rain.baseline_y = -36.0
	reply_rain.speed = rain_speed
	reply_rain.first_live = 0
	reply_rain.live = characters.length()
	reply_rains[reply_sentence_index] = reply_rain
	active_reply_rain_count += 1
	pass


## Bakes one sentence into a thin column texture: rows run upward, so row 0 holds the last
## character and the lowest visible glyph stays on the texture's last row.
##
## Every missing character rasterizes first and only then share one copy per font page: rendering a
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
		var glyph: Image = built.get(character, cached_reply_cell(character, cell))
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
	if rain_multimesh != null:
		rain_multimesh.instance_count = columns.size()
		instance_buffer.resize(columns.size() * INSTANCE_STRIDE)
	if rain_material != null:
		rain_material.set_shader_parameter("column_width", column_width)
	update_instances()
	apply_shader_state()
	pass


func find_tool_column(tool_call_id: String) -> int:
	if columns.is_empty():
		return -1
	var busy := 0
	for column: RainColumn in columns:
		if not column.tool_id.is_empty():
			busy += 1
	if busy >= MAX_TOOL_COLUMNS:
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
	# Model reply glyphs sit behind the outer green rain so the fast layer stays classic Matrix;
	# tool labels paint from [member tool_label_layer], which draws after the rain.
	draw_reply_rains()
	pass


## One textured quad per live sentence. Live characters always form the texture's top rows, so the
## rect only has to shrink as the lowest characters leave the screen.
func draw_reply_rains() -> void:
	if reply_rains.is_empty():
		return
	var accent := ThemeColor.accent_theme_color()
	for reply_rain: ReplyRain in reply_rains.values():
		if reply_rain.texture == null or reply_rain.live <= 0:
			continue
		var top_y := reply_rain.top_y()
		var bottom_y := reply_rain.bottom_y()
		if bottom_y < -float(reply_rain.cell) or top_y > size.y + float(reply_rain.cell):
			continue
		var height := bottom_y - top_y + float(reply_rain.cell)
		var region := Rect2(0.0, 0.0, float(reply_rain.cell), height)
		draw_texture_rect_region(reply_rain.texture, Rect2(reply_rain.x - float(reply_rain.cell) * 0.5, top_y - float(reply_rain.cell) * 0.5, float(reply_rain.cell), height), region, Color(accent, 0.72))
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
