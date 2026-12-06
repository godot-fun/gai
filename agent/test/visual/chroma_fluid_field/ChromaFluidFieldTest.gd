static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.CHROMA_FLUID_FIELD)
	assert(effect != null)
	assert(effect.get_script() == ChromaFluidField)
	effect.free()
	pass


static func solver_chains_advect_through_three_jacobi_steps_test() -> void:
	var effect := ChromaFluidField.new()
	var kinds := effect.pass_kinds()
	assert(kinds.size() == 9)
	assert(kinds[0] == ChromaFluidField.PASS_ADVECT)
	assert(kinds[1] == ChromaFluidField.PASS_WALL)
	assert(kinds[2] == ChromaFluidField.PASS_DIVERGENCE)
	assert(kinds[3] == ChromaFluidField.PASS_JACOBI)
	assert(kinds[4] == ChromaFluidField.PASS_JACOBI)
	assert(kinds[5] == ChromaFluidField.PASS_JACOBI)
	assert(kinds[6] == ChromaFluidField.PASS_PROJECT)
	assert(kinds[7] == ChromaFluidField.PASS_WALL)
	assert(kinds[8] == ChromaFluidField.PASS_DAMPING)
	assert(effect.field_downscale() == 8.0)
	effect.free()
	pass


static func grid_points_sit_on_fourteen_pixel_spacing_test() -> void:
	assert(ChromaFluidField.grid_dimensions(Vector2(2560, 1440)) == Vector2i(182, 102))
	assert(ChromaFluidField.grid_dimensions(Vector2(10, 10)) == Vector2i(1, 1))
	pass


static func shader_solves_the_same_navier_stokes_steps_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/chroma_fluid_field/ChromaFluidFieldSim.gdshader")
	assert(source.contains("#include \"res://agent/views/visuals/simulation/SimulationField.gdshaderinc\""))
	assert(source.contains("float capsule_falloff("))
	assert(source.contains("state_at(UV - state.rg / screen_size)"))
	assert(source.contains("0.5 * (east - west + north - south)"))
	assert(source.contains("(north + south + east + west + jacobi_alpha * state.b) * jacobi_beta"))
	assert(source.contains("state.rg - 0.5 * vec2(east - west, north - south)"))
	assert(source.contains("state.rg * velocity_damping"))
	assert(source.contains("length(velocity) < velocity_sleep"))
	pass


static func display_draws_one_line_per_point_from_the_field_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/chroma_fluid_field/ChromaFluidField.gdshader")
	# The tip comes from a vertex-stage fetch at the grid point, the colour from a fragment-stage
	# fetch under the line itself, exactly like the source effect's two shaders.
	assert(source.contains("VERTEX = point + COLOR.r * texture(field_tex, UV).xy * vector_scale"))
	assert(source.contains("vec2 velocity = texture(field_tex, SCREEN_UV).xy"))
	assert(source.contains("vec3(0.56) + vec3(0.44) * cos(6.28318"))
	assert(source.contains("field_time * 0.06 + energy * 0.25"))
	pass


static func solver_constants_are_ported_verbatim_test() -> void:
	assert(ChromaFluidField.JACOBI_ITERATIONS == 3)
	assert(is_equal_approx(ChromaFluidField.DAMPING_PER_STEP, 0.985))
	assert(is_equal_approx(ChromaFluidField.SLEEP_SPEED, 0.015))
	assert(is_equal_approx(ChromaFluidField.TOUCH_GAIN, 2.0))
	assert(is_equal_approx(ChromaFluidField.VELOCITY_LIMIT, 30.0))
	assert(is_equal_approx(ChromaFluidField.VECTOR_SCALE, 2.5))
	assert(is_equal_approx(ChromaFluidField.VECTOR_SPACING, 14.0))
	pass


static func theme_switches_rest_grey_and_palette_gain_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/chroma_fluid_field/ChromaFluidField.gd")
	assert(source.contains("ThemeColor.is_dark_theme()"))
	assert(source.contains("REST_DARK if dark else REST_LIGHT"))
	assert(source.contains("GAIN_DARK if dark else GAIN_LIGHT"))
	assert(is_equal_approx(ChromaFluidField.REST_DARK, 0.35))
	assert(is_equal_approx(ChromaFluidField.GAIN_DARK, 1.25))
	pass


static func locale_names_exist_test() -> void:
	for locale_path in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_chroma_fluid_field\""))
	pass


func stroke_queues_capsule_segments_with_their_velocity_test() -> void:
	var effect := ChromaFluidField.new()
	effect.screen_size = Vector2(1000.0, 500.0)
	effect.stamp_segment(Vector2(0.2, 0.4), Vector2(0.24, 0.4), Vector2(8.0, 0.0), 30.0)
	assert(effect.pending_segments.size() == 1)
	assert(effect.pending_segments[0].is_equal_approx(Vector4(0.2, 0.4, 0.24, 0.4)))
	assert(effect.pending_velocities[0].is_equal_approx(Vector4(8.0, 0.0, 30.0, 0.0)))
	effect.free()
	pass


func curved_stroke_emits_one_segment_per_step_test() -> void:
	var effect := ChromaFluidField.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.stamp_stroke(Vector2(0.5, 0.5), 0.0, 80.0, 1.0, 8, 30.0, 1.0)
	assert(effect.pending_segments.size() == 8)
	for segment: Vector4 in effect.pending_segments:
		var step := Vector2(segment.z - segment.x, segment.w - segment.y).length()
		assert(step > 0.005 and step < 0.02)
	effect.free()
	pass


func drain_respects_the_impulse_budget_test() -> void:
	var effect := ChromaFluidField.new()
	for _index in range(SimulationEffect.MAX_IMPULSES + 6):
		effect.stamp_segment(Vector2(0.5, 0.5), Vector2(0.51, 0.5), Vector2.ONE, 30.0)
	effect.drain_pending_segments()
	assert(effect.impulse_shapes.size() == SimulationEffect.MAX_IMPULSES)
	assert(effect.pending_segments.size() == 6)
	effect.free()
	pass


func caret_walks_across_then_down_the_chat_test() -> void:
	var effect := ChromaFluidField.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.caret = Vector2(0.24, 0.7)
	var start_y := effect.caret.y
	for _index in range(60):
		effect.stamp_caret_stroke()
	assert(effect.caret.y > start_y)
	assert(effect.caret.x >= 0.2 and effect.caret.x <= 0.82)
	effect.free()
	pass


func streamed_answer_queues_a_pen_stroke_test() -> void:
	var effect := ChromaFluidField.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.on_agent_start(1)
	effect.pending_segments.clear()
	effect.pending_velocities.clear()
	for _index in range(6):
		effect.on_message_update(1, "a streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_field(1.0 / 60.0)
	assert(effect.impulse_shapes.size() > 0)
	assert(effect.impulse_shapes.size() <= ChromaFluidField.MAX_STROKES_PER_FRAME * ChromaFluidField.CARET_STROKE_SEGMENTS)
	assert(effect.pending_velocities.size() == effect.pending_segments.size())
	effect.free()
	pass


func opening_swirl_starts_in_the_centre_test() -> void:
	var effect := ChromaFluidField.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.on_agent_start(1)
	assert(effect.pending_segments.size() == ChromaFluidField.OPENING_STROKES * 8)
	for stroke in range(ChromaFluidField.OPENING_STROKES):
		var start: Vector4 = effect.pending_segments[stroke * 8]
		assert(Vector2(start.x, start.y).distance_to(Vector2(0.5, 0.5)) < 0.1)
	effect.free()
	pass


func tool_call_draws_a_stroke_at_its_own_anchor_test() -> void:
	var effect := ChromaFluidField.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.pending_segments.size() == ChromaFluidField.TOOL_STROKE_SEGMENTS)
	var origin := Vector2(effect.pending_segments[0].x, effect.pending_segments[0].y)
	assert(origin.is_equal_approx(SimulationEffect.tool_anchor("grep")))
	effect.free()
	pass


func line_mesh_covers_the_screen_with_one_segment_per_point_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := ChromaFluidField.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.line_instance != null)
	assert(effect.line_instance.mesh != null)
	assert(effect.line_instance.mesh.get_surface_count() == 1)
	assert(effect.line_instance.mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_LINES)
	assert(effect.grid_dims == ChromaFluidField.grid_dimensions(effect.screen_size))
	assert(effect.display_rect.visible == false)
	effect.queue_free()
	await scene_tree.process_frame
	pass
