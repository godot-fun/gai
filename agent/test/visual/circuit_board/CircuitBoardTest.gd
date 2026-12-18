extends RefCounted


func visual_type_is_registered_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	assert(source.contains("\tCIRCUIT_BOARD,"))
	assert(source.contains("Type.CIRCUIT_BOARD:"))
	assert(source.contains("return CircuitBoard.new()"))
	pass


func display_text_for_chip_test() -> void:
	assert(CircuitBoard.display_text_for_chip("Alpha.") == "Alpha.")
	assert(CircuitBoard.display_text_for_chip("A".repeat(40)) == "A".repeat(40).right(34))
	assert(CircuitBoard.is_informative_chip_text("Alpha."))
	assert(CircuitBoard.is_informative_chip_text("正在分析当前任务"))
	assert(not CircuitBoard.is_informative_chip_text("短句。"))
	assert(not CircuitBoard.is_informative_chip_text("**/?."))
	assert(CircuitBoard.display_tool_status("read_file") == "READ FILE")
	assert(CircuitBoard.tool_flow_mode("read_file") == "inward")
	assert(CircuitBoard.tool_flow_mode("http_request") == "bidirectional")
	assert(CircuitBoard.tool_flow_mode("write_file") == "outward")
	pass


func stream_and_tool_events_create_pulses_test() -> void:
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	assert(effect.traces.size() >= 20)
	assert(effect.components.size() >= 20)
	effect.on_message_update(1, "reason about the next operation", OpenAiClient.STREAM_KIND_REASONING)
	assert(not effect.pulses.is_empty())
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.pulses.size() >= 2)
	effect.on_turn_end(1)
	assert(effect.chip_status == "RESPONDING")
	effect.free()
	pass


func translations_exist_test() -> void:
	var original := TranslationServer.get_locale()
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "call", ReadTool.NAME, {})
	var tool_status := effect.chip_status
	var valid := true
	for language: String in [I18n.ZH, I18n.EN]:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		var translation := I18n.create_translation(data)
		TranslationServer.add_translation(translation)
		TranslationServer.set_locale(data.locale)
		valid = valid and data.data.has("agent.toolbar.visual_circuit_board")
		for status: String in CircuitBoard.PHASE_KEYS:
			effect.chip_status = status
			effect.fit_title()
			var key: String = CircuitBoard.PHASE_KEYS[status]
			valid = valid and data.data.has(key) and effect.title == data.data[key]
		effect.chip_status = tool_status
		effect.fit_title()
		valid = valid and effect.title == data.data["agent.visuals.tools.read"]
		valid = valid and effect.counter_text() == StringUtils.format(data.data["agent.visuals.turn"], "01") + "   /   00000"
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original)
	effect.free()
	assert(valid)
	pass


func routes_survive_resize_test() -> void:
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	effect.advance_pulses(0.2)
	var progress := effect.pulses[0].progress
	for viewport: Vector2 in [Vector2(720, 720), Vector2(400, 900), Vector2(1920, 800), Vector2(800, 780)]:
		effect.size = viewport
		effect.build_board()
		assert(effect.traces.size() == effect.components.size())
		assert(effect.pulses[0].progress == progress)
		for i in effect.traces.size():
			var route := effect.traces[i]
			assert(route.sample(0).is_equal_approx(route.points[0]))
			assert(route.sample(route.length).is_equal_approx(effect.components[i].position))
			for j in range(1, route.points.size()):
				var segment := (route.points[j] - route.points[j - 1]).abs()
				assert(segment.length() > 0)
				assert(segment.x == 0 or segment.y == 0 or is_equal_approx(segment.x, segment.y))
				assert(Rect2(Vector2.ZERO, viewport).has_point(viewport / 2 + route.points[j] * effect.unit))
	effect.free()
	pass


func packet_arrival_and_direction_test() -> void:
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	effect.pulses.clear()
	effect.charge = 0
	effect.on_tool_execution_start(1, "read", "read_file", {})
	assert(effect.pulses[0].inward)
	effect.advance_pulses(3)
	assert(effect.charge == 1 and effect.pulses.is_empty())
	effect.on_tool_execution_start(1, "write", "write_file", {})
	var packet := effect.pulses[0]
	assert(not packet.inward)
	effect.advance_pulses(3)
	assert(effect.components[packet.lane].charge == 1)
	effect.on_tool_execution_start(1, "network", "http_request", {})
	assert(effect.pulses[0].inward != effect.pulses[-1].inward)
	effect.free()
	pass


func stream_pressure_and_restart_test() -> void:
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	for i in 500:
		effect.on_message_update(1, "abc", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.streamed_chars == 1500)
	assert(effect.pulses.size() < CircuitBoard.MAX_PULSES)
	effect.on_agent_end(1, "failed")
	assert(effect.chip_status == "ERROR")
	assert(effect.pulses[0].tint == CircuitBoard.FAULT)
	effect.on_agent_start(2)
	assert(effect.streamed_chars == 0 and effect.chip_status == "BOOTING")
	assert(effect.pulses[0].tint == CircuitBoard.CYAN)
	effect.on_agent_end(2, "")
	assert(effect.chip_status == "COMPLETE")
	effect.advance_pulses(effect.fade_out_seconds())
	assert(effect.pulses.is_empty())
	effect.free()
	pass


func stop_is_a_terminal_phase_distinct_from_failure_test() -> void:
	var effect := CircuitBoard.new()
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		effect.on_agent_start(1)
		effect.on_agent_end(1, marker)
		assert(effect.finished() and effect.chip_status == "STOPPED")
		assert(CircuitBoard.PHASE_KEYS[effect.chip_status] == ToolVisualDisplay.STOPPED)
	effect.free()
	pass


func phase_wave_and_resize_test() -> void:
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	effect.elapsed = 0.5
	effect.on_turn_start(1)
	assert(effect.wave_inward and effect.wave_start == 0.5)
	effect.elapsed = 0.75
	effect.on_message_update(1, "continue", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.wave_start == 0.5)
	effect.on_turn_end(1)
	assert(not effect.wave_inward and effect.wave_start == 0.75)
	effect.advance_pulses(0.2)
	var lane := effect.pulses[0].lane
	assert(effect.traces[lane].heat > 0)
	effect.size = Vector2(900, 1200)
	effect.build_board()
	assert(effect.traces[lane].heat > 0)
	effect.on_agent_start(2)
	assert(effect.traces[lane].heat == 0 and effect.wave_start == 0)
	effect.free()
	pass


func long_tool_name_fits_package_test() -> void:
	var effect := CircuitBoard.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "call", "W".repeat(40), {})
	for resolution in [1, 2, 3]:
		effect.text_scale = resolution
		effect.fit_title()
		var width := Fonts.bold().get_string_size(effect.title, HORIZONTAL_ALIGNMENT_LEFT, -1, effect.title_size).x
		assert(width <= CircuitBoard.TITLE_WIDTH * resolution)
		assert(effect.title.ends_with("…"))
	effect.free()
	pass


func perspective_stage_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	var stage := effect.stage
	assert(stage.own_world_3d and stage.transparent_bg)
	assert(stage.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	assert(stage.body.mesh.get_aabb().size.y > 40)
	assert(stage.routes.mesh.get_aabb().size.y > 0)
	assert(stage.sheets.size() == 4)
	assert(not stage.status.text.begins_with("common."))
	assert(not stage.counters.text.contains("agent.visuals."))
	var start := stage.camera.position
	for step in ceili((stage.flight.impact_time + stage.flight.RECOVER + 0.3) * 10):
		effect.elapsed += 0.1
		stage.move_camera(effect, 0.1)
	assert(stage.camera.position.distance_to(start) > 300)
	var wide := stage.camera.position.length()
	effect.on_tool_execution_start(1, "read", "read_file", {})
	for step in 14:
		effect.elapsed += 0.1
		stage.move_camera(effect, 0.1)
	assert(stage.camera.position.length() < wide * 0.8)
	effect.on_agent_start(2)
	assert(stage.camera.position.is_equal_approx(start))
	effect.free()
	pass


func overview_camera_safe_frame_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for view: Vector2 in [Vector2(420, 920), Vector2(768, 768), Vector2(1920, 800)]:
		effect.size = view
		effect.on_agent_start(1)
		var camera := effect.stage.camera
		for step in 320:
			effect.elapsed += 0.1
			if step % 53 == 2:
				effect.on_tool_execution_start(1, "net", "http_request", {})
			if step % 53 == 23:
				effect.on_turn_end(1)
			effect.stage.frame_overview(effect, 0.1)
			var inverse := camera.transform.affine_inverse()
			for x: int in [-1, 1]:
				for z: int in [-1, 1]:
					for p: Vector3 in [Vector3(x * 103, 0, z * 103), Vector3(x * 50, 101, z * 50 - 10)]:
						var local := inverse * p
						var limit := -local.z * tan(deg_to_rad(camera.fov * 0.5))
						assert(absf(local.y) < limit and absf(local.x) < limit * view.aspect())
	effect.free()
	pass


## Sample real board triangles along the flight, including clearances beneath
## jumpers. The lead must stay between the lens and the first opaque surface.
func current_flight_clearance_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var camera := stage.camera
	var flight := stage.flight
	for view: Vector2 in [Vector2(1280, 720), Vector2(720, 720), Vector2(400, 900), Vector2(2160, 900)]:
		effect.size = view
		effect.on_agent_start(1)
		var solid := stage.body.mesh.generate_triangle_mesh()
		var last := camera.position
		var previous := flight.route.length
		var low := false
		var banked := false
		for step in ceili(flight.impact_time * 60):
			effect.elapsed = step / 60.0
			stage.move_camera(effect, 1.0 / 60)
			assert(flight.front <= previous)
			previous = flight.front
			if flight.front >= 0:
				var copper := flight.route.sample(flight.front)
				assert(Vector2(flight.current.x, flight.current.z).is_equal_approx(copper))
			low = low or camera.position.y < 14
			banked = banked or absf(camera.basis.x.y) > 0.10
			var local := camera.transform.affine_inverse() * flight.current
			var half_height := -local.z * tan(deg_to_rad(camera.fov * 0.5))
			assert(-local.z > camera.near and absf(local.y) < half_height * 0.7)
			assert(absf(local.x) < half_height * view.aspect() * 0.7)
			assert(solid.intersect_segment(last, camera.position).is_empty())
			var hit := solid.intersect_segment(camera.position, flight.current)
			assert(hit.is_empty() or hit.position.distance_to(flight.current) < 0.5)
			last = camera.position
		assert(low and banked)
	effect.free()
	pass


func current_flight_landing_and_restart_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(1200, 750)
	effect.on_agent_start(1)
	var stage := effect.stage
	var flight := stage.flight
	var impact := flight.impact_time
	effect.elapsed = 1.4
	stage.render(effect, 0.016)
	assert(stage.camera.fov > 70.0)
	assert(stage.bus[flight.lane].y == -1 and is_equal_approx(stage.bus[flight.lane].x, flight.front))
	effect.on_tool_execution_start(1, "read", "read_file", {})
	effect.size = Vector2(480, 1070)
	effect.build_board()
	assert(impact == flight.impact_time)
	effect.separation = 1.0
	effect.elapsed = impact
	stage.render(effect, 0.016)
	assert(flight.current.is_equal_approx(stage.sheets[-1].position + Vector3.UP * 10.5))
	assert(flight.impact > 0.8 and flight.strength > 0.9)
	effect.elapsed = impact + flight.RECOVER + 0.1
	stage.render(effect, 0.016)
	assert(flight.release == 1.0 and flight.strength == 0.0 and flight.speed == 0.0)
	assert(stage.filament.get_surface_count() == 0 and stage.camera.fov == 39.0)
	effect.on_agent_start(2)
	assert(flight.strength == 1.0 and flight.release == 0.0 and flight.time == 0.0)
	assert(is_equal_approx(flight.front, flight.route.length))
	effect.free()
	pass


## The die uses one instanced mesh per device family. Test the clearances of
## the actual placements, including the ray between the lens and the pulse.
func die_traversal_clearance_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	var devices: Array[AABB] = []
	var chamber: TriangleMesh
	for group: MultiMesh in stage.Interior.batches:
		if group.instance_count == 1:
			chamber = group.mesh.generate_triangle_mesh()
			continue
		var bounds := group.mesh.get_aabb()
		for i in group.instance_count:
			devices.append(group.get_instance_transform(i) * bounds)
	assert(chamber != null and not devices.is_empty())
	var plate := stage.sheets[-1].mesh.generate_triangle_mesh()
	var to_sheet := stage.sheets[-1].transform.affine_inverse()
	var last := Vector3.ZERO
	var previous := die.ENTRY
	var lowest := INF
	var highest := -INF
	for i in ceili((die.BREACH + 0.72) * 40):
		effect.elapsed = flight.impact_time + i / 40.0
		stage.move_camera(effect, 1.0 / 40)
		var camera := stage.camera
		var eye := die.frame.affine_inverse() * camera.position
		var local := camera.transform.affine_inverse() * flight.current
		var height := -local.z * tan(deg_to_rad(camera.fov * 0.5))
		assert(-local.z > camera.near and absf(local.y) < height * 0.55)
		assert(absf(local.x) < height * 0.2)
		if i == 0:
			last = eye
		assert(plate.intersect_segment(to_sheet * camera.position, to_sheet * flight.current).is_empty())
		assert(plate.intersect_segment(to_sheet * die.world(last), to_sheet * camera.position).is_empty())
		assert(chamber.intersect_segment(last, eye).is_empty())
		assert(chamber.intersect_segment(eye, die.leader).is_empty())
		if die.inside:
			var sweep := AABB(eye, Vector3.ZERO).expand(last).expand(previous).expand(die.leader)
			for box in devices:
				if box.intersects(sweep):
					assert(box.intersects_segment(last, eye) == null)
					assert(box.intersects_segment(previous, die.leader) == null)
					assert(box.intersects_segment(eye, die.leader) == null)
			lowest = minf(lowest, die.leader.y)
			if lowest < 25.0 and die.time < die.ARRIVE:
				highest = maxf(highest, die.leader.y)
		last = eye
		previous = die.leader
	assert(lowest < 20.0 and highest > 140.0)
	effect.free()
	pass


func die_breakout_and_full_board_ignition_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	for view: Vector2 in [Vector2(1920, 1080), Vector2(768, 768), Vector2(360, 1400), Vector2(2300, 720)]:
		effect.size = view
		effect.on_agent_start(1)
		effect.elapsed = flight.impact_time + die.DIVE + 1.0
		stage.render(effect, 1.0 / 60)
		assert(stage.interior.visible and not stage.exterior.visible)
		assert(stage.camera.near < 0.2 and stage.filament.get_surface_count() == 3)
		effect.elapsed = flight.impact_time + die.BREACH + 0.8
		stage.render(effect, 1.0 / 60)
		assert(stage.exterior.visible and not stage.interior.visible)
		assert(die.voltage == 0.0 and flight.current.y > flight.chip.y)
		# Exercise simultaneous traffic, charged pads and the breakout spray.
		effect.burst(false, CircuitBoard.MINT, CircuitBoard.MAX_PULSES)
		for packet in effect.pulses:
			packet.progress = 0.1
		for i in effect.traces.size():
			effect.traces[i].heat = 1.0
			effect.components[i].charge = 1.0
		for t: float in [0.0, die.SPREAD, 0.55]:
			effect.elapsed = flight.impact_time + die.IGNITION + t
			stage.render(effect, 1.0 / 60)
			var half := flight.half + Vector2.ONE * 12
			for x: int in [-1, 1]:
				for z: int in [-1, 1]:
					var corner := Vector3(x * half.x, 0, z * half.y)
					var local := stage.camera.transform.affine_inverse() * corner
					var h := -local.z * tan(deg_to_rad(stage.camera.fov * 0.5))
					assert(-local.z < stage.camera.far)
					assert(absf(local.y) < h and absf(local.x) < h * view.aspect())
			if is_equal_approx(t, die.SPREAD):
				assert(die.voltage == 1.0 and die.power == 1.0)
				assert(stage.light_index < stage.LIGHT_COUNT)
				for lane in effect.traces.size():
					assert(is_equal_approx(stage.bus[lane].x, effect.traces[lane].length))
					assert(stage.bus[lane].y == 1.0)
		effect.on_agent_start(2)
		assert(not stage.interior.visible and stage.exterior.visible)
		assert(stage.camera.near == 4.0 and die.power == 0.0 and die.voltage == 1.0)
	effect.free()
	pass
