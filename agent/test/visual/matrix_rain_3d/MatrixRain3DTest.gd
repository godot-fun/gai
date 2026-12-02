static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.MATRIX_RAIN_3D)
	assert(effect is MatrixRain3D)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_matrix_rain_3d\""))
	pass


static func glyph_atlas_has_ink_and_mipmaps_test() -> void:
	var image := MatrixRain3D.build_glyph_atlas(Fonts.semibold(), MatrixRain3D.GLYPHS, MatrixRain3D.ATLAS_SEED)
	assert(image.get_size() == Vector2i(MatrixRain3D.ATLAS_GRID * MatrixRain3D.ATLAS_CELL, MatrixRain3D.ATLAS_GRID * MatrixRain3D.ATLAS_CELL))
	assert(image.has_mipmaps())
	var inked_cells := 0
	for slot: int in range(MatrixRain3D.ATLAS_GRID):
		var origin := Vector2i(slot * MatrixRain3D.ATLAS_CELL, 0)
		var cell := image.get_region(Rect2i(origin, Vector2i(MatrixRain3D.ATLAS_CELL, MatrixRain3D.ATLAS_CELL)))
		var inked := false
		for y: int in range(0, MatrixRain3D.ATLAS_CELL, 2):
			for x: int in range(0, MatrixRain3D.ATLAS_CELL, 2):
				if cell.get_pixel(x, y).a > 0.5:
					inked = true
					break
			if inked:
				break
		if inked:
			inked_cells += 1
	assert(inked_cells == MatrixRain3D.ATLAS_GRID)
	pass


static func projection_matches_pinhole_camera_test() -> void:
	var center := Vector2(640.0, 360.0)
	assert(MatrixRain3D.project(Vector3(0.0, 0.0, -10.0), center, 500.0).is_equal_approx(center))
	assert(MatrixRain3D.project(Vector3(2.0, 1.0, -10.0), center, 500.0).is_equal_approx(Vector2(740.0, 310.0)))
	var near := MatrixRain3D.project(Vector3(1.0, 0.0, -10.0), center, 500.0)
	var far := MatrixRain3D.project(Vector3(1.0, 0.0, -50.0), center, 500.0)
	assert(near.x - center.x > far.x - center.x)
	pass


func renderer_builds_single_multimesh_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := MatrixRain3D.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	assert(effect.rain != null)
	assert(effect.rain_multimesh.instance_count == MatrixRain3D.COLUMN_COUNT)
	assert(effect.rain_multimesh.transform_format == MultiMesh.TRANSFORM_2D)
	assert(effect.rain_material.shader == MatrixRain3D.RAIN_SHADER)
	assert(effect.rain_material.get_shader_parameter("glyph_atlas") == effect.glyph_texture)
	assert(effect.xs.size() == MatrixRain3D.COLUMN_COUNT)
	effect.free()
	pass


func columns_project_into_view_test() -> void:
	var effect := MatrixRain3D.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.create_rain_renderer()
	effect.reset_columns()
	effect.update_instances()
	var drawn := 0
	for index: int in range(MatrixRain3D.COLUMN_COUNT):
		var offset := index * MatrixRain3D.INSTANCE_STRIDE
		var basis_y := Vector2(effect.instance_buffer[offset + 1], effect.instance_buffer[offset + 5])
		if basis_y.length() > 0.0:
			drawn += 1
			assert(basis_y.y > 0.0)
			assert(effect.instance_buffer[offset + 11] > 0.0)
	assert(drawn > MatrixRain3D.COLUMN_COUNT / 4)
	effect.free()
	pass


func columns_fall_and_respawn_test() -> void:
	var effect := MatrixRain3D.new()
	effect.reset_columns()
	effect.ys[0] = MatrixRain3D.BOTTOM_LIMIT + 0.01
	var before := effect.ys[1]
	effect.advance(0.1)
	assert(is_equal_approx(effect.ys[0], MatrixRain3D.TOP_RESET))
	assert(effect.ys[1] < before)
	effect.ending = true
	effect.ys[0] = MatrixRain3D.BOTTOM_LIMIT + 0.01
	effect.advance(0.1)
	assert(effect.ys[0] < MatrixRain3D.BOTTOM_LIMIT)
	effect.free()
	pass


func reasoning_speeds_up_fall_test() -> void:
	var calm := MatrixRain3D.new()
	var busy := MatrixRain3D.new()
	calm.reset_columns()
	busy.reset_columns()
	busy.speeds = calm.speeds.duplicate()
	busy.ys = calm.ys.duplicate()
	busy.on_message_update(1, "thinking hard about this", OpenAiClient.STREAM_KIND_REASONING)
	assert(busy.reasoning_energy > 0.0)
	calm.advance(0.05)
	busy.advance(0.05)
	assert(busy.ys[3] < calm.ys[3])
	busy.on_message_update(1, "visible answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(busy.content_energy > 0.0)
	calm.free()
	busy.free()
	pass


func tools_claim_and_release_columns_test() -> void:
	var effect := MatrixRain3D.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.reset_columns()
	effect.on_tool_execution_start(1, "call_a", "read", {})
	var index: int = effect.tool_columns["call_a"]
	assert(effect.tool_states[index] == MatrixRain3D.ToolState.RUNNING)
	assert(is_equal_approx(effect.highlights[index], 1.0))
	var depth := MatrixRain3D.CAMERA_Z - effect.zs[index]
	assert(depth >= MatrixRain3D.TOOL_DEPTH_MIN and depth <= MatrixRain3D.TOOL_DEPTH_MAX)
	effect.on_tool_execution_start(1, "call_b", "write", {})
	assert(effect.tool_columns["call_b"] != index)
	effect.on_tool_execution_end(1, "call_a", "read", AgentToolResult.error("failed"))
	assert(not effect.tool_columns.has("call_a"))
	assert(effect.tool_states[index] == MatrixRain3D.ToolState.FAILED)
	assert(effect.column_tint(effect.tool_states[index], Color.BLACK) == effect.error_color)
	effect.respawn_column(index)
	assert(effect.tool_states[index] == MatrixRain3D.ToolState.NONE)
	assert(is_equal_approx(effect.highlights[index], 0.0))
	effect.free()
	pass


func near_rain_is_faster_than_far_rain_test() -> void:
	var near_speed := MatrixRain3D.rain_speed_for_depth(MatrixRain3D.RAIN_DEPTH_MIN)
	var far_speed := MatrixRain3D.rain_speed_for_depth(MatrixRain3D.RAIN_DEPTH_MAX)
	assert(near_speed > far_speed)
	assert(near_speed > MatrixRain3D.rain_speed_for_depth(MatrixRain3D.SENTENCE_DEPTH_MIN))
	pass


func sentences_spawn_fall_and_leave_test() -> void:
	var effect := MatrixRain3D.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.reset_columns()
	effect.spawn_sentence("Hello  world,\n真实 句子。", Color.GREEN)
	assert(effect.sentences.size() == 1)
	var stream := effect.sentences[0]
	assert(stream.text == "Helloworld,真实句子。")
	var depth := MatrixRain3D.CAMERA_Z - stream.z
	assert(depth >= MatrixRain3D.SENTENCE_DEPTH_MIN and depth <= MatrixRain3D.SENTENCE_DEPTH_MAX)
	assert(depth > MatrixRain3D.TOOL_DEPTH_MAX)
	var start_y := stream.top_y
	effect.advance(0.1)
	assert(stream.top_y < start_y)
	stream.top_y = -1000.0
	effect.advance(0.01)
	assert(effect.sentences.is_empty())
	effect.free()
	pass


func sentences_are_capped_test() -> void:
	var effect := MatrixRain3D.new()
	effect.spawn_sentence("   ", Color.GREEN)
	assert(effect.sentences.is_empty())
	effect.spawn_sentence("x".repeat(MatrixRain3D.MAX_SENTENCE_CHARS + 20), Color.GREEN)
	assert(effect.sentences[0].text.length() == MatrixRain3D.MAX_SENTENCE_CHARS)
	for index in range(MatrixRain3D.MAX_SENTENCE_STREAMS + 3):
		effect.spawn_sentence("line %d." % index, Color.GREEN)
	assert(effect.sentences.size() == MatrixRain3D.MAX_SENTENCE_STREAMS)
	effect.on_agent_start(1)
	assert(effect.sentences.is_empty())
	effect.free()
	pass


func agent_end_drops_rain_test() -> void:
	var effect := MatrixRain3D.new()
	effect.reset_columns()
	await effect.on_agent_end(1, "boom")
	assert(effect.ending)
	assert(is_equal_approx(effect.end_speed_scale, MatrixRain3D.END_SPEED_SCALE))
	assert(is_equal_approx(effect.error_pulse, 1.0))
	effect.on_agent_start(1)
	assert(not effect.ending)
	assert(is_equal_approx(effect.end_speed_scale, 1.0))
	effect.free()
	pass
