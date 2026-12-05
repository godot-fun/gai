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
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		assert(text.contains("\"visual_prompt_vortex\""), "missing visual_prompt_vortex in %s" % locale_path)
	pass


## The interface behind must stay visible: the wall paints its own ink and nothing else, so no
## dimming, field tint or vignette is allowed to cover the chat.
static func vortex_paints_only_its_own_ink_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/ui/visuals/prompt_vortex/PromptVortex.gdshader")
	for veil: String in ["screen_dim", "screen_lift", "field_color", "vignette_strength", "glow_gain"]:
		assert(not source.contains(veil), "the vortex must not veil the interface: %s" % veil)
	assert(source.contains("vec3 treated = mix(screen, ink, clamp(vortex.a, 0.0, 1.0))"))
	pass


static func logo_uses_live_theme_accent_test() -> void:
	var script_source := FileAccess.get_file_as_string("res://agent/ui/visuals/prompt_vortex/PromptVortex.gd")
	var shader_source := FileAccess.get_file_as_string("res://agent/ui/visuals/prompt_vortex/PromptVortex.gdshader")
	assert(script_source.contains("gdf.events.theme_changed.connect(update_theme_presentation)"))
	assert(script_source.contains("gdf.events.theme_color_changed.connect(update_theme_presentation)"))
	assert(script_source.contains("VisualColor.appearance_color(ThemeColor.accent_theme_color())"))
	assert(shader_source.contains("uniform vec4 logo_color"))
	assert(shader_source.contains("logo_color.rgb * banner"))
	assert(not shader_source.contains("mix(ink_color.rgb, vec3(1.0), logo_fade)"))
	pass


static func art_wall_keeps_every_prompt_row_test() -> void:
	assert(PromptVortex.ART_LINES.size() == 65)
	for line: String in PromptVortex.ART_LINES:
		assert(StringUtils.is_not_blank(line))
	assert(PromptVortex.LOGO_LINES.size() == 5)
	pass


static func wall_layout_fits_the_surface_test() -> void:
	var font := Fonts.code()
	var layout := PromptVortex.wall_layout(Vector2i(1920, 1080), font)
	var rows: int = layout["rows"]
	var font_size: int = layout["font_size"]
	var cell_width: float = layout["cell_width"]
	var columns: int = layout["columns"]
	var top: int = layout["top"]
	assert(rows == PromptVortex.ART_LINES.size())
	# One character cell per surface row, and a line height of 1.3 cells, exactly like the site.
	assert(font_size == maxi(1, roundi(float(floori(1080.0 / float(rows))) * PromptVortex.CELL_FONT_RATIO)))
	assert(columns >= 1)
	assert(float(columns) * cell_width <= 1920.0 + 0.5)
	assert(float(columns + 1) * cell_width > 1920.0)
	# The art block is centred, so it overflows top and bottom on a short surface.
	assert(top == roundi(float(1080 - rows * font_size) * 0.5))
	pass


static func wall_layout_scales_with_resolution_test() -> void:
	var font := Fonts.code()
	var small := PromptVortex.wall_layout(Vector2i(1280, 720), font)
	var large := PromptVortex.wall_layout(Vector2i(2560, 1440), font)
	# Doubling the surface doubles the character cell, so the column count stays comparable.
	assert(large["font_size"] > small["font_size"])
	assert(large["cell_width"] > small["cell_width"])
	assert(int(large["columns"]) >= int(small["columns"]) - 8)
	assert(int(large["columns"]) <= int(small["columns"]) + 8)
	pass


static func logo_origin_centres_the_banner_test() -> void:
	var origin := PromptVortex.logo_origin_cell(147, 65)
	assert(origin.x == roundi(float(147 - PromptVortex.LOGO_LINES[0].length()) * 0.5) - PromptVortex.LOGO_PADDING_CELLS)
	assert(origin.y == roundi(float(65 - PromptVortex.LOGO_LINES.size()) * 0.5) - PromptVortex.LOGO_PADDING_CELLS)
	# A grid narrower than the banner still starts at the left edge.
	assert(PromptVortex.logo_origin_cell(20, 65).x == -PromptVortex.LOGO_PADDING_CELLS)
	pass


static func wordmark_cell_replaced_follows_the_site_rule_test() -> void:
	assert(not PromptVortex.wordmark_cell_replaced("    ", 1))
	assert(PromptVortex.wordmark_cell_replaced("_|_ ", 2))
	# A blank cell next to a stroke is part of the wordmark, so its swirl character is dissolved.
	assert(PromptVortex.wordmark_cell_replaced("_|_ ", 3))
	assert(PromptVortex.wordmark_cell_replaced(" |  ", 0))
	# ... but a blank cell with blank neighbours keeps its swirling character.
	assert(not PromptVortex.wordmark_cell_replaced(" |  ", 3))
	pass


static func logo_mask_marks_strokes_and_their_neighbours_test() -> void:
	var image := PromptVortex.logo_mask_image()
	var cells := PromptVortex.logo_cell_count()
	var padding := PromptVortex.LOGO_PADDING_CELLS
	assert(image.get_size() == cells)
	assert(cells.x == PromptVortex.LOGO_LINES[0].length() + padding * 2)
	# A blank cell next to a stroke is replaced as well, so the swirl is dissolved around the glyph.
	assert(image.get_pixel(padding + 2, padding).r > 0.5)
	# The padded ring around the banner stays empty.
	assert(image.get_pixel(0, 0).r < 0.5)
	assert(image.get_pixel(cells.x - 1, cells.y - 1).r < 0.5)
	# Strokes and their neighbours cover part of the box, never all of it.
	var replaced := 0
	for row in range(cells.y):
		for column in range(cells.x):
			if image.get_pixel(column, row).r > 0.5:
				replaced += 1
	assert(replaced > 20)
	assert(replaced < cells.x * cells.y)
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
	effect.queue_free()
	await scene_tree.process_frame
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
	effect.collect_sentences("Rewriting the wall from the answer stream. It keeps")
	assert(effect.pending_sentences.size() == 1)
	assert(effect.pending_sentences[0] == "Rewriting the wall from the answer stream.")
	# The unfinished tail waits for the rest of the sentence.
	assert(effect.sentence_buffer == " It keeps")
	effect.collect_sentences(" only whole sentences. Done")
	assert(effect.pending_sentences.size() == 2)
	assert(effect.pending_sentences[1] == "It keeps only whole sentences.")
	effect.flush_sentence_buffer()
	assert(effect.pending_sentences.size() == 3)
	assert(effect.pending_sentences[2] == "Done")
	assert(effect.sentence_buffer.is_empty())
	effect.free()
	pass


func reasoning_and_tool_text_never_reach_the_wall_test() -> void:
	var effect := PromptVortex.new()
	effect.on_message_update(1, "thinking about the next tool call.", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.pending_sentences.is_empty())
	assert(effect.sentence_buffer.is_empty())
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
