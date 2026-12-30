extends RefCounted

const Flight := MatrixRain.Storm.Dragon.Flight


static func visual_type_test() -> void:
	var effect := Visuals.create(Visuals.Type.MATRIX_RAIN)
	assert(effect != null)
	effect.free()
	pass


func reasoning_accelerates_rain_test() -> void:
	var effect := MatrixRain.new()
	effect.on_message_update(1, "inspect the current implementation", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.reasoning_energy > 0.0)
	effect.size = Vector2(1280, 720)
	effect.ensure_columns()
	var column := effect.columns[0]
	column.head_y = 0.0
	effect.visible = true
	effect._process(0.1)
	assert(column.head_y > column.speed * 0.1)
	assert(column.speed <= MatrixRain.MAX_COLUMN_SPEED)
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


func green_rain_is_one_shader_strip_per_column_test() -> void:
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
	var image := GlyphAtlas.build(Fonts.medium(), MatrixRain.GLYPHS, MatrixRain.ATLAS_GRID, MatrixRain.ATLAS_CELL, MatrixRain.ATLAS_FONT_SIZE, MatrixRain.ATLAS_SEED)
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
	var effect := MatrixRain.new()
	effect.size = Vector2(1280.0, 900.0)
	effect.ensure_columns()
	assert(effect.columns.size() >= 80)
	assert(effect.column_width <= MatrixRain.MIN_COLUMN_STEP * 1.2)
	assert(effect.columns.size() <= MatrixRain.MAX_COLUMNS)
	assert(effect.reply_capacity() * MatrixRain.reply_cell_size() <= effect.size.x)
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


func reply_slots_stay_inside_and_reflow_test() -> void:
	var effect := MatrixRain.new()
	var cell := MatrixRain.reply_cell_size()
	effect.size = Vector2(1540, 720)
	effect.ensure_columns()
	for index in 11:
		effect.ingest_sentence("回复 %d" % index)
	for width in [1540, 11 * cell, 1280]:
		effect.size.x = width
		effect.ensure_columns()
		var occupied: Array[float] = []
		for rain: MatrixRain.ReplyRain in effect.reply_rains.values():
			assert(rain.x >= 0.5 * cell and rain.x <= width - 0.5 * cell)
			for x in occupied:
				assert(absf(x - rain.x) >= cell - 0.01)
			occupied.append(rain.x)
	assert(effect.active_reply_rain_count == 11)
	effect.free()
	pass


func resizing_preserves_motion_and_active_tools_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1920, 1080)
	effect.create_rain_renderer()
	effect.ensure_columns()
	var first := effect.columns[0]
	first.head_y = 217.0
	effect.size.x += 1.0
	effect.ensure_columns()
	assert(effect.columns[0] == first and first.head_y == 217.0)
	for id in 3:
		effect.on_tool_execution_start(id, "parallel", "read_file", {})
	effect.size.x = 300
	effect.ensure_columns()
	assert(effect.rain_multimesh.instance_count == effect.columns.size())
	for id in 3:
		assert(effect.find_active_tool_column("parallel", id) >= 0)
	effect.on_session_detached(1)
	assert(effect.find_active_tool_column("parallel", 1) == -1)
	var index := effect.find_active_tool_column("parallel", 2)
	effect.columns[index].head_y = effect.size.y + 10.0
	effect.on_tool_execution_end(2, "parallel", "read_file", AgentToolResult.error("failed"))
	assert(effect.columns[index].head_y < effect.size.y)
	assert(effect.columns[index].tool_state == MatrixRain.ToolState.FAILED)
	assert(effect.columns[effect.find_active_tool_column("parallel", 0)].tool_state == MatrixRain.ToolState.RUNNING)
	effect.free()
	pass


func head_moves_between_stationary_rows_then_releases_on_exit_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(960, 540)
	effect.create_rain_renderer()
	effect.ensure_columns()
	var column := effect.columns[0]
	column.head_y = column.step_y * 2.1
	effect.update_instances()
	var origin := effect.instance_buffer[7]
	var phase := effect.instance_buffer[14]
	column.head_y += column.step_y * 0.6
	effect.update_instances()
	assert(is_equal_approx(effect.instance_buffer[7], origin))
	assert(is_equal_approx(effect.instance_buffer[14] - phase, 0.6))
	effect.on_agent_end(1, "")
	column.head_y += 5.0
	effect.update_instances()
	assert(is_equal_approx(effect.instance_buffer[7], origin + 5.0))
	effect.free()
	pass


func restart_during_exit_restores_regular_rain_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(960, 540)
	effect.on_agent_start(1)
	effect.ingest_sentence("first")
	effect.on_tool_execution_start(1, "old", "shell", {})
	effect.on_agent_end(1, "")
	effect.on_agent_start(2)
	assert(effect.reply_rains.is_empty() and effect.active_reply_rain_count == 0)
	assert(effect.find_active_tool_column("old") == -1)
	assert(not effect.finishing)
	for column in effect.columns:
		assert(column.speed <= MatrixRain.MAX_COLUMN_SPEED)
	effect.free()
	pass


func reply_space_restores_when_text_exits_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280, 720)
	effect.create_rain_renderer()
	effect.ensure_columns()
	effect.ingest_sentence("文字")
	var rain := effect.reply_rains[1]
	rain.baseline_y = 200.0
	var index := floori(rain.x / effect.column_width)
	var alpha := index * MatrixRain.INSTANCE_STRIDE + 11
	effect.update_instances()
	assert(effect.instance_buffer[alpha] < 1.0)
	effect.advance_reply_rains(20.0)
	effect.update_instances()
	assert(effect.instance_buffer[alpha] == 1.0)
	effect.free()
	pass


## A fixed stream makes failures replayable without fixing the production sky.
static func seeded_flight() -> Flight:
	var flight := Flight.new()
	flight.rng.seed = 3122661
	flight.restart()
	return flight


static func next_crossing(flight: Flight) -> void:
	for attempt in 3:
		flight.begin_pass()
		if not flight.path.is_glimpse():
			return
	assert(false, "Expected a flight after two short sightings")
	pass


static func next_glimpse(flight: Flight, kind: Flight.DragonPath.Passage, view: Vector2) -> void:
	for attempt in 48:
		flight.advance(view, flight.next_takeoff)
		if flight.path.passage == kind:
			return
	assert(false, "Expected both types of cloud sighting in the seeded run")
	pass


static func flying_rain() -> MatrixRain:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280, 720)
	effect.create_rain_renderer()
	effect.storm.dragon.flight.rng.seed = 10823
	effect.on_agent_start(1)
	effect.visible = true
	return effect


func every_crossing_draws_new_edges_bends_depth_and_timing_test() -> void:
	var flight := seeded_flight()
	var pairs: Dictionary[Vector4, bool] = {}
	var starts: Dictionary[Vector2, bool] = {}
	var ends: Dictionary[Vector2, bool] = {}
	var bends: Dictionary[Vector2, bool] = {}
	var depths: Dictionary[Vector4, bool] = {}
	var durations: Dictionary[int, bool] = {}
	var gaps: Dictionary[int, bool] = {}
	var previous := Vector4.ZERO
	for i in 512:
		next_crossing(flight)
		var path := flight.path
		var start := Flight.DragonPath.outward(path.entry)
		var finish := Flight.DragonPath.outward(path.exit_point)
		var pair := Vector4(start.x, start.y, finish.x, finish.y)
		assert(start != finish and pair != previous)
		if path.passage == Flight.Passage.THROUGH:
			assert(path.entry.distance_to(path.exit_point) >= 0.9)
		else:
			assert(path.entry.distance_to(path.exit_point) >= 0.47)
			assert((start == Vector2.ZERO) != (finish == Vector2.ZERO))
		assert(flight.facing * (path.entry.x - path.exit_point.x) > 0.0)
		assert(flight.next_takeoff > flight.takeoff + flight.duration)
		pairs[pair] = true
		starts[path.entry] = true
		ends[path.exit_point] = true
		bends[path.bend_a] = true
		depths[path.zoom] = true
		durations[roundi(flight.duration * 10.0)] = true
		gaps[roundi((flight.next_takeoff - flight.takeoff - flight.duration) * 10.0)] = true
		previous = pair
	# 12 edge-to-edge directions plus four into and four out of a cloud.
	assert(pairs.size() == 20)
	assert(starts.size() > 480 and ends.size() > 480)
	assert(bends.size() > 480 and depths.size() > 480)
	assert(durations.size() > 20 and gaps.size() > 30)
	pass


func dragon_avoids_recent_tracks_without_alternating_direction_or_tempo_test() -> void:
	var flight := seeded_flight()
	var crossings: Array[Vector4] = []
	var last_span := 0.0
	var same_heading := 0
	var changed_beat := 0
	for i in 128:
		var previous_facing := flight.facing
		next_crossing(flight)
		var a := flight.path.entry
		var b := flight.path.exit_point
		var crossing := Vector4(a.x, a.y, b.x, b.y)
		var reverse := Vector4(b.x, b.y, a.x, a.y)
		for j in range(maxi(0, i - 3), i):
			assert(crossing.distance_to(crossings[j]) > 0.35)
			assert(reverse.distance_to(crossings[j]) > 0.23)
		crossings.append(crossing)
		if previous_facing == flight.facing:
			same_heading += 1
		var span := flight.next_takeoff - flight.takeoff
		if absf(span - last_span) > 1.0:
			changed_beat += 1
		last_span = span
	assert(same_heading > 20 and same_heading < 100)
	assert(changed_beat > 100)
	pass


func a_dive_always_returns_from_a_different_cloud_test() -> void:
	var flight := seeded_flight()
	var previous := Flight.Passage.THROUGH
	var last_bank := Vector2.ZERO
	var pairs := 0
	var through := 0
	var consecutive := 0
	var changed_direction := 0
	for i in 320:
		var facing := flight.facing
		flight.begin_pass()
		var path := flight.path
		assert((path.passage == Flight.Passage.EMERGE) == (previous == Flight.Passage.DIVE))
		if path.passage == Flight.Passage.DIVE:
			last_bank = path.exit_point
			assert(Rect2(0.20, 0.19, 0.60, 0.62).has_point(last_bank))
			var pause := flight.next_takeoff - flight.takeoff - flight.duration
			assert(pause >= 0.84 and pause < 2.86)
		elif path.passage == Flight.Passage.EMERGE:
			assert(Rect2(0.20, 0.19, 0.60, 0.62).has_point(path.entry))
			assert(path.entry.distance_to(last_bank) > 0.33)
			if facing != flight.facing:
				changed_direction += 1
			pairs += 1
		elif path.passage == Flight.Passage.THROUGH:
			through += 1
		consecutive = consecutive + 1 if path.passage == Flight.Passage.THROUGH else 0
		assert(consecutive <= 2)
		previous = path.passage
	assert(through > 40 and pairs > 60)
	assert(changed_direction > 0 and changed_direction < pairs)
	pass


func glimpses_vary_the_bank_and_break_up_long_crossings_test() -> void:
	var flight := seeded_flight()
	var counts := {Flight.Passage.PEEK: 0, Flight.Passage.ROLL: 0}
	var previous := Flight.Passage.THROUGH
	var consecutive := 0
	var trips := 0
	for i in 320:
		var last := flight.path.exit_point
		var route_count := flight.path.recent.size()
		flight.begin_pass()
		var path := flight.path
		if path.is_glimpse():
			counts[path.passage] += 1
			assert(path.passage != previous and path.entry == path.exit_point)
			assert(path.entry.distance_to(last) >= 0.239 and route_count == path.recent.size())
			assert(flight.next_takeoff - flight.takeoff > flight.duration)
			consecutive += 1
			trips = 0
		elif path.passage != Flight.Passage.EMERGE:
			trips += 1
			consecutive = 0
		assert(consecutive <= 2 and trips <= 2)
		previous = path.passage
	assert(counts[Flight.Passage.PEEK] > 35 and counts[Flight.Passage.ROLL] > 35)
	pass


func curious_head_looks_both_ways_then_retracts_into_the_same_cloud_test() -> void:
	var flight := seeded_flight()
	var view := Vector2(1280, 720)
	for i in 8:
		next_glimpse(flight, Flight.Passage.PEEK, view)
		var start := flight.takeoff
		var anchor := flight.path.entry * view
		var turn := start + flight.glimpse.turn * flight.duration
		var state := flight.rng.state
		assert(flight.exposure(290.0) == 0.0)
		flight.advance(view, turn - 0.20)
		assert(flight.exposure() == 1.0 and flight.exposure(-270.0) == 0.0)
		assert(flight.detail.x == Flight.Glimpse.GLANCE and flight.cloud_bank.z == 1.0)
		assert((anchor.x - flight.head.x) * flight.facing > 65.0)
		var first := flight.tilt
		var gaze := flight.detail.z
		flight.advance(view, turn - 0.13)
		assert(flight.detail.w > 0.99)
		flight.advance(view, turn + 0.08)
		assert(flight.detail.z * gaze < -0.8 and flight.tilt * first > 0.0)
		flight.advance(view, turn + 0.65)
		assert(flight.tilt * first < -0.05 and flight.detail.w == 0.0)
		flight.advance(view, start + flight.duration * 0.955)
		assert(flight.exposure(290.0) == 0.0 and flight.cloud_bank.z > 0.0)
		assert(Vector2(flight.cloud_bank.x, flight.cloud_bank.y).is_equal_approx(anchor))
		assert(flight.rng.state == state)
	pass


func crest_travels_along_the_spine_without_showing_either_end_test() -> void:
	var flight := seeded_flight()
	for view: Vector2 in [Vector2(1280, 720), Vector2(360, 800), Vector2(3440, 1080)]:
		next_glimpse(flight, Flight.Passage.ROLL, view)
		var start := flight.takeoff
		var highest := 0
		var first := -1.0
		var last := -1.0
		for frame in 81:
			flight.advance(view, start + (flight.duration - 0.001) * frame / 80.0)
			assert(flight.exposure() == 0.0 and flight.exposure(290.0) == 0.0)
			assert(flight.exposure(-1440.0) == 0.0 and flight.exposure(-1620.0) == 0.0)
			assert(flight.detail.x == Flight.Glimpse.CREST)
			var count := 0
			var previous := -1
			for index in flight.spine.size():
				if flight.exposure(-index * Flight.STEP) < 0.5:
					continue
				assert(previous == -1 or index == previous + 1)
				previous = index
				count += 1
			if frame == 0 or frame == 80:
				assert(count == 0)
			highest = maxi(highest, count)
			if frame == 30 or frame == 50:
				var mid := flight.immersion.x
				var bone := flight.spine[roundi(mid / Flight.STEP)]
				assert(Rect2(Vector2.ZERO, view).has_point(Vector2(bone.x, bone.y)))
				assert(flight.exposure(-mid) > 0.99 and flight.cloud_bank.z > 0.99)
				if frame == 30:
					first = mid
				else:
					last = mid
		assert(last - first > 120.0 and highest > 20 and highest < Flight.BODY_STEPS / 2)
	pass


func glimpse_masks_hold_across_resizes_and_skipped_frames_test() -> void:
	var view := Vector2(1280, 720)
	var flight := seeded_flight()
	for kind in [Flight.Passage.PEEK, Flight.Passage.ROLL]:
		next_glimpse(flight, kind, view)
		var time := flight.takeoff + flight.duration * 0.42
		flight.advance(view, time)
		var snapshot := flight.spine.duplicate()
		var detail := flight.detail
		var cut := flight.immersion
		var state := flight.rng.state
		for size: Vector2 in [Vector2(280, 2160), Vector2(3840, 360), view]:
			flight.advance(size, time)
			assert(flight.rng.state == state and flight.detail == detail and flight.immersion == cut)
			assert((Vector2(flight.cloud_bank.x, flight.cloud_bank.y) / size).is_equal_approx(flight.path.entry))
			assert(flight.glimpse.eddies.is_finite())
		var jumped := seeded_flight()
		jumped.advance(view, time)
		assert(jumped.spine == snapshot and flight.spine == snapshot)
		assert(jumped.detail == detail and jumped.glimpse.eddies == flight.glimpse.eddies)
		flight.advance(view, time, 1.0)
		assert(flight.exposure() == 0.0 and flight.exposure(-cut.x) == 0.0)
		flight.advance(view, flight.takeoff + flight.duration + 0.1)
		assert(not flight.airborne and flight.detail == Vector4.ZERO)
	pass


func partial_sightings_never_summon_the_pearl_or_a_horn_strike_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	var dragon := storm.dragon
	var flight := dragon.flight
	for kind in [Flight.Passage.PEEK, Flight.Passage.ROLL]:
		next_glimpse(flight, kind, effect.size)
		var time := flight.takeoff + flight.duration * 0.5
		var delta := (time - storm.flight_clock) / 1.24
		storm.advance(delta, time, effect.size, 1.0, false)
		assert(dragon.visible and not dragon.can_strike and not storm.lightning.visible)
		assert(dragon.pearl == Vector4.ZERO and effect.rain_material.get_shader_parameter("pearl") == Vector4.ZERO)
		assert((dragon.wind.w > 0.0) == (kind == Flight.Passage.PEEK))
		assert(storm.veil.get_shader_parameter("glimpse") == dragon.ink.get_shader_parameter("glimpse"))
		assert(storm.veil.get_shader_parameter("eddies") == dragon.ink.get_shader_parameter("eddies"))
		storm.begin_answer(effect.size)
		storm.advance(0.1, time + 0.1, effect.size, 0.0, false)
		assert(storm.seal_shown and flight.path.passage == kind)
		assert(dragon.pearl == Vector4.ZERO and not dragon.can_strike)
	effect.free()
	pass


## Retain the head and tail on opposite sides of the same moving boundary.
## Sample their actual projected coordinates when each passes through the bank.
func all_joints_follow_the_head_into_and_out_of_the_bank_test() -> void:
	for size: Vector2 in [Vector2(1280, 720), Vector2(360, 800), Vector2(3440, 1080), Vector2(280, 2160), Vector2(3840, 360)]:
		var flight := seeded_flight()
		for i in 36:
			flight.advance(size, flight.next_takeoff)
			if flight.path.passage == Flight.Passage.THROUGH or flight.path.is_glimpse():
				continue
			var diving := flight.path.passage == Flight.Passage.DIVE
			if not diving:
				# Longest whisker and pearl must both start behind the bank.
				assert(flight.exposure(290.0) == 0.0 and flight.exposure(flight.immersion.w) == 0.0)
			var bank := (flight.path.exit_point if diving else flight.path.entry) * size
			var cut := flight.path.exit_distance if diving else flight.path.entry_distance
			for index in [0, 18, 45, 61, 80, 90]:
				var along := float(index) * Flight.STEP
				flight.distance = cut + along
				flight.pose(flight.takeoff + 2.0)
				var bone := flight.spine[index]
				assert(Vector2(bone.x, bone.y).distance_to(bank) < 72.0 * flight.unit)
				assert(is_equal_approx(flight.exposure(-along), 0.5))
				assert(flight.exposure(-along - 160.0) == (1.0 if diving else 0.0))
				assert(flight.exposure(-along + 160.0) == (0.0 if diving else 1.0))
			flight.advance(size, flight.takeoff + flight.duration - 0.001)
			if diving:
				assert(flight.exposure(-90.0 * Flight.STEP) == 0.0)
			assert(flight.cloud_bank.z == 0.0)
			flight.advance(size, flight.takeoff + flight.duration + 0.1)
			assert(not flight.airborne and flight.cloud_bank == Vector4.ZERO)
	pass


func resizing_cannot_reveal_a_submerged_head_or_skip_an_emergence_test() -> void:
	var flight := seeded_flight()
	var view := Vector2(1280, 720)
	for i in 36:
		flight.advance(view, flight.next_takeoff)
		if flight.path.passage == Flight.Passage.THROUGH or flight.path.is_glimpse():
			continue
		var diving := flight.path.passage == Flight.Passage.DIVE
		var time := flight.takeoff + flight.duration * (0.63 if diving else 0.025)
		var state := flight.rng.state
		for size: Vector2 in [view, Vector2(280, 2160), Vector2(3840, 360), view]:
			flight.advance(size, time)
			assert(flight.rng.state == state)
			assert(flight.exposure() == 0.0 and flight.exposure(flight.immersion.w) == 0.0)
			var location := Vector2(flight.cloud_bank.x, flight.cloud_bank.y) / size
			assert(location.is_equal_approx(flight.path.exit_point if diving else flight.path.entry))
	pass


func rain_lightning_and_pearl_do_not_give_away_a_hidden_head_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	var dragon := storm.dragon
	var flight := dragon.flight
	var saw_back := false
	var saw_gap := false
	var saw_pearl := false
	var saw_return := false
	for tick in 780:
		var delta := 1.0 / 60.0
		storm.advance(delta, (tick + 1) * delta, effect.size, 0.0, false)
		if flight.airborne:
			assert(storm.veil.get_shader_parameter("cloud_bank") == dragon.ink.get_shader_parameter("cloud_bank"))
			assert(dragon.ink.get_shader_parameter("immersion") == flight.immersion)
		if flight.pass_index == 0 and flight.airborne and flight.exposure() == 0.0 and flight.exposure(-540.0) == 1.0:
			assert(dragon.visible and flight.cloud_bank.z > 0.95)
			assert(not dragon.can_strike and dragon.wind == Vector4.ZERO and dragon.pearl == Vector4.ZERO)
			assert(effect.rain_material.get_shader_parameter("pearl") == Vector4.ZERO)
			saw_back = true
		if saw_back and not flight.airborne:
			assert(not dragon.visible and storm.mist.visible)
			assert(dragon.wind == Vector4.ZERO and dragon.pearl == Vector4.ZERO)
			saw_gap = true
		if saw_gap and flight.airborne and flight.exposure() == 0.0 and dragon.pearl.w > 0.1:
			assert(not dragon.can_strike and dragon.wind == Vector4.ZERO)
			assert(flight.cloud_bank.z > 0.0 and flight.exposure(-540.0) == 0.0)
			saw_pearl = true
		if saw_pearl and flight.exposure() == 1.0:
			assert(dragon.wind.w > 0.0 and flight.exposure(-540.0) == 0.0)
			saw_return = true
			break
	assert(saw_back and saw_gap and saw_pearl and saw_return)
	effect.free()
	pass


func stopping_during_cloud_cover_cannot_force_a_return_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	var flight := storm.dragon.flight
	effect._process(flight.next_takeoff + 0.5)
	effect._process(flight.duration - 0.4)
	assert(flight.path.passage == Flight.Passage.DIVE and not flight.airborne)
	var state := flight.rng.state
	effect.on_agent_end(1, "")
	effect._process(0.45)
	assert(not storm.dragon.visible and not flight.airborne and flight.rng.state == state)
	effect.on_agent_start(2)
	effect._process(flight.next_takeoff + 0.01)
	assert(flight.path.passage != Flight.Passage.EMERGE and flight.pass_index == 0)
	assert(flight.exposure() == 0.0 or not Rect2(Vector2.ZERO, effect.size).has_point(flight.head))
	effect.free()
	pass


func new_runs_draw_a_fresh_prelude_and_crossing_test() -> void:
	var effect := flying_rain()
	var flight := effect.storm.dragon.flight
	var delays: Dictionary[int, bool] = {}
	var entries: Dictionary[Vector2, bool] = {}
	for i in 24:
		effect.on_agent_start(i)
		var delay := flight.next_takeoff
		assert(delay > 0.0 and delay < 2.5)
		effect.storm.advance_flight(delay * 0.5, effect.size, 0.0, false)
		assert(not flight.airborne and not effect.storm.dragon.visible)
		effect.storm.advance_flight(delay * 0.5, effect.size, 0.0, false)
		assert(flight.airborne and flight.pass_index == 0)
		if flight.path.is_glimpse():
			assert(flight.exposure() == 0.0 and flight.cloud_bank.z == 0.0)
		else:
			assert(not Rect2(Vector2.ZERO, effect.size).has_point(flight.head))
		delays[roundi(delay * 100.0)] = true
		entries[flight.path.entry] = true
	assert(delays.size() > 12 and entries.size() == 24)
	effect.free()
	pass


func dragon_follows_the_view_and_keeps_a_continuous_spine_test() -> void:
	var effect := flying_rain()
	var dragon := effect.storm.dragon
	var flight := dragon.flight
	effect._process(flight.next_takeoff + 0.5)
	effect._process(flight.duration * 0.32 - 0.5)
	assert(dragon.visible and dragon.wind.w > 0.0)
	assert(dragon.multimesh.instance_count > 1000)
	assert(dragon.ink.get_shader_parameter("glyph_atlas") == effect.glyph_texture)
	var origin := flight.head
	var state := flight.rng.state
	var pose := flight.spine.duplicate()
	for view: Vector2 in [Vector2(360, 800), Vector2(960, 540), Vector2(3840, 1080)]:
		effect.size = view
		effect._process(0.0)
		assert(Rect2(Vector2.ZERO, view).has_point(flight.head))
		assert(flight.spine.size() == 91)
		assert(flight.pass_index == 0 and flight.head != origin and flight.rng.state == state)
		for joint in flight.spine:
			assert(joint.is_finite())
			var scale := Vector2(joint.z, joint.w).length() / flight.unit
			assert(scale > 0.55 and scale < 1.5)
	effect.size = Vector2(180, 250)
	effect._process(3.0)
	assert(not dragon.visible and dragon.wind == Vector4.ZERO and not effect.storm.mist.visible)
	assert(effect.columns.size() > 0)
	effect.size = Vector2(1280, 720)
	effect._process(0.0)
	assert(flight.spine == pose and flight.rng.state == state)
	effect.free()
	pass


## Sample the projected bones, including the hidden ends, at multiple aspect ratios.
func dragon_crosses_the_screen_between_two_offscreen_poses_test() -> void:
	for size: Vector2 in [Vector2(1280, 720), Vector2(392, 834), Vector2(3440, 1080)]:
		var flight := seeded_flight()
		var screen := Rect2(Vector2.ZERO, size)
		var full := 0
		for index in 56:
			flight.advance(size, flight.next_takeoff)
			if flight.path.passage != Flight.Passage.THROUGH:
				continue
			full += 1
			var previous := flight.head
			var center_seen := false
			var trail_seen := false
			for frame in 81:
				flight.advance(size, flight.takeoff + (flight.duration - 0.001) * frame / 80.0)
				assert(flight.airborne and flight.pass_index == index)
				if frame == 0 or frame == 80:
					for joint in flight.spine:
						assert(not screen.has_point(Vector2(joint.x, joint.y)))
					assert(not screen.has_point(flight.antler_tip) and not screen.has_point(flight.pearl))
				assert(previous.distance_to(flight.head) < size.length() * 0.11)
				if Rect2(size * 0.2, size * 0.6).has_point(flight.head):
					center_seen = true
				var back := flight.spine[45]
				if center_seen and not screen.has_point(flight.head) and screen.has_point(Vector2(back.x, back.y)):
					trail_seen = true
				previous = flight.head
			assert(center_seen and trail_seen)
			flight.advance(size, (flight.takeoff + flight.duration + flight.next_takeoff) * 0.5)
			assert(not flight.airborne and flight.cloud_presence == 0.0)
		assert(full >= 8)
	pass


func shallow_crossing_keeps_the_head_inside_a_tall_window_test() -> void:
	var span := Vector2(1050, 8100)
	for y: float in [0.065, 0.935]:
		var path := Flight.DragonPath.new()
		path.entry = Vector2(0.0, y)
		path.exit_point = Vector2(1.0, y)
		path.bend_a = Vector2(0.33, 0.35)
		path.bend_b = Vector2(0.67, 0.65)
		path.project(span)
		var crossed := false
		for step in 81:
			var point := path.sample_track(path.get_baked_length() * step / 80.0)
			var screen := span * 0.5 + Vector2(point.x, point.y) * Flight.DragonPath.FOCAL / point.z
			if Rect2(span * 0.2, span * 0.6).has_point(screen):
				crossed = true
				break
		assert(crossed)
	pass


func rain_and_mist_keep_moving_between_passes_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	var flight := storm.dragon.flight
	effect._process(flight.next_takeoff + 0.5)
	effect._process(flight.duration - 0.4)
	var weather: Vector4 = storm.veil.get_shader_parameter("weather")
	var head_y := effect.columns[0].head_y
	assert(not storm.dragon.visible and storm.dragon.wind == Vector4.ZERO)
	assert(storm.mist.visible and not storm.dragon.can_strike and storm.dragon.pearl == Vector4.ZERO)
	effect._process(0.1)
	var later: Vector4 = storm.veil.get_shader_parameter("weather")
	assert(later.z > weather.z and effect.columns[0].head_y > head_y)
	effect.on_message_update(1, "reply", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.1)
	assert(storm.seal_shown and not flight.airborne)
	effect.free()
	pass


func dragon_pose_matches_after_skipping_several_random_passes_test() -> void:
	var view := Vector2(1600, 900)
	var stepped := seeded_flight()
	var jumped := seeded_flight()
	for tick in 401:
		stepped.advance(view, tick * 0.15)
	var clock := stepped.next_takeoff + 2.8
	stepped.advance(view, clock)
	jumped.advance(view, clock)
	assert(jumped.pass_index == stepped.pass_index and jumped.pass_index >= 3 and jumped.airborne)
	assert(stepped.next_takeoff == jumped.next_takeoff and stepped.rng.state == jumped.rng.state)
	assert(stepped.head.is_equal_approx(jumped.head))
	assert(stepped.pearl.is_equal_approx(jumped.pearl))
	assert(stepped.spine == jumped.spine)
	pass


func rain_tracks_the_pearl_in_both_directions_test() -> void:
	var effect := flying_rain()
	assert(effect.rain.get_index() > effect.storm.get_index())
	var dragon := effect.storm.dragon
	var headings: Dictionary[float, bool] = {}
	for i in 16:
		var clock := dragon.flight.next_takeoff + 2.0
		effect.storm.advance(clock - effect.storm.flight_clock, clock, effect.size, 0.0, false)
		var center: Vector2 = dragon.ink.get_shader_parameter("pearl")
		var glow: Vector4 = effect.rain_material.get_shader_parameter("pearl")
		if dragon.flight.path.is_glimpse():
			assert(glow == Vector4.ZERO and center == Vector2.ZERO)
			continue
		assert(glow.w > 0.0)
		assert(center.is_equal_approx(Vector2(glow.x, glow.y)))
		assert((dragon.flight.head.x - center.x) * dragon.flight.facing > 0.0)
		assert(dragon.ink.get_shader_parameter("weather") == effect.storm.veil.get_shader_parameter("weather"))
		headings[dragon.flight.facing] = true
	assert(headings.size() == 2)
	effect.free()
	pass


func stopping_carries_the_dragon_out_and_restart_begins_offscreen_test() -> void:
	var effect := flying_rain()
	var flight := effect.storm.dragon.flight
	var screen := Rect2(Vector2.ZERO, effect.size)
	effect._process(flight.next_takeoff + 2.8)
	assert(screen.has_point(flight.head))
	effect.on_agent_end(1, "")
	effect._process(0.45)
	assert((not screen.has_point(flight.head) or flight.exposure() == 0.0) and flight.pass_index == 0)
	effect.on_agent_start(2)
	effect._process(flight.next_takeoff * 0.5)
	assert(not flight.airborne and effect.storm.departure == 0.0)
	effect.on_agent_end(2, "")
	effect._process(0.40)
	assert(not flight.airborne and flight.pass_index == -1)
	effect._process(0.16)
	assert(not effect.storm.dragon.visible and not effect.storm.mist.visible)
	effect.free()
	pass


func lightning_tracks_the_horn_and_respects_cooldown_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	var elapsed := 0.0
	for frame in 240:
		elapsed += 0.025
		storm.advance(0.025, elapsed, effect.size, 0.8, false)
		if storm.lightning.visible:
			break
		assert(not storm.dragon.can_strike)
	assert(storm.lightning.visible and storm.dragon.can_strike)
	var initial := storm.lightning.impacts[0]
	assert(initial.w == MatrixRain.Storm.Lightning.THUNDER)
	storm.advance(0.10, elapsed + 0.10, effect.size, 0.8, false)
	var hit := storm.lightning.impacts[0]
	assert(hit != initial and storm.lightning.next == 1)
	assert((Vector2(hit.x, hit.y) * effect.size).is_equal_approx(storm.dragon.flight.antler_tip))
	storm.advance(2.0, elapsed + 2.10, effect.size, 0.8, false)
	assert(not storm.lightning.visible)
	effect.free()
	pass


func first_answer_composes_once_then_releases_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	assert(not storm.seal_pending)
	effect.on_message_update(1, "first", OpenAiClient.STREAM_KIND_CONTENT)
	assert(storm.seal_pending and not storm.seal_shown)
	for frame in 120:
		effect._process(1.0 / 60.0)
	assert(storm.gathering == 1.0 and storm.seal_pending and not storm.seal_shown)
	var flight := storm.dragon.flight
	var before := flight.distance
	for frame in 172:
		effect._process(1.0 / 60.0)
	assert(storm.seal_shown and not storm.seal_pending)
	assert(storm.seal_time > 1.0 and storm.seal_time < 1.35)
	var focus: Vector4 = effect.rain_material.get_shader_parameter("focus")
	assert(focus.w > 0.9 and flight.distance > before)
	var at_seal := flight.head
	effect.ingest_sentence("second")
	for frame in 90:
		effect._process(1.0 / 60.0)
	assert(storm.seal_time < 0.0 and flight.head != at_seal)
	effect.on_message_update(1, "more", OpenAiClient.STREAM_KIND_CONTENT)
	assert(not storm.seal_pending)
	effect.on_agent_end(1, "")
	effect.on_agent_start(2)
	assert(not storm.seal_shown and not storm.seal_pending and storm.gathering == 0.0)
	effect.free()
	pass


func continuous_answer_allows_the_dragon_to_return_test() -> void:
	var effect := flying_rain()
	var storm := effect.storm
	var transitions := 0
	for frame in 1500:
		if frame % 3 == 0:
			effect.on_message_update(1, "reply", OpenAiClient.STREAM_KIND_CONTENT)
		var previous := storm.seal_time
		effect._process(1.0 / 60.0)
		if previous < 0.0 and storm.seal_time >= 0.0:
			transitions += 1
		if storm.dragon.flight.pass_index == 1 and storm.dragon.wind.w > 0.5:
			break
	assert(transitions == 1)
	assert(storm.seal_time < 0.0 and storm.dragon.visible)
	assert(storm.dragon.flight.pass_index == 1)
	assert(storm.gathering == 1.0 and storm.dragon.wind.w > 0.0)
	effect.free()
	pass


func only_agent_sentences_form_the_answer_test() -> void:
	var session := AgentSessionStore.create_session()
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "Question?"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "Considering."))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "下雨了。"))
	RuntimeManager.get_or_create_runtime(session.id)
	var effect := MatrixRain.new()
	effect.size = Vector2(960, 540)
	effect.create_rain_renderer()
	effect.on_agent_start(session.id)
	assert(not effect.offer_next_sentence())
	assert(not effect.offer_next_sentence())
	assert(not effect.storm.seal_pending and effect.reply_rains.is_empty())
	assert(effect.offer_next_sentence())
	assert(effect.storm.seal_pending and effect.reply_rains[1].text == "下雨了。")
	effect.free()
	RuntimeManager.runtimes.erase(session.id)
	AgentSessionStore.sessions.remove(session.id)
	ChatEntryCursor.remove_session(session.id)
	pass


func tool_bolts_are_bounded_and_expire_test() -> void:
	var effect := MatrixRain.new()
	effect.size = Vector2(1280, 720)
	effect.create_rain_renderer()
	effect.visible = true
	effect.on_agent_start(1)
	var bolt := effect.storm.lightning
	assert(not bolt.visible)
	effect.on_tool_execution_start(1, "tool", "search", {})
	var column := effect.columns[effect.find_active_tool_column("tool")]
	column.head_y = effect.size.y * 0.36 - 1.0
	effect._process(0.02)
	assert(bolt.visible and bolt.impacts[0].w == float(MatrixRain.ToolState.RUNNING))
	effect.on_tool_execution_end(1, "tool", "search", AgentToolResult.error("failed"))
	assert(bolt.impacts[1].w == float(MatrixRain.ToolState.FAILED))
	for i in 10:
		bolt.strike(Vector2(0.5, 0.5), effect.elapsed, MatrixRain.ToolState.SUCCESS)
	assert(bolt.impacts.size() == MatrixRain.Storm.Lightning.CAPACITY)
	effect._process(1.6)
	assert(not bolt.visible and not effect.rain_material.get_shader_parameter("flashing"))
	bolt.strike(Vector2(0.5, 0.5), effect.elapsed, MatrixRain.ToolState.SUCCESS)
	effect.on_agent_end(1, "")
	assert(not bolt.visible)
	effect._process(MatrixRain.END_DROP_SECONDS)
	assert(not effect.storm.dragon.visible)
	effect.free()
	pass


func seal_points_have_unique_destinations_and_two_owners_test() -> void:
	var data := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var stride := MatrixRain.Storm.Dragon.Glyphs.STRIDE
	data.resize(2000 * stride)
	MatrixRain.Storm.Dragon.Glyphs.write_seal(data, rng)
	var seen: Dictionary[Vector2, bool] = {}
	var jade := 0
	var amber := 0
	for offset in range(0, data.size(), stride):
		var owner := data[offset + 10]
		if owner == 0.0:
			continue
		var point := Vector2(data[offset + 8], data[offset + 9])
		assert(Rect2(Vector2.ZERO, Vector2.ONE).has_point(point))
		assert(not seen.has(point))
		seen[point] = true
		if owner == 0.5:
			jade += 1
		else:
			assert(owner == 1.0)
			amber += 1
	assert(jade > 50 and amber > jade)
	pass


func reply_cache_eviction_keeps_current_sentence_test() -> void:
	const Atlas := MatrixRain.ReplyAtlas
	var saved := Atlas.reply_cell_cache
	Atlas.reply_cell_cache = {}
	var cell := Atlas.reply_cell_size()
	var first := Atlas.reply_glyph_cell("A", cell)
	for i in range(1, Atlas.MAX_REPLY_CELLS):
		Atlas.reply_cell_cache[Vector3i(i, cell, -1)] = first
	var image := Atlas.build_reply_texture("AB", cell).get_image()
	var cache := Atlas.reply_cell_cache
	Atlas.reply_cell_cache = saved
	assert(cache.size() <= Atlas.MAX_REPLY_CELLS)
	assert(not cache.has(Vector3i("A".unicode_at(0), cell, Typography.label_small)))
	assert(cache.has(Vector3i("B".unicode_at(0), cell, Typography.label_small)))
	assert(image.get_region(Rect2i(0, cell, cell, cell)).get_data() == first.get_data())
	assert(image.get_region(Rect2i(0, 0, cell, cell)).get_used_rect().has_area())
	pass


func reply_cache_distinguishes_font_sizes_test() -> void:
	var size := Typography.label_small
	var first := MatrixRain.reply_glyph_cell("A", 32)
	Typography.label_small = size + 1
	var second := MatrixRain.reply_glyph_cell("A", 32)
	Typography.label_small = size
	assert(first != second)
	assert(MatrixRain.reply_glyph_cell("A", 32) == first)
	pass
