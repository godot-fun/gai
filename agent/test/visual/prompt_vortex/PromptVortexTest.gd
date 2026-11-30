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
