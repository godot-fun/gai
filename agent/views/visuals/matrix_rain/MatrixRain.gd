class_name MatrixRain
extends VisualEffect

## The dragon crosses the viewport behind the rain. A few scales detach to
## write 语 on the first answer while the rest continue along the flight path.
##
## Frames never loop over per-glyph text. The CPU simulates one head per green column:
## [member rain_multimesh] carries one strip per column and [MatrixRain.gdshader] paints its trail
## glyphs from a shared [GlyphAtlas]. Each model sentence is rasterized once into a thin texture
## when it spawns, so a whole reply rain costs one textured quad per frame instead of one
## [method CanvasItem.draw_string] per character. Only short tool labels stay live text, and they
## paint from [member tool_label_layer] so they stay on top of the shader rain.

const Storm := preload("res://agent/views/visuals/matrix_rain/MatrixStorm.gd")
const ReplyAtlas := preload("res://agent/views/visuals/matrix_rain/MatrixReplyAtlas.gd")
const REPLY_SHADER := preload("res://agent/views/visuals/matrix_rain/MatrixReply.gdshader")
const RAIN_SHADER: Shader = preload("res://agent/views/visuals/matrix_rain/MatrixRain.gdshader")
## Narrow columns pack the outer green rain densely: the count follows the width, and each column
## is only [constant MIN_COLUMN_STEP] wide, so a 1280 px window carries about 90 of them.
const MIN_COLUMN_STEP := 14.0
## Wide screens keep adding columns until the rain is dense enough to read as one curtain.
const MAX_COLUMNS := 320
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
const ATLAS_FONT_SIZE := 17
const GLYPHS := "01234567890123456789ABCDEFGHJKLMNPRSTUVWXYZ<>+*:=$#%/风雨雲龍雷霆電天玄海霄星辰山川水日月空光青金云龙アイウエオカキクケコサシスセソタチツテトナニヌネノハヒフヘホマミムメモヤユヨラリルレロワヲン"
const ATLAS_SEED := 5197
const REPLY_CELL := ReplyAtlas.REPLY_CELL
## Longest sentence baked into one column texture. Longer text keeps its first characters, which
## bounds texture memory and keeps a pathological run-on sentence inside texture size limits.
const MAX_REPLY_CHARS := 256
## Floats per instance in [member MultiMesh.buffer]: Transform2D (8), color (4), custom (4).
const INSTANCE_STRIDE := 16

enum ToolState { NONE, RUNNING, SUCCESS, FAILED }

## Rasterizing the atlas stalls the main thread for tens of milliseconds and [VisualControl]
## builds a fresh effect per run, so every instance shares one texture.
static var shared_glyph_texture: ImageTexture


class RainColumn extends RefCounted:
	var x: float = 0.0
	var head_y: float = 0.0
	var speed: float = 0.0
	var exit_head: float = 0.0
	var length: int = 0
	var step_y: float = 0.0
	var height: float = 0.0
	var cycle: int = 0
	var tint_dirty := true
	var tool_session: int = 0
	var tool_id: String = ""
	var tool_label: String = ""
	var tool_state: ToolState = ToolState.NONE
	var highlight: float = 0.0
	var release_pending: bool = false
	var impact_pending := false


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
		var pad := float(Margin.ma_2)
		var label_height := font.get_height(font_size)
		var right_edge := -pad
		var top := pad
		for column: RainColumn in effect.columns:
			if column.highlight <= 0.0 or column.tool_label.is_empty():
				continue
			var color := VisualColor.appearance_color(MatrixRain.tool_color(column.tool_state))
			var width := font.get_string_size(column.tool_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var x := clampf(column.x - width * 0.5, pad, maxf(size.x - width - pad, pad))
			# Pin captions to the emitter. Even a very short tool call gets a readable result.
			if x < right_edge + pad:
				top += label_height + pad * 2.0
			else:
				top = pad
			right_edge = x + width
			var baseline := Vector2(roundf(x), top + font.get_ascent(font_size))
			var opacity := smoothstep(0.0, 0.75, column.highlight)
			draw_string_outline(font, baseline, column.tool_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(Colors.surface, opacity))
			draw_string(font, baseline, column.tool_label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, opacity))
			var marker := Vector2(column.x, top + label_height + Margin.ma_1)
			var ink := Color(color, opacity)
			var unit := float(Margin.ma_1)
			match column.tool_state:
				MatrixRain.ToolState.SUCCESS:
					var check := PackedVector2Array([marker + Vector2.LEFT * unit,
						marker + Vector2.DOWN * unit * 0.7, marker + Vector2(1.4, -0.7) * unit])
					draw_polyline(check, ink, 2.0, true)
				MatrixRain.ToolState.FAILED:
					var arm := Vector2.ONE * unit * 0.8
					draw_line(marker - arm, marker + arm, ink, 2.0, true)
					arm.x = -arm.x
					draw_line(marker - arm, marker + arm, ink, 2.0, true)
				_:
					draw_line(marker - Vector2.RIGHT * pad, marker + Vector2.RIGHT * pad, ink, 2.0)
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
var matrix_color: Color
var reply_color: Color
var finishing := false
var fall_boost := 0.0
var rain: MultiMeshInstance2D
var tool_label_layer: ToolLabelLayer
var rain_multimesh: MultiMesh
var rain_material: ShaderMaterial
var glyph_texture: ImageTexture
var instance_buffer := PackedFloat32Array()
var column_width: float = MIN_COLUMN_STEP
var layout_dirty := true
var storm: Storm


func _ready() -> void:
	super._ready()
	clip_contents = true
	create_rain_renderer()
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
	var reply_material := ShaderMaterial.new()
	reply_material.shader = REPLY_SHADER
	material = reply_material
	rain_multimesh = MultiMesh.new()
	rain_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	rain_multimesh.use_colors = true
	rain_multimesh.use_custom_data = true
	rain_multimesh.mesh = column_mesh(MAX_TRAIL_LENGTH)
	rain_multimesh.instance_count = columns.size()
	instance_buffer.resize(columns.size() * INSTANCE_STRIDE)
	if shared_glyph_texture == null:
		shared_glyph_texture = ImageTexture.create_from_image(GlyphAtlas.build(Fonts.medium(), GLYPHS, ATLAS_GRID, ATLAS_CELL, ATLAS_FONT_SIZE, ATLAS_SEED))
	glyph_texture = shared_glyph_texture
	rain_material = ShaderMaterial.new()
	rain_material.shader = RAIN_SHADER
	rain_material.set_shader_parameter("glyph_atlas", glyph_texture)
	rain_material.set_shader_parameter("atlas_grid", float(ATLAS_GRID))
	sync_palette()
	rain = MultiMeshInstance2D.new()
	rain.name = "MatrixRainColumns"
	rain.multimesh = rain_multimesh
	rain.material = rain_material
	storm = Storm.new(column_mesh(), glyph_texture, rain_material)
	add_child(storm)
	# The falling tips pass in front of the dragon and the cloud banks. The
	# dragon parts the curtain at its head and lights the rain around the pearl.
	add_child(rain)
	tool_label_layer = ToolLabelLayer.new()
	tool_label_layer.name = "MatrixRainToolLabels"
	tool_label_layer.effect = self
	add_child(tool_label_layer)
	pass


## One strip per lane. Subdivision lets the dragon bend only the adjacent rows.
## Dragon scales use the same UV convention with a single segment.
static func column_mesh(segments: int = 1) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(segments + 1):
		var y := float(i) / segments
		vertices.append(Vector2(-0.5, y - 0.5))
		vertices.append(Vector2(0.5, y - 0.5))
		uvs.append(Vector2(0.0, y))
		uvs.append(Vector2(1.0, y))
		if i < segments:
			var n := i * 2
			indices.append_array(PackedInt32Array([n, n + 1, n + 3, n, n + 3, n + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func on_agent_start(_session_id: int) -> void:
	if finishing:
		columns.clear()
		layout_width = -1.0
		reply_rains.clear()
		active_reply_rain_count = 0
		finishing = false
	if tool_label_layer != null:
		tool_label_layer.show()
		tool_label_layer.queue_redraw()
	fall_boost = 0.0
	if storm != null:
		storm.restart()
	reasoning_energy = 0.28
	ensure_columns()
	queue_redraw()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	ensure_columns()
	finishing = true
	for column: RainColumn in columns:
		column.exit_head = column.head_y
		var column_exit_y := size.y + column.height + 48.0
		column.speed = maxf(END_DROP_MIN_SPEED, (column_exit_y - column.head_y) / END_DROP_SECONDS)
	# A reply rain is one rigid texture, so one speed has to clear its highest character inside
	# [constant END_DROP_SECONDS].
	for reply_rain: ReplyRain in reply_rains.values():
		if reply_rain.live <= 0:
			continue
		reply_rain.speed = maxf(END_DROP_MIN_SPEED, (size.y + 48.0 - reply_rain.top_y()) / END_DROP_SECONDS)
	reasoning_energy = 1.0 if StringUtils.is_not_blank(error_message) else 0.72
	queue_redraw()
	if storm != null:
		storm.lightning.clear()
	if tool_label_layer != null:
		tool_label_layer.hide()
	if not is_inside_tree():
		return
	while finishing and visible and RuntimeManager.runtimes.is_empty():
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
	elif stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
		begin_answer()
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	ensure_columns()
	var column_index := find_tool_column(tool_call_id, session_id)
	if column_index < 0:
		return
	var column := columns[column_index]
	column.tool_session = session_id
	column.tool_id = tool_call_id
	column.tool_label = compact_tool_name(tool_name)
	column.tool_state = ToolState.RUNNING
	column.tint_dirty = true
	column.highlight = 1.0
	column.release_pending = false
	column.head_y = column.step_y
	column.impact_pending = true
	reasoning_energy = 1.0
	if tool_label_layer != null:
		tool_label_layer.queue_redraw()
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var column_index := find_active_tool_column(tool_call_id, session_id)
	if column_index < 0:
		return
	var column := columns[column_index]
	# Bring a result back into view if the running head has already passed the bottom.
	if column.head_y > size.y:
		column.head_y = column.step_y
		column.cycle = (column.cycle + 1) % 16
	column.tool_state = ToolState.FAILED if result.is_error else ToolState.SUCCESS
	column.tint_dirty = true
	column.highlight = 1.0
	column.release_pending = true
	column.impact_pending = false
	if storm != null and size.x > 0.0 and size.y > 0.0:
		var at := Vector2(column.x / size.x, clampf(column.head_y / size.y, 0.40, 0.85))
		storm.lightning.strike(at, elapsed, column.tool_state)
	if tool_label_layer != null:
		tool_label_layer.queue_redraw()
	pass


func on_session_detached(session_id: int) -> void:
	for column: RainColumn in columns:
		if column.tool_state != ToolState.NONE and column.tool_session == session_id:
			clear_tool_column(column)
	if tool_label_layer != null:
		tool_label_layer.queue_redraw()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	ensure_columns()
	elapsed += delta
	var running := not finishing and not RuntimeManager.runtimes.is_empty()
	if running:
		offer_next_sentence()
	reasoning_energy = move_toward(reasoning_energy, 0.12, delta * 0.48)
	# A short attack and a slower release smooth out irregular stream chunks.
	var target := maxf(reasoning_energy - 0.12, 0.0)
	fall_boost = lerpf(fall_boost, target, 1.0 - exp(-delta * (9.0 if target > fall_boost else 3.0)))
	var travel := delta if finishing else delta * (1.0 + 0.5 * fall_boost)
	var redraw_labels := false
	var bottom := size.y
	for column: RainColumn in columns:
		column.head_y += column.speed * travel
		if column.impact_pending and column.head_y >= bottom * 0.36:
			column.impact_pending = false
			if storm != null and not finishing and size.x > 0.0:
				storm.lightning.strike(Vector2(column.x / size.x, 0.36), elapsed, column.tool_state)
		if column.release_pending and column.highlight > 0.0:
			redraw_labels = true
			column.tint_dirty = true
			column.highlight = move_toward(column.highlight, 0.0, delta * TOOL_HIGHLIGHT_FADE)
			if column.highlight == 0.0 and running:
				clear_tool_column(column)
		if running and column.head_y > bottom + column.height:
			recycle_column(column)
	if storm != null:
		storm.advance(delta, elapsed, size, fall_boost, finishing)
	if not reply_rains.is_empty():
		advance_reply_rains(delta)
		queue_redraw()
	update_instances()
	apply_shader_state()
	if redraw_labels and tool_label_layer != null:
		tool_label_layer.queue_redraw()
	pass


## Preserve overshoot across frames. Short, varying pauses avoid a synchronized second wave.
func recycle_column(column: RainColumn) -> void:
	column.head_y = fmod(column.head_y, size.y + column.height)
	column.cycle = (column.cycle + 1) % 16
	if column.release_pending:
		clear_tool_column(column)
	if column.tool_state == ToolState.NONE:
		column.head_y -= column.step_y * float(1 + (column.cycle * 7 + column.length) % 9)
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


## One buffer upload for all trails. Layout and tint rarely change, so most frames
## only write a vertical offset, reply opacity and the continuous head position.
func update_instances() -> void:
	if rain_multimesh == null or instance_buffer.is_empty():
		return
	for index in range(columns.size()):
		var offset := index * INSTANCE_STRIDE
		var column := columns[index]
		if layout_dirty:
			instance_buffer[offset] = column.step_y * 1.2
			instance_buffer[offset + 3] = column.x
			instance_buffer[offset + 5] = column.height
			instance_buffer[offset + 12] = float(column.length)
		if layout_dirty or column.tint_dirty:
			var tint := matrix_color
			if column.tool_state != ToolState.NONE:
				tint = matrix_color.lerp(tool_color(column.tool_state), column.highlight)
			instance_buffer[offset + 8] = tint.r
			instance_buffer[offset + 9] = tint.g
			instance_buffer[offset + 10] = tint.b
			instance_buffer[offset + 13] = column.highlight
			instance_buffer[offset + 15] = float(column.tool_state)
			column.tint_dirty = false
		# Keep the glyph grid stationary. The shader moves the bright front continuously
		# between rows, including the partial row ahead of the head.
		var step := column.step_y
		# Freeze the row identities during the final drop and move the whole strip.
		var head := (column.exit_head if finishing else column.head_y) / step
		var origin_y := (floorf(head) + 1.5) * step - column.height * 0.5
		if finishing:
			origin_y += column.head_y - column.exit_head
		instance_buffer[offset + 7] = origin_y
		instance_buffer[offset + 11] = 1.0
		instance_buffer[offset + 14] = head + column.cycle * 256.0
	layout_dirty = false
	if not reply_rains.is_empty() and can_show_replies():
		make_room_for_replies()
	rain_multimesh.buffer = instance_buffer
	pass


## Soften only the two nearest lanes as a reply enters and leaves. A tool always
## keeps its full intensity, even when a sentence crosses its lane.
func make_room_for_replies() -> void:
	for id: int in reply_rains:
		var reply := reply_rains[id]
		var center := reply.x / column_width - 0.5
		var visibility := smoothstep(-24.0, 36.0, minf(reply.bottom_y(), size.y - reply.top_y()))
		for index in range(maxi(0, floori(center)), mini(columns.size(), floori(center) + 2)):
			if columns[index].tool_state != ToolState.NONE:
				continue
			var weight := 1.0 - smoothstep(0.15, 0.88, absf(center - index))
			var offset := index * INSTANCE_STRIDE + 11
			instance_buffer[offset] = minf(instance_buffer[offset], 1.0 - 0.82 * weight * visibility)
	pass


func apply_shader_state() -> void:
	if rain_material == null:
		return
	rain_material.set_shader_parameter("flicker_time", elapsed)
	rain_material.set_shader_parameter("energy", reasoning_energy)
	pass


func sync_palette() -> void:
	if storm != null:
		storm.sync_palette()
	layout_dirty = true
	matrix_color = VisualColor.appearance_color(Color("15ff86").lerp(ThemeColor.accent_theme_color(), 0.22))
	reply_color = VisualColor.appearance_color(ThemeColor.accent_theme_color())
	if tool_label_layer != null:
		tool_label_layer.queue_redraw()
	queue_redraw()
	if rain_material != null:
		rain_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	pass


func clear_tool_column(column: RainColumn) -> void:
	column.tint_dirty = true
	column.tool_session = 0
	column.tool_id = ""
	column.tool_label = ""
	column.tool_state = ToolState.NONE
	column.highlight = 0.0
	column.release_pending = false
	column.impact_pending = false
	pass


func offer_next_sentence() -> bool:
	if not can_show_replies() or active_reply_rain_count >= mini(MAX_REPLY_RAINS, reply_capacity()):
		return false
	var sentence := ChatEntryCursor.take_next_sentence()
	if sentence.is_empty() or sentence.entry == null or sentence.entry.kind != ChatEntry.KIND_AGENT:
		return false
	ingest_sentence(sentence.text)
	return true


func ingest_sentence(sentence: String) -> void:
	spawn_reply_rain(sentence)
	queue_redraw()
	pass


## Reply cells are wider than rain lanes. Pause the cursor when every slot is occupied.
## Direct ingestion and window resizing always preserve existing sentences.
func reply_capacity(cell: int = reply_cell_size()) -> int:
	return maxi(1, floori(size.x / float(cell)))


func reply_slots(count: int) -> PackedInt32Array:
	var slots := PackedInt32Array()
	slots.resize(count)
	for reply: ReplyRain in reply_rains.values():
		slots[clampi(floori(reply.x * count / maxf(size.x, 1.0)), 0, count - 1)] += 1
	return slots


func choose_reply_x(slots: PackedInt32Array, id: int) -> float:
	var count := slots.size()
	# The golden ratio spreads successive sentences across the viewport.
	var best := floori(fposmod(id * 0.61803398875, 1.0) * count)
	for offset in range(count):
		if slots[best] == 0:
			break
		var index := (offset + id) % count
		if slots[index] < slots[best]:
			best = index
	slots[best] += 1
	return (float(best) + 0.5) * size.x / float(count)


func layout_replies() -> void:
	if reply_rains.is_empty():
		return
	var slots := PackedInt32Array()
	slots.resize(maxi(reply_capacity(), reply_rains.size()))
	for id: int in reply_rains:
		reply_rains[id].x = choose_reply_x(slots, id)
	queue_redraw()
	pass


func begin_answer() -> void:
	if storm != null and not finishing:
		storm.begin_answer(size)
	pass


func spawn_reply_rain(sentence: String) -> void:
	var characters := sentence.replace(" ", "").replace("\t", "").replace("\n", "").replace("\r", "").left(MAX_REPLY_CHARS)
	if characters.is_empty():
		return
	begin_answer()
	reply_sentence_index += 1
	var cell := reply_cell_size()
	var slots := reply_slots(reply_capacity(cell))
	var reply_rain := ReplyRain.new()
	reply_rain.text = characters
	reply_rain.x = choose_reply_x(slots, reply_sentence_index)
	reply_rain.cell = cell
	reply_rain.texture = build_reply_texture(characters, cell)
	reply_rain.baseline_y = -36.0
	reply_rain.speed = reply_rain_speed(characters.length())
	reply_rain.first_live = 0
	reply_rain.live = characters.length()
	reply_rains[reply_sentence_index] = reply_rain
	active_reply_rain_count += 1
	pass


static func build_reply_texture(text: String, cell: int = REPLY_CELL) -> ImageTexture:
	return ReplyAtlas.build_reply_texture(text.left(MAX_REPLY_CHARS), cell)


static func reply_cell_size() -> int:
	return ReplyAtlas.reply_cell_size()


static func reply_glyph_cell(character: String, cell: int = REPLY_CELL) -> Image:
	return ReplyAtlas.reply_glyph_cell(character, cell)


## Longer model sentences fall faster; short ones crawl. Ease-in keeps brief replies clearly slow.
static func reply_rain_speed(character_count: int) -> float:
	var length_factor := clampf(float(character_count) / REPLY_RAIN_FULL_SPEED_LENGTH, 0.0, 1.0)
	length_factor = length_factor * length_factor
	var base_speed := lerpf(MIN_REPLY_RAIN_SPEED, MAX_REPLY_RAIN_SPEED, length_factor)
	return clampf(base_speed * randf_range(0.92, 1.08), MIN_REPLY_RAIN_SPEED, MAX_REPLY_RAIN_SPEED)


## Resize in place so dragging the window cannot restart the curtain or lose active tools.
func ensure_columns() -> void:
	if size.x < 1.0 or is_equal_approx(layout_width, size.x) or finishing:
		return
	layout_width = size.x
	layout_dirty = true
	var count := clampi(floori(size.x / MIN_COLUMN_STEP), MAX_TOOL_COLUMNS, MAX_COLUMNS)
	column_width = size.x / float(count)
	if count < columns.size():
		for index in range(count, columns.size()):
			var column := columns[index]
			if column.tool_state != ToolState.NONE:
				columns[nearest_free_column(index % count, count)] = column
		columns.resize(count)
	while columns.size() < count:
		columns.append(create_column(columns.size()))
	for index in range(count):
		columns[index].x = (float(index) + 0.5) * column_width
	layout_replies()
	if tool_label_layer != null:
		tool_label_layer.queue_redraw()
	if rain_multimesh != null and rain_multimesh.instance_count != count:
		rain_multimesh.instance_count = count
		instance_buffer.resize(count * INSTANCE_STRIDE)
	update_instances()
	apply_shader_state()
	pass


## Depth couples speed, size and brightness, while independent launch phases break up diagonals.
func create_column(index: int) -> RainColumn:
	var rng := RandomNumberGenerator.new()
	rng.seed = ATLAS_SEED + index * 7919
	var depth := rng.randf()
	var column := RainColumn.new()
	column.speed = lerpf(MIN_COLUMN_SPEED, MAX_COLUMN_SPEED, depth)
	column.length = roundi(lerpf(MIN_TRAIL_LENGTH, MAX_TRAIL_LENGTH, depth))
	column.step_y = roundf(lerpf(15.0, 22.0, depth))
	column.height = float(column.length) * column.step_y
	# A few already falling trails bridge the gap until the next wave enters.
	column.head_y = rng.randf_range(0.0, size.y) if rng.randf() < 0.28 else -rng.randf_range(0.0, column.speed * 1.45)
	return column


func find_tool_column(tool_call_id: String, session_id: int = -1) -> int:
	if columns.is_empty() or tool_call_id.is_empty():
		return -1
	var active := find_active_tool_column(tool_call_id, session_id)
	if active >= 0:
		return active
	var busy := 0
	for column: RainColumn in columns:
		if not column.tool_id.is_empty():
			busy += 1
	if busy >= MAX_TOOL_COLUMNS:
		return -1
	return nearest_free_column(absi(tool_call_id.hash()) % columns.size(), columns.size())


## Walk every lane, preferring enough horizontal space for a caption.
func nearest_free_column(preferred: int, count: int) -> int:
	var best := -1
	var best_gap := -1
	var clearance := ceili(Typography.label_small * 10.0 / column_width)
	var occupied := PackedInt32Array()
	for index in range(count):
		if columns[index].tool_state != ToolState.NONE:
			occupied.append(index)
	for offset in range(count):
		var index := (preferred + offset) % count
		if columns[index].tool_state != ToolState.NONE:
			continue
		var gap := count
		for other in occupied:
			gap = mini(gap, absi(other - index))
		if gap >= clearance:
			return index
		if gap > best_gap:
			best = index
			best_gap = gap
	return best


func find_active_tool_column(tool_call_id: String, session_id: int = -1) -> int:
	for index: int in range(columns.size()):
		var column := columns[index]
		if column.tool_id.is_empty() or column.tool_id != tool_call_id:
			continue
		if session_id == -1 or column.tool_session == session_id:
			return index
	return -1


func can_show_replies() -> bool:
	return size.x >= 160.0 and size.y >= 140.0


func _draw() -> void:
	if not can_show_replies():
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
	for reply_rain: ReplyRain in reply_rains.values():
		if reply_rain.texture == null or reply_rain.live <= 0:
			continue
		var top_y := reply_rain.top_y()
		var bottom_y := reply_rain.bottom_y()
		if bottom_y < -float(reply_rain.cell) or top_y > size.y + float(reply_rain.cell):
			continue
		var height := bottom_y - top_y + float(reply_rain.cell)
		var region := Rect2(0.0, 0.0, float(reply_rain.cell), height)
		var origin := Vector2(reply_rain.x, top_y) - Vector2.ONE * (reply_rain.cell * 0.5)
		draw_texture_rect_region(reply_rain.texture, Rect2(origin.round(), region.size), region, Color(reply_color, 0.92))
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
