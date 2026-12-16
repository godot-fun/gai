extends RefCounted


func lightning_fork_path_keeps_endpoints_test() -> void:
	var effect := TeslaLightning.new()
	var path := effect.fork_path(Vector2(10.0, 20.0), Vector2(400.0, 300.0), 5)
	assert(path.size() == (1 << 5) + 1)
	assert(path[0] == Vector2(10.0, 20.0))
	assert(path[path.size() - 1] == Vector2(400.0, 300.0))
	effect.free()
	pass


func lightning_tool_arc_crackles_until_strike_test() -> void:
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.arcs.has("t1"))
	var arc: Vector4 = effect.arcs["t1"]
	assert(Vector2(arc.z, arc.w).is_equal_approx(SimulationEffect.tool_anchor("grep") * effect.size))
	effect.step_lightning(TeslaLightning.ARC_REFORK_SECONDS * 1.01)
	assert(effect.bolts.size() == 1)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(not effect.arcs.has("t1"))
	var strike := effect.bolts[effect.bolts.size() - 1]
	assert(strike.impact_radius > 0.0)
	assert(effect.sparks.size() > 0)
	effect.free()
	pass


func lightning_failed_tool_explodes_red_test() -> void:
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.bolts.size() == 6)
	for bolt: TeslaLightning.Bolt in effect.bolts:
		assert(bolt.color == Colors.error)
	effect.free()
	pass


func lightning_answers_crawl_as_static_test() -> void:
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	var start_caret := effect.caret
	for _index in range(10):
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_lightning(1.0 / 60.0)
	assert(effect.bolts.size() > 0)
	assert(effect.caret != start_caret)
	effect.free()
	pass


func lightning_bolts_and_sparks_are_capped_and_expire_test() -> void:
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	for _index in range(TeslaLightning.MAX_BOLTS + 10):
		effect.add_bolt(Vector2.ZERO, Vector2(100.0, 100.0), 0.1, 1.0, Color.WHITE)
	effect.burst_sparks(Vector2.ZERO, TeslaLightning.MAX_SPARKS + 30, Color.WHITE)
	assert(effect.bolts.size() == TeslaLightning.MAX_BOLTS)
	assert(effect.sparks.size() == TeslaLightning.MAX_SPARKS)
	for _index in range(60):
		effect.step_lightning(1.0 / 60.0)
	assert(effect.bolts.is_empty())
	assert(effect.sparks.is_empty())
	effect.free()
	pass


func lightning_edge_point_is_on_nearest_edge_test() -> void:
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	assert(effect.edge_point_toward(Vector2(30.0, 400.0)).x == 0.0)
	assert(effect.edge_point_toward(Vector2(1250.0, 400.0)).x == 1280.0)
	assert(effect.edge_point_toward(Vector2(640.0, 700.0)).y == 720.0)
	assert(effect.edge_point_toward(Vector2(640.0, 10.0)).y == 0.0)
	effect.free()
	pass


func lightning_flow_field_layer_sits_behind_bolts_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	assert(effect.flow_field != null)
	assert(effect.flow_field.get_parent() == effect)
	assert(effect.flow_field.show_behind_parent)
	assert(effect.flow_field.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	# The sketch paints into a framebuffer that must survive between frames.
	assert(effect.flow_field.viewport.render_target_clear_mode == SubViewport.CLEAR_MODE_NEVER)
	assert(effect.flow_field.trails.get_parent() == effect.flow_field.viewport)
	assert(effect.flow_field.display.texture == effect.flow_field.viewport.get_texture())
	effect.free()
	pass


func lightning_flow_field_seeds_a_particle_per_slot_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	var field := effect.flow_field
	assert(field.particle_count == field.preferred_particle_count())
	assert(field.positions.size() == field.particle_count)
	assert(field.ages.size() == field.particle_count)
	assert(field.lives.size() == field.particle_count)
	assert(field.field_batches.size() == FlowField.BATCHES)
	# Ages start staggered so the whole swarm does not respawn on the same frame.
	var staggered := false
	for age in field.ages:
		if age > 0.0:
			staggered = true
	assert(staggered)
	effect.free()
	pass


func lightning_flow_field_tracks_effect_size_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TeslaLightning.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	var field := effect.flow_field
	assert(field.viewport.size == field.buffer_size())
	effect.size = Vector2(731, 413)
	await tree.process_frame
	assert(field.viewport.size == Vector2i(effect.size))
	assert(field.clear_rect.size == effect.size and field.fade_rect.size == effect.size)
	assert(field.particle_count == field.preferred_particle_count())
	effect.free()
	pass


func lightning_flow_field_steps_particles_along_the_field_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	var field := effect.flow_field
	field.particle_count = 4
	field.positions.resize(4)
	field.ages.resize(4)
	field.lives.resize(4)
	for index in range(4):
		field.positions[index] = Vector2(200.0, 200.0)
		field.ages[index] = 0.0
		field.lives[index] = 1000
	field.step(1.0 / 60.0)
	var written := 0
	for points: PackedVector2Array in field.field_batches:
		written += points.size()
	assert(written > 0)
	assert(field.positions[0] != Vector2(200.0, 200.0))
	effect.free()
	pass


func lightning_flow_field_follows_theme_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	# Swapping the cached theme keeps the user's saved appearance untouched while both branches run.
	var original := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	effect.sync_flow_palette()
	var expected_accent := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.0, 0.7)
	var material := effect.flow_field.display_material
	var actual_accent: Vector3 = material.get_shader_parameter("current_color")
	assert(actual_accent.is_equal_approx(Vector3(expected_accent.r, expected_accent.g, expected_accent.b)))
	assert(is_equal_approx(material.get_shader_parameter("density"), TeslaLightning.FLOW_DENSITY))
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	ThemeColor.refresh_derived_colors()
	effect.sync_flow_palette()
	assert(is_equal_approx(material.get_shader_parameter("density"), TeslaLightning.FLOW_LIGHT_DENSITY))
	ThemeColor.current_theme = original
	ThemeColor.refresh_derived_colors()
	effect.sync_flow_palette()
	effect.free()
	pass


func lightning_flow_field_events_drive_thread_energies_test() -> void:
	var effect := TeslaLightning.new()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	assert(effect.target_flow_reasoning > 0.0)
	effect.on_message_update(1, "streamed answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_flow_response > 0.0)
	effect.on_message_update(1, "streamed thought", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_flow_reasoning > 0.3)
	effect.on_tool_execution_start(1, "call", "grep", {} as Dictionary[String, Variant])
	assert(is_equal_approx(effect.target_flow_tool, 1.0))
	effect.on_tool_execution_end(1, "call", "grep", AgentToolResult.ok("done"))
	assert(is_equal_approx(effect.target_flow_success, 1.0))
	effect.on_tool_execution_end(1, "call", "grep", AgentToolResult.error("failed"))
	assert(is_equal_approx(effect.target_flow_failure, 1.0))
	effect.free()
	pass


func lightning_flow_field_steps_faster_under_tool_load_test() -> void:
	var idle := TeslaLightning.new()
	idle.step_flow_field(1.0 / 60.0)
	var idle_energy := idle.flow_tool_pulse
	idle.free()
	var busy := TeslaLightning.new()
	busy.on_tool_execution_start(1, "call", "grep", {} as Dictionary[String, Variant])
	for _index in range(30):
		busy.step_flow_field(1.0 / 60.0)
	assert(busy.flow_tool_pulse > 0.5)
	assert(busy.flow_tool_pulse > idle_energy * 2.0)
	busy.on_agent_start(1)
	assert(is_zero_approx(busy.flow_tool_pulse))
	busy.free()
	pass


func lightning_flow_field_pushes_energy_into_the_layer_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TeslaLightning.new()
	effect.size = Vector2(1280.0, 720.0)
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.on_tool_execution_end(1, "call", "grep", AgentToolResult.ok("done"))
	effect.step_flow_field(1.0 / 60.0)
	assert(effect.flow_field.success_pulse > 0.0)
	effect.free()
	pass


static func lightning_flow_field_ports_the_source_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/tesla_lightning/FlowField.gd")
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/tesla_lightning/FlowFieldDisplay.gdshader")
	assert(source.contains("https://github.com/aljazfrancic/generative-art-gallery"))
	assert(source.contains("CLEAR_MODE_NEVER"))
	assert(source.contains("const CELL_PX := 20.0"))
	assert(source.contains("const BATCHES := 12"))
	assert(source.contains("60.0 / 255.0"))
	# The trail layer must never turn into an opaque full-screen fill over the chat.
	assert(shader_source.contains("There is deliberately no opaque full-screen background"))
	assert(shader_source.contains("float alpha = intensity * density * edge_weight"))
	assert(not shader_source.contains("COLOR = vec4(thread_color, 1.0)"))
	pass
