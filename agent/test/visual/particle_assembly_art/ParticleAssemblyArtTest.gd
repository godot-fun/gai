func particle_assembly_factory_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PARTICLE_ASSEMBLY_ART)
	assert(effect is ParticleAssemblyArt)
	effect.free()
	pass


func particle_assembly_source_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/particle_assembly_art/ParticleAssemblyArt.gd")
	assert(source.contains("const PARTICLE_COUNT := 3000"))
	assert(source.contains("func build_helix() -> Array:"))
	assert(source.contains("func build_neural() -> Array:"))
	assert(source.contains("func form_for_tool("))
	assert(source.contains("func change_form("))
	assert(source.contains("func draw_shockwaves("))
	assert(source.contains("ParticleAssemblyArt.gdshader"))
	pass


func particle_shader_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/particle_assembly_art/ParticleAssemblyArt.gdshader")
	assert(source.contains("shader_type canvas_item"))
	assert(source.contains("render_mode unshaded, blend_add"))
	assert(source.contains("uniform float activity"))
	assert(source.contains("transition_wave"))
	assert(source.contains("filament"))
	pass


func motion_ids_match_shader_test() -> void:
	const ROOT := "res://agent/views/visuals/particle_assembly_art/"
	var shader := FileAccess.get_file_as_string(ROOT + "AssemblyMotion.gdshaderinc")
	shader += FileAccess.get_file_as_string(ROOT + "AssemblyRig.gdshaderinc")
	for motion: String in ParticleAssemblyArt.Motion.keys():
		var id: int = ParticleAssemblyArt.Motion[motion]
		if id != ParticleAssemblyArt.Motion.STILL:
			assert(shader.contains("const int %s = %d;" % [motion, id]), motion)
	pass


func particle_shader_runtime_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(960.0, 540.0)
	tree.current_scene.add_child(effect)
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	assert(effect.field != null)
	assert(effect.field.material is ShaderMaterial)
	assert(effect.field_material.get_shader_parameter("viewport_size") == Vector2(960.0, 540.0))
	# Exercise real viewport dependencies as well as the headless script path.
	if not OSUtils.is_headless():
		effect.set_targets(ParticleAssemblyArt.Form.TREE, ParticleAssemblyArt.Form.GLOBE)
		effect.on_agent_start(17)
		var deadline := Time.get_ticks_msec() + 5000
		while effect.preparing and Time.get_ticks_msec() < deadline:
			await tree.process_frame
		assert(not effect.preparing)
		assert(effect.target_form == ParticleAssemblyArt.Form.WORDMARK)
		assert(effect.particle_material.get_shader_parameter("target_points") == effect.targets_by_form[effect.target_form])
		effect.set_process(false)
		effect.set_quality(ParticleAssemblyArt.Quality.Tier.HIGH)
		for frame in range(28):
			effect._process(1.0 / 30.0)
			effect.update_shader_field()
			await RenderingServer.frame_post_draw
		var state := effect.dynamics.buffers[effect.dynamics.write].get_texture().get_image()
		assert(state.get_width() == ParticleAssemblyArt.PARTICLE_COUNT)
		assert(state.get_height() == 2 * ParticleAssemblyArt.Dynamics.SEGMENTS + 4)
		# Flights start in waves. Sample the cloud across the middle of
		# the transition and compare against four historical samples ago.
		var moved := 0
		var changed_depth := 0
		for id in range(0, ParticleAssemblyArt.PARTICLE_COUNT, 30):
			if state.get_pixel(id, 0) != state.get_pixel(id, 7):
				moved += 1
			if state.get_pixel(id, 2) != state.get_pixel(id, 7 + ParticleAssemblyArt.Dynamics.SEGMENTS):
				changed_depth += 1
		assert(moved > 85 and changed_depth > 70)
		var screen := effect.lens.viewport.get_texture().get_image()
		assert(not screen.is_empty() and screen.get_used_rect().has_area())
	effect.queue_free()
	await tree.process_frame
	pass


func tool_semantic_form_test() -> void:
	var effect := ParticleAssemblyArt.new()
	assert(effect.form_for_tool("web_search") == ParticleAssemblyArt.Form.SEARCH)
	assert(effect.form_for_tool(BrowserTool.NAME) == ParticleAssemblyArt.Form.SEARCH)
	assert(effect.form_for_tool("read") == ParticleAssemblyArt.Form.DOCUMENT)
	assert(effect.form_for_tool("edit") == ParticleAssemblyArt.Form.DOCUMENT)
	assert(effect.form_for_tool("read_image") == ParticleAssemblyArt.Form.IMAGE)
	assert(effect.form_for_tool("grep") == ParticleAssemblyArt.Form.RADAR)
	assert(effect.form_for_tool("list_dir") == ParticleAssemblyArt.Form.RADAR)
	assert(effect.form_for_tool("bash") == ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.form_for_tool("bash_process") == ParticleAssemblyArt.Form.HOURGLASS)
	assert(effect.form_for_tool("memory_write") == ParticleAssemblyArt.Form.MEMORY)
	assert(effect.form_for_tool("git_commit") == ParticleAssemblyArt.Form.BRANCH)
	assert(effect.form_for_tool("mcp__notes__create") == ParticleAssemblyArt.Form.GEAR)
	effect.free()
	pass


func sculpture_geometry_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	assert(effect.forms.size() == ParticleAssemblyArt.Form.size())
	for form: ParticleAssemblyArt.Form in effect.forms.keys():
		var targets: Array = effect.forms[form]
		assert(not targets.is_empty())
		for data: Dictionary in targets:
			var position: Vector3 = data["point"]
			assert(position.is_finite())
			assert(absf(position.x) <= 1.35)
			assert(absf(position.y) <= 1.15)
			assert(float(data["weight"]) > 0.0)
	effect.free()
	pass


func idle_form_rotation_test() -> void:
	for source: ParticleAssemblyArt.Form in ParticleAssemblyArt.CONTINUATIONS:
		assert(ParticleAssemblyArt.IDLE_FORMS.has(source))
		for destination: ParticleAssemblyArt.Form in ParticleAssemblyArt.CONTINUATIONS[source]:
			assert(ParticleAssemblyArt.IDLE_FORMS.has(destination) and destination != source)
	var effect := ParticleAssemblyArt.new()
	var visited: Array[ParticleAssemblyArt.Form] = []
	for index in range(ParticleAssemblyArt.IDLE_FORMS.size()):
		assert(not visited.has(effect.target_form))
		visited.append(effect.target_form)
		effect.target_form = effect.next_idle_form()
	assert(effect.target_form == ParticleAssemblyArt.Form.CORE)
	for form in [ParticleAssemblyArt.Form.GALAXY, ParticleAssemblyArt.Form.MOBIUS, ParticleAssemblyArt.Form.GLOBE, ParticleAssemblyArt.Form.DNA, ParticleAssemblyArt.Form.GAI, ParticleAssemblyArt.Form.WORDMARK]:
		assert(visited.has(form))
	# A work shape is not part of the calm cycle, so idle restarts at CORE instead of guessing.
	effect.target_form = ParticleAssemblyArt.Form.TERMINAL
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.CORE)
	effect.free()
	pass


func brand_mark_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	var targets: Array = effect.forms[ParticleAssemblyArt.Form.GAI]
	assert(not targets.is_empty())
	# Cog teeth over the top half, plain round badge underneath, as in the logo.
	assert(ParticleAssemblyArt.gai_outline_radius(deg_to_rad(90.0)) > ParticleAssemblyArt.gai_outline_radius(deg_to_rad(270.0)))
	assert(is_equal_approx(ParticleAssemblyArt.gai_outline_radius(deg_to_rad(270.0)), 0.86))
	var pixel_points := 0
	for data: Dictionary in targets:
		if float(data["weight"]) > 1.25:
			pixel_points += 1
	assert(pixel_points > 500)
	var min_x := 1e9
	var max_x := -1e9
	var wordmark: Array = effect.forms[ParticleAssemblyArt.Form.WORDMARK]
	for data: Dictionary in wordmark:
		var position: Vector3 = data["point"]
		min_x = minf(min_x, position.x)
		max_x = maxf(max_x, position.x)
	# The name spans the full width of the dust cloud and stays centred on the control.
	assert(wordmark.size() > 1000)
	assert(absf(min_x + max_x) < 0.001)
	assert(max_x > 1.0)
	effect.free()
	pass


func rapid_form_requests_are_coalesced_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	effect.build_particles()
	effect.target_form = ParticleAssemblyArt.Form.CORE
	effect.morph = 0.35
	effect.request_form(ParticleAssemblyArt.Form.SEARCH)
	effect.request_form(ParticleAssemblyArt.Form.DOCUMENT)
	effect.request_form(ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.target_form == ParticleAssemblyArt.Form.CORE)
	assert(effect.pending_form == ParticleAssemblyArt.Form.TERMINAL)
	effect.morph = 1.0
	effect.form_hold = ParticleAssemblyArt.MORPH_SECONDS + ParticleAssemblyArt.FORM_SETTLE_SECONDS
	effect.try_start_pending_form()
	assert(effect.target_form == ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.pending_form == -1)
	assert(effect.morph == 0.0)
	for index in range(8):
		effect.burst(0.3 + float(index) * 0.05)
	assert(effect.shockwaves.size() == 1)
	assert(effect.shader_flash_target > 0.6)
	effect.free()
	pass


func particle_batch_transition_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(960.0, 540.0)
	effect.setup_shader_field()
	effect.build_forms()
	effect.build_particles()
	assert(effect.cloud.multimesh.visible_instance_count == 6 * ParticleAssemblyArt.PARTICLE_COUNT)
	assert(effect.cloud.position == effect.size * 0.5)
	assert(effect.cloud.visible)
	var material := effect.particle_material
	var core := effect.target_texture(ParticleAssemblyArt.Form.CORE)
	assert(core.get_width() == ParticleAssemblyArt.PARTICLE_COUNT)
	assert(material.get_shader_parameter("target_points") == core)
	effect.change_form(ParticleAssemblyArt.Form.DNA)
	assert(material.get_shader_parameter("source_points") == core)
	assert(material.get_shader_parameter("source_motion") == ParticleAssemblyArt.Motion.KNOT)
	assert(material.get_shader_parameter("target_motion") == ParticleAssemblyArt.Motion.DNA)
	assert(material.get_shader_parameter("morph") == 0.0)
	effect._process(ParticleAssemblyArt.MORPH_SECONDS * 0.5)
	assert(is_equal_approx(material.get_shader_parameter("morph"), 0.5))
	effect.size = Vector2(120.0, 100.0)
	effect.on_resized()
	assert(not effect.cloud.visible and not effect.field.visible)
	effect.size = Vector2(360.0, 720.0)
	effect.on_resized()
	assert(effect.cloud.visible and effect.cloud.position == Vector2(180.0, 360.0))
	assert(is_equal_approx(effect.morph, 0.5))
	effect.free()
	pass


func closed_strands_test() -> void:
	var effect := ParticleAssemblyArt.new()
	var points := ParticleAssemblyArt.build_core()
	assert(points.size() == ParticleAssemblyArt.PARTICLE_COUNT)
	var length := ParticleAssemblyArt.STRAND_LENGTH
	for start in range(0, points.size(), length):
		var first: Vector3 = points[start]["point"]
		var last: Vector3 = points[start + length - 1]["point"]
		assert(first.distance_to(last) < 0.08)
	effect.free()
	pass


func short_session_finish_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	effect.build_particles()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_agent_end(1, "")
	assert(effect.target_form == ParticleAssemblyArt.Form.WORDMARK)
	assert(effect.pending_form == ParticleAssemblyArt.Form.COMPLETE)
	for frame in range(126):
		effect._process(1.0 / 60.0)
	assert(effect.target_form == ParticleAssemblyArt.Form.COMPLETE)
	assert(effect.morph == 1.0)
	effect.free()
	pass


func lazy_geometry_and_motion_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	assert(effect.forms.is_empty())
	assert(effect.targets_by_form.size() == 2)
	for id: int in ParticleAssemblyArt.Form.values():
		var form := id as ParticleAssemblyArt.Form
		var texture := effect.target_texture(form)
		assert(texture.get_width() == ParticleAssemblyArt.PARTICLE_COUNT)
		assert(effect.target_texture(form) == texture)
		effect.set_targets(ParticleAssemblyArt.Form.CORE, form)
		assert(effect.particle_material.get_shader_parameter("target_points") == texture)
		if form >= ParticleAssemblyArt.Form.GALAXY:
			assert(effect.particle_material.get_shader_parameter("target_motion") != ParticleAssemblyArt.Motion.STILL)
	effect.free()
	pass


func quality_hysteresis_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	var scaler := effect.quality
	for tier: int in range(4):
		effect.set_quality(tier as ParticleAssemblyArt.Quality.Tier)
		assert(effect.cloud.multimesh.visible_instance_count == [3000, 9000, 18000, 30000][tier])
		for frame in range(100):
			assert(not scaler.sample_frame(0.04))
	effect.set_quality(ParticleAssemblyArt.Quality.Tier.AUTO)
	assert(not scaler.sample_frame(0.5))
	for frame in range(100):
		scaler.sample_frame(0.04)
	assert(scaler.tier == ParticleAssemblyArt.Quality.Tier.STANDARD)
	for frame in range(540):
		scaler.sample_frame(1.0 / 60.0)
	assert(scaler.tier == ParticleAssemblyArt.Quality.Tier.HIGH)
	effect.free()
	pass


func parallel_sessions_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "same", "web_search", {})
	effect.on_tool_execution_start(2, "same", "read", {})
	assert(effect.active_tools.size() == 2)
	assert(effect.satellites.size() == 2)
	assert(effect.pending_form == ParticleAssemblyArt.Form.CORE)
	effect._process(0.64)
	assert(effect.parallel > 0.9)
	effect.on_tool_execution_end(1, "same", "web_search", AgentToolResult.error("failed"))
	assert(effect.satellites["1/same"].failed)
	assert(effect.pending_form == ParticleAssemblyArt.Form.DOCUMENT)
	effect.on_session_detached(2)
	effect._process(0.75)
	assert(effect.active_tools.is_empty())
	assert(effect.satellites.is_empty())
	assert(effect.return_energy > 0.0)
	effect.free()
	pass


func orbit_capacity_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	for index in range(9):
		effect.on_tool_execution_start(3, str(index), "bash", {})
	assert(effect.satellites.size() == ParticleAssemblyArt.MAX_ORBITS)
	effect._process(0.62)
	effect.on_tool_execution_end(3, "0", "bash", AgentToolResult.new())
	effect._process(0.78)
	assert(effect.satellites.has("3/6"))
	assert(effect.satellites.size() == ParticleAssemblyArt.MAX_ORBITS)
	effect.on_agent_start(4)
	assert(effect.active_tools.is_empty() and effect.satellites.is_empty())
	effect.free()
	pass


func completion_variants_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	for message: String in ["", "Stop.", "Stop..", "Stop...", "failed"]:
		effect.on_agent_start(1)
		effect._process(13.0)
		effect.on_agent_end(1, message)
		for frame in range(64):
			effect._process(1.0 / 30.0)
		if message.is_empty():
			assert(effect.flight == ParticleAssemblyArt.Flight.SUPERNOVA)
			assert(effect.target_form == ParticleAssemblyArt.Form.COMPLETE)
		elif message == "failed":
			assert(effect.flight == ParticleAssemblyArt.Flight.FRACTURE)
			assert(effect.target_form == ParticleAssemblyArt.Form.ERROR)
		else:
			assert(effect.finish == ParticleAssemblyArt.Finish.CANCEL)
			assert(effect.flight == ParticleAssemblyArt.Flight.ASH)
			assert(effect.target_form == ParticleAssemblyArt.Form.DUST)
	effect.free()
	pass


func rapid_orbit_reuse_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(5)
	effect.on_tool_execution_start(5, "long", "web_search", {})
	effect.on_tool_execution_start(5, "short", "read", {})
	effect._process(0.7)
	effect.on_tool_execution_end(5, "short", "read", AgentToolResult.new())
	effect.on_tool_execution_start(5, "new", "bash", {})
	assert(not effect.satellites["5/long"].retiring)
	effect._process(0.8)
	assert(effect.satellites.size() == 2)
	assert(effect.satellites["5/long"].progress == 1.0)
	effect.on_tool_execution_end(5, "new", "bash", AgentToolResult.new())
	for frame in range(115):
		effect._process(1.0 / 60.0)
	assert(effect.target_form == ParticleAssemblyArt.Form.SEARCH)
	assert(effect.flight == ParticleAssemblyArt.Flight.MERGE)
	effect.free()
	pass


func streaming_after_tool_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(9)
	effect.on_tool_execution_start(9, "read", "read", {})
	effect._process(1.7)
	effect.on_tool_execution_end(9, "read", "read", AgentToolResult.new())
	effect.on_message_update(9, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_session_detached(404)
	effect._process(1.7)
	assert(effect.target_form == ParticleAssemblyArt.Form.DNA)
	assert(effect.core_return_timer < 0.0)
	assert(effect.pending_form == -1)
	effect.free()
	pass


func palette_round_trip_test() -> void:
	for color: Color in [Color.WHITE, Color.BLACK, Color.CORNFLOWER_BLUE, Color.SEA_GREEN]:
		var restored := ParticleAssemblyArt.Palette.from_lab(ParticleAssemblyArt.Palette.to_lab(color))
		assert(absf(restored.r - color.r) < 0.001)
		assert(absf(restored.g - color.g) < 0.001)
		assert(absf(restored.b - color.b) < 0.001)
	pass


func delayed_return_superseded_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(8)
	effect.on_tool_execution_start(8, "code", "bash", {})
	effect._process(1.8)
	effect._process(1.8)
	effect.on_tool_execution_end(8, "code", "bash", AgentToolResult.new())
	assert(effect.core_return_timer > 0.0)
	effect.request_form(ParticleAssemblyArt.Form.TESSERACT)
	effect._process(1.8)
	assert(effect.target_form == ParticleAssemblyArt.Form.TESSERACT)
	assert(effect.pending_form == -1 and effect.core_return_timer < 0.0)
	effect.free()
	pass


func transition_coverage_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	var seen: Dictionary[int, bool] = {}
	effect.long_run = true
	for id: int in ParticleAssemblyArt.Form.values():
		effect.set_targets(ParticleAssemblyArt.Form.CORE, id as ParticleAssemblyArt.Form)
		seen[effect.flight] = true
		assert(effect.particle_material.get_shader_parameter("flight_id") == effect.flight)
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.on_tool_execution_start(1, "b", "bash", {})
	effect.set_targets(ParticleAssemblyArt.Form.DOCUMENT, ParticleAssemblyArt.Form.CORE)
	seen[effect.flight] = true
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.new())
	effect.set_targets(ParticleAssemblyArt.Form.CORE, ParticleAssemblyArt.Form.TERMINAL)
	seen[effect.flight] = true
	assert(seen.size() == ParticleAssemblyArt.Flight.size())
	effect.free()
	pass


func correspondence_is_bijective_test() -> void:
	var count := ParticleAssemblyArt.PARTICLE_COUNT
	var a := ParticleAssemblyArt.Transport.project(ParticleAssemblyArt.pack_form(ParticleAssemblyArt.Form.CORE), Basis.IDENTITY, 1.72, 250)
	var b := ParticleAssemblyArt.Transport.project(ParticleAssemblyArt.pack_form(ParticleAssemblyArt.Form.MOBIUS), Basis.IDENTITY, 1.72, 300)
	var order := ParticleAssemblyArt.Transport.identity(count)
	order.reverse()
	var route := ParticleAssemblyArt.Transport.match_points(a, b, order)
	var assigned: Dictionary[int, bool] = {}
	var direct := 0.0
	var cost := 0.0
	for i in range(count):
		var from := int(route[i * 4])
		var to := int(route[i * 4 + 1])
		assert(from == order[i] and not assigned.has(to))
		assigned[to] = true
		cost += a[from].distance_squared_to(b[to])
		direct += a[from].distance_squared_to(b[from])
		for j in [2, 3]:
			var neighbor := int(route[i * 4 + j])
			assert(neighbor >= 0 and neighbor < count and neighbor != i)
	assert(assigned.size() == count and cost < direct * 0.5)
	pass


func worker_route_handoff_test() -> void:
	var order := ParticleAssemblyArt.Transport.identity(ParticleAssemblyArt.PARTICLE_COUNT)
	var task := ParticleAssemblyArt.compile_route.bind(ParticleAssemblyArt.Form.KOI, ParticleAssemblyArt.Form.GLOBE,
			PackedFloat32Array(), PackedFloat32Array(), Basis.IDENTITY, Basis.IDENTITY, 0.8, order)
	var result: Array = await ExecutorHelper.async_execute_pooled(task)
	assert(result.size() == 3)
	for buffer: PackedFloat32Array in result:
		assert(buffer.size() == 4 * order.size())
		for value in buffer:
			assert(is_finite(value))
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.bind_transport(result[2])
	for i in range(order.size()):
		assert(effect.order[i] == int(result[2][4 * i + 1]))
	effect.free()
	pass


func full_resolution_instruments_test() -> void:
	for form: ParticleAssemblyArt.Form in [ParticleAssemblyArt.Form.BRAIN, ParticleAssemblyArt.Form.GLOBE,
			ParticleAssemblyArt.Form.PHOENIX,
			ParticleAssemblyArt.Form.BINARY, ParticleAssemblyArt.Form.CITY, ParticleAssemblyArt.Form.KLEIN,
			ParticleAssemblyArt.Form.KOI, ParticleAssemblyArt.Form.DUNES, ParticleAssemblyArt.Form.CRYSTAL]:
		assert(ParticleAssemblyArt.build_form(form).size() == ParticleAssemblyArt.PARTICLE_COUNT)
	for id in range(ParticleAssemblyArt.Form.SEARCH, ParticleAssemblyArt.Form.GLOBE):
		var form := id as ParticleAssemblyArt.Form
		assert(ParticleAssemblyArt.build_form(form).size() == ParticleAssemblyArt.PARTICLE_COUNT)
		assert(ParticleAssemblyArt.MOTIONS.has(form))
	pass


func geometry_cache_lru_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	var pinned := effect.target_texture(ParticleAssemblyArt.Form.CORE)
	for id in range(ParticleAssemblyArt.Form.DNA, ParticleAssemblyArt.Form.size()):
		effect.target_texture(id as ParticleAssemblyArt.Form)
		assert(effect.targets_by_form.size() <= ParticleAssemblyArt.CACHE_CAPACITY)
		assert(effect.positions.size() == effect.targets_by_form.size())
	assert(effect.target_texture(ParticleAssemblyArt.Form.CORE) == pinned)
	assert(not effect.positions.has(ParticleAssemblyArt.Form.DNA))
	assert(effect.target_texture(ParticleAssemblyArt.Form.DNA).get_width() == ParticleAssemblyArt.PARTICLE_COUNT)
	effect.free()
	pass


func responsive_quality_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(320, 240)
	effect.build_particles()
	assert(effect.quality.tier == ParticleAssemblyArt.Quality.Tier.ECO)
	for frame in range(600):
		effect.quality.sample_frame(1.0 / 60.0)
	assert(effect.quality.tier == ParticleAssemblyArt.Quality.Tier.ECO)
	effect.set_quality(ParticleAssemblyArt.Quality.Tier.ULTRA)
	effect.on_resized()
	assert(effect.cloud.multimesh.visible_instance_count == 30000)
	effect.size = Vector2(3840, 2160)
	effect.set_quality(ParticleAssemblyArt.Quality.Tier.AUTO)
	assert(effect.quality.ceiling == ParticleAssemblyArt.Quality.Tier.HIGH)
	effect.free()
	pass


func director_history_and_duration_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.director.rng.seed = 217
	var durations: Dictionary[int, bool] = {}
	for round_index in range(3):
		var played: Dictionary[int, bool] = {}
		for index in range(ParticleAssemblyArt.IDLE_FORMS.size()):
			var current := effect.target_form
			assert(not played.has(current))
			played[current] = true
			effect.director.begin(current, 1.0)
			assert(effect.director.history.size() <= effect.director.MEMORY)
			assert(effect.director.duration > ParticleAssemblyArt.MORPH_SECONDS)
			durations[roundi(effect.director.duration * 10.0)] = true
			effect.target_form = effect.next_idle_form()
		assert(effect.target_form == ParticleAssemblyArt.Form.CORE)
	assert(durations.size() > 5)
	effect.free()
	pass


func grouped_calls_and_relationships_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	for i in range(8):
		effect.on_tool_execution_start(1, str(i), "read", {"path": "demo.txt"})
	effect.on_tool_execution_start(1, "query", "web_search", {})
	effect.on_tool_execution_start(1, "code", "bash", {"source_tool_call_id": "query"})
	effect.on_tool_execution_start(2, "code", "bash", {"source_tool_call_id": "query"})
	effect._process(0.88)
	var groups := effect.constellation
	assert(groups.slots.size() == ParticleAssemblyArt.MAX_ORBITS)
	assert(groups.slots.has("1/query") and groups.slots.has("1/code"))
	assert(groups.connected_to("1/code") == "1/query")
	assert(groups.connected_to("2/code").is_empty())
	assert(groups.connected_to("1/1") == "1/0" and not groups.upstream.has("1/1"))
	var total := 0
	for amount: int in groups.loads.values():
		total += amount
	assert(total == effect.active_tools.size())
	effect.on_session_detached(1)
	assert(groups.shared.is_empty() and groups.upstream.is_empty())
	effect.on_agent_start(3)
	assert(groups.slots.is_empty() and groups.families.is_empty())
	effect.free()
	pass


func event_expression_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(1)
	assert(effect.current_mood() == ParticleAssemblyArt.Director.Mood.CALM)
	effect.on_turn_start(1)
	assert(effect.current_mood() == ParticleAssemblyArt.Director.Mood.FOCUSED)
	effect._process(1.75)
	assert(effect.current_mood() == ParticleAssemblyArt.Director.Mood.CURIOUS)
	effect.on_tool_execution_start(1, "1", "read", {})
	effect.on_tool_execution_start(1, "2", "bash", {})
	assert(effect.current_mood() == ParticleAssemblyArt.Director.Mood.BUSY)
	effect.on_tool_execution_end(1, "2", "bash", AgentToolResult.error("failed"))
	assert(effect.current_mood() == ParticleAssemblyArt.Director.Mood.UNCERTAIN)
	effect._process(3.0)
	assert(effect.director.uncertain_time == 0.0)
	effect.on_agent_end(1, "")
	assert(effect.current_mood() == ParticleAssemblyArt.Director.Mood.SATISFIED)
	effect.free()
	pass


func phoenix_finale_and_restart_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(1)
	effect.elapsed = ParticleAssemblyArt.PHOENIX_AFTER
	effect.on_agent_end(1, "")
	assert(effect.finale and effect.burst_age() < 0.0)
	for i in range(78):
		effect._process(1.0 / 30.0)
	assert(effect.target_form == ParticleAssemblyArt.Form.PHOENIX and effect.morph == 1.0)
	for i in range(72):
		effect._process(1.0 / 30.0)
	assert(effect.target_form == ParticleAssemblyArt.Form.COMPLETE and effect.morph == 1.0)
	assert(effect.flight == ParticleAssemblyArt.Flight.SUPERNOVA)
	for message: String in ["Stop...", "failed"]:
		effect.on_agent_start(2)
		assert(not effect.finale and not effect.ending and effect.finish_age == 0.0)
		effect.elapsed = 89.0
		effect.on_agent_end(2, message)
		assert(not effect.finale)
		assert(effect.finish_seconds < ParticleAssemblyArt.PHOENIX_HOLD)
	effect.free()
	pass


func connected_ribbons_test() -> void:
	var count := ParticleAssemblyArt.PARTICLE_COUNT
	var core := ParticleAssemblyArt.pack_form(ParticleAssemblyArt.Form.CORE)
	var helix := ParticleAssemblyArt.pack_form(ParticleAssemblyArt.Form.DNA)
	var a := ParticleAssemblyArt.Transport.project(core, Basis.IDENTITY, 2.41, 250)
	var b := ParticleAssemblyArt.Transport.project(helix, Basis.IDENTITY, 2.41, 0)
	var route := ParticleAssemblyArt.Transport.match_ribbons(a, b, 250, 0, 2.41)
	var first := ParticleAssemblyArt.Transport.ribbon_order(count, 250, 2.41)
	var second := ParticleAssemblyArt.Transport.ribbon_order(count, 0, 2.41)
	var rank := PackedInt32Array()
	rank.resize(count)
	for i in range(count):
		rank[second[i] & 65535] = i
	var previous := rank[route[first[count - 1] & 65535]]
	var direction := 0
	for key in first:
		var current := rank[route[key & 65535]]
		var step := posmod(current - previous, count)
		if direction == 0:
			direction = step
		assert(step == direction and step in [1, count - 1])
		previous = current
	pass


func editing_and_camera_guard_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(960.0, 540.0)
	tree.current_scene.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	if effect.lens == null:
		effect.lens = ParticleAssemblyArt.Lens.new()
		effect.lens.mount(effect)
	var input := CodeEdit.new()
	input.position = Vector2(10, 400)
	input.size = Vector2(926, 120)
	tree.current_scene.add_child(input)
	var visual := effect.lens
	visual.refresh(effect)
	assert(visual.has_content)
	assert(not visual.material.shader.code.contains("hint_screen_texture"))
	effect.set_targets(ParticleAssemblyArt.Form.BRAIN, ParticleAssemblyArt.Form.BRAIN)
	effect.director.duration = 8.0
	effect.form_hold = 4.9
	effect.morph = 1.0
	effect.update_camera(1.0)
	if ThemeColor.is_dark_theme():
		assert(effect.dive > 0.95)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	visual.observe(wheel)
	visual.tick(effect, 0.61)
	effect.update_camera(0.61)
	assert(visual.mode == ParticleAssemblyArt.Lens.Mode.READING)
	assert(effect.dive == 0.0 and visual.reading > 0.96)
	input.grab_focus()
	var key := InputEventKey.new()
	key.pressed = true
	visual.observe(key)
	visual.tick(effect, 0.61)
	assert(visual.mode == ParticleAssemblyArt.Lens.Mode.EDITING)
	assert(visual.editing > 0.96)
	input.free()
	effect.queue_free()
	await tree.process_frame
	pass
