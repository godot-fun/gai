func start_runs_a_full_refresh_test() -> void:
	var effect := EInkRefresh.new()
	effect.on_agent_start(1)
	assert(effect.full_refresh != null and effect.opening)
	assert(effect.presence_target == 1.0)
	for _index in 80:
		effect.step_panel(1.0 / 60.0)
	assert(effect.full_refresh == null and not effect.opening)
	assert(effect.presence == 1.0)
	effect.free()
	pass


func streaming_drives_changed_pixels_without_estimating_text_positions_test() -> void:
	var effect := EInkRefresh.new()
	effect.on_agent_start(1)
	effect.step_panel(1.0)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.writing == 0.0 and effect.ghost == 0.0)
	effect.on_message_update(1, "墨水屏\nline 2", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.writing == EInkRefresh.PARTIAL_SECONDS)
	assert(effect.ghost > 0.0)
	effect.on_message_update(1, "墨".repeat(1000037), OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.ghost <= 1.0 and effect.full_refresh == null)
	effect.step_panel(EInkRefresh.PARTIAL_SECONDS)
	assert(effect.writing == 0.0 and effect.ghost > 0.0)
	effect.free()
	pass


func reasoning_uses_fast_refresh_test() -> void:
	var effect := EInkRefresh.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.reasoning == EInkRefresh.FAST_SECONDS and effect.writing == 0.0)
	effect.step_panel(EInkRefresh.FAST_SECONDS)
	assert(effect.reasoning == 0.0)
	effect.on_message_update(1, "another", OpenAiClient.STREAM_KIND_REASONING)
	effect.on_message_complete(1, null)
	assert(effect.reasoning == 0.0 and effect.writing > 0.0)
	effect.free()
	pass


func tool_success_releases_ink_and_error_leaves_a_short_residue_test() -> void:
	var effect := EInkRefresh.new()
	effect.on_tool_execution_start(1, "t1", "grep", {})
	effect.on_tool_execution_start(1, "t2", "read", {})
	effect.step_panel(3.25)
	assert(effect.busy[1].size() == 2 and is_equal_approx(effect.tool_time, 0.25))
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("ok"))
	assert(effect.release > 0.0 and effect.stuck == 0.0)
	assert(effect.busy[1].has("t2") and not effect.busy[1].has("t1"))
	effect.on_tool_execution_end(1, "t2", "read", AgentToolResult.error("failed"))
	assert(effect.stuck == EInkRefresh.STUCK_SECONDS and effect.busy.is_empty())
	effect.step_panel(EInkRefresh.STUCK_SECONDS)
	assert(effect.stuck == 0.0 and effect.release == 0.0)
	effect.free()
	pass


func concurrent_tools_share_call_ids_without_sharing_busy_state_test() -> void:
	var effect := EInkRefresh.new()
	effect.on_tool_execution_start(1, "same", "grep", {})
	effect.on_tool_execution_start(2, "same", "write", {})
	effect.on_tool_execution_start(2, "same", "write", {})
	assert(effect.busy.size() == 2 and effect.busy[2].size() == 1)
	effect.on_session_detached(1)
	assert(effect.busy.size() == 1 and effect.busy[2].has("same"))
	effect.on_agent_start(3)
	assert(effect.busy.is_empty() and effect.stuck == 0.0)
	effect.free()
	pass


func full_refresh_clears_ghosting_and_ignores_rapid_turns_test() -> void:
	var effect := EInkRefresh.new()
	effect.on_agent_start(1)
	var first := effect.full_refresh
	effect.on_turn_start(2)
	assert(effect.full_refresh == first)
	effect.step_panel(EInkRefresh.PAGE_HOLD)
	effect.on_turn_start(1)
	assert(effect.full_refresh == null)
	effect.on_message_update(1, "a".repeat(500), OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.ghost > 0.3)
	effect.on_turn_start(1)
	assert(effect.full_refresh != null and effect.full_refresh != first)
	assert(not effect.opening and not effect.closing)
	assert(effect.priming and effect.ghost == 0.0)
	effect.step_panel(EInkRefresh.FULL_SECONDS + 0.1)
	effect.on_message_update(1, "b".repeat(500), OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_turn_start(2)
	assert(effect.full_refresh == null and effect.ghost > 0.0)
	effect.free()
	pass


func reuse_during_erase_and_resize_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var panel := SimulateAgent.prepare_effect(layer, Visuals.Type.EINK_REFRESH) as EInkRefresh
	panel.on_agent_start(1)
	panel.set_visual_visible(true, false)
	assert(panel.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(panel.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(panel.history.size == view.size and panel.history.gui_disable_input)
	panel.step_panel(EInkRefresh.PAGE_HOLD)
	panel.on_agent_end(1, "error")
	assert(panel.closing and panel.full_refresh != null)
	panel.step_panel(EInkRefresh.FINISH_SECONDS * 0.5)
	var halfway := panel.presence
	assert(is_equal_approx(halfway, 0.5))
	panel.on_agent_start(2)
	assert(is_equal_approx(panel.presence, halfway))
	view.size = Vector2i(520, 980)
	await tree.process_frame
	await tree.process_frame
	assert(not panel.closing and panel.presence_target == 1.0)
	assert(panel.size == Vector2(view.size) and panel.history.size == view.size)
	assert(panel.priming and panel.opening)
	await panel.on_agent_end(2, "Stop..")
	assert(panel.full_refresh == null and panel.presence_target == 0.0)
	panel.set_visual_visible(false, false)
	assert(not panel.is_processing() and panel.history.size == Vector2i(2, 2))
	assert(panel.history.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	view.free()
	pass


func short_reply_and_repeated_runs_do_not_restart_a_flash_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 405))
	var effect := EInkRefresh.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	var first := effect.full_refresh
	effect.step_panel(0.18)
	effect.on_agent_end(1, "")
	assert(effect.full_refresh == first and not effect.closing)
	effect.step_panel(EInkRefresh.FULL_SECONDS)
	await tree.process_frame
	await tree.process_frame
	assert(effect.presence_target == 0.0 and effect.full_refresh == null)
	effect.on_agent_start(2)
	effect.step_panel(EInkRefresh.FULL_SECONDS + 0.15)
	await effect.on_agent_end(2, "")
	assert(effect.presence_target == 0.0 and effect.full_refresh == null)
	effect.on_agent_start(3)
	effect.step_panel(EInkRefresh.PAGE_HOLD)
	effect.on_agent_end(3, "")
	assert(effect.closing and effect.full_refresh != null)
	effect.step_panel(EInkRefresh.FINISH_SECONDS + 0.01)
	await tree.process_frame
	assert(effect.presence == 0.0 and effect.full_refresh == null)
	view.free()
	pass


func charge_clock_is_independent_of_display_refresh_rate_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(320, 180))
	var effect := EInkRefresh.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	for rate: int in [30, 60, 75, 144]:
		effect.on_agent_start(1)
		effect.step_panel(EInkRefresh.FULL_SECONDS)
		var samples := 0
		for i in rate:
			effect.step_panel(1.0 / rate)
			effect.apply_shader_state()
			if effect.history.render_target_update_mode == SubViewport.UPDATE_ONCE:
				samples += 1
				effect.history.render_target_update_mode = SubViewport.UPDATE_DISABLED
		assert(samples == roundi(1.0 / EInkRefresh.SAMPLE_PERIOD), str(rate, " ", samples))
		assert(effect.sample_time < 0.0001)
	view.free()
	pass


func history_uses_the_effect_rect_and_limits_large_targets_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var effect := EInkRefresh.new()
	view.add_child(effect)
	effect.position = Vector2(96, 135)
	effect.size = Vector2(768, 270)
	effect.set_visual_visible(true, false)
	assert(effect.history.size == Vector2i(768, 270))
	var frame: Vector4 = effect.sensor.get_shader_parameter("frame")
	assert(frame.is_equal_approx(Vector4(0.1, 0.25, 0.8, 0.5)))
	effect.size = Vector2(3840, 2160)
	assert(effect.history.size == Vector2i(2560, 1440))
	effect.size = Vector2.ZERO
	assert(effect.history.size == Vector2i(2, 2) and not effect.is_processing())
	view.free()
	pass


## Real GL coverage. Hold the application still, replace a line, then compare
## the old footprint with the exact same pixels after discharge.
func rendered_paper_tracks_only_changed_strokes_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var original_theme := ThemeColor.current_theme
	for theme: ThemeColor.ThemeEnum in [ThemeColor.ThemeEnum.LIGHT, ThemeColor.ThemeEnum.DARK]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		await check_paper_frame()
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


## Emulate the 4K memory ratio in a small viewport. Sampling a blend of
## adjacent pixels used to re-trigger faint gray stems indefinitely.
func reduced_history_returns_gray_text_to_the_same_pixels_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(612, 360))
	var background := ColorRect.new()
	background.color = Colors.app_background
	view.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 9:
		var gray := 0.30 + 0.064 * i
		make_label(view, "局部刷新 %02d / E-Ink 20:00" % i, Vector2(31, 32 + i * 31), Color(gray, gray, gray))
	var panel := EInkRefresh.new()
	view.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.on_agent_start(1)
	panel.set_visual_visible(true, false)
	panel.set_process(false)
	panel.history.size = view.size * 2 / 3
	await draw_frame(panel, 1.0)
	for i in 3:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	var first := view.get_texture().get_image().get_data()
	for offset: float in [6.0, -6.0]:
		for child in view.get_children():
			if child is Label:
				child.position.y += offset
		for i in 16:
			await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	for i in 3:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
		assert(first == view.get_texture().get_image().get_data())
	view.free()
	pass


func draw_frame(panel: EInkRefresh, delta: float) -> void:
	panel.step_panel(delta)
	panel.apply_shader_state()
	await RenderingServer.frame_post_draw
	pass


func make_label(view: SubViewport, text: String, pos: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.title_large)
	label.add_theme_color_override("font_color", color)
	view.add_child(label)
	label.position = pos
	return label


## A fade can only blend between the original UI and the settled paper.
## Check strokes and blank space across the page, allowing for 8-bit blending.
func check_paper_fade(image: Image, source: Image, paper: Image, opacity: float) -> void:
	for y in range(8, image.get_height(), 9):
		for x in range(8, image.get_width(), 11):
			var expected := source.get_pixel(x, y).lerp(paper.get_pixel(x, y), opacity)
			assert(absf(image.get_pixel(x, y).get_luminance() - expected.get_luminance()) < 0.012)
	pass


func check_paper_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 320))
	var background := ColorRect.new()
	background.color = Colors.app_background
	view.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	make_label(view, "固定标题 · 12345", Vector2(36, 32), Colors.secondary_text)
	var line := make_label(view, "墨水屏刷新   E-ink 0123", Vector2(48, 143), Colors.primary_text)
	var panel := SteppedPanel.new()
	view.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await RenderingServer.frame_post_draw
	var source := view.get_texture().get_image()
	panel.on_agent_start(1)
	panel.set_visual_visible(true, false)
	var opening: Array[Image] = []
	var opacity: Array[float] = []
	for i in 20:
		await draw_frame(panel, EInkRefresh.FULL_SECONDS / 20.0)
		assert(i == 0 or panel.presence >= opacity[-1])
		opening.append(view.get_texture().get_image())
		opacity.append(panel.presence)
	for i in 4:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	var held := view.get_texture().get_image()
	assert(source.get_data() != held.get_data())
	for i in opening.size():
		check_paper_fade(opening[i], source, held, opacity[i])
	var area := Rect2i(12, 125, 320, 68)
	var stationary := Rect2i(16, 16, 245, 61)
	var solid := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var sample := source.get_pixel(x, y).get_luminance()
			if absf(sample - background.color.get_luminance()) < 0.70:
				continue
			solid += 1
			assert(absf(held.get_pixel(x, y).get_luminance() - held.get_pixel(15, y).get_luminance()) > 0.52)
	assert(solid > 120)
	panel.on_message_update(1, "unchanged", OpenAiClient.STREAM_KIND_CONTENT)
	for i in 8:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	assert(held.get_data() == view.get_texture().get_image().get_data())
	line.position = Vector2(344, 222)
	panel.on_message_update(1, "moved", OpenAiClient.STREAM_KIND_CONTENT)
	await draw_frame(panel, 0.012)
	var first := view.get_texture().get_image()
	for i in 4:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	var fading := view.get_texture().get_image()
	for i in 12:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	var settled := view.get_texture().get_image()
	var footprint := 0
	var residual := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var clean := settled.get_pixel(x, y).get_luminance()
			var old := absf(clean - held.get_pixel(x, y).get_luminance())
			var echo := absf(clean - first.get_pixel(x, y).get_luminance())
			if old > 0.58:
				footprint += 1
				if echo > 0.045 and echo < 0.16 and absf(clean - fading.get_pixel(x, y).get_luminance()) < echo:
					residual += 1
			elif old < 0.1:
				assert(echo < 0.012)
	assert(residual > footprint * 0.92 and footprint > 120, str(residual, " ", footprint))
	for image: Image in [first, fading, settled]:
		assert(image.get_region(stationary).get_data() == held.get_region(stationary).get_data())
	for i in 6:
		await draw_frame(panel, EInkRefresh.SAMPLE_PERIOD)
	assert(settled.get_data() == view.get_texture().get_image().get_data())
	line.position = Vector2(48, 143)
	panel.step_panel(EInkRefresh.PAGE_HOLD)
	panel.on_message_update(1, "墨".repeat(120), OpenAiClient.STREAM_KIND_CONTENT)
	panel.on_turn_start(1)
	assert(panel.full_refresh != null and not panel.opening)
	for i in 20:
		await draw_frame(panel, EInkRefresh.FULL_SECONDS / 20.0)
		assert(held.get_data() == view.get_texture().get_image().get_data())
	panel.step_panel(EInkRefresh.MIN_ERASE_GAP)
	panel.on_agent_end(1, "error")
	assert(panel.closing)
	for i in 21:
		var before := panel.presence
		await draw_frame(panel, EInkRefresh.FINISH_SECONDS / 20.0)
		assert(panel.presence <= before)
		check_paper_fade(view.get_texture().get_image(), source, held, panel.presence)
	assert(source.get_data() == view.get_texture().get_image().get_data())
	view.free()
	pass


func staggered_clusters_finish_within_one_flush_test() -> void:
	var ink := EInkRefresh.GlyphRefresh.new()
	var font := Fonts.regular()
	var size := Typography.title_large
	var text := "e\u0301墨 i"
	var band := Rect2(Vector2(12, 40), font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size))
	var group := ink.shape(text, font, size, band)
	assert(group.size() == 3)
	assert(group[0].end.x <= group[1].position.x and group[1].end.x < group[2].position.x)
	assert(group[1].size.x > group[2].size.x)
	ink.schedule(group)
	assert(ink.ages[0] == 0.0 and ink.ages[1] < 0.0 and ink.ages[2] < ink.ages[1])
	var burst: Array[Rect2] = []
	for i in 64:
		burst.append(Rect2(i * 12.0, 0.0, 12.0, 24.0))
	ink.schedule(burst.slice(-EInkRefresh.GlyphRefresh.LIMIT))
	assert(ink.cells.size() == EInkRefresh.GlyphRefresh.LIMIT and ink.cells[-1] == burst[-1])
	ink.advance(ChatBubbleFlusher.FLUSH_MS * 0.001)
	assert(ink.ages.min() > 0.0)
	ink.advance(EInkRefresh.GlyphRefresh.SETTLE)
	assert(ink.ages.is_empty() and ink.cells.is_empty())
	pass


func make_messages(view: SubViewport) -> VBoxContainer:
	var rows := VBoxContainer.new()
	rows.size = Vector2(view.size)
	rows.theme = Theme.new()
	rows.theme.default_font = Fonts.regular()
	rows.theme.default_font_size = Typography.body_medium
	view.add_child(rows)
	return rows


## A pending event can arrive several frames before the UI redraws.
## Arrange the last three characters across a real line break.
func delayed_bubble_wraps_a_batch_without_reprinting_old_text_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(880, 320))
	var rows := make_messages(view)
	var ink := EInkRefresh.GlyphRefresh.new()
	ink.messages = rows
	var entry := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "文".repeat(11))
	var bubble := ChatBubbleFactory.append(rows, 1, entry) as AgentBubble
	await tree.process_frame
	await tree.process_frame
	var label := bubble.markdown_label
	var old_end := label.get_line_width(0)
	var em := old_end / 11.0
	rows.size.x = rows.size.x - label.size.x + ceili(old_end + em) + 1
	await tree.process_frame
	await tree.process_frame
	entry.body += "在微光"
	ink.pending = 3
	ink.observe()
	assert(ink.cells.is_empty() and ink.pending == 3)
	bubble.refresh(entry)
	await tree.process_frame
	await tree.process_frame
	ink.observe()
	assert(ink.pending == 0 and ink.cells.size() == 3, str(ink.cells))
	assert(ink.cells[0].position.x >= old_end)
	assert(ink.cells[1].position.y > ink.cells[0].position.y)
	assert(ink.cells[1].position.x < ink.cells[2].position.x)
	assert(ink.ages[0] == 0.0 and ink.ages[2] < ink.ages[1])
	rows.hide()
	ink.observe()
	assert(ink.cells.is_empty() and ink.body == null)
	view.free()
	pass


class SteppedPanel extends EInkRefresh:
	func _process(_delta: float) -> void:
		# Drive the actual pre-draw hook at known offsets into the waveform.
		pass


func rendered_stream_reverses_then_sets_each_glyph_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var original := ThemeColor.current_theme
	for theme: ThemeColor.ThemeEnum in [ThemeColor.ThemeEnum.LIGHT, ThemeColor.ThemeEnum.DARK]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		await check_glyphs(false)
		await check_glyphs(true)
	ThemeColor.current_theme = original
	ThemeColor.refresh_derived_colors()
	pass


func check_glyphs(during_refresh: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(820, 230))
	var rows := make_messages(view)
	var entry := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "前面的字保持静止　　　　")
	var bubble := ChatBubbleFactory.append(rows, 1, entry) as AgentBubble
	var panel := SteppedPanel.new()
	view.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.glyphs.messages = rows
	panel.on_agent_start(1)
	panel.set_visual_visible(true, false)
	await draw_frame(panel, 1.0)
	for i in 5:
		await draw_frame(panel, 0.05)
	var blank := view.get_texture().get_image()
	if during_refresh:
		# New glyphs can arrive while a turn is clearing its charge history.
		panel.start_full_refresh()
	entry.body += "墨墨"
	panel.on_message_update(1, "墨墨", OpenAiClient.STREAM_KIND_CONTENT)
	await draw_frame(panel, 0.04)
	assert(panel.glyphs.cells.is_empty())
	bubble.refresh(entry)
	await draw_frame(panel, 0.01)
	assert(panel.glyphs.cells.size() == 2 and panel.glyphs.printed != Vector4.ZERO)
	var first := Rect2i(panel.glyphs.cells[0]).abs()
	first.position += Vector2i(bubble.markdown_label.global_position)
	var second := Rect2i(panel.glyphs.cells[1]).abs()
	second.position += Vector2i(bubble.markdown_label.global_position)
	await draw_frame(panel, 0.024)
	var early := view.get_texture().get_image()
	await draw_frame(panel, 0.042)
	var later := view.get_texture().get_image()
	await draw_frame(panel, 0.065)
	var solid := view.get_texture().get_image()
	for i in 9:
		await draw_frame(panel, 0.05)
	var settled := view.get_texture().get_image()
	assert(panel.glyphs.cells.is_empty() and panel.glyphs.printed == Vector4.ZERO)
	check_reverse(first, blank, early, solid, settled)
	check_reverse(second, blank, later, solid, settled)
	var fixed := Rect2i(0, first.position.y, first.position.x / 2, first.size.y)
	for image: Image in [early, later, solid, settled]:
		assert(image.get_region(fixed).get_data() == blank.get_region(fixed).get_data())
	panel.reset_charge()
	await draw_frame(panel, 0.05)
	assert(settled.get_data() == view.get_texture().get_image().get_data())
	view.free()
	pass


func check_reverse(rect: Rect2i, blank: Image, reverse: Image, bold: Image, final_print: Image) -> void:
	var strokes := 0
	var reversed := 0
	var field := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var paper := blank.get_pixel(x, y).get_luminance()
			var target := absf(final_print.get_pixel(x, y).get_luminance() - paper)
			var pulse := absf(reverse.get_pixel(x, y).get_luminance() - paper)
			var ink := absf(bold.get_pixel(x, y).get_luminance() - paper)
			if target > 0.54:
				strokes += 1
				if pulse < 0.29 and ink > 0.52:
					reversed += 1
			elif target < 0.06 and pulse > 0.22:
				field += 1
	assert(strokes > 10 and reversed > strokes * 0.80 and field > 7, str(strokes, " ", reversed, " ", field))
	pass


func final_batch_can_settle_but_never_blocks_stop_or_next_run_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 300))
	var panel := SteppedPanel.new()
	panel.glyphs.messages = make_messages(view)
	view.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.on_agent_start(1)
	panel.set_visual_visible(true, false)
	panel.step_panel(3.0)
	panel.on_message_update(1, "最后一字", OpenAiClient.STREAM_KIND_CONTENT)
	panel.on_agent_end(1, "")
	assert(not panel.closing and panel.glyphs.is_printing())
	panel.on_agent_start(2)
	await tree.process_frame
	assert(panel.opening and not panel.closing and panel.glyphs.pending == 0)
	panel.step_panel(3.0)
	panel.on_message_update(2, "字", OpenAiClient.STREAM_KIND_CONTENT)
	await panel.on_agent_end(2, "Stop.")
	assert(not panel.glyphs.is_printing() and panel.presence_target == 0.0)
	panel.on_agent_start(3)
	panel.step_panel(3.0)
	panel.on_message_update(3, "结束", OpenAiClient.STREAM_KIND_CONTENT)
	panel.on_agent_end(3, "")
	assert(not panel.closing)
	panel.step_panel(0.25)
	await tree.process_frame
	await tree.process_frame
	assert(panel.closing and panel.full_refresh != null)
	panel.step_panel(1.0)
	await tree.process_frame
	assert(panel.presence == 0.0)
	view.free()
	pass
