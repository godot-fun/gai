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


func tool_beam_follows_first_contact_test() -> void:
	for fps: int in [30, 60, 120]:
		var effect := new_deck()
		effect.outer_angle = 0.01
		effect.on_tool_execution_start(1, "call", "grep", {})
		var first := INF
		for comet: Orrery.Comet in effect.comets:
			first = minf(first, comet.impact_time())
		var delay := first + Orrery.FLASH_RISE
		var delta := 1.0 / fps
		for frame in range(ceili(delay * fps) + 1):
			effect.step_orrery(delta)
			assert(absf(effect.pulses[0].y - (effect.clock - delay)) < 0.00001)
			assert(effect.impact >= 0.0 and effect.impact <= 1.0)
		var matched := false
		for flash: Vector2 in effect.ring_flashes:
			if absf(flash.y - (effect.clock - first)) < 0.00001:
				matched = absf(angle_difference(flash.x, effect.pulses[0].x)) < 0.00001
		assert(matched and effect.impact > 0.8)
		effect.free()
	pass


func motion_handoff_and_reset_test() -> void:
	var effect := new_deck()
	effect.on_message_update(1, "think".repeat(30), OpenAiClient.STREAM_KIND_REASONING)
	effect.step_orrery(0.05)
	assert(effect.motion.x > 0.0 and effect.motion.x < effect.reasoning_energy)
	assert(effect.runner_beat > 0.0 and effect.runner_beat < 1.0)
	var before := effect.motion.x
	effect.on_message_update(1, "answer".repeat(30), OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_orrery(0.05)
	assert(effect.motion.x > 0.0 and effect.motion.x < before and effect.motion.y > 0.0)
	effect.on_tool_execution_start(1, "call", "grep", {})
	effect.step_orrery(0.05)
	assert(effect.motion.z > 0.0 and effect.motion.y > 0.0)
	effect.on_agent_start(2)
	assert(effect.motion == Vector3.ZERO and effect.runner_beat == 0.0 and effect.impact == 0.0)
	effect.free()
	pass


func panels_follow_the_stream_without_restarting_on_each_token_test() -> void:
	var effect := new_deck()
	var screen := OrreryScreen.new()
	screen.orrery = effect
	assert(OrreryScreen.PANEL_CONTRAST.size() == Orrery.PANEL_TITLES.size())
	for index in range(Orrery.PANEL_TITLES.size()):
		assert(screen.panel_gain(index) == 1.0)
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	for frame in range(20):
		if frame % 5 == 0:
			effect.on_message_update(1, "b", OpenAiClient.STREAM_KIND_REASONING)
		var previous := effect.panel_focus.x
		effect.step_orrery(0.05)
		assert(effect.panel_focus.x >= previous)
	assert(screen.panel_gain(1) > screen.panel_gain(0) and screen.panel_gain(3) > 1.0)
	effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_orrery(0.05)
	assert(effect.panel_focus.x > 0.0 and effect.panel_focus.y > 0.0)
	assert(effect.panel_focus.dot(Vector3.ONE) <= 1.00001)
	for frame in range(12):
		effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
		effect.step_orrery(0.05)
	assert(screen.panel_gain(0) > 1.0 and screen.panel_gain(1) < 1.0)
	assert(screen.panel_gain(3) > screen.panel_gain(6))
	effect.on_agent_end(1, "")
	effect.step_orrery(Orrery.END_SECONDS)
	assert(effect.panel_focus.length() < 0.01)
	effect.on_agent_start(2)
	assert(effect.panel_focus == Vector3.ZERO)
	screen.free()
	effect.free()
	pass


func panels_keep_parallel_tools_and_failures_visible_test() -> void:
	var effect := new_deck()
	var screen := OrreryScreen.new()
	screen.orrery = effect
	effect.on_tool_execution_start(1, "a", "read_file", {})
	effect.on_tool_execution_start(1, "b", "read_file", {})
	effect.on_tool_execution_start(1, "c", "grep", {})
	effect.on_tool_execution_end(1, "a", "read_file", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "c", "grep", AgentToolResult.error("failed"))
	for _frame in range(100):
		effect.step_orrery(0.05)
	assert(effect.panel_focus.z > 0.99 and effect.tool_energy < 0.31)
	assert(screen.panel_gain(2) > 1.0 and screen.panel_gain(6) > screen.panel_gain(4))
	assert(screen.track_gain(effect.tracks[0]) < screen.track_gain(effect.tracks[1]))
	assert(screen.tool_gain("read_file") == screen.track_gain(effect.tracks[1]))
	assert(screen.track_gain(effect.tracks[2]) >= 1.0)
	effect.on_tool_execution_end(1, "b", "read_file", AgentToolResult.ok("done"))
	effect.on_message_update(1, "resume", OpenAiClient.STREAM_KIND_CONTENT)
	effect.step_orrery(0.1)
	assert(effect.panel_focus.y > 0.0 and effect.panel_focus.z < 0.9)
	screen.free()
	effect.free()
	pass


func fast_tool_focus_survives_one_refresh_then_fades_test() -> void:
	var reference := 0.0
	for fps: int in [30, 60, 120]:
		var effect := new_deck()
		effect.on_message_update(1, "think", OpenAiClient.STREAM_KIND_REASONING)
		effect.on_tool_execution_start(1, "a", "grep", {})
		effect.on_tool_execution_end(1, "a", "grep", AgentToolResult.ok("done"))
		for _frame in range(fps / 5):
			effect.step_orrery(1.0 / fps)
		assert(effect.panel_focus.z > 0.5 and effect.panel_focus.x == 0.0)
		if fps == 30:
			reference = effect.panel_focus.z
		else:
			assert(absf(effect.panel_focus.z - reference) < 0.02)
		for _frame in range(fps * 2):
			effect.step_orrery(1.0 / fps)
		assert(effect.panel_focus.length() < 0.001)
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


## Identical chunks at 15 Hz should carry the rings the same distance on different displays.
func rotation_matches_across_frame_rates_test() -> void:
	var reference := Vector3.ZERO
	for fps: int in [30, 60, 120]:
		var effect := new_deck()
		for frame in range(4 * fps):
			if frame % (fps / 15) == 0:
				var kind := OpenAiClient.STREAM_KIND_REASONING if frame < 2 * fps else OpenAiClient.STREAM_KIND_CONTENT
				effect.on_message_update(1, "streamed text", kind)
			effect.step_orrery(1.0 / fps)
		var angles := Vector3(effect.inner_angle, effect.layer_phase, effect.outer_angle)
		if fps == 30:
			reference = angles
		else:
			assert(angles.distance_to(reference) < deg_to_rad(0.1))
		effect.free()
	pass


## The disc and the gap between layers can each complete a turn on a different frame.
func web_depth_survives_angle_wrap_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := new_deck()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.sync_children()
	var stage := effect.stage
	assert(stage.web_layers.size() == 4)
	for fps: int in [30, 60, 120]:
		effect.inner_angle = TAU - 0.0001
		effect.layer_phase = TAU - 0.00001
		effect.outer_angle = 0.0001
		stage.sync_layers()
		var previous := PackedFloat32Array()
		for layer: Node2D in stage.web_layers:
			previous.append(layer.rotation)
		var ring_before := stage.ring_mesh.rotation
		effect.step_orrery(1.0 / fps)
		stage.sync_layers()
		var slower := 0.0
		for index in range(stage.web_layers.size()):
			var speed := angle_difference(previous[index], stage.web_layers[index].rotation) * fps
			assert(speed > slower and speed < 0.08)
			slower = speed
		assert(angle_difference(ring_before, stage.ring_mesh.rotation) < 0.0)
		assert(absf(angle_difference(stage.ring_mesh.rotation, effect.outer_angle)) < 0.00001)
	effect.queue_free()
	await tree.process_frame
	pass


## The GPU strip's tail, middle and tip must all stay on its own rotating curve.
func runner_strip_stays_on_moving_web_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	var effect := new_deck()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.sync_children()
	var stage := effect.stage
	var batch := stage.runner_layer.multimesh
	effect.inner_angle = 1.3
	effect.layer_phase = 0.47
	for height: int in [720, 2160]:
		stage.size = Vector2(height * 16.0 / 9.0, height)
		effect.zoom = Orrery.ZOOM_MIN if height == 720 else Orrery.ZOOM_MAX
		stage.sync_layers()
		var seen := 0
		for i in range(effect.runners.size()):
			var runner := effect.runners[i]
			var index := effect.web_layers[runner.curve] + 1
			seen |= 1 << index
			var web := stage.web_layers[index].transform
			var strip := stage.runner_layer.transform * batch.get_instance_transform_2d(i)
			var data := batch.get_instance_custom_data(i)
			var start := maxf(0.0, runner.t - clampf(runner.speed * 0.35, 0.02, 0.18))
			for t: float in [0.0, 0.5, 1.0]:
				var drawn := strip * Orrery.quad_point(Vector2(data.b, data.a), Vector2(data.r, data.g), Vector2.ZERO, t)
				var expected := web * effect.web_point(runner.curve, lerpf(start, runner.t, t))
				# The compatibility renderer packs relative offsets into half floats.
				var tolerance := 0.001 if t == 1.0 else 0.25 * height / 720.0
				assert(drawn.distance_to(expected) < tolerance)
		assert(seen == (1 << stage.web_layers.size()) - 1)
	effect.queue_free()
	await tree.process_frame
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


## Rotation must reuse the four cached sets of curves, including during a zoom.
func cached_web_survives_rotation_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := Orrery.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.size = Vector2(960, 540)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for frame in 3:
		await tree.process_frame
	var draws := [0]
	for layer: Node2D in effect.stage.web_layers:
		layer.draw.connect(func() -> void: draws[0] += 1)
	effect.on_message_update(1, "reasoning", OpenAiClient.STREAM_KIND_REASONING)
	for frame in 4:
		await tree.process_frame
	assert(draws[0] == 0)
	effect.set_visual_visible(false, false)
	assert(effect.screen_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.queue_free()
	await tree.process_frame
	pass


func trail_opacity_fades_at_both_ends_test() -> void:
	for tail: float in [0.02, 0.18]:
		assert(OrreryStage.trail_opacity(0.0, tail) == 0.0)
		assert(is_equal_approx(OrreryStage.trail_opacity(tail * 0.25, tail), 0.5))
		assert(OrreryStage.trail_opacity(0.5, tail) == 1.0)
		assert(is_equal_approx(OrreryStage.trail_opacity(1.0 - tail * 0.5, tail), 0.5))
		assert(OrreryStage.trail_opacity(1.0, tail) == 0.0)
	pass


func comet_fades_while_tail_is_visible_test() -> void:
	var comet := Orrery.Comet.new()
	assert(comet.progress() == Vector3.ZERO)
	comet.life = comet.impact_time()
	var contact := comet.progress()
	assert(contact.y == 1.0 and contact.z == 1.0 and contact.x < contact.y)
	comet.life = (comet.life + comet.duration) * 0.5
	var fading := comet.progress()
	assert(fading.x > contact.x and fading.x < fading.y)
	assert(is_equal_approx(fading.z, 0.5))
	comet.life = comet.duration
	assert(comet.progress() == Vector3(1.0, 1.0, 0.0))
	pass


func impact_and_beam_share_contact_time_test() -> void:
	for arc: bool in [false, true]:
		var effect := new_deck()
		effect.spawn_comet(0.2, arc)
		var comet := effect.comets[0]
		var impact := comet.impact_time()
		assert(is_equal_approx(Orrery.ease_in_out(impact / comet.duration) * (1.0 + comet.window), 1.0))
		effect.step_orrery(impact - 0.01)
		assert(effect.ring_flashes.is_empty() and effect.pulses.is_empty())
		effect.step_orrery(0.03)
		assert(effect.ring_flashes.size() == 1 and effect.pulses.size() == 1)
		assert(is_equal_approx(effect.ring_flashes[0].y, 0.02))
		assert(effect.pulses[0].y < 0.0)
		assert(is_equal_approx(effect.ring_flashes[0].x, effect.pulses[0].x))
		effect.step_orrery(Orrery.FLASH_RISE)
		assert(effect.pulses.size() == 1 and is_equal_approx(effect.pulses[0].y, 0.02))
		effect.free()
	pass


func ring_tile_keeps_text_resolution_during_zoom_test() -> void:
	var effect := Orrery.new()
	for height in [320, 720, 1080, 2160]:
		effect.size = Vector2(height * 1.6, height)
		effect.zoom = Orrery.ZOOM_MIN
		var tile := effect.tile_pixel_size()
		assert(tile.x >= Orrery.TILE_MIN_WIDTH and tile.y <= Orrery.TILE_MAX_HEIGHT)
		assert(absf(tile.y - tile.x * Orrery.TILE_ASPECT) <= 2.0)
		effect.zoom = Orrery.ZOOM_MAX
		assert(effect.tile_pixel_size() == tile)
	effect.free()
	pass


func camera_follows_latest_stream_and_tool_test() -> void:
	var effect := new_deck()
	effect.on_message_update(1, "thinking".repeat(40), OpenAiClient.STREAM_KIND_REASONING)
	effect.step_orrery(0.3)
	var velocity := effect.zoom_velocity
	var spin := effect.spin
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.zoom_target(), lerpf(Orrery.ZOOM_MIN, Orrery.ZOOM_MAX, 0.45)))
	effect.step_orrery(0.001)
	assert(absf(effect.zoom_velocity - velocity) < 0.02)
	assert(effect.spin.distance_to(spin) < 0.01)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_tool_execution_start(1, "t", "grep", {})
	effect.on_tool_execution_end(1, "t", "grep", AgentToolResult.ok(""))
	assert(effect.zoom_target() == Orrery.ZOOM_MIN)
	effect.free()
	pass


func camera_exit_at_different_frame_rates_test() -> void:
	for fps: int in [30, 60, 120]:
		var effect := new_deck()
		var delta := 1.0 / fps
		effect.on_message_update(1, "thinking".repeat(40), OpenAiClient.STREAM_KIND_REASONING)
		for frame in range(fps / 3):
			effect.step_orrery(delta)
		var velocity := effect.zoom_velocity
		var start := effect.zoom
		effect.on_agent_end(1, "")
		assert(effect.zoom == start and effect.zoom_velocity == velocity)
		for frame in range(ceili(Orrery.END_SECONDS * fps) + 1):
			effect.step_orrery(delta)
			assert(effect.zoom >= Orrery.ZOOM_END - 0.00001 and effect.zoom <= Orrery.ZOOM_MAX)
		assert(is_equal_approx(effect.zoom, Orrery.ZOOM_END))
		assert(is_zero_approx(effect.zoom_velocity) and effect.spin.is_zero_approx())
		var angles := Vector3(effect.inner_angle, effect.layer_phase, effect.outer_angle)
		var runner_t := effect.runners[0].t
		effect.step_orrery(delta)
		assert(angles == Vector3(effect.inner_angle, effect.layer_phase, effect.outer_angle))
		assert(runner_t == effect.runners[0].t)
		effect.free()
	pass


func rings_render_behind_the_ui_without_a_screen_copy_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var visuals := VisualControl.new()
	tree.root.add_child.call_deferred(visuals)
	await tree.process_frame
	var effect := SimulateAgent.prepare_effect(visuals, VisualControl.Type.ORRERY) as Orrery
	assert(visuals.layer == VisualControl.BACKGROUND_LAYER)
	assert(effect.find_children("*", "BackBufferCopy", true, false).is_empty())
	assert(effect.screen_viewport != null and effect.screen_viewport.transparent_bg)
	visuals.free()
	pass
