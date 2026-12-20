extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.QUANTUM_CIRCUIT)
	assert(effect != null)
	effect.free()
	pass


func turn_and_reasoning_create_wire_and_gates_test() -> void:
	var effect := QuantumCircuit.new()
	effect.on_turn_start(1)
	effect.on_message_update(1, "reason about the next operation", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.wires.size() == 1)
	assert(bool(effect.active_wire["active"]))
	assert((effect.wires[0]["gates"] as Array).size() >= 1)
	assert(int(effect.active_wire["signal_kind"]) == QuantumCircuit.SignalKind.REASONING)
	effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(int(effect.active_wire["signal_kind"]) == QuantumCircuit.SignalKind.OUTPUT)
	effect.on_turn_end(1)
	assert(not bool(effect.active_wire["active"]))
	effect.free()
	pass


func tool_measurement_and_decoherence_test() -> void:
	var effect := QuantumCircuit.new()
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "ok", "read_file", {})
	assert((effect.active_wire["tool_echoes"] as Array).is_empty())
	effect.on_tool_execution_end(1, "ok", "read_file", AgentToolResult.ok("done"))
	assert(int(effect.tool_gates["ok"]["state"]) == QuantumCircuit.GateState.MEASURED)
	assert((effect.active_wire["tool_echoes"] as Array).size() == 1)
	effect.on_tool_execution_start(1, "bad", "write_file", {})
	effect.on_tool_execution_end(1, "bad", "write_file", AgentToolResult.error("failed"))
	assert(int(effect.tool_gates["bad"]["state"]) == QuantumCircuit.GateState.FAILED)
	assert(float(effect.active_wire["decoherence"]) == 1.0)
	effect.free()
	pass


func final_answer_starts_collapse_test() -> void:
	var effect := QuantumCircuit.new()
	effect.on_agent_end(1, "")
	assert(effect.completing)
	assert(not effect.ended_with_error)
	effect.free()
	pass


func palette_follows_accent_theme_color_test() -> void:
	var original: Color = ThemeColor.theme_color
	ThemeColor.theme_color = Color(0.18, 0.52, 0.96)
	ThemeColor.refresh_derived_colors()
	assert(QuantumCircuit.circuit_color() == VisualColor.appearance_color(ThemeColor.accent_theme_color()))
	var effect := QuantumCircuit.new()
	effect.refresh_palette()
	assert(effect.circuit_tint == QuantumCircuit.circuit_color())
	assert(effect.phase_tint == QuantumCircuit.phase_color())
	assert(effect.tool_tint == QuantumCircuit.tool_color())
	var first_phase := QuantumCircuit.phase_color()
	var first_tool := QuantumCircuit.tool_color()
	assert(first_phase != QuantumCircuit.circuit_color())
	assert(first_tool != QuantumCircuit.circuit_color())
	ThemeColor.theme_color = Color(0.95, 0.3, 0.12)
	ThemeColor.refresh_derived_colors()
	assert(QuantumCircuit.circuit_color() == VisualColor.appearance_color(ThemeColor.accent_theme_color()))
	assert(QuantumCircuit.phase_color() != first_phase)
	assert(QuantumCircuit.tool_color() != first_tool)
	ThemeColor.theme_color = original
	ThemeColor.refresh_derived_colors()
	effect.free()
	pass


func full_register_replaces_slots_without_reflow_test() -> void:
	var effect := QuantumCircuit.new()
	for index in range(QuantumCircuit.MAX_WIRES):
		effect.on_turn_start(1)
	var stable_second: Dictionary = effect.wires[1]
	var stable_last: Dictionary = effect.wires[QuantumCircuit.MAX_WIRES - 1]
	effect.on_turn_start(1)
	assert(effect.wires.size() == QuantumCircuit.MAX_WIRES)
	assert(int(effect.wires[0]["turn"]) == QuantumCircuit.MAX_WIRES + 1)
	assert(effect.wires[1] == stable_second)
	assert(effect.wires[QuantumCircuit.MAX_WIRES - 1] == stable_last)
	effect.on_turn_start(1)
	assert(int(effect.wires[1]["turn"]) == QuantumCircuit.MAX_WIRES + 2)
	assert(effect.wires[QuantumCircuit.MAX_WIRES - 1] == stable_last)
	effect.free()
	pass


static func reasoning_chunk_boundaries_test() -> void:
	var effect := QuantumCircuit.new()
	for index in range(49):
		effect.on_message_update(1, "x", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.active_wire["gates"].size() == 3)
	var phase := float(effect.active_wire["phase"])
	effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.active_wire["phase"] == phase)
	effect.free()
	pass


static func tool_lifetime_under_load_test() -> void:
	var effect := QuantumCircuit.new()
	effect.on_tool_execution_start(1, "busy", "read_file", {})
	assert(effect.active_wire["signal_kind"] == QuantumCircuit.SignalKind.TOOL)
	effect.on_message_update(1, "x".repeat(2048), OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.active_wire["gates"].size() == QuantumCircuit.MAX_GATES)
	assert(effect.tool_gates.has("busy"))
	var original := effect.active_wire
	effect.on_turn_start(1)
	effect.on_tool_execution_end(1, "busy", "read_file", AgentToolResult.error("failed"))
	assert(original["decoherence"] == 1.0)
	assert(effect.active_wire["decoherence"] == 0.0)
	for index in range(QuantumCircuit.MAX_WIRES - 1):
		effect.on_turn_start(1)
	assert(not effect.tool_gates.has("busy"))
	for index in range(QuantumCircuit.MAX_GATES * 3):
		effect.on_tool_execution_start(1, str(index), "read_file", {})
		effect.on_tool_execution_end(1, str(index), "read_file", AgentToolResult.ok("ok"))
	assert(effect.tool_gates.size() == QuantumCircuit.MAX_GATES)
	assert(effect.active_wire["tool_echoes"].size() == QuantumCircuit.MAX_GATES)
	effect.free()
	pass


static func queued_run_interrupts_collapse_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1100, 620)
	effect.on_tool_execution_start(1, "previous", "read_file", {})
	effect.on_agent_end(1, "error")
	effect._process(0.8)
	assert(effect.collapse > 0.0 and effect.finale.charge > 0.0)
	effect._process(0.65)
	assert(effect.finale.fronts.y > 0.0 and effect.finale.fronts.w > 0.0)
	effect.on_agent_start(2)
	assert(not effect.completing and not effect.ended_with_error)
	assert(effect.collapse == 0.0 and effect.readout_height == 0.0)
	assert(effect.finale.charge == 0.0 and effect.finale.pinch == 0.0 and effect.finale.flash == 0.0)
	assert(effect.finale.fronts.y == 0.0 and effect.finale.fronts.w == 0.0)
	assert(effect.finale.release == 0.0 and effect.finale.settle == 0.0)
	assert(effect.wires.is_empty() and effect.tool_gates.is_empty())
	effect.on_turn_start(2)
	assert(effect.active_wire["turn"] == 1)
	effect.free()
	pass


static func register_geometry_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280.0, 720.0)
	for index in range(4):
		effect.on_turn_start(1)
		effect.on_tool_execution_start(1, str(index), "read_file", {})
	effect._process(5.0)
	assert(effect.wire_spacing() == 72.0)
	assert(is_equal_approx(effect.readout_height, 216.0))
	for index in range(4):
		var y := float(effect.wires[index]["display_y"])
		assert(is_equal_approx(y, 720.0 * 0.53 + (index - 1.5) * 72.0))
		assert(is_equal_approx(effect.lensed_wire_y(1162.0, y, index), y))
	effect.place_tool_orbits()
	assert(not effect.orbit_positions.is_empty())
	for i in range(effect.orbit_positions.size()):
		for j in range(i):
			assert(effect.orbit_positions[i].distance_to(effect.orbit_positions[j]) >= 78.0)
	effect.free()
	pass


static func gate_columns_and_stream_order_test() -> void:
	var small := QuantumCircuit.new()
	var bulk := QuantumCircuit.new()
	for index in range(480):
		small.on_message_update(1, "x", OpenAiClient.STREAM_KIND_REASONING)
	bulk.on_message_update(1, "x".repeat(480), OpenAiClient.STREAM_KIND_REASONING)
	assert(small.gate_serial == bulk.gate_serial)
	for i in range(QuantumCircuit.MAX_GATES):
		var first: Dictionary = small.active_wire["gates"][i]
		var second: Dictionary = bulk.active_wire["gates"][i]
		assert(first["operation"] == second["operation"])
		assert(first["kind"] == second["kind"])
	for viewport_size: Vector2 in [Vector2(320, 220), Vector2(620, 360), Vector2(1280, 720), Vector2(3840, 2160)]:
		small.size = viewport_size
		var slots := small.gate_capacity()
		assert(slots >= 1 and slots <= QuantumCircuit.MAX_GATES)
		var previous := 0.0
		for column in range(slots):
			var x := small.column_x(column, slots)
			assert(x - previous >= QuantumCircuit.GATE_PITCH - 0.01)
			assert(x < viewport_size.x * QuantumCircuit.CENTER.x - small.core_radius())
			previous = x
	small.free()
	bulk.free()
	pass


static func signal_crossfade_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	effect.on_message_update(1, "x", OpenAiClient.STREAM_KIND_REASONING)
	effect._process(1.0)
	var initial: Vector3 = effect.active_wire["mix"]
	assert(initial.x > 0.99)
	effect.on_message_update(1, "x", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(1.0 / 60.0)
	var crossing: Vector3 = effect.active_wire["mix"]
	assert(crossing.x > 0.0 and crossing.y > 0.0)
	effect._process(1.0)
	var settled: Vector3 = effect.active_wire["mix"]
	assert(settled.y > 0.99)
	effect.free()
	pass


static func running_tool_keeps_orbit_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(320.0, 220.0)
	effect.on_tool_execution_start(1, "current", "test", {})
	for i in range(6):
		effect.on_tool_execution_start(1, str(i), "read_file", {})
		effect.on_tool_execution_end(1, str(i), "read_file", AgentToolResult.ok("ok"))
	effect.place_tool_orbits()
	assert(effect.orbit_gates.front()["id"] == "current")
	assert(effect.orbit_gates.size() <= 2)
	effect.free()
	pass


static func new_lane_clears_previous_gates_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	for turn in range(QuantumCircuit.MAX_WIRES):
		effect.on_turn_start(1)
		for frame in range(90):
			effect._process(1.0 / 60.0)
			for i in range(1, effect.wires.size()):
				var gap := float(effect.wires[i]["display_y"]) - float(effect.wires[i - 1]["display_y"])
				assert(gap > 54.0)
	effect.free()
	pass


static func core_current_frame_rate_test() -> void:
	var slow := QuantumCircuit.new()
	var fast := QuantumCircuit.new()
	slow.pulse = 1.0
	fast.pulse = 1.0
	for step in range(30):
		slow.advance_core(1.0 / 30.0)
	for step in range(144):
		fast.advance_core(1.0 / 144.0)
	assert(is_equal_approx(slow.current_speed, fast.current_speed))
	assert(is_equal_approx(slow.current_phase, fast.current_phase))
	assert(is_equal_approx(slow.core_energy, fast.core_energy))
	slow.free()
	fast.free()
	pass


static func core_current_transition_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	effect._process(1.0 / 60.0)
	assert(effect.core_energy > 0.16 and effect.core_energy < 1.0)
	effect._process(1.0)
	var phase := effect.current_phase
	var reasoning_speed := effect.current_speed
	effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.current_phase == phase)
	effect._process(1.0)
	assert(effect.current_phase > phase and effect.current_speed < reasoning_speed)
	effect.on_agent_end(1, "")
	effect._process(QuantumCircuit.COLLAPSE_SECONDS)
	assert(effect.current_speed > 0.0 and effect.current_speed < 0.5)
	effect.free()
	pass


static func packet_path_through_gates_and_hub_test() -> void:
	var effect := QuantumCircuit.new()
	effect.on_turn_start(1)
	for bounds: Vector2 in [Vector2(320, 220), Vector2(620, 360), Vector2(1280, 720), Vector2(3840, 2160)]:
		effect.size = bounds
		var hub := bounds * QuantumCircuit.CENTER
		var y := hub.y - 64.0
		var slots := effect.gate_capacity()
		for column in range(slots):
			var x := effect.column_x(column, slots)
			effect.active_wire["phase"] = inverse_lerp(QuantumCircuit.LEFT, hub.x, x)
			assert(is_equal_approx(effect.packet_position(effect.active_wire, 0), x))
			assert(is_equal_approx(effect.lensed_wire_y(x, y, 0), y))
			assert(is_zero_approx(effect.branch_progress(0, x, 70.0)))
		var bend := effect.bend_start()
		assert(bend > effect.column_x(slots - 1, slots))
		assert(is_equal_approx(effect.lensed_wire_y((bend + hub.x) * 0.5, y, 0), (y + hub.y) * 0.5))
		assert(is_equal_approx(effect.lensed_wire_y(hub.x, y, 0), hub.y))
		effect.active_wire["phase"] = effect.contact_phase()
		assert(is_equal_approx(hub.x - effect.packet_position(effect.active_wire, 0), effect.aperture_radius()))
	effect.free()
	pass


static func packet_impact_across_frame_rates_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	var arrival := QuantumCircuit.PACKET_SECONDS * effect.contact_phase()
	for fps: int in [30, 60, 144]:
		effect.on_agent_start(1)
		effect.on_turn_start(1)
		var steps := ceili(QuantumCircuit.PACKET_SECONDS * fps) + 1
		for frame in range(steps):
			effect._process(1.0 / fps)
			if float(frame + 1) / fps < arrival:
				assert(effect.impact_age == QuantumCircuit.IMPACT_SECONDS)
		var seconds := float(steps) / fps
		assert(is_equal_approx(effect.impact_age, seconds - arrival))
		assert(is_equal_approx(float(effect.active_wire["phase"]), fmod(seconds / QuantumCircuit.PACKET_SECONDS, 1.0)))
	effect.free()
	pass


static func inactive_wire_coasts_through_contact_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	effect.on_turn_start(1)
	effect._process(effect.contact_phase() * QuantumCircuit.PACKET_SECONDS - 0.005)
	effect.on_turn_end(1)
	effect._process(1.0 / 60.0)
	assert(effect.impact_age > 0.0 and effect.impact_age < 1.0 / 60.0)
	effect.on_agent_start(2)
	assert(effect.impact_age == QuantumCircuit.IMPACT_SECONDS)
	effect.on_turn_start(2)
	effect.on_turn_start(2)
	effect._process(1.0)
	var inactive := float(effect.wires[0]["phase"])
	assert(inactive > 0.0 and inactive < float(effect.active_wire["phase"]))
	effect.free()
	pass


static func opening_exposure_test() -> void:
	var state := QuantumCircuit.Opening.new()
	state.sample(0.0)
	assert(state.caption == 0.0 and state.dial == 0.0 and state.field == 0.0 and state.meter == 0.0)
	state.sample(QuantumCircuit.Opening.LAUNCH)
	assert(state.caption > 0.0 and state.dial == 0.0 and state.meter == 0.0)
	state.sample(0.81)
	assert(state.caption == 1.0 and state.dial > state.field and state.field > state.meter)
	state.sample(QuantumCircuit.Opening.DURATION + 1.0)
	assert(state.caption == 1.0 and state.dial == 1.0 and state.field == 1.0 and state.meter == 1.0)
	assert(state.socket_gain(state.seconds) == 1.0)
	pass


static func opening_first_pass_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	for fps: int in [24, 30, 60, 144]:
		effect.on_agent_start(1)
		for lane in QuantumCircuit.MAX_WIRES:
			effect.on_turn_start(1)
		var last := PackedFloat64Array()
		last.resize(QuantumCircuit.MAX_WIRES)
		last.fill(QuantumCircuit.LEFT)
		for frame in range(ceili(QuantumCircuit.Opening.DURATION * fps)):
			effect._process(1.0 / fps)
			for lane in QuantumCircuit.MAX_WIRES:
				var wire := effect.wires[lane]
				var entry := float(wire["entry"])
				var x := effect.packet_position(wire, lane)
				assert(x >= last[lane] and x <= effect.size.x * QuantumCircuit.CENTER.x)
				if entry <= QuantumCircuit.Opening.REFLECTION:
					assert(x == QuantumCircuit.LEFT)
				if entry >= QuantumCircuit.Opening.JOIN:
					assert(is_equal_approx(inverse_lerp(QuantumCircuit.LEFT, effect.size.x * QuantumCircuit.CENTER.x, x), wire["phase"]))
				last[lane] = x
		assert(effect.impact_age == QuantumCircuit.IMPACT_SECONDS)
		assert(is_equal_approx(float(effect.active_wire["phase"]), ceili(QuantumCircuit.Opening.DURATION * fps) / float(fps) / QuantumCircuit.PACKET_SECONDS))
	effect.free()
	pass


static func opening_gate_order_test() -> void:
	var state := QuantumCircuit.Opening.new()
	state.sample(1.5)
	assert(state.gate_progress(-0.01, 1.0) == 0.0)
	assert(is_equal_approx(state.gate_progress(0.47, 1.0), 0.47))
	assert(state.gate_progress(1.0, 1.0) == 1.0)
	assert(state.gate_progress(1.0, -0.01) == 0.0)
	assert(is_equal_approx(state.gate_progress(1.0, QuantumCircuit.Opening.GATE_SECONDS * 0.5), 0.5))
	assert(state.link_gain(QuantumCircuit.Opening.LAUNCH, 0.3) == 0.0)
	assert(state.link_gain(QuantumCircuit.Opening.REFLECTION, 0.3) == 1.0)
	pass


static func opening_split_batch_test() -> void:
	var effect := QuantumCircuit.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	effect._process(3.0)
	# Even a batch larger than the entire register should reveal only new slots.
	effect.on_message_update(1, "x".repeat(1000), OpenAiClient.STREAM_KIND_REASONING)
	var starts: PackedFloat64Array = effect.active_wire["column_starts"]
	assert(starts.size() == QuantumCircuit.MAX_GATES and starts[0] == 0.0)
	for column in range(1, starts.size()):
		assert(is_equal_approx(starts[column], 3.0 + (column - 1) * QuantumCircuit.Opening.COLUMN_DELAY))
	effect._process(QuantumCircuit.Opening.COLUMN_DELAY * 1.5)
	assert(effect.opening.gate_progress(1.0, effect.elapsed - starts[0]) == 1.0)
	var first := effect.opening.gate_progress(1.0, effect.elapsed - starts[1])
	var next := effect.opening.gate_progress(1.0, effect.elapsed - starts[2])
	assert(first > next and next > 0.0 and effect.opening.gate_progress(1.0, effect.elapsed - starts[3]) == 0.0)
	var saved := starts.duplicate()
	effect.on_message_update(1, "y".repeat(600), OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.active_wire["column_starts"] == saved)
	effect.free()
	pass


static func opening_late_and_reused_rows_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(640, 360)
	effect.on_agent_start(1)
	for lane in QuantumCircuit.MAX_WIRES:
		effect.on_turn_start(1)
	effect._process(0.71)
	var entry := float(effect.wires[0]["entry"])
	assert(entry > float(effect.wires[1]["entry"]))
	effect.on_turn_start(1)
	assert(effect.active_wire["entry"] == entry and effect.active_wire["first_pass"])
	effect.on_agent_start(2)
	effect._process(3.0)
	assert(effect.wires.is_empty())
	effect.on_turn_start(2)
	assert(effect.active_wire["entry"] == QuantumCircuit.Opening.LAUNCH)
	effect._process(0.18)
	assert(effect.packet_position(effect.active_wire, 0) == QuantumCircuit.LEFT)
	effect._process(0.40)
	assert(effect.packet_position(effect.active_wire, 0) > QuantumCircuit.LEFT)
	effect._process(2.0)
	assert(not effect.active_wire["first_pass"])
	effect.free()
	pass


static func opening_early_finish_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(320, 220)
	for age: float in [0.0, 0.21, 0.52, 0.92, 1.1, 1.84]:
		effect.on_agent_start(1)
		effect.on_turn_start(1)
		effect.on_message_update(1, "x".repeat(144), OpenAiClient.STREAM_KIND_REASONING)
		effect._process(age)
		effect.on_agent_end(1, "stopped")
		effect._process(0.30)
		assert(effect.opening.handoff == 1.0 and effect.opening.field == 1.0 and effect.opening.meter == 1.0)
		assert(is_equal_approx(effect.finale.seconds, 0.30) and effect.ended_with_error)
		effect._process(QuantumCircuit.Finale.END_TIME)
		assert(effect.finale.glimmer == 0.0 and effect.finale.caption_alpha == 0.0)
		effect.on_agent_start(2)
		assert(effect.opening.seconds == 0.0 and effect.opening.handoff == 0.0 and effect.opening.dial == 0.0)
	effect.free()
	pass


static func synchronized_final_sweep_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	for lane in range(QuantumCircuit.MAX_WIRES):
		effect.on_turn_start(1)
		effect.on_message_update(1, "x".repeat(320), OpenAiClient.STREAM_KIND_REASONING)
	effect._process(1.0)
	effect.on_agent_end(1, "")
	var hub := effect.size * QuantumCircuit.CENTER
	var duration := QuantumCircuit.COLLAPSE_SECONDS * QuantumCircuit.SWEEP_END
	var previous := PackedFloat64Array()
	previous.resize(QuantumCircuit.MAX_WIRES)
	previous.fill(QuantumCircuit.LEFT)
	for step in range(60):
		effect._process(duration / 60.0)
		var lead := hub.x
		for lane in range(QuantumCircuit.MAX_WIRES):
			var x := effect.packet_position(effect.wires[lane], lane)
			assert(x >= previous[lane] and x <= lead + 0.001)
			if step == 30 and lane > 0:
				assert(x < lead)
			previous[lane] = x
			lead = x
		if float(step + 1) / 60.0 < effect.contact_phase():
			assert(effect.impact_age == QuantumCircuit.IMPACT_SECONDS)
	for x in previous:
		assert(is_equal_approx(x, hub.x))
	assert(is_equal_approx(effect.impact_age, duration * (1.0 - effect.contact_phase())))
	effect._process(QuantumCircuit.COLLAPSE_SECONDS - duration)
	for wire in effect.wires:
		assert(is_equal_approx(effect.settled_y(wire, hub.y), hub.y))
	effect.free()
	pass


static func finale_charge_and_release_test() -> void:
	var timeline := QuantumCircuit.Finale.new()
	var burst := QuantumCircuit.Finale.BURST_TIME
	timeline.sample(QuantumCircuit.Finale.SWEEP_SECONDS)
	assert(timeline.charge > 0.7 and timeline.pinch < 0.1)
	assert(timeline.flash == 0.0 and timeline.fronts.y == 0.0)
	timeline.sample(burst - 0.04)
	assert(timeline.charge > 0.99 and timeline.pinch > 0.99)
	assert(timeline.flash == 0.0 and timeline.settle == 0.0)
	timeline.sample(burst + 0.04)
	assert(timeline.flash > 0.9 and timeline.fronts.y > 0.0)
	assert(timeline.fronts.w == 0.0 and timeline.release == 0.0)
	timeline.sample(burst + 0.27)
	assert(timeline.pinch == 0.0 and timeline.charge == 0.0)
	assert(timeline.fronts.y > 0.0 and timeline.fronts.w > 0.0)
	assert(timeline.fronts.x > timeline.fronts.z and timeline.fronts.z > 0.0)
	assert(timeline.release > 0.0 and timeline.release < 1.0)
	timeline.sample(burst + QuantumCircuit.Finale.READOUT_TIME)
	assert(is_equal_approx(timeline.release, 1.0))
	assert(timeline.fronts.w > 0.0)
	pass


static func finale_frame_rate_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	for fps: int in [24, 30, 60, 144]:
		effect.on_agent_start(1)
		for lane in range(QuantumCircuit.MAX_WIRES):
			effect.on_turn_start(1)
		effect.on_agent_end(1, "")
		var state := effect.finale
		var peak := 0.0
		var previous := state.fronts
		var previous_release := 0.0
		var previous_capture := 0.0
		var previous_reflection := 0.0
		var hub := effect.size.x * QuantumCircuit.CENTER.x
		var source := effect.measurement_point().x - QuantumCircuit.SOCKET_RADIUS
		var previous_x := source
		var previous_motion := 0.0
		for frame in range(ceili(QuantumCircuit.COLLAPSE_SECONDS * fps)):
			effect._process(1.0 / fps)
			if state.age < 0.0:
				assert(state.flash == 0.0 and state.fronts.y == 0.0 and state.fronts.w == 0.0)
			if state.fronts.w > 0.0:
				assert(state.fronts.x > state.fronts.z)
			assert(state.fronts.x >= previous.x and state.fronts.z >= previous.z)
			assert(state.release >= previous_release)
			assert(state.capture >= previous_capture and state.reflection >= previous_reflection)
			var x := state.return_x(source, hub, effect.aperture_radius(), QuantumCircuit.LEFT)
			assert(x <= previous_x + 0.001 and x >= QuantumCircuit.LEFT)
			assert(state.motion_time >= previous_motion - 0.000001)
			assert(state.motion_time - previous_motion <= 1.0 / fps + 0.000001)
			previous_motion = state.motion_time
			previous_x = x
			if state.contact_age < 0.0:
				assert(state.afterglow == 0.0 and state.capture == 0.0)
			if state.lock_age < 0.0:
				assert(state.reveal == 0.0 and state.reflection_gain == 0.0)
			if state.reveal > 0.0:
				assert(state.release == 1.0 and state.capture == 1.0)
			previous_capture = state.capture
			previous_reflection = state.reflection
			previous = state.fronts
			previous_release = state.release
			peak = maxf(peak, state.flash)
		assert(peak > 0.75)
		assert(is_equal_approx(previous_x, QuantumCircuit.LEFT) and state.quiet == 1.0)
		assert(state.release == 1.0 and state.settle == 1.0)
		assert(state.reveal == 1.0 and state.afterglow == 0.0 and state.reflection_gain == 0.0)
		assert(state.flash == 0.0 and state.fronts.y == 0.0 and state.fronts.w == 0.0)
	effect.free()
	pass


static func finale_skipped_frames_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(640, 360)
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_agent_end(1, "interrupted")
	effect._process(QuantumCircuit.COLLAPSE_SECONDS + 1.0)
	var state := effect.finale
	assert(effect.ended_with_error and effect.collapse == 1.0)
	assert(state.charge == 0.0 and state.pinch == 0.0 and state.flash == 0.0)
	assert(state.fronts.y == 0.0 and state.fronts.w == 0.0)
	assert(state.release == 1.0 and state.settle == 1.0)
	assert(state.capture == 1.0 and state.reveal == 1.0)
	assert(state.reflection_gain == 0.0 and state.afterglow == 0.0)
	assert(state.seconds == QuantumCircuit.Finale.END_TIME and state.contraction == 1.0 and state.glimmer == 0.0)
	assert(state.instrument_alpha == 0.0 and state.glass_alpha == 0.0 and state.caption_alpha == 0.0)
	effect.free()
	pass


static func measurement_flight_and_capture_test() -> void:
	var state := QuantumCircuit.Finale.new()
	var hit := QuantumCircuit.Finale.BURST_TIME + QuantumCircuit.Finale.READOUT_TIME
	state.sample(hit - QuantumCircuit.Finale.FLIGHT_SECONDS * 0.5)
	assert(state.release > 0.0 and state.release < 0.5)
	assert(state.capture == 0.0 and state.reveal == 0.0)
	state.sample(hit - 0.01)
	assert(state.release > 0.9 and state.release < 1.0)
	assert(state.afterglow == 0.0)
	state.sample(hit + QuantumCircuit.Finale.LOCK_DELAY * 0.5)
	assert(state.release == 1.0 and is_equal_approx(state.capture, 0.5))
	assert(state.afterglow > 0.8 and state.reveal == 0.0)
	assert(state.reflection == 0.0 and state.tick_response(0.0) == 0.0)
	state.sample(hit + QuantumCircuit.Finale.LOCK_DELAY + 0.06)
	assert(state.capture == 1.0 and state.reveal > 0.0 and state.reveal < 1.0)
	assert(state.reflection_gain > 0.8 and state.reflection > 0.0)
	pass


static func measurement_ruler_and_afterglow_test() -> void:
	var state := QuantumCircuit.Finale.new()
	var lock := QuantumCircuit.Finale.BURST_TIME + QuantumCircuit.Finale.READOUT_TIME + QuantumCircuit.Finale.LOCK_DELAY
	var peak := lock + QuantumCircuit.Finale.TICK_RISE
	state.sample(peak)
	var first := state.afterglow
	assert(state.tick_response(0.0) > 0.99 and state.tick_response(0.5) == 0.0)
	state.sample(peak + QuantumCircuit.Finale.SCAN_SECONDS * 0.5)
	assert(state.tick_response(0.5) > 0.99 and state.tick_response(1.0) == 0.0)
	assert(state.afterglow < first and state.reveal == 1.0)
	state.sample(peak + QuantumCircuit.Finale.SCAN_SECONDS)
	assert(state.tick_response(0.0) == 0.0 and state.tick_response(1.0) > 0.99)
	state.sample(QuantumCircuit.COLLAPSE_SECONDS)
	assert(state.tick_response(1.0) == 0.0 and state.afterglow == 0.0)
	assert(state.reflection == 1.0 and state.reflection_gain == 0.0)
	assert(state.reveal == 1.0 and state.settle == 1.0)
	pass


static func measurement_interruption_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_agent_end(1, "error")
	effect._process(QuantumCircuit.Finale.BURST_TIME + QuantumCircuit.Finale.READOUT_TIME + QuantumCircuit.Finale.LOCK_DELAY + 0.11)
	var state := effect.finale
	assert(effect.ended_with_error and state.reveal == 1.0 and state.reflection_gain > 0.0)
	effect.on_agent_start(2)
	effect._process(0.5)
	assert(not effect.ended_with_error and not effect.completing)
	assert(state.capture == 0.0 and state.reveal == 0.0 and state.afterglow == 0.0)
	assert(state.reflection == 0.0 and state.reflection_gain == 0.0)
	assert(state.tick_response(0.0) == 0.0)
	effect.free()
	pass


static func measurement_clearance_test() -> void:
	var effect := QuantumCircuit.new()
	for bounds: Vector2 in [Vector2(320, 220), Vector2(499, 270), Vector2(500, 270), Vector2(680, 420), Vector2(1280, 720), Vector2(3840, 2160)]:
		effect.size = bounds
		var hub := bounds * QuantumCircuit.CENTER
		var meter := effect.measurement_point()
		assert(is_equal_approx(hub.y, meter.y))
		assert(meter.x - QuantumCircuit.SOCKET_RADIUS > hub.x + effect.aperture_radius())
		assert(meter.x + QuantumCircuit.SOCKET_RADIUS < bounds.x)
	effect.free()
	pass


static func echo_glass_and_wire_alignment_test() -> void:
	var effect := QuantumCircuit.new()
	var state := effect.finale
	var lock := QuantumCircuit.Finale.LOCK_TIME
	var entry := lock + QuantumCircuit.Finale.RETURN_TO_IRIS
	var exit_time := lock + QuantumCircuit.Finale.BUS_START
	for bounds: Vector2 in [Vector2(320, 220), Vector2(499, 270), Vector2(500, 270), Vector2(1280, 720), Vector2(3840, 2160)]:
		effect.size = bounds
		var source := effect.measurement_point().x - QuantumCircuit.SOCKET_RADIUS
		var hub := bounds.x * QuantumCircuit.CENTER.x
		var iris := effect.aperture_radius()
		var left := QuantumCircuit.LEFT
		state.sample(lock)
		assert(is_equal_approx(state.return_x(source, hub, iris, left), source))
		state.sample(entry)
		assert(is_equal_approx(state.return_x(source, hub, iris, left), hub + iris))
		state.sample((entry + exit_time) * 0.5)
		assert(is_equal_approx(state.return_x(source, hub, iris, left), hub))
		assert(is_equal_approx(state.iris_pass, 0.5) and state.bus_phase == 0.0)
		state.sample(exit_time)
		assert(is_equal_approx(state.return_x(source, hub, iris, left), hub - iris))
		for radius: float in [18.0, 30.0, 34.0]:
			var lead := QuantumCircuit.Finale.rim_lead(radius, hub - iris - left)
			state.sample(QuantumCircuit.Finale.ARRIVAL - lead)
			assert(is_equal_approx(state.return_x(source, hub, iris, left), left + radius))
		var slots := effect.gate_capacity()
		for column in slots:
			# The shader inverts the same trajectory to age each ghost independently.
			var x := effect.column_x(column, slots)
			var phase := acos(2.0 * (x - left) / (hub - iris - left) - 1.0) / PI
			state.sample(exit_time + phase * QuantumCircuit.Finale.BUS_SECONDS)
			assert(is_equal_approx(state.return_x(source, hub, iris, left), x))
	effect.free()
	pass


static func echo_braking_and_hold_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.on_agent_end(1, "")
	var state := effect.finale
	effect._process(QuantumCircuit.Finale.LOCK_TIME + QuantumCircuit.Finale.BUS_START)
	var first := effect.elapsed
	effect._process(QuantumCircuit.Finale.BUS_SECONDS * 0.5)
	var middle := effect.elapsed
	assert(is_equal_approx(state.quiet, 0.5))
	effect._process(QuantumCircuit.Finale.BUS_SECONDS * 0.5)
	var last := effect.elapsed
	var angle := effect.current_phase
	assert(middle - first > last - middle and last > middle)
	assert(is_equal_approx(last - first, QuantumCircuit.Finale.BUS_SECONDS * 0.5))
	effect._process(0.24)
	assert(effect.collapse < 1.0 and state.reflection_gain == 0.0 and state.reveal == 1.0)
	assert(is_equal_approx(effect.elapsed, last) and is_equal_approx(effect.current_phase, angle))
	effect._process(1.0)
	assert(state.quiet == 1.0 and is_equal_approx(effect.current_phase, angle))
	effect.on_agent_start(2)
	effect._process(0.1)
	assert(state.bus_phase == 0.0 and state.iris_pass == 0.0 and state.quiet == 0.0)
	assert(effect.elapsed > last and effect.current_phase > angle)
	effect.free()
	pass


static func afterglow_focus_and_fade_test() -> void:
	var effect := QuantumCircuit.new()
	var state := effect.finale
	var arrival := QuantumCircuit.Finale.ARRIVAL
	var duration := QuantumCircuit.Finale.FOCUS_DELAY
	state.sample(arrival)
	assert(state.quiet == 1.0 and state.contraction == 0.0 and state.glimmer == 0.0)
	assert(state.instrument_alpha == 1.0 and state.glass_alpha == 1.0 and state.caption_alpha == 1.0)
	state.sample(arrival + duration * 0.5)
	assert(state.contraction > 0.0 and state.contraction < 0.5 and state.glimmer == 0.0)
	state.sample(arrival + duration)
	assert(is_equal_approx(state.contraction, 1.0) and state.glimmer > 0.8)
	assert(state.instrument_alpha < state.glass_alpha and state.glass_alpha < state.caption_alpha)
	assert(state.seconds < QuantumCircuit.COLLAPSE_SECONDS)
	assert(is_equal_approx(QuantumCircuit.COLLAPSE_SECONDS + effect.fade_out_seconds(), QuantumCircuit.Finale.END_TIME))
	effect.free()
	pass


static func afterglow_frame_rate_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(1280, 720)
	var state := effect.finale
	for fps: int in [24, 30, 60, 144]:
		effect.on_agent_start(1)
		effect.on_turn_start(1)
		effect.on_agent_end(1, "")
		effect._process(QuantumCircuit.Finale.ARRIVAL)
		var still := effect.elapsed
		var peak := 0.0
		var point_only := 0
		for frame in range(ceili((QuantumCircuit.Finale.END_TIME - state.seconds) * fps) + 1):
			var previous := Vector3(state.instrument_alpha, state.glass_alpha, state.caption_alpha)
			var contraction := state.contraction
			var light := state.glimmer
			effect._process(1.0 / fps)
			assert(is_equal_approx(effect.elapsed, still) and state.contraction >= contraction)
			assert(state.instrument_alpha <= previous.x and state.glass_alpha <= previous.y and state.caption_alpha <= previous.z)
			assert(state.instrument_alpha <= state.glass_alpha and state.glass_alpha <= state.caption_alpha)
			if effect.collapse >= 1.0:
				assert(state.contraction == 1.0 and state.glimmer <= light)
			if state.caption_alpha == 0.0 and state.glimmer > 0.0:
				point_only += 1
			peak = maxf(peak, state.glimmer)
		assert(peak > 0.94 and point_only > fps / 4.0)
		assert(state.glimmer == 0.0 and state.caption_alpha == 0.0)
	effect.free()
	pass


static func afterglow_interruption_test() -> void:
	var effect := QuantumCircuit.new()
	effect.size = Vector2(320, 220)
	var state := effect.finale
	for time: float in [QuantumCircuit.Finale.ARRIVAL + 0.17, QuantumCircuit.COLLAPSE_SECONDS + 0.21]:
		effect.on_turn_start(1)
		effect.on_agent_end(1, "error")
		effect._process(time)
		assert(state.contraction > 0.0 and state.instrument_alpha < 1.0 and state.glass_alpha < 1.0)
		effect.on_agent_start(2)
		assert(not effect.completing and not effect.ended_with_error)
		assert(state.contraction == 0.0 and state.glimmer == 0.0 and state.arrival_age < 0.0)
		assert(state.instrument_alpha == 1.0 and state.glass_alpha == 1.0 and state.caption_alpha == 1.0)
	effect.free()
	pass
