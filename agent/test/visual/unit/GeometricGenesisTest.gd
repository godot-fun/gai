extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.GEOMETRIC_GENESIS)
	assert(effect != null)
	effect.free()
	pass


func turns_create_persistent_seals_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_turn_start(1)
	assert(effect.seals.size() == 1)
	assert(effect.seals[0].state == GeometricGenesis.SealState.CONSTRUCTING)
	effect.on_turn_end(1)
	assert(effect.seals[0].state == GeometricGenesis.SealState.COMPLETE)
	effect.on_turn_start(1)
	assert(effect.seals.size() == 2)
	effect.free()
	pass


func tool_results_become_geometry_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "ok", "read_file", {})
	effect.on_tool_execution_end(1, "ok", "read_file", AgentToolResult.ok("done"))
	effect.on_tool_execution_start(1, "bad", "write_file", {})
	effect.on_tool_execution_end(1, "bad", "write_file", AgentToolResult.error("failed"))
	var motifs := effect.seals[0].motifs
	assert(motifs.size() == 2)
	assert(motifs[0].state == GeometricGenesis.ToolState.SUCCESS)
	assert(motifs[1].state == GeometricGenesis.ToolState.FAILED)
	effect.free()
	pass


func seal_count_is_bounded_test() -> void:
	var effect := GeometricGenesis.new()
	for index in range(GeometricGenesis.MAX_SEALS + 8):
		effect.on_turn_start(1)
		effect.on_turn_end(1)
	assert(effect.seals.size() == GeometricGenesis.MAX_SEALS)
	assert(effect.turn_serial == GeometricGenesis.MAX_SEALS + 8)
	assert(effect.seals[0].turn == GeometricGenesis.MAX_SEALS + 1)
	assert(effect.focus == effect.seals[7])
	assert(effect.seals[8].turn == 9)
	effect.free()
	pass


func seals_grow_from_simple_to_varied_geometry_test() -> void:
	var sides: Dictionary[int, bool] = {}
	var kinds: Dictionary[int, bool] = {}
	var previous_complexity := 0
	for index in range(GeometricGenesis.MAX_SEALS):
		var seal := GeometricGenesis.make_seal(index + 1, index)
		sides[seal.sides] = true
		kinds[seal.geometry_kind] = true
		var complexity := seal.complexity
		assert(complexity >= previous_complexity)
		previous_complexity = complexity
		if index < 3:
			assert(complexity == 0)
			assert(seal.sides <= 5)
	assert(previous_complexity == 4)
	assert(sides.size() == 7)
	assert(kinds.size() == GeometricGenesis.GeometryKind.size())
	pass


func every_geometry_kind_has_a_formula_test() -> void:
	for kind: int in GeometricGenesis.GeometryKind.values():
		assert(StringUtils.is_not_blank(GeometricGenesis.geometry_formula(kind, 7)))
	pass


func coordinate_plane_reveals_before_geometry_test() -> void:
	var effect := GeometricGenesis.new()
	effect.visible = true
	effect.on_turn_start(1)
	effect._process(GeometricGenesis.COORDINATE_REVEAL_SECONDS * 0.4)
	assert(effect.coordinate_reveal > 0.0)
	assert(effect.seals[0].growth == 0.0)
	effect._process(GeometricGenesis.COORDINATE_REVEAL_SECONDS * 0.2)
	assert(effect.seals[0].growth > 0.0)
	var single_step := GeometricGenesis.new()
	single_step.on_turn_start(1)
	single_step._process(GeometricGenesis.COORDINATE_REVEAL_SECONDS * 0.6)
	assert(is_equal_approx(single_step.focus.growth, effect.focus.growth))
	single_step.free()
	effect.free()
	pass


func completed_formula_remains_visible_test() -> void:
	var effect := GeometricGenesis.new()
	effect.size = Vector2(1920, 1080)
	effect.prepare_formula_layout(effect.size * 0.5)
	effect.on_turn_start(1)
	var first := effect.focus
	effect.on_turn_end(1)
	effect.on_turn_start(1)
	effect._process(2.0)
	var label := effect.formula_layout[first.index]
	var formula := GeometricGenesis.geometry_formula(first.geometry_kind, first.sides)
	var text_width := Fonts.code().get_string_size(formula, HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.label_small).x
	assert(label.has_area() and label.size.x >= text_width)
	assert(effect.outgoing == null and effect.seals[first.index] == first)
	effect.free()
	pass


func formula_layout_avoids_available_space_test() -> void:
	var effect := GeometricGenesis.new()
	effect.size = Vector2(1600.0, 900.0)
	var occupied: Array[Rect2] = []
	var first := effect.find_formula_rect(Vector2(800.0, 450.0), 50.0, occupied)
	occupied.append(first)
	var second := effect.find_formula_rect(Vector2(800.0, 450.0), 50.0, occupied)
	assert(not first.intersects(second))
	effect.free()
	pass


func existing_formula_layout_stays_stable_test() -> void:
	var effect := GeometricGenesis.new()
	effect.size = Vector2(1600.0, 900.0)
	effect.on_turn_start(1)
	effect.prepare_formula_layout(effect.size * 0.5)
	var first_rect: Rect2 = effect.formula_layout[0]
	effect.on_turn_end(1)
	effect.on_turn_start(1)
	effect.prepare_formula_layout(effect.size * 0.5)
	assert(effect.formula_layout[0] == first_rect)
	assert(effect.formula_layout.has(1))
	effect.free()
	pass


func tools_in_different_sessions_can_share_ids_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_tool_execution_start(1, "same", "read", {})
	var first := effect.focus.motifs[0]
	effect.on_turn_start(2)
	effect.on_tool_execution_start(2, "same", "read", {})
	effect.on_tool_execution_start(2, "same", "read", {})
	var second := effect.focus.motifs[0]
	assert(effect.focus.motifs.size() == 1 and effect.active_tools.size() == 2)
	effect.on_tool_execution_end(1, "same", "read", AgentToolResult.error("late"))
	assert(first.state == GeometricGenesis.ToolState.FAILED)
	assert(second.state == GeometricGenesis.ToolState.RUNNING)
	effect.on_session_detached(1)
	assert(effect.active_seal == effect.focus)
	effect.on_session_detached(2)
	assert(second.state == GeometricGenesis.ToolState.STOPPED)
	assert(effect.active_tools.is_empty() and effect.active_seal == null)
	assert(second.intensity() > 0.0)
	effect._process(0.5)
	assert(second.intensity() == 0.0)
	effect.free()
	pass


func evicted_tools_no_longer_receive_results_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_turn_start(1)
	for i in GeometricGenesis.MAX_MOTIFS + 4:
		effect.on_tool_execution_start(1, str(i), "read", {})
	var motifs := effect.focus.motifs
	assert(motifs.size() == GeometricGenesis.MAX_MOTIFS)
	assert(effect.active_tools.size() == motifs.size())
	assert(not is_equal_approx(motifs[-1].bearing, motifs[-2].bearing))
	for i in GeometricGenesis.MAX_SEALS:
		effect.on_turn_start(1)
	assert(effect.active_tools.is_empty())
	effect.on_tool_execution_end(1, "5", "read", AgentToolResult.ok("late"))
	assert(effect.focus.motifs.is_empty())
	effect.free()
	pass


func new_agent_can_interrupt_completion_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.seals.is_empty())
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.answer_energy > 0.0)
	await effect.on_agent_end(1, "cancelled")
	effect._process(GeometricGenesis.COMPLETION_SECONDS * 0.5)
	assert(effect.ended_with_error and is_equal_approx(effect.completion, 0.5))
	assert(effect.focus.growth > 0.0)
	effect.on_agent_start(2)
	assert(effect.seals.is_empty() and effect.focus == null and effect.outgoing == null)
	assert(not effect.completing and not effect.ended_with_error and effect.completion == 0.0)
	effect.on_turn_start(2)
	assert(effect.focus.turn == 1 and effect.focus.index == 0)
	effect.free()
	pass


func winding_and_construction_geometry_test() -> void:
	for i in GeometricGenesis.MAX_SEALS * 2:
		var seal := GeometricGenesis.make_seal(i + 1, i % GeometricGenesis.MAX_SEALS)
		var p := int(seal.form.x)
		var q := -int(seal.form.y)
		assert(p > 0 and q > 0 and p + q == seal.sides)
		for divisor in range(2, mini(p, q) + 1):
			assert(p % divisor != 0 or q % divisor != 0)
		assert(not seal.paths.is_empty())
		for path in seal.paths:
			assert(path.size() >= 2)
			for point in path:
				assert(point.is_finite() and point.length() <= 1.04)
	pass


func wings_and_formulas_stay_clear_test() -> void:
	for bounds: Vector2 in [Vector2(1920, 1080), Vector2(720, 1280), Vector2(832, 832), Vector2(3440, 1440)]:
		var effect := GeometricGenesis.new()
		effect.size = bounds
		effect.prepare_formula_layout(bounds * 0.5)
		var labels: Array[Rect2] = []
		for i in GeometricGenesis.MAX_SEALS:
			var pos := effect.positions[i]
			var r := effect.radii[i] * 1.16
			assert(Rect2(Vector2.ZERO, bounds).grow(-r).has_point(pos))
			assert(pos.distance_to(bounds * 0.5) > effect.compass_radius * 1.05 + r)
			for j in i:
				assert(pos.distance_to(effect.positions[j]) > r + effect.radii[j] * 1.16)
			var label := effect.formula_layout[i]
			if not label.has_area():
				continue
			assert(Rect2(Vector2.ZERO, bounds).encloses(label))
			assert(not effect.overlaps_construction(label))
			for other in labels:
				assert(not other.intersects(label))
			labels.append(label)
		effect.free()
	pass


func inspection_only_opens_for_a_settled_seal_test() -> void:
	var effect := GeometricGenesis.new()
	effect.size = Vector2(1280, 720)
	effect.prepare_formula_layout(effect.size * 0.5)
	effect.on_turn_start(1)
	effect._process(2.0)
	effect.on_turn_start(1)
	var pos := effect.positions[0]
	effect.update_inspection(pos, 0.3)
	assert(effect.outgoing == effect.seals[0] and effect.inspected == null)
	effect._process(1.2)
	effect.update_inspection(pos, 0.1)
	effect.update_inspection(pos, 0.1)
	assert(effect.inspection == 0.0)
	effect.update_inspection(pos, 0.3)
	assert(effect.inspected == effect.seals[0] and effect.inspection == 1.0)
	assert(effect.focus == effect.seals[1])
	effect.update_inspection(effect.size * 0.5, 0.3)
	assert(effect.inspected == null and effect.inspection == 0.0)
	effect.free()
	pass


func portrait_overlay_passes_clicks_and_releases_buffers_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SubViewport.new()
	view.size = Vector2i(720, 1280)
	tree.root.add_child(view)
	var button := Button.new()
	button.toggle_mode = true
	button.size = view.size
	view.add_child(button)
	var effect := GeometricGenesis.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(7)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(7)
	effect._process(2.0)
	var drawing := effect.drawing
	assert(drawing.stage.size == view.size)
	assert(drawing.center.y + drawing.trace_from.y > effect.caption_area.end.y)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = drawing.center
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		view.push_input(event, true)
	assert(button.button_pressed)
	effect.set_visual_visible(false, false)
	assert(not drawing.sheet.visible)
	assert(drawing.stage.size == Vector2i(2, 2) and drawing.archive.paper.size == Vector2i(2, 2))
	view.free()
	pass


func star_circuits_and_miniatures_close_test() -> void:
	const Curves := GeometricGenesis.Drawing.Curves
	for sides in range(5, 10):
		var paths := Curves.construction_paths(GeometricGenesis.GeometryKind.STAR, sides)
		assert(paths.size() == (1 if sides % 2 == 1 else 2))
		var edges := 0
		for path in paths:
			assert(path[0].is_equal_approx(path[-1]))
			edges += path.size() - 1
			for i in path.size() - 1:
				assert(is_equal_approx(path[i].angle_to(path[i+1]), 2.0 * TAU / sides))
		assert(edges == sides)
	for turn in range(1, GeometricGenesis.MAX_SEALS + 1):
		var form := GeometricGenesis.make_seal(turn, turn - 1).form
		assert(form.z >= 0.0 and form.z < Curves.LOBES.size())
		for line in Curves.winding_paths(form):
			assert(line[0].distance_to(line[-1]) < 0.0001)
			for point in line:
				assert(point.is_finite() and point.length() < 1.09)
	pass


func impulses_do_not_teleport_the_sculpture_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect._process(2.0)
	effect.on_message_complete(1, null)
	effect.on_tool_execution_start(1, "a", "read", {})
	var hand := effect.focus.motifs[0]
	assert(hand.extension(effect.focus.growth) == 0.0)
	assert(effect.response.z == 0.0)
	effect._process(1.0 / 60.0)
	assert(effect.response.y > 0.0 and effect.response.y < effect.answer_energy)
	assert(effect.response.z > 0.0 and effect.response.z < effect.tool_energy)
	effect._process(0.45)
	assert(hand.extension(effect.focus.growth) == 1.0)
	assert(is_equal_approx(hand.angle_at(1.0), hand.bearing))
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
	assert(hand.intensity() == 1.0)
	effect._process(1.1)
	assert(hand.intensity() == 0.0)
	effect.on_agent_start(2)
	assert(effect.response.y == 0.0 and effect.response.z == 0.0)
	effect.free()
	pass


func each_construction_has_a_distinct_entrance_test() -> void:
	var first_page: Dictionary[Vector3i, bool] = {}
	var effect := GeometricGenesis.new()
	for i in GeometricGenesis.MAX_SEALS * 2:
		var seal := GeometricGenesis.make_seal(i + 1, i % GeometricGenesis.MAX_SEALS)
		var palette := GeometricGenesis.Drawing.palette_index(seal.turn)
		var key := Vector3i(seal.geometry_kind, seal.sides, palette)
		if i < GeometricGenesis.MAX_SEALS:
			assert(not first_page.has(key))
			first_page[key] = true
		# The phase and brush are attached to the turn, independent of the slot.
		var alternate := GeometricGenesis.make_seal(i + 1, 0)
		assert(seal.entrance == alternate.entrance and seal.form == alternate.form)
		assert(seal.cue == alternate.cue and seal.sculpture == alternate.sculpture)
		assert(seal.entrance.x == seal.geometry_kind and absf(seal.entrance.y) == 1.0)
		assert(seal.entrance.z >= 0.0 and seal.entrance.z < 1.0)
		assert((int(seal.form.x) * seal.inverse_winding) % seal.sides == 1)
		effect.motion = i * 2.145
		effect.present(seal)
		var start := seal.form.w + 0.092*effect.motion + seal.entrance.w
		var sector := (start + PI*0.5) * seal.sides / TAU
		assert(absf(sector - roundf(sector)) < 0.0001)
		assert(absf(seal.entrance.w) <= PI / seal.sides + 0.0001)
	effect.free()
	pass


func pen_and_flight_progress_are_monotonic_test() -> void:
	var effect := GeometricGenesis.new()
	for i in GeometricGenesis.MAX_SEALS * 2:
		var seal := GeometricGenesis.make_seal(i + 1, i % GeometricGenesis.MAX_SEALS)
		effect.present(seal)
		if i > 0:
			assert(seal.hesitation > 0.0)
		var stroke := seal.reveal()
		var flight := seal.flight()
		assert(stroke == 0.0 and flight == 0.0)
		for step in range(1, 201):
			seal.growth = step * 0.005
			assert(stroke <= seal.reveal() and flight <= seal.flight())
			stroke = seal.reveal()
			flight = seal.flight()
			if seal.growth >= GeometricGenesis.LANDING:
				assert(flight == 1.0 and is_equal_approx(stroke, seal.growth))
		assert(stroke == 1.0)
	effect.free()
	pass


func queued_proofs_arrive_in_turn_order_across_the_wrap_test() -> void:
	const Archive := GeometricGenesis.Drawing.Archive
	var last := GeometricGenesis.MAX_SEALS - 2
	var focus := GeometricGenesis.make_seal(last + 5, 2)
	var prior: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for step in 86:
		focus.growth = step * 0.01
		var earlier := 1.0
		for i in prior.size():
			var arrival := Archive.arrival(last, last + i + 1, focus)
			assert(arrival >= prior[i] and arrival <= earlier)
			prior[i] = arrival
			earlier = arrival
	assert(prior[-1] == 1.0)
	pass


func catalogue_visits_every_sculpture_before_repeating_test() -> void:
	var count := GeometricGenesis.Sculpture.size()
	assert(count == GeometricGenesis.MAX_SEALS)
	assert(GeometricGenesis.PATCH_COUNTS.size() == count and GeometricGenesis.CUES.size() == count)
	assert(GeometricGenesis.Drawing.INKS.size() == count)
	var last_seen: Dictionary[int, int] = {}
	var used: Dictionary[int, bool] = {}
	var entrances: Dictionary[Vector4, bool] = {}
	for i in count * (GeometricGenesis.STRIDES.size() + 1):
		if i % count == 0:
			used.clear()
		var seal := GeometricGenesis.make_seal(i + 1, i % GeometricGenesis.MAX_SEALS)
		var model := int(seal.sculpture.x)
		var palette := GeometricGenesis.Drawing.palette_index(seal.turn)
		assert(model >= 0 and model < count and not used.has(model))
		assert(palette >= 0 and palette < GeometricGenesis.Drawing.DYES.size())
		assert(seal.cue.is_finite() and seal.cue.x >= 0 and seal.cue.x < GeometricGenesis.Gesture.size())
		assert(seal.cue.z >= 2.0 and absf(seal.cue.w) < 0.7)
		if i < count:
			assert(model == i and not entrances.has(seal.cue))
			entrances[seal.cue] = true
		else:
			assert(i - last_seen[model] >= 18)
		last_seen[model] = i
		used[model] = true
		if (i + 1) % count == 0:
			assert(used.size() == count)
	pass


## Component indices travel through texture channels without a type tag.
## Catch a reassigned index before a sphere can turn into a different surface.
func shader_indices_match_sculpture_and_pose_data_test() -> void:
	const Rig := GeometricGenesis.Drawing.Silk.Studio
	var shared := preload("res://agent/views/visuals/geometric_genesis/Harmonics.gdshaderinc").code
	var surface := preload("res://agent/views/visuals/geometric_genesis/Sculpture.gdshaderinc").code
	for mapping: Dictionary in [GeometricGenesis.GeometryKind, GeometricGenesis.Sculpture, GeometricGenesis.Gesture]:
		for key: String in mapping:
			assert(shared.contains("const float %s = %d.0;" % [key, mapping[key]]))
	for mapping: Dictionary in [Rig.Surface, Rig.Finish]:
		for key: String in mapping:
			assert(surface.contains("const float %s = %d.0;" % [key, mapping[key]]))
	pass


func short_runs_continue_catalogue_without_sharing_state_test() -> void:
	var saved := GeometricGenesis.next_opening
	var count := GeometricGenesis.Sculpture.size()
	GeometricGenesis.next_opening = count - 2
	var previous := GeometricGenesis.new()
	previous.on_agent_start(1)
	previous.on_turn_start(1)
	assert(previous.focus.sculpture.x == count - 2)
	previous.on_tool_execution_start(1, "pending", "read", {})
	previous.free()
	var effect := GeometricGenesis.new()
	effect.on_agent_start(2)
	assert(effect.seals.is_empty() and effect.active_tools.is_empty())
	effect.on_turn_start(2)
	assert(effect.focus.sculpture.x == count - 1)
	assert(effect.focus.turn == 1 and effect.focus.index == 0)
	assert(effect.focus.palette == GeometricGenesis.Drawing.INKS[-1])
	effect.on_agent_start(3)
	effect.on_turn_start(3)
	assert(effect.focus.sculpture.x == 0 and effect.seals.size() == 1)
	effect.free()
	GeometricGenesis.next_opening = saved
	for start in [1, 17, 42, 63]:
		var seen: Dictionary[int, bool] = {}
		for i in count:
			var seal := GeometricGenesis.make_seal(i + 1, i, start)
			var model := int(seal.sculpture.x)
			var reference_seal := GeometricGenesis.make_seal(model + 1, 0)
			assert(not seen.has(model) and seal.turn == i + 1 and seal.index == i)
			assert(seal.palette == reference_seal.palette and seal.entrance == reference_seal.entrance)
			assert(seal.form == reference_seal.form and seal.cue == reference_seal.cue)
			seen[model] = true
	pass


func every_sculpture_builds_finite_surface_poses_test() -> void:
	const Studio := GeometricGenesis.Drawing.Silk.Studio
	var rig := Studio.new()
	var texture := rig.texture
	for i in GeometricGenesis.Sculpture.size():
		var seal := GeometricGenesis.make_seal(i + 1, i)
		var spec := seal.sculpture
		assert(spec.y > 0.0 and spec.y <= Studio.CAPACITY)
		for phase: Vector2 in [Vector2(0.267, 0), Vector2(0.46, 0), Vector2(0.71, 0), Vector2(1, 0.57), Vector2.ONE]:
			rig.compose(spec, 3.45, phase.x, phase.y)
			assert(rig.count == int(spec.y))
			for j in rig.count:
				var first := j * Studio.WIDTH
				var surface := rig.data[first].w
				var finish := rig.data[first + 1].w
				assert(surface >= 0 and surface < Studio.Surface.size())
				assert(finish >= 0 and finish < Studio.Finish.size())
				for k in Studio.WIDTH:
					assert(rig.data[first + k].is_finite())
		rig.upload()
		assert(rig.texture == texture)
		assert(rig.image.get_width() == Studio.WIDTH and rig.image.get_height() == Studio.CAPACITY)
	pass


func settled_pose_is_continuous_across_early_handoffs_test() -> void:
	const Studio := GeometricGenesis.Drawing.Silk.Studio
	var rig := Studio.new()
	for i in GeometricGenesis.Sculpture.size() * 2:
		var spec := GeometricGenesis.make_seal(i + 1, i % GeometricGenesis.MAX_SEALS).sculpture
		rig.compose(spec, 7.83, GeometricGenesis.LANDING, 0.0)
		var settled := rig.data.slice(0, rig.count * Studio.WIDTH)
		rig.compose(spec, 7.83, 1.0, 0.0)
		assert(rig.data.slice(0, settled.size()) == settled, "Turn %d jumps when the next model takes over" % (i + 1))
		rig.compose(spec, 8.57, 1.0, 0.0)
		assert(rig.data.slice(0, settled.size()) != settled, "Turn %d stopped moving" % (i + 1))
	pass


func one_depth_buffer_serves_both_turns_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SubViewport.new()
	view.size = Vector2i(1600, 900)
	view.disable_3d = true
	tree.root.add_child(view)
	var effect := GeometricGenesis.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	effect.on_agent_start(5)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(5)
	effect._process(0.25)
	var silk := effect.drawing.silk
	var guide := effect.drawing.blueprint
	var relay := effect.drawing.relay
	assert(not guide.visible and not relay.visible)
	assert(not silk.visible and silk.world.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.drawing.archive.modulate.a == 0.0)
	effect._process(1.8)
	assert(effect.drawing.archive.modulate.a == 1.0)
	assert(silk.visible and silk.loom.material_override == silk.current)
	assert(not guide.visible and not relay.visible)
	assert(not (relay.material as ShaderMaterial).get_shader_parameter("has_previous"))
	assert(silk.world.transparent_bg and silk.world.own_world_3d)
	assert(silk.world.size.x == silk.world.size.y and silk.world.size.x > effect.compass_radius * 2.0)
	# Allow initial redraws to drain before history becomes necessary.
	var archive := effect.drawing.archive
	await tree.process_frame
	await tree.process_frame
	assert(archive.paper.size == Vector2i(2, 2))
	var poses := silk.parts.texture
	assert(silk.current.get_shader_parameter("poses") == poses)
	assert(silk.parts.count == int(effect.focus.sculpture.y))
	assert(silk.loom.multimesh.visible_instance_count == silk.parts.count)
	var surface := silk.world
	var grid := silk.loom.multimesh.mesh
	effect.on_turn_start(5)
	effect._process(0.15)
	assert(archive.paper.size.x > 2 and archive.paper.size.y > 2)
	assert(silk.loom.material_override == silk.previous)
	assert(guide.visible and relay.visible)
	var handoff := relay.material as ShaderMaterial
	assert(handoff.get_shader_parameter("has_previous"))
	const Drawing := GeometricGenesis.Drawing
	var draft := effect.drawing.draft
	var paths := effect.drawing.drafting
	assert(paths.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(paths.size.x == 2 * (Drawing.SEGMENTS + 1))
	var slots := (paths.size.y - Drawing.PEN_COUNT) * (Drawing.SEGMENTS + 1)
	assert(slots >= Drawing.FIBRE_COUNT + Drawing.SPARK_COUNT + Drawing.STREAM_COUNT)
	assert(draft.get_shader_parameter("poses") == poses)
	assert(draft.get_shader_parameter("owner_shape") == effect.outgoing.sculpture)
	assert(draft.get_shader_parameter("sculpture") == effect.focus.sculpture)
	assert(draft.get_shader_parameter("plotting"))
	for consumer: ShaderMaterial in [handoff, guide.material, effect.drawing.old_dust, effect.drawing.live_dust]:
		assert(consumer.get_shader_parameter("paths") == paths.get_texture())
		assert(consumer.get_shader_parameter("pen_rows") == Drawing.PEN_COUNT)
	assert(handoff.get_shader_parameter("last_cue") == effect.outgoing.cue)
	assert(handoff.get_shader_parameter("cue") == effect.focus.cue)
	assert(silk.previous.get_shader_parameter("poses") == poses)
	assert(silk.parts.count == int(effect.outgoing.sculpture.y))
	assert(silk.loom.multimesh.visible_instance_count == silk.parts.count)
	assert((effect.drawing.compass.material as ShaderMaterial).get_shader_parameter("last_form") == effect.outgoing.form)
	assert(handoff.get_shader_parameter("form") == effect.focus.form)
	assert(handoff.get_shader_parameter("entrance") == effect.focus.entrance)
	var intervals := int(draft.get_shader_parameter("intervals"))
	assert(intervals > 0 and intervals % (4 * effect.focus.sides) == 0)
	assert((guide.material as ShaderMaterial).get_shader_parameter("intervals") == intervals)
	var gesture: Vector4 = silk.previous.get_shader_parameter("parting")
	assert(gesture.x == effect.focus.geometry_kind and is_equal_approx(gesture.w, effect.focus.reveal()))
	assert(silk.position.is_equal_approx(effect.drawing.transfer.position))
	effect._process(0.32)
	assert(silk.loom.material_override == silk.current)
	assert(silk.position.is_equal_approx(effect.drawing.center))
	assert(silk.world == surface and silk.loom.multimesh.mesh == grid)
	assert(silk.parts.texture == poses and silk.parts.count == int(effect.focus.sculpture.y))
	assert(draft.get_shader_parameter("owner_shape") == effect.focus.sculpture)
	assert(silk.loom.multimesh.visible_instance_count == silk.parts.count)
	effect.set_visual_visible(false, false)
	assert(not silk.visible and silk.world.size == Vector2i(2, 2))
	assert(paths.render_target_update_mode == SubViewport.UPDATE_DISABLED and paths.size == Vector2i(2, 2))
	assert(silk.world.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(archive.paper.size == Vector2i(2, 2) and archive.cells.is_empty())
	effect.set_visual_visible(true, false)
	effect._process(0.5)
	assert(archive.paper.size.x > 2 and archive.pending.has(0))
	assert(silk.visible and silk.world == surface)
	assert(paths.size == Drawing.DRAFT_SIZE and paths.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect._process(0.35)
	assert(not draft.get_shader_parameter("plotting"))
	assert(not guide.visible and not relay.visible)
	assert(not effect.drawing.transfer.visible)
	view.free()
	pass


func history_lens_rebuilds_the_model_and_releases_its_buffers_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SubViewport.new()
	view.size = Vector2i(1200, 800)
	tree.root.add_child(view)
	var effect := GeometricGenesis.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	var saved := GeometricGenesis.next_opening
	GeometricGenesis.next_opening = GeometricGenesis.Sculpture.GALAXY
	effect.on_agent_start(3)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(3)
	effect._process(2.0)
	var drawing := effect.drawing
	var old := effect.focus
	var cameos := drawing.cameos
	assert(old.sculpture.x == GeometricGenesis.Sculpture.GALAXY)
	assert(drawing.exhibit == null and cameos.pending == old and cameos.stars.visible)
	# Headless runs have no GPU frame to signal the end of this copy.
	cameos.on_stamp_printed()
	assert(cameos.has_pose(old))
	assert(not cameos.has_pose(GeometricGenesis.make_seal(GeometricGenesis.MAX_SEALS + 1, 0)))
	effect.on_turn_start(3)
	effect._process(2.0)
	var current := effect.focus
	var pointer := effect.positions[old.index]
	effect.update_inspection(pointer, 0.1)
	effect.update_inspection(pointer, 0.48)
	drawing.advance()
	assert(effect.inspected == old and effect.focus == current)
	assert(drawing.exhibit.visible and drawing.starlight.visible)
	assert(drawing.exhibit.current.get_shader_parameter("sculpture") == old.sculpture)
	assert(drawing.silk.current.get_shader_parameter("sculpture") == current.sculpture)
	assert(drawing.exhibit.parts.texture != drawing.silk.parts.texture)
	assert(drawing.exhibit.world.size.x > 2 and drawing.exhibit.world.size.x < drawing.silk.world.size.x)
	effect.update_inspection(drawing.center, 0.3)
	drawing.advance()
	assert(not drawing.exhibit.visible and not drawing.starlight.visible)
	assert(drawing.exhibit.world.size == Vector2i(2, 2))
	assert(drawing.exhibit.world.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.set_visual_visible(false, false)
	assert(cameos.size == Vector2i(2, 2) and cameos.printed.is_empty() and cameos.pending == null)
	view.free()
	GeometricGenesis.next_opening = saved
	pass


func archive_cells_fit_each_proof_and_formula_test() -> void:
	var effect := GeometricGenesis.new()
	var archive := GeometricGenesis.Drawing.Archive.new()
	var stage := SubViewport.new()
	archive.setup(effect, stage)
	for viewport_size: Vector2 in [Vector2(3840, 2160), Vector2(640, 960), Vector2(160, 160)]:
		effect.on_agent_start(1)
		effect.size = viewport_size
		effect.prepare_formula_layout(viewport_size * 0.5)
		archive.fit()
		assert(archive.cells.size() == GeometricGenesis.MAX_SEALS)
		var page := Rect2(Vector2.ZERO, archive.extent)
		for i in archive.cells.size():
			var cell := archive.cells[i]
			assert(page.encloses(cell))
			assert(cell.size.x > effect.radii[i] * 3.12 and cell.size.y > effect.radii[i] * 3.12)
			var label := effect.formula_layout[i]
			if label.has_area():
				label.position += cell.get_center() - effect.positions[i]
				assert(cell.encloses(label))
			for j in i:
				assert(not cell.intersects(archive.cells[j]))
	archive.free()
	stage.free()
	effect.free()
	pass


func rapid_turns_complete_the_current_flight_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_agent_start(7)
	effect.on_turn_start(7)
	effect._process(2.0)
	effect.on_turn_start(7)
	effect._process(4.0 / 60.0)
	var opening := effect.focus
	var progress := opening.growth
	for session in range(8, 11):
		effect.on_turn_start(session)
		effect.on_tool_execution_start(session, "lookup", "read", {})
		effect.on_turn_end(session)
	assert(effect.focus == opening and effect.outgoing == effect.seals[0])
	assert(effect.queued == effect.seals[4] and effect.active_seal == null)
	effect.on_tool_execution_end(8, "lookup", "read", AgentToolResult.error("late"))
	assert(effect.seals[2].motifs[0].state == GeometricGenesis.ToolState.FAILED)
	assert(effect.seals[4].motifs[0].state == GeometricGenesis.ToolState.RUNNING)
	assert(not effect.in_history(effect.seals[2]))
	effect._process(0.1)
	assert(effect.focus == opening and opening.growth > progress)
	effect._process(0.34)
	assert(effect.focus == effect.seals[4] and effect.outgoing == opening)
	assert(effect.queued == null and effect.focus.growth > 0.0)
	assert(effect.in_history(effect.seals[2]) and effect.in_history(effect.seals[3]))
	assert(not effect.in_history(effect.focus))
	effect._process(1.3)
	assert(effect.outgoing == null and effect.focus.growth == 1.0)
	effect.free()
	pass


func completion_after_a_burst_keeps_the_latest_formula_test() -> void:
	var effect := GeometricGenesis.new()
	effect.on_turn_start(1)
	effect._process(2.0)
	effect.on_turn_start(1)
	for i in GeometricGenesis.MAX_SEALS + 3:
		effect.on_turn_start(1)
	var newest := effect.active_seal
	await effect.on_agent_end(1, "")
	effect._process(GeometricGenesis.COMPLETION_SECONDS)
	assert(effect.focus == newest and effect.focus.growth == 1.0)
	assert(effect.queued == null and effect.outgoing == null)
	assert(effect.seals.size() == GeometricGenesis.MAX_SEALS)
	effect.on_agent_start(2)
	assert(effect.queued == null and effect.draw_rate == GeometricGenesis.DRAW_RATE)
	effect.free()
	pass
