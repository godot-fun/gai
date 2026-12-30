static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.MATRIX_RAIN_3D)
	assert(effect is MatrixRain3D)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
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
	var travel := effect.speeds[0] * MatrixRain3D.FALL_SPEED * 0.1
	assert(is_equal_approx(effect.ys[0], MatrixRain3D.TOP_RESET + 0.01 - travel))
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
	var index: int = effect.tool_columns[1]["call_a"]
	assert(effect.tool_states[index] == MatrixRain3D.ToolState.RUNNING)
	assert(is_equal_approx(effect.highlights[index], 1.0))
	var depth := MatrixRain3D.CAMERA_Z - effect.zs[index]
	assert(depth >= MatrixRain3D.TOOL_DEPTH_MIN and depth <= MatrixRain3D.TOOL_DEPTH_MAX)
	effect.on_tool_execution_start(1, "call_b", "write", {})
	assert(effect.tool_columns[1]["call_b"] != index)
	effect.on_tool_execution_end(1, "call_a", "read", AgentToolResult.error("failed"))
	assert(not effect.tool_columns[1].has("call_a"))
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


func camera_travels_and_reprojects_without_reseeding_test() -> void:
	var effect := MatrixRain3D.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.create_rain_renderer()
	effect.rng.seed = 421
	effect.reset_columns()
	effect.update_instances()
	var initial_xs := effect.xs.duplicate()
	var initial_z := effect.zs[100]
	effect.advance(0.1)
	assert(effect.zs[100] > initial_z)
	var depths := effect.zs.duplicate()
	var heights := effect.ys.duplicate()
	for rect: Vector2 in [Vector2(540.0, 900.0), Vector2(2560.0, 1080.0)]:
		effect.size = rect
		effect.update_camera(0.2, rect)
		effect.update_instances()
		assert(Rect2(Vector2.ZERO, rect).has_point(effect.horizon_layer.get_rect().get_center()))
		var on_screen := 0
		for index in MatrixRain3D.RAIN_COUNT:
			var offset := index * MatrixRain3D.INSTANCE_STRIDE
			var unit := effect.instance_buffer[offset]
			if unit <= 0.0:
				continue
			# The waterline and its reflected strip must agree at every depth.
			var floor_y := effect.instance_buffer[offset + 7]
			assert(is_equal_approx(floor_y, effect.horizon.y + MatrixRain3D.EYE_HEIGHT * unit))
			var floor_x := effect.instance_buffer[offset + 3]
			if floor_x > 0.0 and floor_x < rect.x:
				on_screen += 1
		assert(on_screen > 100)
	assert(effect.xs == initial_xs and effect.zs == depths and effect.ys == heights)
	effect.free()
	pass


func simultaneous_tools_have_independent_impacts_test() -> void:
	var effect := MatrixRain3D.new()
	effect.reset_columns()
	var banks := effect.xs.slice(0, MatrixRain3D.RAIN_COUNT)
	effect.on_tool_execution_start(11, "same", "read", {})
	effect.on_tool_execution_start(22, "same", "write", {})
	var first: int = effect.tool_columns[11]["same"]
	var second: int = effect.tool_columns[22]["same"]
	assert(first != second and effect.xs[first] * effect.xs[second] < 0.0)
	effect.on_tool_execution_start(11, "same", "read", {})
	assert(effect.tool_columns[11]["same"] == first)
	effect.on_tool_execution_end(22, "same", "write", AgentToolResult.ok("done"))
	assert(effect.tool_states[second] == MatrixRain3D.ToolState.SUCCESS)
	assert(effect.tool_states[first] == MatrixRain3D.ToolState.RUNNING)
	effect.on_session_detached(11)
	assert(effect.tool_columns.is_empty())
	assert(effect.tool_states[first] == MatrixRain3D.ToolState.NONE)
	effect.advance(0.2)
	assert(effect.ys[second] <= 0.0 and effect.highlights[second] > 0.0)
	for step in 15:
		effect.advance(0.1)
	assert(effect.tool_states[second] == MatrixRain3D.ToolState.NONE)
	assert(effect.xs.slice(0, MatrixRain3D.RAIN_COUNT) == banks)
	effect.free()
	pass


func portrait_tools_flank_the_ring_and_echo_results_test() -> void:
	var effect := MatrixRain3D.new()
	effect.rng.seed = 56
	effect.size = Vector2(524.0, 930.0)
	effect.create_rain_renderer()
	effect.sync_palette()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "right", "read", {})
	effect.on_tool_execution_start(2, "left", "write", {})
	for pointer: Vector2 in [effect.size, Vector2.ZERO]:
		effect.update_camera(2.0, pointer)
		effect.update_instances()
		var center := effect.horizon_layer.get_rect().get_center().x
		var radius := effect.horizon_layer.size.x / 6.0
		var right: int = effect.tool_columns[1]["right"] * MatrixRain3D.INSTANCE_STRIDE
		var left: int = effect.tool_columns[2]["left"] * MatrixRain3D.INSTANCE_STRIDE
		assert(effect.instance_buffer[right + 3] > center + radius)
		assert(effect.instance_buffer[left + 3] < center - radius)
	effect.on_tool_execution_end(1, "right", "read", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(2, "left", "write", AgentToolResult.error("failed"))
	effect.update_instances()
	assert(effect.horizon_material.get_shader_parameter("right_impact") == Color(effect.success_color, 1.0))
	assert(effect.horizon_material.get_shader_parameter("left_impact") == Color(effect.error_color, 1.0))
	effect.advance(MatrixRain3D.TOOL_RELEASE_SECONDS + 0.01)
	effect.update_instances()
	assert(effect.horizon_material.get_shader_parameter("right_impact") == Color.TRANSPARENT)
	assert(effect.horizon_material.get_shader_parameter("left_impact") == Color.TRANSPARENT)
	effect.free()
	pass


func tool_burst_cannot_steal_a_running_lane_test() -> void:
	var effect := MatrixRain3D.new()
	effect.reset_columns()
	for index in MatrixRain3D.TOOL_COUNT + 3:
		effect.on_tool_execution_start(1, str(index), "read", {})
	assert(effect.tool_columns[1].size() == MatrixRain3D.TOOL_COUNT)
	for index in MatrixRain3D.TOOL_COUNT:
		var slot: int = effect.tool_columns[1][str(index)]
		assert(effect.tool_states[slot] == MatrixRain3D.ToolState.RUNNING)
		assert(slot >= MatrixRain3D.RAIN_COUNT)
	var oldest: int = effect.tool_columns[1]["0"]
	var latest: int = effect.tool_columns[1]["1"]
	effect.on_tool_execution_end(1, "0", "read", AgentToolResult.ok("done"))
	effect.advance(0.18)
	effect.on_tool_execution_end(1, "1", "read", AgentToolResult.error("failed"))
	effect.on_tool_execution_start(2, "burst", "read", {})
	assert(effect.tool_columns[2]["burst"] == oldest)
	assert(effect.tool_states[oldest] == MatrixRain3D.ToolState.RUNNING)
	assert(effect.tool_states[latest] == MatrixRain3D.ToolState.FAILED)
	effect.on_session_detached(1)
	effect.on_tool_execution_start(2, "next", "read", {})
	assert(effect.tool_columns[2].has("next"))
	effect.free()
	pass


func baked_sentences_keep_top_to_bottom_order_test() -> void:
	var effect := MatrixRain3D.new()
	effect.reset_columns()
	effect.spawn_sentence("雨 1。", Color.GREEN)
	var stream := effect.sentences[0]
	var width := stream.texture.get_width()
	assert(stream.texture.get_height() == width * stream.text.length())
	if not OSUtils.is_headless():
		var pixels := stream.texture.get_image()
		var first := pixels.get_region(Rect2i(0, 0, width, width))
		assert(first.get_data() == MatrixRain3D.ReplyAtlas.reply_glyph_cell("雨", width).get_data())
	effect.advance(0.15)
	assert(stream.texture == effect.sentences[0].texture)
	effect.free()
	pass


func queued_run_during_exit_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := MatrixRain3D.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.on_message_complete(1, null)
	effect.on_agent_end(1, "Stop.")
	effect.advance(0.2)
	assert(effect.error_pulse == 0.0 and effect.end_speed_scale > 1.0)
	effect.on_agent_start(2)
	effect.advance(0.1)
	assert(effect.reply_pulse == 0.0 and effect.departure == 0.0)
	await tree.create_timer(MatrixRain3D.END_DROP_SECONDS + 0.05).timeout
	assert(not effect.ending and is_equal_approx(effect.end_speed_scale, 1.0))
	effect.free()
	pass


## The rain crosses a UI stroke on layer 0 while gaps leave the stroke visible.
func rendered_rain_and_text_contrast_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await tree.process_frame
	var visuals := VisualControl.new()
	view.add_child(visuals)
	var backdrop := ColorRect.new()
	backdrop.size = view.size
	backdrop.visible = false
	view.add_child(backdrop)
	var stroke := ColorRect.new()
	stroke.position = Vector2(0.0, 118.0)
	stroke.size = Vector2(view.size.x, 3.0)
	stroke.visible = false
	view.add_child(stroke)
	var effect := SimulateAgent.prepare_effect(visuals, VisualControl.Type.MATRIX_RAIN_3D) as MatrixRain3D
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.rng.seed = 81
	effect.on_agent_start(1)
	# Fix the capture palette independently of the developer's current theme.
	effect.matrix_color = MatrixRain3D.BASE_MATRIX_COLOR
	effect.deep_color = MatrixRain3D.DEEP_COLOR
	effect.rain_material.set_shader_parameter("light_mode", 0.0)
	effect.horizon_material.set_shader_parameter("light_mode", 0.0)
	effect.advance(1.5)
	effect.update_instances()
	effect.apply_shader_state()
	for i in 3:
		await RenderingServer.frame_post_draw
	var before := view.get_texture().get_image()
	effect.advance(0.26)
	effect.update_instances()
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var after := view.get_texture().get_image()
	var clear := 0
	var falling := 0
	var reflected := 0
	for y in range(0, view.size.y, 2):
		for x in range(0, view.size.x, 2):
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			if a.a == 0.0 and a.g == 0.0:
				clear += 1
			if absf(b.g - a.g) > 0.06:
				if y < 180:
					falling += 1
				elif y > 240:
					reflected += 1
	assert(clear > 9000)
	assert(falling > 600)
	assert(reflected > 60)
	backdrop.visible = true
	stroke.visible = true
	for light: bool in [false, true]:
		backdrop.color = Color.WHITE if light else Color.BLACK
		stroke.color = Color(0.35, 0.35, 0.35) if light else Color(0.65, 0.65, 0.65)
		for shader: ShaderMaterial in [effect.rain_material, effect.horizon_material]:
			shader.set_shader_parameter("light_mode", 1.0 if light else 0.0)
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		var covered := 0
		var untouched := 0
		for x in view.size.x:
			var difference := frame.get_pixel(x, 119) - stroke.color
			var contrast := maxf(absf(difference.r), maxf(absf(difference.g), absf(difference.b)))
			if contrast > 0.03:
				covered += 1
			if contrast < 0.005:
				untouched += 1
		assert(covered > 0 and untouched > 0)
	view.queue_free()
	pass
