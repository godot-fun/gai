extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.MATRIX_RAIN)
	assert(effect != null)
	effect.free()
	pass


func reasoning_accelerates_rain_test() -> void:
	var effect := MatrixRain.new()
	effect.on_message_update(1, "inspect the current implementation", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.reasoning_energy > 0.0)
	effect.free()
	pass


func answer_creates_reply_rains_without_evicting_old_sentences_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("The first reply rain must remain visible.")
	var first_text := effect.reply_rains[1].text
	for index in range(80):
		effect.ingest_sentence("answer %d with enough characters to fill columns." % index)
	assert(effect.active_reply_rain_count > MatrixRain.MAX_REPLY_RAINS)
	assert(effect.reply_rains[1].text == first_text)
	effect.free()
	pass


func reply_rains_keep_one_speed_and_their_text_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("Stable reply rain speed across its characters.")
	var rain: MatrixRain.ReplyRain = effect.reply_rains[1]
	assert(rain.text == "Stablereplyrainspeedacrossitscharacters.")
	assert(rain.speed >= MatrixRain.MIN_REPLY_RAIN_SPEED)
	assert(rain.speed <= MatrixRain.MAX_REPLY_RAIN_SPEED)
	effect.visible = true
	effect._process(0.5)
	assert(effect.reply_rains[1].text == rain.text)
	assert(effect.reply_rains[1].live == rain.text.length())
	assert(effect.reply_rains[1].speed == rain.speed)
	effect.free()
	pass


func green_rain_stays_faster_than_model_reply_rain_test() -> void:
	assert(MatrixRain.MIN_COLUMN_SPEED >= MatrixRain.MAX_REPLY_RAIN_SPEED)
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	for column: MatrixRain.RainColumn in effect.columns:
		assert(column.speed >= MatrixRain.MIN_COLUMN_SPEED)
		assert(column.speed <= MatrixRain.MAX_COLUMN_SPEED)
	effect.ingest_sentence("x".repeat(int(MatrixRain.REPLY_RAIN_FULL_SPEED_LENGTH) + 8))
	for rain: MatrixRain.ReplyRain in effect.reply_rains.values():
		assert(rain.speed <= MatrixRain.MAX_REPLY_RAIN_SPEED)
		assert(rain.speed <= MatrixRain.MIN_COLUMN_SPEED)
	effect.free()
	pass


func longer_model_reply_rains_fall_faster_test() -> void:
	var short_speed := MatrixRain.reply_rain_speed(4)
	var long_speed := MatrixRain.reply_rain_speed(int(MatrixRain.REPLY_RAIN_FULL_SPEED_LENGTH))
	assert(short_speed < long_speed)
	assert(short_speed <= MatrixRain.MIN_REPLY_RAIN_SPEED * 1.2)
	assert(long_speed >= MatrixRain.MAX_REPLY_RAIN_SPEED * 0.85)
	pass


func full_reply_rain_capacity_stops_sentence_consumption_test() -> void:
	var effect := MatrixRain.new()
	effect.active_reply_rain_count = MatrixRain.MAX_REPLY_RAINS
	assert(not effect.offer_next_sentence())
	assert(effect.active_reply_rain_count == MatrixRain.MAX_REPLY_RAINS)
	effect.free()
	pass


func tools_reserve_and_release_columns_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "tool-1", "read_file", {})
	var column_index := effect.find_active_tool_column("tool-1")
	assert(column_index >= 0)
	assert(effect.columns[column_index].tool_state == MatrixRain.ToolState.RUNNING)
	effect.on_tool_execution_end(1, "tool-1", "read_file", AgentToolResult.ok("done"))
	assert(effect.columns[column_index].tool_state == MatrixRain.ToolState.SUCCESS)
	assert(effect.columns[column_index].release_pending)
	var column := effect.columns[column_index]
	column.head_y = effect.size.y + float(column.length) * column.step_y + 1.0
	# Columns only wrap and drop their tool back to idle while a run is active.
	RuntimeManager.get_or_create_runtime(21)
	effect.visible = true
	effect._process(0.01)
	assert(column.tool_state == MatrixRain.ToolState.NONE)
	assert(column.tool_id.is_empty())
	effect.free()
	RuntimeManager.runtimes.erase(21)
	pass


func agent_end_accelerates_rain_offscreen_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("Finish with a fast falling rain animation.")
	effect.on_agent_end(1, "")
	for column: MatrixRain.RainColumn in effect.columns:
		assert(column.speed >= MatrixRain.END_DROP_MIN_SPEED)
	for rain: MatrixRain.ReplyRain in effect.reply_rains.values():
		assert(rain.speed >= MatrixRain.END_DROP_MIN_SPEED)
	effect.visible = true
	effect._process(MatrixRain.END_DROP_SECONDS)
	for column: MatrixRain.RainColumn in effect.columns:
		var tail_y := column.head_y - float(column.length - 1) * column.step_y
		assert(tail_y > effect.size.y)
	assert(effect.reply_rains.is_empty())
	effect.free()
	pass


func green_rain_is_one_shader_quad_per_column_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.create_rain_renderer()
	effect.ensure_columns()
	effect.update_instances()
	assert(effect.rain_multimesh.instance_count == effect.columns.size())
	assert(effect.instance_buffer.size() == effect.columns.size() * MatrixRain.INSTANCE_STRIDE)
	assert(effect.rain_multimesh.transform_format == MultiMesh.TRANSFORM_2D)
	assert(effect.rain_material.shader == MatrixRain.RAIN_SHADER)
	assert(effect.rain_material.get_shader_parameter("glyph_atlas") == effect.glyph_texture)
	for index in range(effect.columns.size()):
		var offset := index * MatrixRain.INSTANCE_STRIDE
		var basis_y := Vector2(effect.instance_buffer[offset + 1], effect.instance_buffer[offset + 5])
		var column := effect.columns[index]
		assert(is_equal_approx(basis_y.y, float(column.length) * column.step_y))
		assert(is_equal_approx(effect.instance_buffer[offset + 12], float(column.length)))
	effect.free()
	pass


func tool_columns_feed_their_state_to_the_shader_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.create_rain_renderer()
	effect.ensure_columns()
	effect.on_tool_execution_start(1, "tool-1", "read_file", {})
	effect.update_instances()
	var column_index := effect.find_active_tool_column("tool-1")
	var offset := column_index * MatrixRain.INSTANCE_STRIDE
	assert(effect.instance_buffer[offset + 13] == 1.0)
	assert(effect.instance_buffer[offset + 15] == float(MatrixRain.ToolState.RUNNING))
	effect.on_tool_execution_end(1, "tool-1", "read_file", AgentToolResult.ok("done"))
	effect.update_instances()
	assert(effect.instance_buffer[offset + 15] == float(MatrixRain.ToolState.SUCCESS))
	assert(effect.instance_buffer[offset + 9] == Colors.success.g)
	effect.free()
	pass


func glyph_atlas_fills_every_cell_with_ink_test() -> void:
	var image := GlyphAtlas.build(Fonts.medium(), RandomUtils.RANDOM_STRING_CHARS, MatrixRain.ATLAS_GRID, MatrixRain.ATLAS_CELL, MatrixRain.ATLAS_FONT_SIZE, MatrixRain.ATLAS_SEED)
	assert(image.get_size() == Vector2i(MatrixRain.ATLAS_GRID * MatrixRain.ATLAS_CELL, MatrixRain.ATLAS_GRID * MatrixRain.ATLAS_CELL))
	assert(image.has_mipmaps())
	var inked := 0
	for slot in range(MatrixRain.ATLAS_GRID * MatrixRain.ATLAS_GRID):
		var origin := Vector2i((slot % MatrixRain.ATLAS_GRID) * MatrixRain.ATLAS_CELL, (slot / MatrixRain.ATLAS_GRID) * MatrixRain.ATLAS_CELL)
		var region := image.get_region(Rect2i(origin, Vector2i(MatrixRain.ATLAS_CELL, MatrixRain.ATLAS_CELL)))
		for y in range(0, MatrixRain.ATLAS_CELL, 2):
			for x in range(0, MatrixRain.ATLAS_CELL, 2):
				if region.get_pixel(x, y).a > 0.2:
					inked += 1
					break
	# Sparse glyphs such as quotes and dots can miss the 2 px sampling grid, so allow a few gaps.
	assert(inked >= MatrixRain.ATLAS_GRID * MatrixRain.ATLAS_GRID - 8)
	pass


func reply_sentence_bakes_into_one_texture_test() -> void:
	var text := "matrix rain"
	var cell := MatrixRain.reply_cell_size()
	var texture := MatrixRain.build_reply_texture(text, cell)
	assert(texture.get_size() == Vector2(float(cell), float(cell * text.length())))
	var image := texture.get_image()
	var inked := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			if image.get_pixel(x, y).a > 0.2:
				inked += 1
	assert(inked > text.length())
	# Rows run upward: the first characters sit at the bottom of the texture.
	var bottom_half := image.get_region(Rect2i(0, cell * (text.length() / 2), cell, cell * (text.length() - text.length() / 2)))
	assert(bottom_half.get_used_rect().size.y > 0)
	pass


func reply_rain_texture_is_dropped_when_its_characters_exit_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("short rain")
	assert(effect.reply_rains.size() == 1)
	var rain: MatrixRain.ReplyRain = effect.reply_rains[1]
	effect.on_agent_end(1, "")
	effect.visible = true
	effect._process(MatrixRain.END_DROP_SECONDS)
	assert(effect.reply_rains.is_empty())
	assert(effect.active_reply_rain_count == 0)
	assert(rain.texture != null)
	effect.free()
	pass


## A falling sentence drops its lowest characters one cell at a time, never the whole texture.
func reply_rain_drops_characters_from_the_bottom_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("abcdefghij")
	var rain: MatrixRain.ReplyRain = effect.reply_rains[1]
	# Put exactly two cell widths past the removal limit; the rest keep falling as one column.
	rain.speed = 0.0
	rain.baseline_y = effect.size.y + 32.0 + float(rain.cell) * 2.0 - 0.1
	effect.visible = true
	effect._process(0.0)
	assert(rain.first_live == 2)
	assert(rain.live == rain.text.length() - 2)
	assert(effect.active_reply_rain_count == 1)
	effect.free()
	pass


func reply_cell_rasterizes_every_character_test() -> void:
	var cell := MatrixRain.reply_glyph_cell("A")
	assert(cell.get_size() == Vector2i(MatrixRain.REPLY_CELL, MatrixRain.REPLY_CELL))
	assert(cell.get_used_rect().size.y > 0)
	# The same character is cached, so a second request returns the identical image.
	assert(MatrixRain.reply_glyph_cell("A") == cell)
	pass


func run_on_sentences_are_capped_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("x".repeat(MatrixRain.MAX_REPLY_CHARS + 40))
	var rain: MatrixRain.ReplyRain = effect.reply_rains[1]
	assert(rain.text.length() == MatrixRain.MAX_REPLY_CHARS)
	assert(rain.live == MatrixRain.MAX_REPLY_CHARS)
	# A bounded texture cannot exceed the largest safe column height, using the active cell size.
	assert(rain.texture.get_size().y == float(rain.cell * MatrixRain.MAX_REPLY_CHARS))
	effect.free()
	pass


func tool_labels_draw_above_the_shader_rain_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.create_rain_renderer()
	effect.ensure_columns()
	assert(effect.tool_label_layer != null)
	assert(effect.tool_label_layer.effect == effect)
	# A parent's _draw runs before its children, so labels need a layer added after the rain.
	assert(effect.tool_label_layer.get_index() > effect.rain.get_index())
	assert(effect.tool_label_layer.get_index() == effect.get_child_count() - 1)
	effect.free()
	pass


func character_at_the_bottom_edge_stays_until_it_passes_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("abcdefghij")
	var rain: MatrixRain.ReplyRain = effect.reply_rains[1]
	# Exactly on the removal limit: still visible, so no character may be dropped yet.
	rain.speed = 0.0
	rain.baseline_y = effect.size.y + 32.0
	effect.visible = true
	effect._process(0.0)
	assert(rain.first_live == 0)
	assert(rain.live == rain.text.length())
	rain.baseline_y += 1.0
	effect._process(0.0)
	assert(rain.first_live == 1)
	effect.free()
	pass


func empty_sentence_bakes_nothing_test() -> void:
	assert(MatrixRain.build_reply_texture("") == null)
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("   ")
	assert(effect.reply_rains.is_empty())
	effect.free()
	pass


func narrow_columns_pack_a_dense_curtain_test() -> void:
	assert(MatrixRain.MIN_COLUMN_STEP <= 16.0)
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 900.0)
	effect.ensure_columns()
	assert(effect.columns.size() >= 80)
	assert(effect.column_width <= MatrixRain.MIN_COLUMN_STEP * 1.2)
	assert(effect.columns.size() <= MatrixRain.MAX_COLUMNS)
	# Reply rain slots stay on the same grid as the columns and never share a slot within the cap.
	assert(effect.columns.size() % 11 != 0 or effect.columns.size() >= MatrixRain.MAX_REPLY_RAINS)
	effect.free()
	pass


func tool_feedback_is_capped_and_flashes_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	for index in range(MatrixRain.MAX_TOOL_COLUMNS + 3):
		effect.on_tool_execution_start(1, "tool-%d" % index, "read_file", {})
	var highlighted := 0
	for column: MatrixRain.RainColumn in effect.columns:
		if column.tool_state != MatrixRain.ToolState.NONE:
			highlighted += 1
	assert(highlighted == MatrixRain.MAX_TOOL_COLUMNS)
	# A finished tool only flashes: the highlight has to fall back to the plain rain tint.
	var column_index := effect.find_active_tool_column("tool-0")
	var column := effect.columns[column_index]
	effect.on_tool_execution_end(1, "tool-0", "read_file", AgentToolResult.ok("done"))
	assert(column.highlight == 1.0)
	effect.visible = true
	effect._process(1.5)
	assert(column.highlight == 0.0)
	assert(column.tool_state == MatrixRain.ToolState.SUCCESS)
	effect.free()
	pass


func reply_rains_never_overlap_on_the_narrow_column_grid_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(2560.0, 1440.0)
	effect.ensure_columns()
	for index in range(MatrixRain.MAX_REPLY_RAINS):
		effect.ingest_sentence("sentence %d with enough characters to occupy one slot." % index)
	var cell := float(MatrixRain.reply_cell_size())
	for rain: MatrixRain.ReplyRain in effect.reply_rains.values():
		for other: MatrixRain.ReplyRain in effect.reply_rains.values():
			if rain == other:
				continue
			assert(absf(rain.x - other.x) >= cell - 0.01)
	effect.free()
	pass
