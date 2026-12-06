static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.WARPED_TEXT_WALL)
	assert(effect != null)
	assert(effect.get_script() == WarpedTextWall)
	effect.free()
	pass


static func top_is_crisp_and_bottom_is_warped_test() -> void:
	assert(WarpedTextWall.warp_falloff(0.0, 800.0) == 0.0)
	assert(WarpedTextWall.warp_falloff(400.0, 800.0) > 0.2)
	assert(WarpedTextWall.warp_falloff(787.0, 800.0) == 1.0)
	var top := WarpedTextWall.warp_displacement(Vector2(300.0, 0.0), 2.0, Vector2(1200.0, 800.0))
	var bottom := WarpedTextWall.warp_displacement(Vector2(300.0, 785.0), 2.0, Vector2(1200.0, 800.0))
	assert(top == Vector2.ZERO)
	assert(bottom.length() > 1.0)
	pass


static func value_noise_is_deterministic_and_bounded_test() -> void:
	var first := WarpedTextWall.noise3(1.25, -2.5, 0.75)
	assert(is_equal_approx(first, WarpedTextWall.noise3(1.25, -2.5, 0.75)))
	assert(first >= -1.0 and first <= 1.0)
	pass


static func shader_displaces_once_per_character_cell_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gdshader")
	assert(source.contains("vec2 cell_point"))
	assert(source.contains("source_point = cell_point + displacement"))
	assert(not source.contains("source_point = pixel + displacement"))
	pass


## The reference animates source lookup, never the output lattice. Characters may morph in place,
## but their screen rows and the pixels inside each glyph cell cannot scroll or page.
static func shader_animates_source_without_moving_output_rows_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gdshader")
	var script_source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gd")
	assert(source.contains("cell_point.y / span * 3.0 - elapsed * 0.1"))
	assert(source.contains("elapsed * 0.03"))
	assert(source.contains("- elapsed * 0.08"))
	assert(source.contains("float depth = elapsed * 0.1"))
	assert(source.contains("vec2 local_pixel = mod(grid_pixel, cell_size)"))
	assert(source.contains("vec2 source_point = cell_point + displacement"))
	assert(not source.contains("local_pixel + displacement"))
	assert(not script_source.contains("% maxi(words.size(), 1)"))
	pass


## The visual is an overlay above chat: empty character cells must reveal the transcript rather
## than reproduce Nell's opaque page background.
static func shader_background_is_transparent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gdshader")
	assert(not source.contains("paper_color"))
	assert(source.contains("COLOR = vec4(ink_color.rgb, alpha * ink_alpha)"))
	assert(not source.contains("COLOR = vec4(color, 1.0)"))
	pass


static func answer_text_builds_dynamic_unicode_atlas_test() -> void:
	var effect := WarpedTextWall.new()
	effect.atlas_painter = WarpedTextWall.AtlasPainter.new()
	effect.atlas_viewport = SubViewport.new()
	effect.rebuild_glyph_atlas("回答 Answer！")
	assert(effect.glyph_slots.has("回"))
	assert(effect.glyph_slots.has("答"))
	assert(effect.glyph_slots.has("A"))
	assert(effect.atlas_painter.glyphs[0] == " ")
	effect.atlas_viewport.free()
	effect.atlas_painter.free()
	effect.free()
	pass


static func wall_contains_only_model_answer_text_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gd")
	assert(not source.contains("SOURCE_TEXT"))
	assert(not source.contains("ToolVisualDisplay.upper_name"))
	assert(source.contains("stream_kind == OpenAiClient.STREAM_KIND_CONTENT"))
	assert(source.contains("ChatEntryCursor.latest_entry_text"))
	pass


static func wall_ink_follows_theme_accent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gd")
	assert(source.contains("ThemeColor.accent_theme_color()"))
	assert(source.contains("VisualColor.appearance_color(accent)"))
	assert(not source.contains("Color(\"ff5069\")"))
	pass


static func streaming_character_map_rebuilds_are_coalesced_test() -> void:
	assert(WarpedTextWall.STREAM_REBUILD_INTERVAL == 5.0)
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gd")
	assert(source.contains("rendered_revision != source_revision and rebuild_cooldown <= 0.0"))
	assert(source.contains("rebuild_cooldown = STREAM_REBUILD_INTERVAL"))
	assert(source.contains("Image.create_from_data"))
	assert(not source.contains("image.set_pixel"))
	assert(source.contains("glyph_map_texture.update(image)"))
	assert(source.contains("var encoded_lines: Array[PackedByteArray]"))
	assert(source.count("wrapped_lines(words, 0, max_chars, grid_size.y)") == 1)
	assert(not source.contains("set_shader_parameter(\"activity\""))
	pass


func gpu_surface_enters_tree_test() -> void:
	var effect := WarpedTextWall.new()
	effect.size = Vector2(960.0, 540.0)
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.surface != null)
	assert(effect.atlas_viewport != null)
	assert(effect.glyph_map_texture != null)
	assert(effect.wall_material.shader == WarpedTextWall.WALL_SHADER)
	assert(effect.presentation_size == Vector2i(960, 540))
	effect.queue_free()
	await scene_tree.process_frame
	pass


static func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_warped_text_wall\""))
	pass
