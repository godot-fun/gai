extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.TOOL_CONSTELLATION)
	assert(effect != null)
	effect.free()
	pass


static func planet_material_mapping_test() -> void:
	var cases := {
		"read": ToolConstellation.ToolFamily.READ,
		"write": ToolConstellation.ToolFamily.WRITE,
		"edit": ToolConstellation.ToolFamily.EDIT,
		"grep": ToolConstellation.ToolFamily.SEARCH,
		"exec_command": ToolConstellation.ToolFamily.SHELL,
		"web_search": ToolConstellation.ToolFamily.WEB,
		"web_fetch": ToolConstellation.ToolFamily.FETCH,
		"read_image": ToolConstellation.ToolFamily.IMAGE,
		"audio_speech": ToolConstellation.ToolFamily.AUDIO,
		"unknown": ToolConstellation.ToolFamily.GENERIC,
	}
	for tool: String in cases:
		assert(ToolConstellation.make_node("id", tool, {}, 0).family == cases[tool])
	pass


func tool_energy_and_return_test() -> void:
	var effect := ToolConstellation.new()
	effect.visible = true
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "live", "read", {})
	effect.advance_animation(0.14)
	assert(is_equal_approx(effect.charge_strength(), 1.0))
	assert(effect.emission_progress() < 0.01)
	effect.advance_animation(0.18)
	assert(is_zero_approx(effect.charge_strength()))
	assert(is_equal_approx(effect.launch_kick(), 1.0))
	assert(effect.emission_progress() > 0.0 and effect.emission_progress() < 1.0)
	effect.advance_animation(0.28)
	assert(effect.impact_phase() > 0.0 and effect.impact_phase() < 1.0)
	assert(is_equal_approx(effect.comet_progress(effect.nodes[0]), 1.0))
	assert(is_equal_approx(effect.tool_focus(), 1.0))
	var point := effect.node_world(0)
	assert(ToolConstellation.flight_point(point, 0.0, true).is_zero_approx())
	assert(ToolConstellation.flight_point(point, 1.0, true).is_equal_approx(point))
	var mid := ToolConstellation.flight_point(point, 0.5)
	assert(mid.distance_to(ToolConstellation.flight_point(point, 0.5, true)) > 0.1)
	effect.on_tool_execution_end(1, "live", "read", AgentToolResult.ok("done"))
	effect.advance_tool_queue(ToolConstellation.MIN_TOOL_PLAY_SECONDS)
	effect.advance_animation(0.31)
	var light := effect.comet_light()
	var position := Vector3(light.x, light.y, light.z)
	assert(light.w > 0.95)
	assert(position.is_equal_approx(ToolConstellation.flight_point(effect.node_world(0), 1.0 - effect.nodes[0].settle, true)))
	effect.advance_animation(0.32)
	assert(effect.absorb_flash > 0.95)
	effect.advance_animation(0.15)
	assert(effect.comet_light().is_zero_approx())
	effect.free()
	pass


static func whale_eclipse_and_glide_test() -> void:
	var motion := ToolConstellation.WhaleMotion.new()
	motion.reset(1)
	var crossing := ToolConstellation.WhaleMotion.ECLIPSE_TIME
	var transit := motion.sample(crossing, 0.0, Basis.IDENTITY)
	assert(transit.z > 0.9 and Vector2(transit.x, transit.y).length() < 0.01)
	assert(motion.sample(crossing, 1.0, Basis.IDENTITY).is_zero_approx())
	var next_lap := crossing + ToolConstellation.WhaleMotion.ECLIPSE_PERIOD * 0.5
	assert(motion.sample(next_lap, 0.0, Basis.IDENTITY).z < -0.7)
	var step := 1.0 / 30.0
	for i in 720:
		var previous := motion.heading
		motion.advance(step, Vector3.ZERO, 0.0, 0.0, 0.0)
		motion.steer(step, 0.0, 0.0, Basis.IDENTITY)
		if i > 60:
			assert(motion.heading.is_normalized())
			assert(previous.angle_to(motion.heading) < deg_to_rad(4.6))
	var rest := motion.stroke
	motion.advance(step, Vector3.ZERO, 0.0, 0.0, 0.0)
	assert(motion.stroke - rest < step * 0.6)
	motion.advance(step, Vector3.RIGHT, 1.0, 0.0, 0.0)
	assert(is_zero_approx(motion.idle) and motion.interest.x > 0.0)
	motion.reset(2)
	assert(is_zero_approx(motion.clock) and is_zero_approx(motion.surge))
	assert(motion.heading.is_zero_approx() and motion.interest.is_zero_approx())
	pass


static func shared_visual_status_translations_test() -> void:
	var original := TranslationServer.get_locale()
	for language: String in I18nHelper.LOCALE_PATHS:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		var translation := I18n.create_translation(data)
		TranslationServer.add_translation(translation)
		TranslationServer.set_locale(data.locale)
		var hole := SemanticBlackHole.new()
		hole.tool_status_label = Label.new()
		hole.on_tool_execution_end(1, "call", ReadTool.NAME, AgentToolResult.ok("ok"))
		var labels := {
			"awaiting_tokens": I18n.t(ToolVisualDisplay.AWAITING_TOKENS),
			"connecting": CyberCommandDeck.pod_status(CyberCommandDeck.PodState.CONNECTING),
			"executing": I18n.t(ToolVisualDisplay.EXECUTING),
			"returning": hole.tool_status_label.text,
			"result_ready": I18n.t(ToolVisualDisplay.RESULT_READY),
			"clean_slate": I18n.t(ToolVisualDisplay.CLEAN_SLATE),
			"ok": I18n.t(ToolVisualDisplay.SUCCESS),
			"error": ContextMemoryRiver.label_for_type(ContextMemoryRiver.StreamType.ERROR),
			"task_complete": I18n.t(Cat3D.Bubble.LABELS[Cat3D.Mood.CELEBRATE]),
		}
		hole.tool_status_label.free()
		hole.free()
		var deck := CyberCommandDeck.new()
		deck.on_agent_start(1)
		labels["system_online"] = deck.core_status()
		deck.on_message_update(1, "plan", OpenAiClient.STREAM_KIND_REASONING)
		labels["radar_analysis"] = deck.core_status()
		deck.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
		labels["synthesizing"] = deck.core_status()
		deck.phase = CyberCommandDeck.DeckPhase.ENDING
		labels["mission_complete"] = deck.core_status()
		deck.outcome = CyberCommandDeck.PodState.FAILED
		labels["task_failed"] = deck.core_status()
		deck.free()
		TranslationServer.remove_translation(translation)
		TranslationServer.set_locale(original)
		for key: String in labels:
			var expected := data.data.get("agent.visuals.status." + key, "") as String
			assert(not expected.is_empty() and labels[key] == expected, "%s in %s" % [key, language])
	pass


static func shared_visual_tool_translations_test() -> void:
	var original := TranslationServer.get_locale()
	var valid := true
	for language: String in [I18n.ZH, I18n.EN]:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		var translation := I18n.create_translation(data)
		TranslationServer.add_translation(translation)
		TranslationServer.set_locale(data.locale)
		var generic := data.data["agent.visuals.tool"]
		valid = valid and ToolVisualDisplay.upper_name("") == generic and ToolVisualDisplay.title_name("  ") == generic
		valid = valid and ToolVisualDisplay.gate_name("") == generic and ToolVisualDisplay.glyph("") == "TO"
		valid = valid and ContextMemoryRiver.label_for_type(ContextMemoryRiver.StreamType.WEB) == generic
		var river := ContextMemoryRiver.new()
		river.on_chat_entry_add(1, ChatEntry.new(ChatEntry.KIND_EXPLORER_TOOL, GrepTool.NAME))
		river.on_chat_entry_add(1, ChatEntry.new(ChatEntry.KIND_WEB_TOOL, WebFetchTool.NAME))
		river.on_chat_entry_add(1, ChatEntry.new(ChatEntry.KIND_WEB_RESULT))
		valid = valid and river.items.size() == 3 and river.items[0].label == data.data["agent.visuals.tools.grep"]
		valid = valid and river.items[1].label == data.data["agent.visuals.tools.web_fetch"] and river.items[2].label == data.data["agent.visuals.result"]
		river.free()
		var statuses := {
			"running": [CyberCommandDeck.PodState.EXECUTING, Orrery.Tag.TOOL],
			"complete": [CyberCommandDeck.PodState.COMPLETE, Orrery.Tag.OK],
			"failed": [CyberCommandDeck.PodState.FAILED, Orrery.Tag.FAIL],
			"stopped": [CyberCommandDeck.PodState.STOPPED, Orrery.Tag.STOPPED],
		}
		for key: String in statuses:
			var status := data.data.get("agent.visuals.status." + key, "") as String
			valid = valid and not status.is_empty() and CyberCommandDeck.pod_status(statuses[key][0]) == status
			valid = valid and Orrery.tag_text(statuses[key][1]) == status.to_upper()
		for tool: String in ToolVisualDisplay.BUILT_INS:
			var expected := data.data.get("agent.visuals.tools." + tool, "") as String
			valid = valid and not expected.is_empty() and ToolVisualDisplay.title_name(tool) == expected
			valid = valid and ToolVisualDisplay.upper_name(tool) == expected
			valid = valid and CyberCommandDeck.DeckToolInfo.new(tool, {}).label("") == expected
			if language == I18n.ZH:
				valid = valid and ToolVisualDisplay.gate_name(tool) == expected
		valid = valid and ToolVisualDisplay.title_name("limit") == "Limit"
		valid = valid and ToolVisualDisplay.upper_name("mcp__demo__read") == "MCP DEMO READ"
		valid = valid and ToolVisualDisplay.glyph(ReadTool.NAME) == "R"
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original)
	assert(valid)
	pass


static func node_and_labels_test() -> void:
	var node := ToolConstellation.make_node("call-1", "web_search", {"query": "Godot"}, 0)
	assert(node.id == "call-1")
	assert(node.orbit == 0.0)
	assert(node.family == ToolConstellation.ToolFamily.WEB)
	assert(ToolVisualDisplay.title_name(WebSearchTool.NAME) == "Web Search")
	assert(ToolVisualDisplay.glyph(ReadTool.NAME) == "R")
	assert(ToolVisualDisplay.glyph(WriteTool.NAME) == "W")
	assert(ToolVisualDisplay.glyph(EditTool.NAME) == "E")
	assert(ToolVisualDisplay.glyph(BashTool.NAME) == ">_")
	assert(ToolVisualDisplay.glyph(BashProcessTool.NAME) == "BP")
	assert(ToolVisualDisplay.glyph(BrowserOpenTool.NAME) == "BO")
	assert(ToolVisualDisplay.glyph(BrowserObserveTool.NAME) == "BV")
	assert(ToolVisualDisplay.glyph(BrowserActTool.NAME) == "BA")
	assert(ToolVisualDisplay.glyph(ReadImageTool.NAME) == "IM")
	assert(ToolVisualDisplay.glyph(DeleteTool.NAME) == "X")
	assert(ToolVisualDisplay.glyph(GrepTool.NAME) == "?")
	assert(ToolVisualDisplay.glyph(GlobTool.NAME) == "*")
	assert(ToolVisualDisplay.glyph(ListDirTool.NAME) == "/")
	assert(ToolVisualDisplay.glyph(WebFetchTool.NAME) == "@")
	assert(ToolVisualDisplay.glyph(WebSearchTool.NAME) == "#")
	assert(ToolVisualDisplay.glyph_emoji(ReadTool.NAME) == "📚")
	assert(ToolVisualDisplay.glyph_emoji(WriteTool.NAME) == "🖊️")
	assert(ToolVisualDisplay.glyph_emoji(EditTool.NAME) == "✂️")
	assert(ToolVisualDisplay.glyph_emoji(BashTool.NAME) == "🐚")
	assert(ToolVisualDisplay.glyph_emoji(BashProcessTool.NAME) == "⏳")
	assert(ToolVisualDisplay.glyph_emoji(BrowserOpenTool.NAME) == "🌍")
	assert(ToolVisualDisplay.glyph_emoji(BrowserObserveTool.NAME) == "👁️")
	assert(ToolVisualDisplay.glyph_emoji(BrowserActTool.NAME) == "🖱️")
	assert(ToolVisualDisplay.glyph_emoji(ReadImageTool.NAME) == "📸")
	assert(ToolVisualDisplay.glyph_emoji(DeleteTool.NAME) == "❌")
	assert(ToolVisualDisplay.glyph_emoji(GrepTool.NAME) == "🕵️")
	assert(ToolVisualDisplay.glyph_emoji(GlobTool.NAME) == "⭐")
	assert(ToolVisualDisplay.glyph_emoji(ListDirTool.NAME) == "📂")
	assert(ToolVisualDisplay.glyph_emoji(WebFetchTool.NAME) == "📡")
	assert(ToolVisualDisplay.glyph_emoji(WebSearchTool.NAME) == "🌐")
	assert(ToolVisualDisplay.glyph_emoji("unknown_tool") == "🤖")
	assert(ToolVisualDisplay.glyph("unknown_tool") == "UN")
	assert(ToolVisualDisplay.title_name(SimulateAgent.MCP_FIXTURE_NAME) == "Mcp Demo Echo")
	assert(ToolVisualDisplay.glyph(SimulateAgent.MCP_FIXTURE_NAME) == "MC")
	assert(ToolVisualDisplay.glyph_emoji(SimulateAgent.MCP_FIXTURE_NAME) == "🔌")
	pass


func message_pulse_and_tool_failure_test() -> void:
	var effect := ToolConstellation.new()
	effect.on_message_update(1, "message", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.core_pulse > 0.0)
	effect.on_tool_execution_start(1, "shell-1", "exec_command", {"cmd": "godot --headless"})
	assert(effect.nodes[0].state == ToolConstellation.ExecutionState.RUNNING)
	effect.on_tool_execution_end(1, "shell-1", "exec_command", AgentToolResult.error("failed"))
	effect.advance_tool_queue(ToolConstellation.MIN_TOOL_PLAY_SECONDS)
	assert(effect.error_pulse > 0.0)
	assert(effect.nodes[0].state == ToolConstellation.ExecutionState.FAILED)
	effect.free()
	pass


func lifecycle_test() -> void:
	var effect := ToolConstellation.new()
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "read-1", "read", {"path": "res://file.gd"})
	assert(effect.nodes.size() == 1)
	assert(effect.active_calls.has("read-1"))
	effect.on_tool_execution_end(1, "read-1", "read", AgentToolResult.ok("done"))
	effect.advance_tool_queue(ToolConstellation.MIN_TOOL_PLAY_SECONDS)
	assert(effect.nodes[0].state == ToolConstellation.ExecutionState.SUCCESS)
	assert(not effect.active_calls.has("read-1"))
	effect.free()
	pass


func fast_tools_play_in_order_test() -> void:
	var effect := ToolConstellation.new()
	effect.on_tool_execution_start(1, "first", "read", {})
	effect.on_tool_execution_start(1, "second", "write", {})
	effect.on_tool_execution_end(1, "first", "read", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "second", "write", AgentToolResult.ok("done"))
	assert(effect.nodes.size() == 1)
	assert(effect.pending_calls.size() == 1)
	effect.advance_tool_queue(ToolConstellation.MIN_TOOL_PLAY_SECONDS)
	assert(effect.nodes[0].state == ToolConstellation.ExecutionState.SUCCESS)
	assert(effect.nodes.size() == 1)
	effect.advance_tool_queue(ToolConstellation.RESULT_HOLD_SECONDS)
	assert(effect.nodes.size() == 2)
	assert(effect.nodes[1].state == ToolConstellation.ExecutionState.RUNNING)
	effect.advance_tool_queue(ToolConstellation.MIN_TOOL_PLAY_SECONDS)
	assert(effect.nodes[1].state == ToolConstellation.ExecutionState.SUCCESS)
	effect.free()
	pass


func field_spread_expands_then_collapses_test() -> void:
	var effect := ToolConstellation.new()
	effect.visible = true
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.field_spread, 0.0))
	effect._process(ToolConstellation.RING_EXPAND_SECONDS * 0.5)
	assert(effect.field_spread > 0.4 and effect.field_spread < 0.7)
	effect._process(ToolConstellation.RING_EXPAND_SECONDS)
	assert(is_equal_approx(effect.field_spread, 1.0))
	effect.completing = true
	effect.completion = 0.0
	effect._process(ToolConstellation.COMPLETE_SECONDS * 0.5)
	assert(effect.field_spread > 0.4 and effect.field_spread < 0.7)
	effect._process(ToolConstellation.COMPLETE_SECONDS)
	assert(is_equal_approx(effect.field_spread, 0.0))
	effect.free()
	pass


func rings_expand_one_layer_at_a_time_test() -> void:
	var effect := ToolConstellation.new()
	# Mid expand: an inner ring should already be open while an outer ring is still closed.
	effect.field_spread = 0.28
	effect.completing = false
	assert(effect.layer_spread(1, ToolConstellation.RING_LAYER_COUNT) > 0.85)
	assert(effect.layer_spread(ToolConstellation.RING_LAYER_COUNT, ToolConstellation.RING_LAYER_COUNT) < 0.05)
	# Mid collapse: the outer ring retracts before the inner ring.
	effect.completing = true
	effect.field_spread = 0.72
	assert(effect.layer_spread(ToolConstellation.RING_LAYER_COUNT, ToolConstellation.RING_LAYER_COUNT) < 0.2)
	assert(effect.layer_spread(1, ToolConstellation.RING_LAYER_COUNT) > 0.85)
	effect.free()
	pass


func tool_nodes_retract_with_their_orbits_test() -> void:
	var effect := ToolConstellation.new()
	effect.size = Vector2(1200.0, 800.0)
	effect.nodes.append(ToolConstellation.make_node("read-1", "read", {}, 0))
	effect.nodes[0].orbit = 2.0
	var center := effect.field_center()
	var expanded_distance := effect.node_position(0, 1, center).distance_to(center)
	effect.completing = true
	effect.field_spread = 0.4
	var retracting_distance := effect.node_position(0, 1, center).distance_to(center)
	effect.field_spread = 0.0
	var collapsed_distance := effect.node_position(0, 1, center).distance_to(center)
	assert(retracting_distance < expanded_distance)
	assert(is_zero_approx(collapsed_distance))
	effect.free()
	pass


func responsive_composition_scale_test() -> void:
	var effect := ToolConstellation.new()
	effect.size = Vector2(640.0, 480.0)
	assert(is_equal_approx(effect.display_scale(), ToolConstellation.MIN_DISPLAY_SCALE))
	assert(effect.field_half() == effect.size * 0.5)
	var compact_inner := effect.orbit_radius(0.0)
	effect.size = Vector2(2048.0, 1200.0)
	assert(is_equal_approx(effect.display_scale(), ToolConstellation.MAX_DISPLAY_SCALE))
	assert(effect.field_half() == effect.size * 0.5)
	assert(effect.orbit_radius(0.0) > compact_inner)
	var node := ToolConstellation.make_node("web", "web_search", {}, 0)
	effect.size = Vector2(1920, 1080)
	var radius := effect.beacon_radius(node, 0.5)
	effect.size = Vector2(3840, 2160)
	assert(is_equal_approx(effect.beacon_radius(node, 0.5), radius * 2.0))
	effect.free()
	pass


func full_constellation_replaces_oldest_slot_test() -> void:
	var effect := ToolConstellation.new()
	for index in range(ToolConstellation.MAX_NODES):
		var call_id := "call-%d" % index
		effect.on_tool_execution_start(1, call_id, "read", {})
		effect.on_tool_execution_end(1, call_id, "read", AgentToolResult.ok("done"))
		effect.advance_tool_queue(ToolConstellation.MIN_TOOL_PLAY_SECONDS)
		effect.advance_tool_queue(ToolConstellation.RESULT_HOLD_SECONDS)
	assert(effect.nodes.size() == ToolConstellation.MAX_NODES)
	var preserved_id := effect.nodes[1].id
	effect.on_tool_execution_start(1, "call-new", "write", {})
	assert(effect.nodes.size() == ToolConstellation.MAX_NODES)
	assert(effect.nodes[0].id == "call-new")
	assert(effect.nodes[0].state == ToolConstellation.ExecutionState.RUNNING)
	assert(effect.nodes[1].id == preserved_id)
	assert(effect.active_calls["call-new"] == 0)
	effect.free()
	pass


func packed_orbits_stay_inside_viewport_test() -> void:
	var effect := ToolConstellation.new()
	for i in ToolConstellation.MAX_NODES:
		var node := ToolConstellation.make_node(str(i), "read", {}, i)
		node.orbit = 2.0 if i < 4 else 1.0
		effect.nodes.append(node)
	effect.nodes.back().orbit = 0.0
	for viewport: Vector2 in [Vector2(320, 240), Vector2(480, 800), Vector2(640, 480), Vector2(1280, 720), Vector2(3440, 1440)]:
		effect.size = viewport
		var center := effect.field_center()
		var clearance := minf(effect.star_radius() * 0.56, 28.0 * effect.display_scale())
		var bounds := Rect2(Vector2.ZERO, viewport).grow(-clearance)
		for step in 48:
			effect.elapsed = step * 5.0
			var positions := PackedVector2Array()
			for i in effect.nodes.size():
				var pos := effect.node_position(i, effect.nodes.size(), center)
				assert(bounds.has_point(pos))
				assert(pos.distance_to(center) > effect.star_radius() + clearance)
				for other in positions:
					assert(pos.distance_to(other) > clearance * 1.5)
				positions.append(pos)
	effect.free()
	pass


func early_finish_keeps_current_orbit_spread_test() -> void:
	var effect := ToolConstellation.new()
	effect.visible = true
	effect.on_agent_start(1)
	effect._process(0.8)
	var opening := effect.field_spread
	var first := effect.layer_spread(1, ToolConstellation.RING_LAYER_COUNT)
	effect.completing = true
	effect.closing_spread = opening
	effect._process(0.01)
	assert(effect.field_spread < opening)
	assert(effect.layer_spread(1, ToolConstellation.RING_LAYER_COUNT) <= first)
	assert(is_zero_approx(effect.layer_spread(2, ToolConstellation.RING_LAYER_COUNT)))
	effect.free()
	pass


func restart_during_result_drain_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := ToolConstellation.new()
	tree.root.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "old", "read", {})
	effect.on_tool_execution_start(1, "queued", "write", {})
	effect.on_agent_end(1, "interrupted")
	effect.on_agent_start(2)
	await tree.process_frame
	await tree.process_frame
	assert(not effect.completing and not effect.ended_with_error)
	assert(effect.nodes.is_empty() and effect.pending_calls.is_empty())
	assert(effect.pending_results.is_empty() and effect.active_calls.is_empty())
	assert(effect.playing_call == null)
	assert(effect.core.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect.on_message_update(2, "reasoning", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_update(2, "reply", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.core_pulse > 0.0)
	effect.free()
	pass


func perspective_and_flight_test() -> void:
	var effect := ToolConstellation.new()
	effect.size = Vector2(1280, 720)
	var lens := effect.camera_scale()
	var near_point := Vector3(0.45, 0.12, 0.7)
	var far_point := Vector3(0.45, 0.12, -0.7)
	var near_size := effect.project(near_point, lens).length()
	var far_size := effect.project(far_point, lens).length()
	assert(near_size > far_size * 1.4)
	var plane := effect.orbital_plane(1.0)
	assert(is_equal_approx(plane.x.dot(plane.y), 0.0))
	assert(effect.orbital_point(PI * 0.5, plane, 1.0).z > 0.7)
	assert(effect.orbital_point(PI * 1.5, plane, 1.0).z < -0.7)
	assert(ToolConstellation.flight_point(far_point, 0.0).is_zero_approx())
	assert(ToolConstellation.flight_point(far_point, 1.0).is_equal_approx(far_point))
	assert(ToolConstellation.flight_point(far_point, 0.5).z > far_point.z * 0.5)
	effect.free()
	pass


func launch_camera_keeps_foreground_visible_test() -> void:
	var effect := ToolConstellation.new()
	for i in ToolConstellation.MAX_NODES:
		var node := ToolConstellation.make_node(str(i), "read", {}, i)
		node.orbit = 2.0 if i < 4 else 1.0
		node.settle = 1.0
		node.state = ToolConstellation.ExecutionState.SUCCESS
		effect.nodes.append(node)
	effect.spawn_sequence = ToolConstellation.MAX_NODES
	effect.on_tool_execution_start(1, "live", "web_search", {})
	effect.playing_seconds = 0.32
	assert(is_equal_approx(effect.launch_kick(), 1.0))
	for viewport: Vector2 in [Vector2(320, 240), Vector2(420, 800), Vector2(1080, 720), Vector2(3840, 2160)]:
		effect.size = viewport
		for step in 96:
			effect.elapsed = 2.1 * step
			effect.camera_pan = effect.camera_offset()
			var center := effect.field_center()
			for i in effect.nodes.size():
				var point := effect.node_world(i)
				var pos := effect.node_position(i, effect.nodes.size(), center)
				var margin := effect.beacon_radius(effect.nodes[i], point.z)
				var bounds := Rect2(Vector2.ZERO, 2.0 * effect.field_half()).grow(-margin)
				assert(bounds.has_point(pos))
	effect.playing_seconds = ToolConstellation.MIN_TOOL_PLAY_SECONDS
	assert(is_zero_approx(effect.launch_kick()))
	effect.free()
	pass


func whale_return_path_test() -> void:
	assert(ToolConstellation.whale_position(0.0, 0.0).is_zero_approx())
	assert(ToolConstellation.whale_position(3.6, 0.0).z > 0.7)
	assert(ToolConstellation.whale_position(13.0, 0.0).z < -0.7)
	for start: float in [0.08, 0.95, 3.4, 10.0, 20.0, 44.0]:
		var previous := ToolConstellation.whale_position(start, 0.0)
		for frame in range(1, 169):
			var time := frame / 60.0
			var point := ToolConstellation.whale_position(start + time, time / ToolConstellation.COMPLETE_SECONDS)
			assert(point.is_finite() and point.distance_to(previous) < 0.05)
			previous = point
		assert(previous.is_zero_approx())
	pass


func crowded_names_keep_clearance_test() -> void:
	var node := ToolConstellation.make_node("grep", "grep", {}, 1)
	var pos := Vector2(100, 235)
	var offset := Vector2(42, 35)
	var extent := Vector2(32, 18)
	var bounds := Rect2(5, 5, 630, 470)
	var occupied: Array[Rect2] = [Rect2(121, 191, 26, 18).grow(12), Rect2(80, 260, 40, 20)]
	node.label_side = ToolConstellation.label_direction(node, pos, offset, extent, bounds, occupied)
	assert(node.label_side == Vector2.LEFT)
	occupied.clear()
	assert(ToolConstellation.label_direction(node, pos, offset, extent, bounds, occupied) == Vector2.LEFT)
	assert(ToolConstellation.label_direction(node, Vector2(32, 235), offset, extent, bounds, occupied) == Vector2.UP)
	occupied.append(bounds)
	assert(ToolConstellation.label_direction(node, pos, offset, extent, bounds, occupied) == Vector2.ZERO)
	pass


func shared_camera_and_focus_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := ToolConstellation.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.advance_animation(3.0)
	effect.on_tool_execution_start(1, "shot", "web_fetch", {})
	effect.advance_animation(0.32)
	var stage := effect.core
	var planet := stage.planet_at(0)
	assert(planet.mesh is SphereMesh and planet.get_viewport() == stage.world)
	assert(stage.planet_at(1).mesh == planet.mesh)
	assert(stage.planet_at(1).material_override != planet.material_override)
	stage.set_rendering(true)
	effect.nebula.set_rendering(true)
	for bounds: Vector2 in [Vector2(420, 800), Vector2(1280, 720), Vector2(3840, 2160)]:
		effect.size = bounds
		effect.camera_pan = effect.camera_offset()
		var center := effect.field_center()
		var lens := effect.camera_scale()
		stage.frame_camera(bounds, center - effect.camera_pan, effect.camera_pan, lens, effect.orientation, effect.eye_distance())
		effect.sync_nebula(center, 1.0)
		effect.draw_swimmer(center, 1.0)
		assert(stage.camera.projection == Camera3D.PROJECTION_FRUSTUM)
		assert(stage.world.size.x * stage.world.size.y <= ToolConstellation.Stage.MAX_PIXELS + 2500)
		var volume := effect.nebula.volume
		assert(volume.size.x * volume.size.y <= ToolConstellation.NebulaField.MAX_PIXELS + 1000)
		for point: Vector3 in [Vector3.ZERO, effect.node_world(0), Vector3(-0.46, 0.14, -0.7), effect.swimmer_point]:
			var pixel := stage.camera.unproject_position(stage.world_position(point)) * bounds / Vector2(stage.world.size)
			assert(pixel.distance_to(center + effect.project(point, lens)) < 0.6)
		# Force a crossing. The live tool comes in front along the same ray.
		var behind := effect.swimmer_point - Vector3.BACK
		var pos := center + effect.project(behind, lens)
		effect.whale.position = pos
		var front := effect.focus_position(behind, pos, 24.0, 0.0)
		assert(front.z > effect.swimmer_point.z)
		assert(effect.project(front, lens).distance_to(pos - center) < 0.02)
		assert(effect.focus_position(behind, pos, 24.0, 1.0) == behind)
	effect.on_agent_start(2)
	assert(stage.planet_at(0) == planet)
	effect.set_visual_visible(false, false)
	assert(stage.world.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.nebula.volume.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(stage.world.size == Vector2i(2, 2) and effect.nebula.volume.size == Vector2i(2, 2))
	assert(not effect.whale.swimmer.visible)
	effect.set_visual_visible(true, false)
	effect.size = Vector2(960, 540)
	effect.advance_animation(0.4)
	await tree.process_frame
	await tree.process_frame
	assert(stage.world.size == Vector2i(960, 540))
	assert(effect.nebula.volume.size.x > 2)
	assert(stage.world.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	effect.free()
	pass


func swimmer_and_light_pass_lifecycle_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := ToolConstellation.new()
	tree.root.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.core.frame_camera(effect.size, effect.field_center(), Vector2.ZERO, effect.camera_scale(), effect.orientation, effect.eye_distance())
	assert(effect.nebula.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.burst.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.core.world.gui_disable_input and effect.core.world.transparent_bg)
	assert(effect.whale.swimmer.mesh != null)
	assert(effect.whale.swimmer.get_viewport() == effect.core.star.get_viewport())
	effect.advance_animation(0.23)
	effect.sync_burst(effect.field_center())
	assert(effect.burst.visible)
	effect.advance_animation(2.8)
	effect.sync_burst(effect.field_center())
	effect.draw_swimmer(effect.field_center(), 1.0)
	assert(not effect.burst.visible and effect.whale.visible)
	assert(effect.whale.swimmer.basis.is_finite())
	assert(effect.whale.background_visibility(effect.whale.position) < 0.5)
	effect.completing = true
	effect.advance_animation(0.8 * ToolConstellation.COMPLETE_SECONDS)
	effect.sync_burst(effect.field_center())
	effect.draw_swimmer(effect.field_center(), 1.0)
	assert(effect.burst.visible and not effect.whale.visible)
	assert(not effect.whale.swimmer.visible)
	await tree.process_frame
	await tree.process_frame
	assert(effect.core.world.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(2)
	assert(is_zero_approx(effect.elapsed) and is_zero_approx(effect.dust_time))
	assert(not effect.completing)
	effect.free()
	pass
