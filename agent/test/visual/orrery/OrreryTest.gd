extends RefCounted


func new_deck() -> Orrery:
	var effect := Orrery.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	return effect


## Asserted from source for the same reason as [GoBoard]: the factory script is not loaded here.
func visual_type_is_registered_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	assert(source.contains("\tORRERY,"))
	assert(source.contains("Type.ORRERY:"))
	assert(source.contains("return Orrery.new()"))
	pass


func translations_exist_test() -> void:
	var keys: Array[String] = [
		"agent.toolbar.visual_orrery", "agent.visuals.session", "agent.visuals.tool_summary",
		"agent.visuals.stats.calls", "agent.visuals.stats.load", "agent.visuals.reasoning_paths",
		ToolVisualDisplay.IDLE, ToolVisualDisplay.RESPONDING, ToolVisualDisplay.TOOL_DISPATCH, ToolVisualDisplay.CLOSING,
	]
	keys.append_array(Orrery.PANEL_TITLES)
	keys.append_array(OrreryScreen.STAT_KEYS)
	for language: String in I18nHelper.LOCALE_PATHS:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		for key: String in keys:
			assert(not StringUtils.is_blank(data.data.get(key, "")), "missing %s in %s" % [key, language])
	pass


func feed_follows_locale_without_changing_tool_identity_test() -> void:
	var effect := new_deck()
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "read-1", ReadTool.NAME, {})
	effect.on_tool_execution_end(1, "read-1", ReadTool.NAME, AgentToolResult.ok(""))
	effect.push_feed(Orrery.Tag.WRITE, "agent.visuals.tool")
	var original := TranslationServer.get_locale()
	var valid := true
	for language: String in [I18n.ZH, I18n.EN]:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		var translation := I18n.create_translation(data)
		TranslationServer.add_translation(translation)
		TranslationServer.set_locale(data.locale)
		for tag: int in Orrery.Tag.values():
			valid = valid and data.data.has(Orrery.TAG_KEYS[tag]) and not Orrery.tag_text(tag).is_empty()
		valid = valid and effect.feed[0].display_text() == StringUtils.format(data.data["agent.visuals.session"], 1)
		valid = valid and effect.feed[1].display_text() == StringUtils.format(data.data["agent.visuals.turn"], "01")
		valid = valid and effect.feed[2].display_text() == data.data["agent.visuals.tools.read"]
		valid = valid and effect.feed[3].display_text() == data.data["agent.visuals.tools.read"] + " 0.0s"
		valid = valid and effect.feed[4].display_text() == "agent.visuals.tool"
		valid = valid and effect.ranked_tools()[0] == ReadTool.NAME and Orrery.display_name("") == data.data["agent.visuals.tool"]
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original)
	effect.free()
	assert(valid)
	pass


func mixed_width_labels_fit_their_column_test() -> void:
	var long_message := OrreryScreen.fit_text("工具结果 ".repeat(20000), 160.0, 16)
	assert(long_message.ends_with("…") and OrreryScreen.text_width(long_message, 16) <= 160.0)
	for value: String in ["读取文件  path=目录/测试数据.json", "Shell process", "mcp__demo__read"]:
		for budget in [0, 3, 50, 90, 560]:
			var fitted := OrreryScreen.fit_text(value, budget, 16)
			assert(OrreryScreen.text_width(fitted, 16) <= budget)
			if OrreryScreen.text_width(value, 16) <= budget:
				assert(fitted == value)
			elif budget >= 50:
				assert(fitted.ends_with("…"))
	pass


## The end scan is parked on the top edge while `end_progress` is 0, so an ungated line draws a hard
## white bar across the whole effect at rest. Asserted from source: shader code is not inspectable here.
func scan_line_stays_off_at_rest_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/orrery/OrreryProcedural.gdshader")
	assert(source.contains("float scan_active = smoothstep(0.0, 0.05, end_progress) * (1.0 - end_progress)"))
	assert(source.contains("stroke(abs(pixel.y - scan_y), 1.0) * 0.8 * scan_active"))
	assert(not source.contains("* 0.8 * (1.0 - end_progress)"))
	pass


func web_curves_run_rim_to_rim_inside_the_disc_test() -> void:
	var effect := Orrery.new()
	assert(effect.web_curves.size() == Orrery.WEB_CURVES * 3)
	assert(effect.web_layers.size() == Orrery.WEB_CURVES)
	var pulse_curves := 0
	for curve in range(Orrery.WEB_CURVES):
		assert(absf(effect.web_curves[curve * 3].length() - 1.0) < 0.0001)
		assert(absf(effect.web_curves[curve * 3 + 2].length() - 1.0) < 0.0001)
		assert(effect.web_point(curve, 0.5).length() <= 1.0001)
		if effect.web_layers[curve] >= 0:
			pulse_curves += 1
	assert(pulse_curves > Orrery.WEB_CURVES / 5 and pulse_curves < Orrery.WEB_CURVES / 2)
	assert(effect.web_nodes.size() == Orrery.WEB_NODES)
	assert(Orrery.ease_in_out(0.0) == 0.0 and Orrery.ease_in_out(1.0) == 1.0)
	effect.free()
	pass


func runners_glide_and_respawn_test() -> void:
	var effect := new_deck()
	assert(effect.runners.size() == Orrery.RUNNER_COUNT)
	var first := effect.runners[0]
	var start := first.t
	effect.step_orrery(1.0 / 30.0)
	assert(effect.runners[0] != first or first.t > start)
	for _index in range(300):
		effect.step_orrery(1.0 / 30.0)
	assert(effect.runners.size() == Orrery.RUNNER_COUNT)
	for runner: Orrery.Runner in effect.runners:
		assert(runner.t >= 0.0 and runner.t < 1.0)
	effect.free()
	pass


func comets_land_on_the_ring_and_flash_it_test() -> void:
	var effect := new_deck()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.comets.size() == 4)
	var pulses_before := effect.pulses.size()
	for _index in range(45):
		effect.step_orrery(1.0 / 30.0)
		if not effect.ring_flashes.is_empty():
			break
	assert(not effect.ring_flashes.is_empty())
	assert(effect.pulses.size() > pulses_before)
	# A converging tool comet lands near that tool's bearing on the ring.
	var flash := effect.ring_flashes[0]
	var landing := flash.x + effect.outer_angle
	assert(absf(angle_difference(landing, Orrery.tool_angle("grep"))) < 0.2)
	for _index in range(60):
		effect.step_orrery(1.0 / 30.0)
	assert(effect.comets.is_empty() and effect.ring_flashes.is_empty())
	effect.free()
	pass


func turns_pulse_the_web_layers_test() -> void:
	var effect := new_deck()
	effect.on_turn_start(1)
	assert(effect.layer_env[0] >= 0.6 and effect.beat_env == 1.0)
	assert(effect.comets.size() == 6)
	for _index in range(60):
		effect.step_orrery(1.0 / 30.0)
	assert(effect.layer_env[0] < 0.2 and effect.beat_env < 0.05)
	effect.free()
	pass


func ring_tiles_cover_the_circumference_test() -> void:
	var tiles := Orrery.ring_tiles()
	assert(tiles >= 3)
	var effect := Orrery.new()
	effect.size = Vector2(1600.0, 900.0)
	var tile := effect.tile_pixel_size()
	assert(tile.y > tile.x * 3)
	effect.free()
	pass


func reasoning_zooms_in_and_tools_zoom_out_test() -> void:
	var effect := new_deck()
	assert(effect.zoom_target() == Orrery.ZOOM_MIN)
	for _index in range(4):
		effect.on_message_update(1, "thinking about the overlay in depth", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.zoom_target() == Orrery.ZOOM_MAX)
	for _index in range(60):
		effect.step_orrery(1.0 / 30.0)
		effect.on_message_update(1, "thinking about the overlay in depth", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.zoom > 1.5)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.zoom_target() == Orrery.ZOOM_MIN)
	effect.on_agent_end(1, "")
	assert(effect.zoom_target() == Orrery.ZOOM_END)
	effect.free()
	pass


func inner_and_outer_layers_rotate_independently_test() -> void:
	var effect := new_deck()
	effect.step_orrery(0.5)
	assert(effect.inner_angle > 0.0)
	# Outer layers turn the opposite way; fposmod keeps the angle in [0, TAU).
	assert(effect.outer_angle > PI)
	effect.free()
	pass


func tools_and_answers_emit_pulses_test() -> void:
	var effect := new_deck()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.pulses.size() == 1 and effect.pulses[0].w == 1.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.pulses.size() == 2 and effect.pulses[1].w == 2.0)
	assert(Orrery.tool_angle("grep") == Orrery.tool_angle("grep"))
	for _index in range(60):
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pulses.size() > 2 and effect.pulses.size() <= Orrery.PULSE_LIMIT)
	# Comets still in flight land later and emit pulses of their own, so let all of them drain.
	for _index in range(150):
		effect.step_orrery(1.0 / 30.0)
	assert(effect.pulses.is_empty())
	effect.free()
	pass


func helpers_format_for_terminal_rows_test() -> void:
	assert(Orrery.compact_count(999) == "999")
	assert(Orrery.compact_count(12300) == "12.3K")
	assert(Orrery.format_clock(75.4) == "01:15")
	assert(Orrery.clip_text("abcdef", 4) == "abc…")
	assert(Orrery.clean_text("a\nb\tc") == "a b c")
	var args: Dictionary[String, Variant] = {"path": "res://a.gd", "line": 3, "extra": true}
	assert(Orrery.compact_args(args, 64) == "path=res://a.gd line=3")
	assert(Orrery.histogram_bin(0) == 0)
	assert(Orrery.histogram_bin(100000) == Orrery.HISTOGRAM_BINS - 1)
	pass


func stream_fills_feed_and_buffers_test() -> void:
	var effect := new_deck()
	assert(effect.phase_key() == "agent.visuals.status.idle")
	for _index in range(4):
		effect.on_message_update(1, "considering which files define the visual overlay", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_update(1, "Here is the plan.", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.phase_key() == "agent.visuals.status.responding")
	effect.on_turn_end(1)
	assert(effect.reasoning_chars > 0 and effect.content_chars > 0)
	assert(effect.reasoning_energy > 0.0)
	assert(not effect.dots.is_empty())
	var tags := effect.feed.map(func(line: Orrery.FeedLine) -> int: return line.tag)
	assert(tags.has(Orrery.Tag.THINK))
	assert(tags.has(Orrery.Tag.WRITE))
	assert(effect.feed.size() <= Orrery.FEED_LIMIT)
	for _index in range(30):
		effect.step_orrery(1.0 / 30.0)
	assert(effect.reasoning_history.size() == Orrery.HISTORY_SIZE)
	assert(effect.reasoning_history[effect.reasoning_history.size() - 1] > 0.0)
	effect.free()
	pass


func tools_track_success_and_failure_test() -> void:
	var effect := new_deck()
	effect.on_tool_execution_start(1, "t1", "grep", {"pattern": "deck"} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t3", "grep", {} as Dictionary[String, Variant])
	assert(effect.running_tools() == 3)
	assert(effect.phase_key() == "agent.visuals.status.tool_dispatch")
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
	effect.on_tool_execution_end(1, "missing", "grep", AgentToolResult.ok("ignored"))
	assert(effect.running_tools() == 1)
	assert(effect.tool_total == 3)
	assert(effect.tool_failed == 1)
	assert(effect.error_flash > 0.0)
	assert(effect.tool_stats["grep"] == Vector2i(2, 0))
	assert(effect.tool_stats["read_file"] == Vector2i(1, 1))
	assert(effect.ranked_tools()[0] == "grep")
	effect.free()
	pass


func tracks_trim_finished_before_running_test() -> void:
	var effect := new_deck()
	effect.on_tool_execution_start(1, "long", "bash", {} as Dictionary[String, Variant])
	for index in range(Orrery.TRACK_LIMIT + 3):
		var id := "t%d" % index
		effect.on_tool_execution_start(1, id, "grep", {} as Dictionary[String, Variant])
		effect.on_tool_execution_end(1, id, "grep", AgentToolResult.ok("done"))
	assert(effect.tracks.size() == Orrery.TRACK_LIMIT)
	assert(effect.track_by_id.has("long"))
	assert(effect.tracks[0].id == "long")
	effect.free()
	pass


func stopped_runs_use_status_instead_of_raw_loop_markers_test() -> void:
	for marker: String in ["Stop.", "Stop..", "Stop..."]:
		var effect := new_deck()
		effect.on_tool_execution_start(1, "active", GrepTool.NAME, {})
		effect.on_agent_end(1, marker)
		assert(effect.feed[-1].tag == Orrery.Tag.STOPPED and effect.feed[-1].display_text() == "00:00")
		assert(effect.feed[-2].tag == Orrery.Tag.STOPPED and effect.running_tools() == 0)
		assert(effect.tool_failed == 0 and effect.tool_stats[GrepTool.NAME] == Vector2i(1, 0))
		effect.free()
	assert(not VisualEffect.is_user_stop("Stop request failed"))
	pass


func ending_finishes_tools_and_runs_scan_test() -> void:
	var effect := new_deck()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_agent_end(1, "network down")
	assert(effect.ending)
	assert(effect.phase_key() == "agent.visuals.status.closing")
	assert(effect.running_tools() == 0)
	assert(effect.tool_failed == 1)
	assert(effect.feed[effect.feed.size() - 1].tag == Orrery.Tag.FAIL)
	effect.on_message_update(1, "late chunk", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.content_chars == 0)
	for _index in range(40):
		effect.step_orrery(1.0 / 30.0)
	assert(effect.end_progress == 1.0)
	effect.on_agent_start(2)
	assert(not effect.ending and effect.feed.size() == 1 and effect.tool_total == 0)
	effect.free()
	pass


func deck_survives_a_full_event_sequence_in_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := Orrery.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_tool_execution_start(1, "t1", "grep", {"pattern": "x"} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	for _index in range(3):
		effect.on_message_update(1, "streamed answer chunk of a reasonable length", OpenAiClient.STREAM_KIND_CONTENT)
		await scene_tree.process_frame
	assert(effect.screen_viewport != null)
	assert(effect.screen_viewport.size.x > 16)
	assert(effect.stage != null and effect.stage.clip_contents)
	assert(effect.stage.size.y > 16.0)
	assert(effect.stage.ring_mesh != null and effect.stage.ring_mesh.mesh != null)
	assert(effect.stage.procedural_layer != null and effect.stage.procedural_material != null)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
	effect.on_message_complete(1, null)
	effect.on_turn_end(1)
	for _frame in range(3):
		await scene_tree.process_frame
	effect.queue_free()
	await scene_tree.process_frame
	pass
