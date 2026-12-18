const Art = preload("res://agent/views/visuals/particle_assembly_art/ParticleAssemblyArt.gd")
const Hull = preload("res://agent/views/visuals/particle_assembly_art/AssemblyProjection.gd")
const Camera = preload("res://agent/views/visuals/particle_assembly_art/AssemblyViewfinder.gd")


## Project the identical samples through each real camera, undo only the
## final framing roll and check membership against the source drawing.
func projection_silhouettes_test() -> void:
	assert(Art.PROJECTIONS.size() == Hull.Piece.size())
	for form: Art.Form in Art.PROJECTIONS:
		var piece: Hull.Piece = Art.PROJECTIONS[form]
		var data := Art.pack_form(form)
		var view := Camera.new(piece)
		assert(data.size() == 4 * Art.PARTICLE_COUNT * Hull.ROWS)
		assert(Art.MOTIONS[form] == Art.Motion.PROJECTION)
		var size: Vector3 = Hull.HALF_SIZE[piece]
		var resolution := Hull.GRID if view.last == 2.0 else Hull.RESOLUTION
		for station in range(Hull.DRAWINGS[piece].size()):
			view.phase = float(station)
			var basis := view.rotation()
			if station == 2:
				basis = Basis(Vector3.BACK, deg_to_rad(37.0)) * basis
			var mask := Hull.stencil(Hull.DRAWINGS[piece][station], resolution)
			var occupied := {}
			var expected := {}
			for i in range(mask.size()):
				if mask[i] != 0:
					expected[cell(i, resolution)] = true
			var hits := 0
			for offset in range(0, data.size(), 4):
				var p := basis * (Vector3(data[offset], data[offset + 1], data[offset + 2]) / size)
				var u := clampi(int((1.0 + p.x) * 0.5 * resolution), 0, resolution - 1)
				var v := clampi(int((1.0 - p.y) * 0.5 * resolution), 0, resolution - 1)
				var index := v * resolution + u
				if mask[index] != 0:
					hits += 1
				if offset < 4 * Art.PARTICLE_COUNT:
					occupied[cell(index, resolution)] = true
				var light := (int(data[offset + 3]) >> (station * 8)) & 127
				assert(light > 0)
			# A coordinate can straddle a pixel boundary at float32 precision.
			assert(hits >= Art.PARTICLE_COUNT * Hull.ROWS - 1, Art.Form.keys()[form])
			assert(occupied.size() >= 0.87 * expected.size(), "Low tier lost a section of the drawing")
	pass


func cell(index: int, resolution: int) -> Vector2i:
	return Vector2i(floori(28.0 * (index % resolution) / resolution),
			floori(28.0 * floori(float(index) / resolution) / resolution))


func optical_axis_and_framing_test() -> void:
	for piece: Hull.Piece in Hull.Piece.values():
		var view := Camera.new(piece)
		var points := Hull.build(piece, Art.PARTICLE_COUNT)
		var last := Basis.IDENTITY
		for i in range(1 + 24 * int(view.last)):
			view.phase = float(i) / 24.0
			var rotation := view.rotation()
			assert(is_equal_approx(rotation.determinant(), 1.0))
			assert(rotation.inverse().is_equal_approx(rotation.transposed()))
			assert(last.get_rotation_quaternion().angle_to(rotation.get_rotation_quaternion()) < 0.18)
			last = rotation
			for offset in range(0, points.size(), 52):
				var pos := rotation * Vector3(points[offset], points[offset + 1], points[offset + 2]) * view.zoom()
				assert(absf(pos.x) < 1.36 and absf(pos.y) < 1.24)
	pass


func projection_drag_resume_test() -> void:
	var view := Camera.new(Hull.Piece.WISH)
	view.advance(0.4, false)
	view.begin_drag(0.5)
	view.drag_to(1.8)
	assert(is_equal_approx(view.phase, 1.3))
	var middle := view.rotation()
	view.advance(5.0, false)
	view.release_drag()
	view.advance(0.7, false)
	view.advance(0.0, false)
	assert(middle.is_equal_approx(view.rotation()))
	view.advance(view.duration(), false)
	assert(view.phase == 2.0)
	view.begin_drag(2.0)
	view.drag_to(-1.0)
	assert(view.phase == 0.0)
	pass


func projection_distribution_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.director.rng.seed = 9003
	for round_index in range(3):
		var slots: Array[int] = []
		for index in range(Art.IDLE_FORMS.size()):
			assert(effect.target_form != Art.Form.QUESTION_KEY)
			if Art.PROJECTIONS.has(effect.target_form):
				slots.append(index)
			effect.target_form = effect.next_idle_form()
		assert(slots == [1, 5, 9, 13, 17, 21])
	effect.free()
	pass


func first_answer_reveal_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	effect._process(1.75)
	effect._process(3.2)
	assert(effect.target_form == Art.Form.QUESTION_KEY and effect.view.phase == 0.0)
	var cloud := effect.targets_by_form[effect.target_form]
	var order := effect.order.duplicate()
	assert(cloud.get_width() == Art.PARTICLE_COUNT and cloud.get_height() == Hull.ROWS)
	effect.on_message_update(1, "response", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(1.19)
	assert(is_equal_approx(effect.view.phase, 0.5))
	effect.on_message_complete(1, null)
	effect.on_turn_end(1)
	effect._process(1.35)
	assert(effect.view.phase == 1.0)
	assert(effect.targets_by_form[effect.target_form] == cloud and effect.order == order)
	assert(effect.pending_form < 0)
	effect._process(1.5)
	assert(effect.target_form == Art.Form.DNA)
	effect.free()
	pass


func interrupted_projection_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(960, 540)
	effect.setup_shader_field()
	effect.build_particles()
	effect.set_targets(Art.Form.CORE, Art.Form.BOOK_CRANE)
	effect._process(3.7)
	var basis := effect.form_rotation(Art.Form.BOOK_CRANE)
	var phase := effect.view.phase
	assert(phase > 0.1 and phase < 0.9)
	effect.on_tool_execution_start(6, "a", "read", {})
	assert(effect.source_form == Art.Form.BOOK_CRANE and effect.target_form == Art.Form.DOCUMENT)
	assert(effect.form_rotation(effect.source_form).is_equal_approx(basis))
	effect._process(0.6)
	assert(effect.previous_view.phase == phase and effect.view == null)
	assert(effect.particle_material.get_shader_parameter("source_rotation").is_equal_approx(basis))
	effect.free()
	pass


func instant_answer_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect._process(0.21)
	effect.on_message_update(1, "OK", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_complete(1, null)
	effect.on_agent_end(1, "")
	var seen := false
	var revealed := false
	for frame in range(360):
		effect._process(1.0 / 60.0)
		if effect.target_form == Art.Form.QUESTION_KEY and effect.morph == 1.0:
			seen = seen or effect.view.phase == 0.0
			revealed = revealed or effect.view.phase == 1.0
	assert(seen and revealed)
	assert(effect.target_form == Art.Form.COMPLETE and effect.morph == 1.0)
	effect.free()
	pass


func delayed_answer_and_tool_priority_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	effect.on_agent_start(3)
	effect.on_turn_start(3)
	effect._process(1.8)
	effect._process(6.4)
	assert(effect.awaiting_answer and effect.target_form in Art.REASONING)
	effect._process(1.75)
	effect.on_message_update(3, "solution", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_form == Art.Form.QUESTION_KEY)
	effect._process(3.3)
	effect.on_tool_execution_start(3, "code", "bash", {})
	assert(effect.target_form == Art.Form.TERMINAL and not effect.awaiting_answer)
	effect.on_tool_execution_start(3, "network", "web_search", {})
	assert(effect.pending_form == Art.Form.CORE)
	effect.free()
	pass


func answer_finish_and_cancel_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_particles()
	for message: String in ["", "Stop.", "failed"]:
		effect.on_agent_start(2)
		effect.on_turn_start(2)
		effect._process(1.8)
		effect._process(2.0)
		effect.on_agent_end(2, message)
		if message.is_empty():
			assert(effect.answer_outro > 0.0)
			effect._process(effect.answer_outro - 0.15)
			assert(effect.view.phase == 1.0)
			effect._process(0.25)
			assert(effect.target_form == Art.Form.COMPLETE)
		else:
			assert(effect.answer_outro == 0.0 and effect.view == null)
			assert(effect.target_form == (Art.Form.DUST if message == "Stop." else Art.Form.ERROR))
	effect.on_agent_start(3)
	assert(effect.previous_view == null and effect.view == null and effect.answer_outro == 0.0)
	effect.free()
	pass


## Check the production worker, viewport feedback and display shader together.
func projection_renderer_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(960, 540)
	tree.current_scene.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.set_quality(Art.Quality.Tier.HIGH)
	effect.set_targets(Art.Form.CORE, Art.Form.HEART_STAR_INFINITY)
	var deadline := Time.get_ticks_msec() + 5000
	while effect.preparing and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert(not effect.preparing)
	effect.set_process(false)
	effect.morph = 1.0
	var material := effect.particle_material
	var texture := effect.targets_by_form[Art.Form.HEART_STAR_INFINITY]
	var previous := 0
	for station in range(3):
		effect.view.phase = float(station)
		for frame in range(5):
			effect.elapsed += 1.0 / 60.0
			effect.update_shader_field()
			await RenderingServer.frame_post_draw
		assert(material.get_shader_parameter("target_points") == texture)
		assert(material.get_shader_parameter("target_view") == effect.view.shader_view())
		var screen := effect.lens.viewport.get_texture().get_image()
		var stamp := hash(screen.get_data())
		assert(stamp != previous)
		previous = stamp
		var state := effect.dynamics.buffers[effect.dynamics.write].get_texture().get_image()
		var samples := effect.positions[effect.target_form]
		var rotation := effect.view.rotation()
		for i in range(0, Art.PARTICLE_COUNT, 137):
			var offset := 4 * effect.order[i]
			var pos := rotation * Vector3(samples[offset], samples[offset + 1], samples[offset + 2])
			var pixel := state.get_pixel(i, 0)
			var actual := Vector2(pixel.r8 * 256 + pixel.b8 - 32768, pixel.g8 * 256 + pixel.a8 - 32768) * (3.0 / 32767.0)
			assert(actual.distance_to(Vector2(pos.x, pos.y)) < 0.002)
		if ThemeColor.is_dark_theme():
			var glow := effect.glow.levels[effect.glow.feedback].get_texture().get_image()
			assert(glow.get_pixel(2, 2).v < 0.1, "An unbound history buffer brightened the whole canvas")
	effect.queue_free()
	await tree.process_frame
	pass
