static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PROMPT_VORTEX)
	assert(effect != null)
	assert(effect.get_script() == PromptVortex)
	effect.free()
	pass


static func visual_script_instantiates_test() -> void:
	var effect: Variant = PromptVortex.new()
	assert(effect.get_script() == PromptVortex)
	effect.free()
	pass


## The toolbar popup looks these keys up from the [VisualControl.Type] name, so a missing one shows
## the raw key instead of the effect's name.
static func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		assert(text.contains("\"visual_prompt_vortex\""), "missing visual_prompt_vortex in %s" % locale_path)
	pass


static func art_wall_keeps_every_prompt_row_test() -> void:
	assert(PromptVortex.ART_LINES.size() == 65)
	for line: String in PromptVortex.ART_LINES:
		assert(StringUtils.is_not_blank(line))
	pass


static func logo_mask_matches_the_dot_matrix_test() -> void:
	var image := PromptVortex.logo_mask_image()
	assert(image.get_width() == PromptVortex.LOGO_LINES[0].length())
	assert(image.get_height() == PromptVortex.LOGO_LINES.size())
	for row in image.get_height():
		var line := PromptVortex.LOGO_LINES[row]
		assert(line.length() == image.get_width())
		for column in image.get_width():
			assert((image.get_pixel(column, row).r > 0.5) == (line[column] == "#"))
	assert(image.get_pixel(0, 0).r == 0.0)
	assert(image.get_pixel(2, 0).r == 1.0)
	pass


static func strips_preserve_character_width_and_bound_long_lines_test() -> void:
	var painter := PromptVortex.WallPainter.new()
	painter.lines.resize(1)
	var latin := painter.set_line(0, "AB")
	var chinese := painter.set_line(0, "文字")
	var long_line := painter.set_line(0, "文字".repeat(200))
	assert(latin > 2 * PromptVortex.STRIP_PADDING)
	assert(chinese > latin)
	assert(chinese < long_line and long_line <= PromptVortex.STRIP_WIDTH)
	painter.free()
	pass


static func logo_fade_ramps_over_two_seconds_test() -> void:
	assert(is_equal_approx(PromptVortex.logo_fade_for(0.0), 0.0))
	assert(PromptVortex.logo_fade_for(1000.0) > 0.5)
	assert(is_equal_approx(PromptVortex.logo_fade_for(2000.0), 1.0))
	assert(is_equal_approx(PromptVortex.logo_fade_for(90000.0), 1.0))
	var previous := 0.0
	for step in range(20):
		var fade := PromptVortex.logo_fade_for(float(step) * 100.0)
		assert(fade >= previous)
		previous = fade
	pass


func advance_accumulates_milliseconds_test() -> void:
	var effect := PromptVortex.new()
	effect.advance(1.5)
	assert(is_equal_approx(effect.elapsed_ms, 1500.0))
	effect.advance(-3.0)
	assert(is_equal_approx(effect.elapsed_ms, 1500.0))
	effect.reset_vortex()
	assert(effect.elapsed_ms == 0.0)
	effect.free()
	pass


func a_frame_stall_does_not_skip_the_reveal_test() -> void:
	var effect := PromptVortex.new()
	effect.set_visual_visible(true, false)
	effect._process(2.0)
	assert(is_equal_approx(effect.elapsed_ms, PromptVortex.MAX_MOTION_STEP * 1000.0))
	effect.set_visual_visible(false, false)
	effect._process(2.0)
	assert(is_equal_approx(effect.elapsed_ms, PromptVortex.MAX_MOTION_STEP * 1000.0))
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect := PromptVortex.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.surface != null)
	assert(effect.vortex_material != null)
	assert(effect.vortex_material.shader == PromptVortex.VORTEX_SHADER)
	assert(effect.logo_mask_texture != null)
	assert(effect.wall_viewport != null)
	assert(effect.vortex_material.get_shader_parameter("logo_color") == VisualColor.appearance_color(ThemeColor.accent_theme_color()))
	assert(effect.vortex_material.get_shader_parameter("light_theme") == ThemeColor.is_light_theme())
	effect.queue_free()
	await scene_tree.process_frame
	pass


func resize_keeps_the_running_wall_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := PromptVortex.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.size = Vector2(1280, 720)
	effect.advance(4.0)
	effect.append_wall_sentence("从这里开始。")
	var strip := effect.wall_painter.lines[0]
	var atlas_size := effect.wall_viewport.size
	effect.size = Vector2(420, 800)
	assert(effect.vortex_material.get_shader_parameter("screen_px") == effect.size)
	assert(effect.wall_viewport.size == atlas_size)
	assert(effect.wall_painter.lines[0] == strip)
	assert(effect.wall_line(0) == "从这里开始。")
	assert(effect.elapsed_ms == 4000.0)
	effect.queue_free()
	await tree.process_frame
	pass


func swapping_one_strip_preserves_the_outgoing_line_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := PromptVortex.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	var spare := PromptVortex.ART_LINES.size()
	var first := effect.wall_painter.lines[0]
	var next := effect.wall_painter.lines[1]
	var original := effect.row_info[0]
	effect.advance(3.0)
	effect.append_wall_sentence("New text.")
	assert(effect.wall_painter.lines.size() == spare + 1)
	assert(effect.wall_painter.lines[0] != first)
	assert(effect.wall_painter.lines[1] == next)
	assert(effect.wall_painter.lines[spare] == first)
	assert(effect.row_info[spare] == original)
	assert(effect.row_info[0].y == 3.0)
	effect.on_agent_start(2)
	assert(effect.wall_line(0) == PromptVortex.ART_LINES[0])
	assert(effect.row_info[0] == original)
	assert(effect.wall_painter.lines[spare] == null)
	effect.queue_free()
	await tree.process_frame
	pass


## Exercise the actual shader on a transparent viewport when a rendering driver is available.
## A fresh line starts on the old ink, the eye stays clear, and a full wall of short replies
## must still have visible, moving type in all four quadrants after a long run.
func rendered_vortex_motion_and_transparency_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.transparent_bg = true
	view.size = Vector2i(640, 360)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await tree.process_frame
	var visuals := VisualControl.new()
	view.add_child(visuals)
	var effect := SimulateAgent.prepare_effect(visuals, VisualControl.Type.PROMPT_VORTEX) as PromptVortex
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.advance(6.0)
	for frame in 3:
		await RenderingServer.frame_post_draw
	var initial := view.get_texture().get_image()
	effect.append_wall_sentence("你好。")
	for frame in 2:
		await RenderingServer.frame_post_draw
	var swapped := view.get_texture().get_image()
	# The same ink is now at the bottom of the texture. Linear filtering can round the last bit.
	var original_pixels := initial.get_data()
	var swapped_pixels := swapped.get_data()
	for index in range(3, original_pixels.size(), 4):
		assert(absi(original_pixels[index] - swapped_pixels[index]) <= 1)
	for row in PromptVortex.ART_LINES.size():
		effect.advance(PromptVortex.SENTENCE_INTERVAL_SECONDS)
		effect.append_wall_sentence("短句。" if row % 2 == 0 else "Hello.")
	effect.advance(90.0)
	for frame in 2:
		await RenderingServer.frame_post_draw
	var before := view.get_texture().get_image()
	effect.advance(0.5)
	await RenderingServer.frame_post_draw
	var after := view.get_texture().get_image()
	await check_chat_contrast(view, effect)
	view.queue_free()
	check_quadrants(before, after)
	pass


func check_quadrants(before: Image, after: Image) -> void:
	assert(before.get_pixel(320, 155).a == 0.0)
	assert(before.get_pixel(283, 175).a > 0.5)
	assert(before.get_pixel(320, 195).a == 0.0)
	for origin: Vector2i in [Vector2i.ZERO, Vector2i(320, 0), Vector2i(0, 180), Vector2i(320, 180)]:
		var ink := 0
		var clear := 0
		var moved := 0
		for y in range(origin.y, origin.y + 180, 2):
			for x in range(origin.x, origin.x + 320, 2):
				if x > 270 and x < 370 and y > 150 and y < 210:
					continue
				var alpha := before.get_pixel(x, y).a
				if alpha == 0.0:
					clear += 1
				if alpha > 0.08:
					ink += 1
					if after.get_pixel(x, y).a < 0.04:
						moved += 1
		assert(clear > 4000 and ink > 150)
		assert(moved > ink * 0.2)
	pass


## Foreground pixels must stay intact even where the wordmark is brightest.
func check_chat_contrast(view: SubViewport, effect: PromptVortex) -> void:
	var foreground := ColorRect.new()
	foreground.size = Vector2(view.size)
	view.add_child(foreground)
	view.move_child(foreground, 0)
	for light: bool in [false, true]:
		foreground.color = Color.BLACK if light else Color.WHITE
		effect.vortex_material.set_shader_parameter("light_theme", light)
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		for y in range(160, 200):
			for x in range(275, 365):
				var color := image.get_pixel(x, y)
				var difference := color - foreground.color
				assert(maxf(absf(difference.r), maxf(absf(difference.g), absf(difference.b))) < 0.005)
	pass


static func wall_falls_back_to_the_built_in_prompts_test() -> void:
	var effect := PromptVortex.new()
	assert(effect.wall_sentences.is_empty())
	assert(effect.wall_line(0) == PromptVortex.ART_LINES[0])
	var last := PromptVortex.ART_LINES.size() - 1
	assert(effect.wall_line(last) == PromptVortex.ART_LINES[last])
	# Rows past the end of the grid still resolve to something printable.
	assert(effect.wall_line(PromptVortex.ART_LINES.size()) == PromptVortex.ART_LINES[0])
	effect.free()
	pass


func sentences_sit_on_top_of_the_wall_test() -> void:
	var effect := PromptVortex.new()
	assert(effect.append_wall_sentence("The first live sentence."))
	assert(effect.append_wall_sentence("And the second one."))
	assert(effect.wall_line(0) == "The first live sentence.")
	assert(effect.wall_line(1) == "And the second one.")
	assert(effect.wall_line(2) == PromptVortex.ART_LINES[2])
	effect.free()
	pass


func full_wall_rewrites_one_row_at_a_time_test() -> void:
	var effect := PromptVortex.new()
	var rows := PromptVortex.ART_LINES.size()
	for index in range(rows):
		effect.append_wall_sentence("sentence %d" % index)
	assert(effect.wall_sentences.size() == rows)
	var untouched: String = effect.wall_line(1)
	# Once the wall is full, the newest sentence overwrites the oldest row in place: only that row
	# changes, so the rest of the wall never jumps.
	assert(effect.append_wall_sentence("fresh sentence"))
	assert(effect.wall_sentences.size() == rows)
	assert(effect.wall_line(0) == "fresh sentence")
	assert(effect.wall_line(1) == untouched)
	assert(effect.wall_write_index == 1)
	effect.free()
	pass


func append_wall_sentence_flattens_and_skips_blank_test() -> void:
	var effect := PromptVortex.new()
	assert(not effect.append_wall_sentence("  \n "))
	assert(effect.wall_sentences.is_empty())
	assert(effect.append_wall_sentence("first line\nsecond\tcolumn"))
	assert(effect.wall_line(0) == "first line second column")
	effect.free()
	pass


func streamed_text_is_cut_into_finished_sentences_test() -> void:
	var effect := PromptVortex.new()
	effect.on_message_update(1, "Rewriting the wall from the answer stream. It keeps", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pending_sentences.size() == 1)
	assert(effect.pending_sentences[0] == "Rewriting the wall from the answer stream.")
	# The unfinished tail waits for the rest of the sentence.
	assert(effect.sentence_buffers[1] == " It keeps")
	effect.on_message_update(1, " only whole sentences. Done", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pending_sentences.size() == 2)
	assert(effect.pending_sentences[1] == "It keeps only whole sentences.")
	effect.on_message_complete(1, null)
	assert(effect.pending_sentences.size() == 3)
	assert(effect.pending_sentences[2] == "Done")
	assert(effect.sentence_buffers.is_empty())
	effect.free()
	pass


func reasoning_and_tool_text_never_reach_the_wall_test() -> void:
	var effect := PromptVortex.new()
	effect.on_message_update(1, "thinking about the next tool call.", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.pending_sentences.is_empty())
	assert(effect.sentence_buffers.is_empty())
	effect.on_message_update(1, "The wall follows the words.", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pending_sentences.size() == 1)
	effect.free()
	pass


func wall_takes_one_sentence_per_interval_test() -> void:
	var effect := PromptVortex.new()
	effect.pending_sentences.append("first sentence")
	effect.pending_sentences.append("second sentence")
	effect.pump_transcript(PromptVortex.SENTENCE_INTERVAL_SECONDS * 0.5)
	assert(effect.wall_sentences.is_empty())
	effect.pump_transcript(PromptVortex.SENTENCE_INTERVAL_SECONDS)
	assert(effect.wall_sentences.size() == 1)
	assert(effect.wall_line(0) == "first sentence")
	assert(effect.pending_sentences.size() == 1)
	effect.pump_transcript(PromptVortex.SENTENCE_INTERVAL_SECONDS)
	assert(effect.wall_sentences.size() == 2)
	assert(effect.wall_line(1) == "second sentence")
	effect.free()
	pass


func restarting_drops_pending_and_visible_sentences_test() -> void:
	var effect := PromptVortex.new()
	for index in range(PromptVortex.ART_LINES.size() + 2):
		effect.append_wall_sentence("Previous run %d" % index)
	effect.on_message_update(1, "Completed. A fragment", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_agent_start(2)
	assert(effect.pending_sentences.is_empty() and effect.sentence_buffers.is_empty())
	assert(effect.wall_sentences.is_empty() and effect.wall_write_index == 0)
	assert(effect.wall_line(0) == PromptVortex.ART_LINES[0])
	effect.free()
	pass


func concurrent_answers_keep_their_own_fragments_test() -> void:
	var effect := PromptVortex.new()
	effect.on_message_update(1, "窗外", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(2, "The last train", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(1, "下雨了。还有", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(2, " left", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_complete(2, null)
	assert(effect.pending_sentences == ["窗外下雨了。", "The last train left"])
	assert(effect.sentence_buffers[1] == "还有")
	effect.on_session_detached(1)
	assert(effect.sentence_buffers.is_empty())
	effect.free()
	pass


func long_streams_bound_the_tail_and_keep_recent_text_test() -> void:
	var effect := PromptVortex.new()
	effect.on_message_update(1, "x".repeat(PromptVortex.MAX_SENTENCE_BUFFER + 200), OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.sentence_buffers[1].length() == PromptVortex.MAX_SENTENCE_BUFFER)
	assert(effect.pending_sentences.is_empty())
	effect.on_message_update(1, "。", OpenAiClient.STREAM_KIND_CONTENT)
	for index in range(PromptVortex.MAX_PENDING_SENTENCES + 1):
		effect.on_message_update(1, "%d!" % index, OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pending_sentences.size() == PromptVortex.MAX_PENDING_SENTENCES)
	assert(effect.pending_sentences.front() == "1!")
	assert(effect.pending_sentences.back() == "%d!" % PromptVortex.MAX_PENDING_SENTENCES)
	effect.free()
	pass
