class_name WarpedTextWall
extends VisualEffect

## The atlas holds undistorted answer text. The shader bends the full page,
## keeping each glyph attached to its moving row through every fold.

const WALL_SHADER: Shader = preload("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gdshader")
const COLUMN_CELLS := 18
const CELL_WIDTH := 18
const ATLAS_SCALE := 2
const FONT_SIZE := 14 * ATLAS_SCALE
const LINE_HEIGHT := 20
const ATLAS_COLUMNS := 64
const TEXT_LIMIT := 4000
## Keep the buffer small during streaming while still allowing the next column
## to continue the answer below the visible rows.
const EXTRA_ROWS := 24
const STREAM_REBUILD_INTERVAL := 0.5
const ROW_GROUPS := 3
const TEXT_BLEND_SECONDS := STREAM_REBUILD_INTERVAL
const REVEAL_SECONDS := 0.85
const FIRST_UPDATE_INTERVAL := 0.12
const MAX_MOTION_STEP := 1.0 / 30.0


class AtlasPainter extends Control:
	var font: Font
	var glyphs := PackedStringArray()


	func _draw() -> void:
		if font == null:
			return
		var tile := Vector2i(CELL_WIDTH, LINE_HEIGHT) * ATLAS_SCALE
		var ascent := floorf((tile.y + font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5)
		for glyph_index in range(glyphs.size()):
			var column := glyph_index % ATLAS_COLUMNS
			var row := glyph_index / ATLAS_COLUMNS
			var glyph := glyphs[glyph_index]
			var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			var x := column * tile.x + floorf((tile.x - width) * 0.5)
			var baseline := row * tile.y + ascent
			draw_string(font, Vector2(x, baseline), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
		pass


var surface: ColorRect
var wall_material: ShaderMaterial
var atlas_viewport: SubViewport
var atlas_painter: AtlasPainter
var glyph_map_texture: ImageTexture
var elapsed := 0.0
var opening_text := ""
var stream_text := ""
var answer_started_at := -1.0
var presentation_size := Vector2i.ZERO
var source_revision := 0
var rendered_revision := -1
var rebuild_cooldown := 0.0
var next_row_group := 0
var pending_rows := false
var target_lines: Array[PackedStringArray] = []
var displayed_lines: Array[PackedStringArray] = []
var wall_font: Font
var glyph_slots: Dictionary[String, int] = {}


func _ready() -> void:
	super._ready()
	wall_font = Fonts.code()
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
	atlas_viewport.size = Vector2i(CELL_WIDTH * ATLAS_COLUMNS, LINE_HEIGHT) * ATLAS_SCALE
	add_child(atlas_viewport)
	atlas_painter = AtlasPainter.new()
	atlas_painter.font = wall_font
	atlas_painter.glyphs = PackedStringArray([" "])
	atlas_painter.size = Vector2(atlas_viewport.size)
	atlas_viewport.add_child(atlas_painter)
	pass


## Use only the current user bubble while waiting. The runtime appends it before
## agent_start. Do not include hidden context, reasoning, or tool arguments.
func on_agent_start(session_id: int) -> void:
	elapsed = 0.0
	answer_started_at = -1.0
	opening_text = ""
	var session := AgentSessionStore.load_session(session_id)
	if session != null:
		var index := ChatEntryCursor.find_latest_user_entry(session.chat_entries)
		if index < session.chat_entries.size():
			opening_text = session.chat_entries[index].body.strip_edges().left(TEXT_LIMIT)
		if opening_text.is_empty():
			opening_text = I18n.t("agent.toolbar.visual_warped_text_wall")
	# A queued run can reuse the previous effect during its fade. Never blend
	# the preceding session's page into the new prompt.
	if not opening_text.is_empty():
		displayed_lines = []
	stream_text = ""
	source_revision += 1
	rebuild_cooldown = 0.0
	rebuild_presentation()
	pass


## Only the first printable answer delta replaces the opening page. Further
## tool-only turns leave the current page and animation clock untouched.
func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if stream_kind != OpenAiClient.STREAM_KIND_CONTENT or chunk.is_empty():
		return
	if answer_started_at < 0.0:
		if chunk.strip_edges().is_empty():
			return
		answer_started_at = elapsed
		opening_text = ""
	var next := (stream_text + chunk.replace("\n", " ")).right(TEXT_LIMIT)
	if next != stream_text:
		stream_text = next
		source_revision += 1
	pass


## A short reply can arrive and finish in the same frame. Let the opening
## reveal and the first answer reach the screen before VisualControl fades it.
func on_agent_end(_session_id: int, error_message: String) -> void:
	if not error_message.is_empty() or not is_inside_tree():
		return
	var until := REVEAL_SECONDS
	if answer_started_at >= 0.0:
		until = maxf(until, answer_started_at + FIRST_UPDATE_INTERVAL + (ROW_GROUPS - 1) * STREAM_REBUILD_INTERVAL)
	if until > elapsed:
		await get_tree().create_timer(until - elapsed).timeout
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	# Do not replay a stalled main thread's entire time gap in one visible frame.
	var step := clampf(delta, 0.0, MAX_MOTION_STEP)
	elapsed += step
	rebuild_cooldown = maxf(0.0, rebuild_cooldown - step)
	if (rendered_revision != source_revision or pending_rows) and rebuild_cooldown <= 0.0:
		rebuild_character_map()
	wall_material.set_shader_parameter("elapsed", elapsed)
	pass


func rebuild_presentation() -> void:
	if wall_material == null or size.x < 2.0 or size.y < 2.0:
		return
	var resolution := Vector2i(maxi(2, roundi(size.x)), maxi(2, roundi(size.y)))
	if resolution == presentation_size and rendered_revision == source_revision:
		return
	var rebuild := resolution.y != presentation_size.y or rendered_revision != source_revision
	presentation_size = resolution
	if rebuild:
		rebuild_character_map()
	wall_material.set_shader_parameter("resolution", Vector2(resolution))
	wall_material.set_shader_parameter("glyph_atlas", atlas_viewport.get_texture())
	wall_material.set_shader_parameter("elapsed", elapsed)
	sync_palette()
	pass


func rebuild_character_map() -> void:
	if presentation_size == Vector2i.ZERO:
		return
	# One column suffices even on wide monitors. Store atlas coordinates directly,
	# so long answers are not limited to 255 distinct characters.
	var grid_size := Vector2i(COLUMN_CELLS + 1, ceili(float(presentation_size.y) / LINE_HEIGHT) + EXTRA_ROWS)
	var resized_map := glyph_map_texture == null or glyph_map_texture.get_height() != grid_size.y
	if resized_map or rendered_revision != source_revision:
		var text := opening_text if answer_started_at < 0.0 else stream_text
		text = text.replace("\t", " ").replace("\n", " ").replace("\r", " ").strip_edges()
		target_lines = wrapped_lines(text, COLUMN_CELLS, grid_size.y)
		rendered_revision = source_revision
	if not resized_map and rebuild_cooldown > 0.0 and not target_lines.is_empty():
		pending_rows = target_lines != displayed_lines
		return
	var lines := next_display_lines()
	if not resized_map and lines == displayed_lines:
		return
	surface.visible = not lines.is_empty()
	rebuild_cooldown = STREAM_REBUILD_INTERVAL if surface.visible else 0.0
	if displayed_lines.is_empty() and surface.visible:
		# Fold the next few tokens in before the first repeated word is fully lit.
		rebuild_cooldown = FIRST_UPDATE_INTERVAL
		wall_material.set_shader_parameter("reveal_start", elapsed)
		wall_material.set_shader_parameter("reveal_seconds", REVEAL_SECONDS)
	# Both pages share one atlas. RG addresses the new glyph and BA the previous
	# one, so a changed row can dissolve without moving the sheet or its neighbours.
	var blend := not lines.is_empty() and lines.size() == displayed_lines.size()
	rebuild_glyph_atlas(lines + displayed_lines if blend else lines)
	wall_material.set_shader_parameter("blend_start", elapsed if blend else -TEXT_BLEND_SECONDS)
	wall_material.set_shader_parameter("blend_seconds", TEXT_BLEND_SECONDS)
	var pixels := PackedByteArray()
	pixels.resize(grid_size.x * grid_size.y * 4)
	for row in range(lines.size()):
		var line := lines[row]
		var previous := displayed_lines[row] if blend else line
		for column in range(maxi(line.size(), previous.size())):
			var slot := glyph_slots[line[column]] if column < line.size() else 0
			var old_slot := glyph_slots[previous[column]] if column < previous.size() else 0
			var offset := (row * grid_size.x + column) * 4
			pixels[offset] = slot % ATLAS_COLUMNS
			pixels[offset + 1] = slot / ATLAS_COLUMNS
			pixels[offset + 2] = old_slot % ATLAS_COLUMNS
			pixels[offset + 3] = old_slot / ATLAS_COLUMNS
	displayed_lines = lines
	var image := Image.create_from_data(grid_size.x, grid_size.y, false, Image.FORMAT_RGBA8, pixels)
	if glyph_map_texture == null:
		glyph_map_texture = ImageTexture.create_from_image(image)
	elif glyph_map_texture.get_width() == grid_size.x and glyph_map_texture.get_height() == grid_size.y:
		glyph_map_texture.update(image)
	else:
		glyph_map_texture.set_image(image)
	wall_material.set_shader_parameter("atlas_size", Vector2(atlas_viewport.size) / ATLAS_SCALE)
	wall_material.set_shader_parameter("cell_size", Vector2(CELL_WIDTH, LINE_HEIGHT))
	wall_material.set_shader_parameter("glyph_map", glyph_map_texture)
	wall_material.set_shader_parameter("glyph_map_size", Vector2(grid_size))
	pass


## Short answers repeat to fill the sheet, so appending even one character can
## reflow almost every row. Rotate through interleaved rows and keep draining
## the last update after streaming stops. New deltas supersede queued text.
func next_display_lines() -> Array[PackedStringArray]:
	if target_lines.size() != displayed_lines.size() or target_lines.is_empty():
		next_row_group = 0
		pending_rows = false
		return target_lines
	var lines := displayed_lines.duplicate()
	# Skip groups with no changes instead of waiting a full interval for each.
	for group in range(ROW_GROUPS):
		var start := next_row_group
		next_row_group = (next_row_group + 1) % ROW_GROUPS
		for row in range(start, lines.size(), ROW_GROUPS):
			lines[row] = target_lines[row]
		if lines != displayed_lines:
			break
	pending_rows = lines != target_lines
	return lines


func rebuild_glyph_atlas(lines: Array[PackedStringArray]) -> void:
	var glyphs := PackedStringArray([" "])
	glyph_slots = {" ": 0}
	for line in lines:
		for glyph in line:
			if glyph_slots.has(glyph):
				continue
			glyph_slots[glyph] = glyphs.size()
			glyphs.append(glyph)
	if atlas_painter.glyphs == glyphs:
		return
	atlas_viewport.size = Vector2i(CELL_WIDTH * ATLAS_COLUMNS, ceili(float(glyphs.size()) / ATLAS_COLUMNS) * LINE_HEIGHT) * ATLAS_SCALE
	atlas_painter.size = Vector2(atlas_viewport.size)
	atlas_painter.glyphs = glyphs
	atlas_painter.queue_redraw()
	atlas_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	if wall_material == null:
		return
	var accent := ThemeColor.accent_theme_color()
	var ink := VisualColor.appearance_color(accent)
	var dark := ThemeColor.is_dark_theme()
	wall_material.set_shader_parameter("ink_color", ink)
	wall_material.set_shader_parameter("crest_color", ink.lerp(Color.WHITE, 0.66) if dark else ink.darkened(0.24))
	wall_material.set_shader_parameter("shadow_color", VisualColor.appearance_color(accent, 0.09))
	wall_material.set_shader_parameter("ink_alpha", 0.94 if dark else 0.76)
	pass


## One cell holds a wide glyph or two monospace ASCII characters. Pair only
## inside a line so a displacement can never tear a wide glyph in half.
static func wrapped_lines(text: String, columns: int, row_count: int) -> Array[PackedStringArray]:
	var lines: Array[PackedStringArray] = []
	var words := text.split(" ", false)
	if words.is_empty() or columns <= 0:
		return lines
	var line := PackedStringArray()
	var word_index := 0
	while lines.size() < row_count:
		var word := words[word_index]
		word_index = (word_index + 1) % words.size()
		if not line.is_empty():
			var remaining := (columns - line.size()) * 2
			if can_pair(line[-1]):
				remaining += 1
			# Keep Latin words intact. Unbroken CJK passages can wrap at any cell.
			var ascii := word.length() == word.to_utf8_buffer().size()
			var needed := word.length() if ascii else 2
			if remaining < needed + 1:
				lines.append(line)
				if lines.size() == row_count:
					return lines
				line = PackedStringArray()
			else:
				word = " " + word
		for index in range(word.length()):
			var character := word.substr(index, 1)
			if not line.is_empty() and can_pair(line[-1]) and can_pair(character):
				line[-1] += character
				continue
			if line.size() == columns:
				lines.append(line)
				if lines.size() == row_count:
					return lines
				line = PackedStringArray()
			line.append(character)
	return lines


static func can_pair(glyph: String) -> bool:
	return glyph.length() == 1 and glyph.unicode_at(0) < 128
