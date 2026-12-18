extends RefCounted


func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.CIRCUIT_BOARD)
	assert(effect is CircuitBoard)
	effect.free()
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
			if not flight.run.active and flight.front >= 0:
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
	effect.elapsed = flight.LAUNCH + 1.4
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
	# Match the moving overview just before control passes back to the stage.
	effect.elapsed = impact + flight.RECOVER - 0.001
	stage.move_camera(effect, 0.0)
	var landing := stage.camera.transform
	assert(flight.release < 1.0 and is_equal_approx(stage.camera.fov, 39.0))
	stage.frame_overview(effect, 0.0)
	assert(landing.origin.distance_to(stage.camera.position) < 0.1)
	assert(landing.basis.is_equal_approx(stage.camera.basis))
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
	var grid := stage.interior.layout(die)
	var placements := [grid.gates, grid.buses, grid.columns]
	var chamber := stage.Interior.batches[-1].mesh.generate_triangle_mesh()
	for i in placements.size():
		var group: MultiMesh = stage.Interior.batches[i]
		assert(group.instance_count == placements[i].size())
		var bounds := group.mesh.get_aabb()
		for placement: Transform3D in placements[i]:
			devices.append(placement * bounds)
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


## Integrate the lens position around the moving spark in die space. A
## roll or an animation of the background cannot satisfy this check.
func die_bullet_time_orbit_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	for view: Vector2 in [Vector2(1280, 720), Vector2(450, 1000)]:
		effect.size = view
		effect.on_agent_start(1)
		effect.elapsed = flight.impact_time + die.RIM + die.EASE
		stage.move_camera(effect, 0.016)
		var collar := die.clock
		effect.elapsed = flight.impact_time + die.RESUME
		stage.move_camera(effect, 0.016)
		assert(is_equal_approx(flight.speed, die.DROP_RATE))
		assert(is_equal_approx(die.clock - collar, (die.RESUME - die.RIM - die.EASE) * die.DROP_RATE))
		var previous := Vector2.RIGHT
		var swept := 0.0
		var initial := 0.0
		var low := INF
		var high := -INF
		for i in 181:
			effect.elapsed = flight.impact_time + die.SLOW + die.LAP * i / 180.0
			stage.move_camera(effect, 1.0 / 60)
			if i == 0:
				initial = die.clock
			assert(die.inside and is_equal_approx(flight.speed, die.SLOW_RATE))
			var offset := stage.camera.position - flight.current
			assert(stage.camera.basis.z.dot(offset.normalized()) > 0.9999)
			var arm := die.frame.basis.inverse() * offset
			var radial := Vector2(-arm.x, arm.z)
			var delta := previous.angle_to(radial)
			assert(delta >= -0.0001 and delta < 0.06)
			assert(radial.length() > 21 and radial.length() < 45)
			swept += delta
			previous = radial
			low = minf(low, arm.y)
			high = maxf(high, arm.y)
		assert(absf(swept - TAU) < 0.001 and low < 0 and high > 30)
		assert(is_equal_approx(die.clock - initial, die.SLOW_RATE * die.LAP))
		var fov := stage.camera.fov
		var level := die.leader.y
		effect.elapsed = flight.impact_time + die.PEAK
		stage.move_camera(effect, 0.016)
		assert(flight.speed > 1.5 and die.leader.y > level + 35 and stage.camera.fov > fov + 14)
		effect.elapsed = flight.impact_time + die.BREACH
		stage.move_camera(effect, 0.016)
		assert(die.leader.distance_to(die.ENTRY) < 0.01 and not die.inside)
	effect.free()
	pass


func transistor_ignition_sweep_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.on_agent_start(1)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	var gates: MultiMesh = stage.Interior.batches[0]
	var pins := stage.Interior.terminals
	assert(gates.use_custom_data and pins.size() >= 200)
	var steps := Vector4i.ZERO
	var socket := 0
	var grid := stage.interior.layout(die)
	for i in grid.gates.size():
		var placement := grid.gates[i]
		if placement.origin.y == 0:
			continue
		var pin := pins[socket]
		var location := placement * Vector3(0, 21, 0)
		assert(location.distance_to(Vector3(pin.x, pin.y, pin.z)) < 0.01)
		assert(is_equal_approx(stage.Interior.trigger(placement.origin), pin.w) and pin.w > 0 and pin.w < 1)
		if DisplayServer.get_name() != "headless":
			var data := gates.get_instance_custom_data(i)
			assert(data.g > 0.9 and absf(data.r - pin.w) < 0.005)
			assert(gates.get_instance_transform(i).is_equal_approx(placement))
		steps[floori(pin.w * 4)] += 1
		socket += 1
	assert(socket == pins.size() and steps[steps.min_axis_index()] >= 30)
	var prev := 0
	var linked := false
	for i in 25:
		effect.elapsed = flight.impact_time + die.SLOW + die.LAP * i / 24.0
		stage.render(effect, 1.0 / 60)
		var sweep: float = stage.interior.surface.get_shader_parameter("sweep")
		var count := 0
		for pin in pins:
			if sweep >= pin.w:
				count += 1
		assert(count >= prev and stage.light_index < stage.LIGHT_COUNT)
		if i == 0:
			assert(count == 0)
		if i == 12:
			assert(count > pins.size() * 0.35 and count < pins.size() * 0.65)
		linked = linked or stage.filament.get_surface_count() > 3
		prev = count
	assert(prev == pins.size() and linked)
	effect.on_agent_start(2)
	assert(die.sweep == 0 and die.bullet == 0 and not stage.interior.visible)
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
			var card := stage.expansion.cooler
			var bounds := card.mesh.get_aabb()
			for corner in 8:
				var point := card.global_transform * bounds.get_endpoint(corner)
				assert(Rect2(Vector2.ZERO, view).has_point(stage.camera.unproject_position(point)))
			assert(card.global_basis.y.dot((stage.camera.position - card.global_position).normalized()) > 0.4)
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


## Follow the eye in board space, including the two side views where a
## tall card can hide the CPU or a board corner can leave the frame.
func board_bullet_time_orbit_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	var camera := stage.camera
	for view: Vector2 in [Vector2(1920, 1080), Vector2(768, 768), Vector2(360, 1400), Vector2(2300, 720)]:
		effect.size = view
		effect.on_agent_start(1)
		var card := stage.expansion.cooler
		var bounds := card.global_transform * card.get_aabb()
		var start := flight.impact_time + die.IGNITION
		var previous := Vector2.ZERO
		var turn := 0.0
		var clock := 0.0
		var lowest := INF
		var highest := -INF
		for i in 181:
			effect.elapsed = start + die.SPREAD * i / 180.0
			stage.move_camera(effect, 1.0 / 60)
			var eye := Vector2(camera.position.x, camera.position.z)
			if i == 0:
				clock = flight.run.time
			else:
				var delta := previous.angle_to(eye)
				assert(absf(delta) < 0.05 and delta * turn >= -0.00001)
				turn += delta
			previous = eye
			lowest = minf(lowest, camera.basis.z.y)
			highest = maxf(highest, camera.basis.z.y)
			assert(is_equal_approx(die.board_bullet, 1.0) and flight.release == 0.0)
			assert(bounds.intersects_segment(camera.position, Vector3.UP * 38) == null)
			var inverse := camera.transform.affine_inverse()
			for corner in die.corners:
				var p := inverse * corner
				var limit := -p.z * tan(deg_to_rad(camera.fov * 0.5))
				assert(-p.z > camera.near and -p.z < camera.far)
				assert(absf(p.y) < limit * 0.98 and absf(p.x) < limit * view.aspect() * 0.98)
		assert(absf(absf(turn) - TAU) < 0.001 and highest - lowest > 0.30)
		assert(is_equal_approx(flight.run.time - clock, die.SPREAD * die.BOARD_RATE))
		effect.elapsed = flight.illumination_time() + 0.5
		stage.move_camera(effect, 1.0 / 60)
		clock = flight.run.time
		effect.elapsed += 0.1
		stage.move_camera(effect, 1.0 / 60)
		assert(is_equal_approx(flight.run.time - clock, 0.1) and die.board_bullet == 0)
	effect.free()
	pass


## The shutter reprojects a real PCB point onto its previous pixel. A cut
## or a restart must not carry that transform into another shot.
func board_shutter_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	for view: Vector2 in [Vector2(1280, 720), Vector2(540, 1080)]:
		effect.size = view
		effect.on_agent_start(1)
		assert(effect.composite.get_shader_parameter("orbit_shutter") == 0.0)
		effect.elapsed = flight.impact_time + lerpf(die.DISCHARGE, die.IGNITION, 0.5)
		stage.render(effect, 1.0 / 60)
		assert(stage.shockwave.visible and die.voltage == 0.0)
		assert(die.wave_radius > 0 and die.wave_radius < CircuitBoard.PIN)
		var point := Vector3(flight.half.x * 0.81, 0.0, flight.half.y * 0.85)
		for phase: float in [0.22, 0.49, 0.76]:
			effect.elapsed = flight.impact_time + die.IGNITION + die.SPREAD * phase
			stage.render(effect, 1.0 / 60)
			assert(effect.composite.get_shader_parameter("orbit_shutter") == 0.0)
			var prev := stage.camera.unproject_position(point)
			effect.elapsed += 1.0 / 60
			stage.render(effect, 1.0 / 60)
			assert(effect.composite.get_shader_parameter("orbit_shutter") > 0.0)
			var transform: Basis = effect.composite.get_shader_parameter("to_previous")
			var pixel := stage.camera.unproject_position(point) * 2.0 / view - Vector2.ONE
			var old := transform * Vector3(pixel.x, pixel.y, 1.0)
			var reprojection := (Vector2(old.x, old.y) / old.z + Vector2.ONE) * view * 0.5
			assert(reprojection.distance_to(prev) < 0.01)
	effect.free()
	pass


## A single physical radius drives the etched copper, expansion devices and
## flare positions. Verify the intersections even on long diagonal runs.
func radial_discharge_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var flight := stage.flight
	var die := flight.die
	for view: Vector2 in [Vector2(1640, 900), Vector2(470, 1210)]:
		effect.size = view
		effect.on_agent_start(1)
		assert(not stage.shockwave.visible and die.wave_radius < 0)
		var last := 0.0
		var mixed := false
		for i in range(1, 49):
			effect.elapsed = flight.impact_time + die.IGNITION + die.SPREAD * i / 48.0
			stage.render(effect, 1.0 / 60)
			var radius := die.wave_radius
			assert(radius > last and stage.shockwave.visible)
			assert(is_equal_approx(stage.crest.get_shader_parameter("radius"), radius))
			for shader: ShaderMaterial in [stage.hardware, stage.copper, stage.expansion.surfaces[0], stage.expansion.surfaces[-1]]:
				assert(is_equal_approx(shader.get_shader_parameter("surge"), radius))
			last = radius
			var charged := 0
			for lane in effect.traces.size():
				var trace := effect.traces[lane]
				var distance := stage.bus[lane].x
				var end := effect.components[lane].position
				var expected := clampf(radius, trace.points[0].length(), end.length())
				assert(absf(trace.sample(distance).length() - expected) < 0.01)
				if end.length() + 12.0 < radius:
					assert(die.voltage_at(end) == 1.0 and is_equal_approx(distance, trace.length))
					charged += 1
				elif end.length() > radius + 8.0:
					assert(die.voltage_at(end) == 0.0 and distance < trace.length)
			mixed = mixed or (charged > 0 and charged < effect.traces.size())
			assert(stage.light_index < stage.LIGHT_COUNT)
		assert(mixed and last > flight.half.length())
		effect.elapsed = flight.impact_time + die.DURATION
		stage.render(effect, 1.0 / 60)
		assert(not stage.shockwave.visible and die.wave_radius < 0 and die.power == 0)
	effect.free()
	pass


## Test the actual contact surfaces. The PCIe edge sits on the socket and
## both end brackets, and all three fan axes stay parallel to the board.
func gpu_mount_alignment_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var rig := stage.expansion
	var plate := rig.cooler.mesh.generate_triangle_mesh()
	var riser := rig.riser.mesh.generate_triangle_mesh()
	var mount := rig.Kit.MOUNT
	var anchors: Array[Vector2] = [rig.Kit.CONNECTOR, Vector2(-mount.x, mount.y), mount]
	for view: Vector2 in [Vector2(1280, 720), Vector2(720, 1280), Vector2(720, 720)]:
		effect.size = view
		effect.on_agent_start(1)
		var pose := rig.cooler.global_transform
		var support := rig.riser.global_transform
		assert(pose.basis.z.is_equal_approx(Vector3.DOWN))
		assert(pose.basis.y.is_equal_approx(support.basis.z))
		assert(support.basis.y.is_equal_approx(Vector3.UP))
		var seat := pose.origin.y - rig.Kit.EDGE
		var bounds := support * rig.riser.mesh.get_aabb()
		assert(is_zero_approx(bounds.position.y) and is_equal_approx(bounds.end.y, seat))
		for point in anchors:
			var p := Vector3(point.x, point.y, rig.Kit.EDGE)
			var foot := support.affine_inverse() * (pose * p)
			var above := plate.intersect_segment(p + Vector3.BACK * 2, p + Vector3.FORWARD * 2)
			var below := riser.intersect_segment(foot + Vector3.UP * 2, foot + Vector3.DOWN * 2)
			assert(not above.is_empty() and not below.is_empty())
			assert((pose * above.position).is_equal_approx(support * below.position))
		for t: float in [0.42, rig.Run.SLOW, 2.88, rig.Run.PEAK, 25.0]:
			effect.elapsed = t
			stage.render(effect, 1.0 / 60)
			assert(rig.cooler.global_transform.is_equal_approx(pose))
			assert(rig.riser.global_transform.is_equal_approx(support))
			for fan in rig.fans:
				assert(fan.global_basis.y.is_equal_approx(pose.basis.y))
				assert(is_zero_approx(fan.global_basis.y.y))
	effect.free()
	pass


## Sample the speed ramps independently of the display refresh rate. Seeking
## to the same frame must restore the same aperture and lead after a restart.
func fan_bullet_time_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.on_agent_start(1)
	var stage := effect.stage
	var flight := stage.flight
	var run := flight.run
	var slow := run.motion_time(run.SLOW)
	var exit := run.motion_time(run.KICK)
	assert(slow < run.PASS and exit > run.PASS + run.LAG)
	assert(is_equal_approx((exit - slow) / (run.KICK - run.SLOW), run.SLOW_RATE))
	var surge := run.motion_time(run.COAST) - run.motion_time(run.PEAK)
	assert(is_equal_approx(surge / (run.COAST - run.PEAK), run.EXIT_RATE))
	assert(is_equal_approx(run.motion_time(flight.LAUNCH), run.DURATION))
	for t: float in [run.BRAKE, run.SLOW, run.KICK, run.PEAK, run.COAST, run.CRUISE]:
		var left := (run.motion_time(t) - run.motion_time(t - 0.001)) * 1000
		var right := (run.motion_time(t + 0.001) - run.motion_time(t)) * 1000
		assert(absf(left - right) < 0.001)
	effect.elapsed = (run.SLOW + run.KICK) * 0.5
	stage.render(effect, 1.0 / 60)
	var eye := stage.camera.transform
	var front := flight.current
	var rotor := stage.expansion.fans[0].global_transform
	var fov := stage.camera.fov
	assert(flight.speed < 0.1 and run.bullet == 1.0)
	assert(is_zero_approx(effect.composite.get_shader_parameter("fan_shutter")))
	effect.elapsed = run.PEAK
	stage.render(effect, 1.0 / 30)
	assert(flight.speed > 1.5 and stage.camera.fov > fov + 15)
	effect.on_agent_start(2)
	effect.elapsed = (run.SLOW + run.KICK) * 0.5
	stage.render(effect, 1.0 / 24)
	assert(stage.camera.transform.is_equal_approx(eye) and flight.current.is_equal_approx(front))
	assert(stage.expansion.fans[0].global_transform.is_equal_approx(rotor))
	effect.free()
	pass


## Check the camera's world position relative to the moving charge, so
## rolling the frame or just rotating the fan cannot count as an orbit.
func fan_orbit_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var run := stage.flight.run
	var start := run.SLOW + (run.ORBIT_START - run.motion_time(run.SLOW)) / run.SLOW_RATE
	var span := (run.ORBIT_END - run.ORBIT_START) / run.SLOW_RATE
	assert(start >= run.SLOW and start + span <= run.KICK)
	for view: Vector2 in [Vector2(1280, 720), Vector2(450, 1000)]:
		effect.size = view
		effect.on_agent_start(1)
		var previous := Vector2.RIGHT
		var swept := 0.0
		for i in 241:
			effect.elapsed = start + span * i / 240.0
			stage.move_camera(effect, 1.0 / 60)
			var offset := stage.camera.position - stage.flight.current
			assert(stage.camera.basis.z.dot(offset.normalized()) > 0.9999)
			var local := run.axes.transposed() * offset
			var radial := Vector2(local.z, local.x)
			assert(radial.length() > 13 and radial.length() < 45)
			var delta := previous.angle_to(radial)
			assert(delta > -0.0001 and delta < 0.08)
			swept += delta
			previous = radial
		assert(absf(swept - TAU) < 0.001)
	effect.free()
	pass


## In the rotor's own frame, both the lens and pulse must pass through
## the opening between the hub and the rim, without touching a moving blade.
func moving_fan_clearance_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var rig := stage.expansion
	var run := stage.flight.run
	assert(rig.fans.size() == 3)
	var rotor := rig.fans[0]
	var blades := rotor.mesh.generate_triangle_mesh()
	var duct := rig.cooler.mesh.generate_triangle_mesh()
	var supports := rig.riser.mesh.generate_triangle_mesh()
	for view: Vector2 in [Vector2(1280, 720), Vector2(450, 1000)]:
		effect.size = view
		effect.on_agent_start(1)
		var plate := rig.cooler.global_transform.affine_inverse()
		var base := rig.riser.global_transform.affine_inverse()
		var previous := stage.camera.position
		var previous_pulse := stage.flight.current
		var last_eye := Vector3.ZERO
		var last_pulse := Vector3.ZERO
		var last_axis := rotor.basis.x
		var crossings := 0
		var grazed := false
		for step in range(220, ceili((run.COAST + 0.15) * 200)):
			effect.elapsed = step / 200.0
			stage.move_camera(effect, 0.005)
			rig.update(run, effect.accent, stage.flight.current, 1, 1, 0)
			assert(stage.flight.trail(0).is_equal_approx(stage.flight.current))
			var inverse := rotor.global_transform.affine_inverse()
			var eye := inverse * stage.camera.position
			var pulse := inverse * stage.flight.current
			assert(duct.intersect_segment(plate * stage.camera.position, plate * stage.flight.current).is_empty())
			assert(blades.intersect_segment(eye, pulse).is_empty())
			assert(supports.intersect_segment(base * stage.camera.position, base * stage.flight.current).is_empty())
			if step > 220:
				assert(supports.intersect_segment(base * previous, base * stage.camera.position).is_empty())
				assert(supports.intersect_segment(base * previous_pulse, base * stage.flight.current).is_empty())
			previous = stage.camera.position
			previous_pulse = stage.flight.current
			if run.time >= run.LOCK_IN and run.time < run.LOCK_OUT:
				if not blades.intersect_segment(eye, eye + Vector3.FORWARD * 3).is_empty():
					grazed = true
				var tail := pulse
				for j in range(1, 19):
					var point := inverse * stage.flight.trail(j * 5.0)
					assert(blades.intersect_segment(tail, point).is_empty())
					tail = point
				var corners: Array[Vector2] = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
				for k in corners.size():
					var a := stage.camera.project_position(corners[k - 1] * view, stage.camera.near)
					var b := stage.camera.project_position(corners[k] * view, stage.camera.near)
					assert(blades.intersect_segment(inverse * a, inverse * b).is_empty())
			if step > 220:
				assert(last_axis.signed_angle_to(rotor.basis.x, Vector3.UP) < -0.9 * run.GATE_SPEED * run.SLOW_RATE * 0.005)
				assert(blades.intersect_segment(last_eye, eye).is_empty())
				assert(blades.intersect_segment(last_pulse, pulse).is_empty())
				if last_pulse.y > 0 and pulse.y <= 0:
					assert(absf(run.time - run.PASS) < 0.001 and eye.y > 0)
					assert(absf(pulse.x - run.GATE_RADIUS) < 1 and absf(pulse.z) < 1)
					crossings += 1
				if last_eye.y > 0 and eye.y <= 0:
					assert(crossings == 1 and pulse.y < 0 and run.time < run.PASS + run.LAG)
					assert(eye.x > 54 and eye.x < 62 and absf(eye.z) < 5)
					crossings += 1
			last_axis = rotor.basis.x
			last_eye = eye
			last_pulse = pulse
		assert(crossings == 2 and grazed)
	effect.free()
	pass


func memory_bullet_time_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.on_agent_start(1)
	var stage := effect.stage
	var run := stage.flight.run
	for i in 3:
		var start := run.lane_clock(i)
		var slow := start + run.EASE
		var kick := slow + run.LANE_HOLD[i]
		assert(is_equal_approx(run.motion_time(start), run.LANE_START[i]))
		assert(is_equal_approx((run.motion_time(kick) - run.motion_time(slow)) / (kick - slow), run.LANE_RATE))
		for t: float in [start, slow, kick, kick + run.EASE, kick + run.SURGE, kick + run.SURGE + run.EASE]:
			var left := (run.motion_time(t) - run.motion_time(t - 0.001)) * 1000
			var right := (run.motion_time(t + 0.001) - run.motion_time(t)) * 1000
			assert(absf(left - right) < 0.001)
		effect.elapsed = (slow + kick) * 0.5
		stage.render(effect, 1.0 / 60)
		assert(run.channel == i and run.bullet == 1.0 and is_equal_approx(stage.flight.speed, run.LANE_RATE))
		assert(absf(run.lead.z - run.SLOT_Z) < 15)
		assert(stage.filament.get_surface_count() == 5)
		var tip := run.light_tip(i)
		assert(tip.x > run.lead.x and tip.y > run.lead.y)
		assert(is_equal_approx(absf(tip.z - run.lead.z), 0.11 * run.STRIP_LENGTH))
		var fov := stage.camera.fov
		effect.elapsed = kick + (run.EASE + run.SURGE) * 0.5
		stage.render(effect, 1.0 / 60)
		assert(is_equal_approx(stage.flight.speed, run.LANE_EXIT) and stage.camera.fov > fov + 12)
		assert(stage.filament.get_surface_count() == 3)
	effect.free()
	pass


func memory_slalom_and_rgb_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var stage := effect.stage
	var run := stage.flight.run
	var rig := stage.expansion
	assert(rig.memory.size() == 4)
	var dimm := rig.memory[0].mesh.generate_triangle_mesh()
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	for view: Vector2 in [Vector2(1280, 720), Vector2(430, 1024), Vector2(2350, 720)]:
		effect.size = view
		effect.on_agent_start(1)
		var previous: Vector4 = rig.surfaces[1].get_shader_parameter("fronts")
		assert(previous[previous.max_axis_index()] < 0)
		var passes := Vector3i.ZERO
		for step in range(floori((run.FAN_DELAY + 2.4) * 60), ceili((run.EXTRA_TIME + 5.18) * 60)):
			effect.elapsed = step / 60.0
			stage.move_camera(effect, 1.0 / 60)
			rig.update(run, effect.accent, stage.flight.current, 1, 1, 0)
			var fronts: Vector4 = rig.surfaces[1].get_shader_parameter("fronts")
			var eye := run.axes.transposed() * stage.camera.position
			# A wide lens can clip the heat spreader even when the eye is clear.
			var frame := PackedVector3Array()
			for corner in corners:
				frame.append(run.axes.transposed() * stage.camera.project_position(corner * view, stage.camera.near))
			for i in rig.memory.size():
				var pos := rig.memory[i].position
				assert(dimm.intersect_segment(eye - pos, run.lead - pos).is_empty())
				for k in frame.size():
					assert(dimm.intersect_segment(frame[k - 1] - pos, frame[k] - pos).is_empty())
				assert(fronts[i] >= previous[i])
				if fronts[i] > 0 and previous[i] <= 0:
					assert(absf(run.time - run.ARRIVALS[i]) < 0.08)
					assert(i == 0 or fronts[i - 1] >= 1.0)
				if i < 3 and fronts[i] > 0 and fronts[i] < 1 and absf(run.lead.z - pos.z) < 25:
					var next := rig.memory[i + 1].position
					var direction := 1 if i % 2 == 0 else -1
					assert(absf(fronts[i] - 0.61 - direction * (run.lead.z - pos.z) / run.STRIP_LENGTH) < 0.001)
					assert(run.lead.x < pos.x - 10 and run.lead.x > next.x + 10)
					assert(eye.x < pos.x - 10 and eye.x > next.x + 10)
					assert(run.lead.y < 65 and eye.y < 84)
					passes[i] += 1
			previous = fronts
		assert(passes[passes.min_axis_index()] >= 4 and previous[previous.min_axis_index()] >= 1.0)
		# The pullback must show the entire bank, including both ends of each diffuser.
		effect.elapsed = run.EXTRA_TIME + 4.79
		stage.move_camera(effect, 1.0 / 60)
		for stick in rig.memory:
			for end: int in [-1, 1]:
				var tip := stick.global_transform * Vector3(0, 84, end * run.STRIP_LENGTH * 0.5)
				assert(Rect2(Vector2.ZERO, view).has_point(stage.camera.unproject_position(tip)))
	effect.free()
	pass


func short_reply_preserves_crossing_and_board_orbit_test() -> void:
	var effect := CircuitBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.current_scene.add_child(effect)
	effect.on_agent_start(1)
	var flight := effect.stage.flight
	var run := flight.run
	var start := flight.impact_time + flight.die.SLOW
	var kick := flight.impact_time + flight.die.KICK
	var ignition := flight.impact_time + flight.die.IGNITION
	for t: float in [0.0, 0.15, run.SLOW, 2.25, 3.2, 5.1, 6.5, 7.6, 8.3, flight.impact_time, start, start + 1.2, kick, flight.real_time_start() - 0.01, ignition, ignition + 1.75]:
		effect.elapsed = t
		effect.finish_shots = flight.finish_shots(t)
		var crossed := false
		var orbit_frames := 0
		var board_frames := 0
		# Keep the old seven-second travel budget and measure the new lap separately.
		for i in 420 + ceili(flight.die.SPREAD * 60.0):
			var before := effect.elapsed
			effect.advance_flight(1.0 / 60)
			if before >= run.BRAKE and before <= run.COAST:
				assert(is_equal_approx(effect.elapsed - before, 1.0 / 60))
				crossed = true
			if before >= start and before < kick:
				orbit_frames += 1
				assert(effect.elapsed - before <= 2.501 / 60.0)
				if t >= flight.impact_time:
					assert(is_equal_approx(effect.elapsed - before, 1.0 / 60))
			if before < ignition:
				assert(i < 420)
			elif before < flight.illumination_time():
				board_frames += 1
				assert(effect.elapsed - before <= 2.001 / 60.0)
				if t >= flight.impact_time:
					assert(is_equal_approx(effect.elapsed - before, 1.0 / 60))
			if before >= flight.illumination_time():
				assert(is_equal_approx(effect.elapsed - before, 1.0 / 60))
				break
		assert(crossed or t > run.COAST)
		assert(orbit_frames >= 64 or t > start)
		assert(board_frames >= floori(flight.die.SPREAD * 30.0) - 1 or t > ignition)
		assert(effect.finish_shots.is_empty() and effect.elapsed >= flight.illumination_time())
	effect.free()
	pass
