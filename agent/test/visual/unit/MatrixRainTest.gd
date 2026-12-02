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


func answer_creates_reply_rains_without_evicting_old_glyphs_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("The first reply rain must remain visible.")
	var first_text := effect.reply_glyphs[0].text
	for index in range(80):
		effect.ingest_sentence("answer %d with enough characters to fill columns." % index)
	assert(effect.active_reply_rain_count > MatrixRain.MAX_REPLY_RAINS)
	assert(effect.reply_glyphs[0].text == first_text)
	effect.free()
	pass


func reply_glyphs_keep_their_character_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_columns()
	effect.ingest_sentence("Stable reply rain speed across its characters.")
	var first_text := effect.reply_glyphs[0].text
	var first_rain_speed := effect.reply_glyphs[0].speed
	for reply_glyph: MatrixRain.ReplyGlyph in effect.reply_glyphs:
		assert(reply_glyph.speed >= MatrixRain.MIN_REPLY_RAIN_SPEED)
		assert(reply_glyph.speed <= MatrixRain.MAX_REPLY_RAIN_SPEED)
		assert(is_equal_approx(reply_glyph.speed, first_rain_speed))
	effect.visible = true
	effect._process(0.5)
	assert(effect.reply_glyphs[0].text == first_text)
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
	for reply_glyph: MatrixRain.ReplyGlyph in effect.reply_glyphs:
		assert(reply_glyph.speed <= MatrixRain.MAX_REPLY_RAIN_SPEED)
		assert(reply_glyph.speed <= MatrixRain.MIN_COLUMN_SPEED)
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
	for reply_glyph: MatrixRain.ReplyGlyph in effect.reply_glyphs:
		assert(reply_glyph.speed >= MatrixRain.END_DROP_MIN_SPEED)
	effect.visible = true
	effect._process(MatrixRain.END_DROP_SECONDS)
	for column: MatrixRain.RainColumn in effect.columns:
		var tail_y := column.head_y - float(column.length - 1) * column.step_y
		assert(tail_y > effect.size.y)
	assert(effect.reply_glyphs.is_empty())
	effect.free()
	pass
