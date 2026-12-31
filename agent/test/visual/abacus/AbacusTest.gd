extends RefCounted


func new_abacus() -> Abacus:
	var effect := Abacus.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	return effect


## Asserted from source for the same reason as [GoBoard]: the factory script is not loaded here.
func visual_type_is_registered_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/Visuals.gd")
	assert(source.contains("\tABACUS,"))
	assert(source.contains("Type.ABACUS:"))
	assert(source.contains("return Abacus.new()"))
	pass


func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		assert(text.contains("\"visual_abacus\""), "missing visual_abacus in %s" % locale_path)
		assert(text.contains("\"abacus_preview\""), "missing abacus_preview in %s" % locale_path)
	pass


func digits_are_units_first_test() -> void:
	var digits := Abacus.digits_of(1234, 6)
	assert(digits.size() == 6)
	assert(digits[0] == 4)
	assert(digits[1] == 3)
	assert(digits[2] == 2)
	assert(digits[3] == 1)
	assert(digits[4] == 0)
	assert(digits[5] == 0)
	pass


func bead_targets_split_upper_and_lower_decks_test() -> void:
	assert(Abacus.bead_targets(0) == Vector2i(0, 0))
	assert(Abacus.bead_targets(4) == Vector2i(0, 4))
	assert(Abacus.bead_targets(5) == Vector2i(1, 0))
	assert(Abacus.bead_targets(7) == Vector2i(1, 2))
	assert(Abacus.bead_targets(9) == Vector2i(1, 4))
	assert(Abacus.rod_value(1, 2) == 7)
	pass


func carry_lands_on_the_next_rod_test() -> void:
	assert(Abacus.carry_rod(8) == 0)
	assert(Abacus.carry_rod(9) == 1)
	assert(Abacus.carry_rod(99) == 2)
	assert(Abacus.carry_rod(108) == 0)
	pass


func value_commits_beads_and_carries_test() -> void:
	var effect := new_abacus()
	effect.set_value(9)
	assert(effect.rods[0].target_upper == 1)
	assert(effect.rods[0].target_lower == 4)
	effect.set_value(10)
	assert(effect.rods[0].target_upper == 0)
	assert(effect.rods[0].target_lower == 0)
	assert(effect.rods[1].target_upper == 0)
	assert(effect.rods[1].target_lower == 1)
	effect.free()
	pass


func content_stream_counts_units_test() -> void:
	var effect := new_abacus()
	for _index in range(6):
		effect.on_message_update(1, "streamed answer chunk of a reasonable length", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.value > 0)
	var digits := Abacus.digits_of(effect.value, effect.rods.size())
	for index in range(effect.rods.size()):
		var targets := Abacus.bead_targets(digits[index])
		assert(effect.rods[index].target_upper == targets.x)
		assert(effect.rods[index].target_lower == targets.y)
	effect.free()
	pass


func reasoning_previews_without_committing_test() -> void:
	var effect := new_abacus()
	effect.set_value(3)
	for _index in range(2):
		effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.value == 3)
	assert(effect.preview_value > effect.value)
	effect.on_turn_start(1)
	assert(effect.value == effect.preview_value)
	effect.free()
	pass


func tool_failure_restores_the_snapshot_test() -> void:
	var effect := new_abacus()
	effect.set_value(5)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.active_rod == Abacus.carry_rod(6))
	effect.set_value(12)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.value == 5)
	assert(effect.active_rod == -1)
	var shook := false
	for rod: Abacus.Rod in effect.rods:
		if rod.shake > 0.0:
			shook = true
	assert(shook)
	effect.free()
	pass


func tool_success_commits_the_preview_test() -> void:
	var effect := new_abacus()
	effect.set_value(3)
	for _index in range(3):
		effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	var preview := effect.preview_value
	assert(preview > 3)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(effect.value >= preview)
	assert(effect.preview_value == effect.value)
	effect.free()
	pass


func ending_clears_the_frame_to_zero_test() -> void:
	var effect := new_abacus()
	effect.set_value(42)
	effect.on_agent_end(1, "")
	assert(effect.clearing)
	assert(effect.value == 0)
	assert(effect.rods[0].target_lower == 0)
	assert(effect.rods[1].target_lower == 0)
	effect.free()
	pass


func beads_settle_on_their_targets_test() -> void:
	var effect := new_abacus()
	effect.set_value(8)
	for _index in range(120):
		effect.step_abacus(1.0 / 60.0)
	assert(effect.rods[0].upper_pos == 1.0)
	assert(effect.rods[0].lower_pos == 3.0)
	effect.free()
	pass


func switching_effects_during_the_first_carve_reuses_both_meshes_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var initial := mount_abacus()
	var frame := Abacus.Instrument.brass_frame
	var sculpture := Abacus.Guardians.sculpture
	initial.free()
	var replacement := mount_abacus()
	var deadline := Time.get_ticks_msec() + 5000
	while frame.get_surface_count() == 0 or sculpture.get_surface_count() == 0:
		assert(Time.get_ticks_msec() < deadline, "the background carving never published its geometry")
		await tree.process_frame
	assert(Abacus.Instrument.brass_frame == frame and Abacus.Guardians.sculpture == sculpture)
	assert(frame.get_surface_count() == 1 and sculpture.get_surface_count() == 1)
	assert(replacement.instrument.beads.mesh == replacement.instrument.ghosts.mesh)
	replacement.free()
	pass


func a_chain_of_carries_starts_one_ring_and_failure_cancels_it_test() -> void:
	var effect := new_abacus()
	effect.set_value(99)
	effect.set_value(100)
	assert(effect.chime_rod == 2 and effect.chime == Vector2(0, 1))
	effect.step_abacus(0.073)
	var age := effect.chime.x
	effect.set_value(109)
	effect.set_value(110)
	assert(effect.chime.x == age and effect.chime.y == 1.0)
	effect.on_tool_execution_start(1, "t", "read", {} as Dictionary[String, Variant])
	effect.set_value(113)
	effect.on_tool_execution_end(1, "t", "read", AgentToolResult.error("rolled back"))
	assert(effect.chime.y == 0.0 and effect.resonance == 0.0)
	assert(effect.fault_rod == 0 and effect.value == 110)
	assert(effect.carries.is_empty() and effect.clacks.is_empty())
	effect.free()
	pass


func abacus_survives_a_full_event_sequence_in_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := Abacus.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	for _index in range(3):
		effect.on_message_update(1, "streamed answer chunk of a reasonable length", OpenAiClient.STREAM_KIND_CONTENT)
		await scene_tree.process_frame
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
	effect.on_message_complete(1, null)
	effect.on_turn_end(1)
	for _frame in range(3):
		await scene_tree.process_frame
	effect.queue_free()
	await scene_tree.process_frame
	pass


func reversing_mid_slide_never_crosses_a_neighbor_test() -> void:
	var effect := new_abacus()
	for step in range(150):
		effect.set_value([4, 5, 8, 2, 0, 9, 1, 7, 3][step % 9])
		effect.step_abacus(1.0 / float(20 + (step * 17) % 120))
		var slides := effect.rods[0].slides
		for row in range(Abacus.Instrument.ROWS):
			assert(slides[row] >= 0.0 and slides[row] <= 1.0)
			if row == 0 or row == Abacus.UPPER_BEADS:
				continue
			var near := Abacus.Instrument.bead_y(row - 1, slides[row - 1])
			var far := Abacus.Instrument.bead_y(row, slides[row])
			var spacing := (far - near) if row < Abacus.UPPER_BEADS else (near - far)
			assert(spacing >= Abacus.Carving.PITCH - 0.00001, "bead crossed its neighbor")
	effect.free()
	pass


func carry_waits_for_the_previous_rod_and_expires_test() -> void:
	var effect := new_abacus()
	effect.set_value(99)
	for _frame in range(20):
		effect.step_abacus(1.0 / 30.0)
	effect.set_value(100)
	assert(effect.carries.size() == 2)
	effect.step_abacus(0.04)
	assert(effect.rods[0].lower_pos < 4.0)
	assert(effect.rods[1].lower_pos == 4.0)
	assert(effect.rods[2].lower_pos == 0.0)
	for _frame in range(60):
		effect.step_abacus(1.0 / 60.0)
	assert(effect.rods[2].lower_pos == 1.0)
	assert(effect.carries.is_empty() and effect.clacks.is_empty())
	effect.set_value(0)
	assert(effect.carries.is_empty())
	effect.free()
	pass


func stream_burst_bounds_the_count_and_transients_test() -> void:
	var effect := new_abacus()
	for index in range(240):
		effect.set_value(index * 10 + 9)
		effect.set_value(index * 10 + 10)
		effect.step_abacus(0.001)
	assert(effect.carries.size() <= Abacus.RODS)
	assert(effect.clacks.size() <= Abacus.MAX_CLACKS)
	effect.set_value(Abacus.CAPACITY + 1)
	effect.on_message_update(1, "the count cannot overflow the nine rods", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.value == Abacus.CAPACITY)
	for rod: Abacus.Rod in effect.rods:
		assert(Abacus.rod_value(rod.target_upper, rod.target_lower) == 9)
	effect.free()
	pass


func same_tool_id_in_two_sessions_keeps_its_own_highlight_test() -> void:
	var effect := new_abacus()
	var args: Dictionary[String, Variant] = {}
	effect.set_value(9)
	effect.on_tool_execution_start(1, "call", "read", args)
	assert(effect.active_rod == 1)
	effect.set_value(99)
	effect.on_tool_execution_start(2, "call", "read", args)
	assert(effect.active_rod == 2 and effect.tools.size() == 2)
	effect.on_session_detached(2)
	assert(effect.active_rod == 1)
	effect.on_tool_execution_end(2, "call", "read", AgentToolResult.ok("late"))
	assert(effect.value == 99 and effect.active_rod == 1)
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.ok("done"))
	assert(effect.value == 100 and effect.active_rod == -1)
	effect.free()
	pass


func clearing_rejects_late_events_and_restart_resets_flight_test() -> void:
	var effect := new_abacus()
	effect.set_value(99)
	effect.on_tool_execution_start(1, "pending", "read", {} as Dictionary[String, Variant])
	effect.on_agent_end(1, "Stop.")
	effect.on_tool_execution_end(1, "pending", "read", AgentToolResult.ok("late"))
	effect.on_message_update(1, "late content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.value == 0 and effect.tools.is_empty() and effect.carries.is_empty())
	assert(effect.rods[0].shake == 0.0)
	effect.step_abacus(0.12)
	effect.on_agent_start(2)
	assert(not effect.clearing and effect.clock == 0.0 and effect.end_age == 0.0)
	assert(effect.active_rod == -1 and effect.preview_value == 0)
	effect.free()
	pass


func stage_tracks_the_view_without_resetting_the_count_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1440, 900)
	tree.root.add_child(viewport)
	var effect := Abacus.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_value(27)
	for _frame in range(100):
		effect.step_abacus(1.0 / 60.0)
	for bounds: Vector2i in [Vector2i(390, 844), Vector2i(1280, 720), Vector2i(3840, 2160)]:
		viewport.size = bounds
		await tree.process_frame
		effect.update_view(0.0)
		assert(effect.value == 27 and effect.rods[0].lower_pos == 2.0)
		assert(effect.instrument.stage.size.x <= 2048)
		assert(effect.guardians.stage.size[effect.guardians.stage.size.max_axis_index()] <= 3584)
		assert(effect.guardians.pair.size() == 2)
		assert(not effect.instrument.ribbons.visible)
		assert(effect.instrument.beads.instance_count == 63)
		assert(effect.instrument.flights.count(0.0) == 63)
		for node: Node in effect.find_children("*", "Control", true, false):
			assert(node.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		for x: float in [-4.96, 4.96]:
			for y: float in [-3.2, 3.2]:
				var point := effect.instrument.project(Vector3(x, y, 0.32))
				assert(Rect2(Vector2.ZERO, Vector2(bounds)).has_point(point))
	effect.set_visual_visible(false, false)
	assert(effect.instrument.stage.size == Vector2i(2, 2))
	assert(effect.guardians.stage.size == Vector2i(2, 2))
	viewport.free()
	pass


func ending_during_assembly_reverses_the_orbits_smoothly_test() -> void:
	var effect := new_abacus()
	for _frame in range(9):
		effect.step_abacus(1.0 / 60.0)
	effect.on_agent_end(1, "")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var previous := effect.instrument.heads.duplicate()
	for _frame in range(108):
		effect.step_abacus(1.0 / 60.0)
		effect.update_view(0.0)
		for index in range(previous.size()):
			var next := effect.instrument.heads[index]
			assert(previous[index].distance_to(next) < effect.unit * 0.85, "flight jumped on reversal")
			previous[index] = next
	assert(effect.instrument.flights.count(1.0) == 63)
	assert(effect.instrument.assembly == 0.0)
	effect.free()
	pass


func mount_abacus() -> Abacus:
	var effect := new_abacus()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	return effect


func tilted_orbits_keep_their_radii_and_leave_no_stale_trails_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var rig := effect.instrument
	rig.aim = Vector2(-0.83, 1.0)
	effect.step_abacus(0.15)
	effect.update_view(0.0)
	assert(rig.ribbons.visible)
	for i in range(rig.beads.instance_count):
		var radius := 2.94 if i % Abacus.Instrument.ROWS < 2 else 3.97
		assert(is_equal_approx(rig.heads[i].distance_to(effect.size * 0.5) / effect.unit, radius))
		var start := rig.paths.get_pixel(0, i)
		assert(rig.project(Vector3(start.r, start.g, start.b)).is_equal_approx(rig.heads[i]))
	effect.step_abacus(1.48)
	effect.update_view(0.0)
	assert(not rig.ribbons.visible)
	assert(rig.paths.get_pixel(0, 0).a == 0.0)
	effect.free()
	pass


func the_contact_map_follows_actual_positions_when_reversing_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(1.8)
	effect.set_value(9784)
	for i in range(20):
		if i == 3:
			effect.set_value(11)
		effect.step_abacus(0.022)
		effect.update_view(0.0)
		for column in range(Abacus.RODS):
			var rod := effect.rods[column]
			for row in range(Abacus.Instrument.ROWS):
				var sampled := effect.instrument.layout.get_pixel(row, column)
				assert(is_equal_approx(sampled.r, Abacus.Instrument.bead_y(row, rod.slides[row])))
				assert(is_equal_approx(sampled.g, rod.slides[row]) and sampled.a == 1.0)
	effect.free()
	pass


func distinct_breaths_preview_commit_and_reset_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	var sun := effect.guardians.pair[0]
	var moon := effect.guardians.pair[1]
	var args: Dictionary[String, Variant] = {}
	effect.step_abacus(1.8)
	effect.set_value(9)
	for i in range(2):
		effect.on_message_update(1, "reason about how to carry", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_abacus(0.12)
	effect.update_view(0.0)
	assert(sun.focus == 0.0 and moon.focus > 0.1)
	assert(effect.value == 9 and effect.preview_value == 10)
	# One upper and four lower beads return home, one advances in the tens column.
	assert(effect.instrument.ghosts.visible_instance_count == 6)
	effect.on_tool_execution_start(1, "t", "read", args)
	for i in range(35):
		effect.step_abacus(1.0 / 60.0)
	assert(sun.focus > 0.7 and moon.focus > 0.7)
	assert(absf(effect.guardians.beam_x - 3.0) < 0.01)
	effect.on_tool_execution_end(1, "t", "read", AgentToolResult.ok("done"))
	effect.update_view(0.0)
	assert(effect.instrument.ghosts.visible_instance_count == 0 and effect.value == 10)
	effect.on_agent_start(2)
	assert(sun.focus == 0.0 and moon.focus == 0.0 and effect.guardians.tension == 0.0)
	effect.on_message_update(2, "a fresh stream of content", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_abacus(0.1)
	assert(sun.focus > 0.1 and moon.focus == 0.0)
	effect.free()
	pass


func guardian_frames_stay_orthonormal_and_clear_of_the_instrument_test() -> void:
	await (Engine.get_main_loop() as SceneTree).process_frame
	var effect := mount_abacus()
	effect.step_abacus(2.4)
	for ratio: float in [0.48, 0.95, 1.08, 1.16, 1.25, 1.6, 2.4]:
		effect.size = Vector2(ratio * 640, 640)
		for direction: float in [-1.0, 1.0]:
			effect.instrument.aim = Vector2(direction, -direction)
			effect.step_abacus(0.38)
			effect.update_view(0.0)
			var border := PackedVector2Array()
			for corner: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				border.append(effect.instrument.project(Vector3(corner.x * 4.96, corner.y * 3.20, 0.33)))
			for dragon: Abacus.Guardians.Guardian in effect.guardians.pair:
				var source := effect.size * 0.5 + dragon.source * effect.unit
				assert(Rect2(Vector2.ZERO, effect.size).has_point(source))
				assert(not Geometry2D.is_point_in_polygon(source, border))
				for i in range(Abacus.Guardians.BONES):
					var along := dragon.frames.get_pixel(i, 1)
					var normal := dragon.frames.get_pixel(i, 2)
					var axis := Vector3(along.r, along.g, along.b)
					var up := Vector3(normal.r, normal.g, normal.b)
					assert(axis.is_normalized() and up.is_normalized())
					assert(absf(axis.dot(up)) < 0.00001)
	effect.free()
	pass
