static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.ASCII_CLOUD_BANNER)
	assert(effect != null)
	assert(effect.get_script() == AsciiCloudBanner)
	effect.free()
	pass


static func shader_owns_the_full_ascii_pipeline_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/ascii_cloud_banner/AsciiCloudBanner.gdshader")
	assert(source.contains("shader_type canvas_item"))
	assert(source.contains("uniform sampler2D glyph_atlas"))
	assert(source.contains("uniform sampler2D text_map"))
	assert(source.contains("float glyph_alpha("))
	assert(source.contains("distance_to_center"))
	assert(source.contains("float wave ="))
	assert(source.contains("vertical_mask"))
	assert(source.contains("vec2 cell_size"))
	pass


static func cpu_only_rasterizes_the_real_ramp_once_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/ascii_cloud_banner/AsciiCloudBanner.gd")
	assert(source.contains("ShaderMaterial.new()"))
	assert(source.contains("const RAMP := \" .:-=+xX#8@\""))
	assert(source.contains("set_shader_parameter(\"glyph_atlas\""))
	assert(source.contains("func apply_latest_answer() -> void:"))
	assert(source.contains("func rasterize_one_glyph() -> void:"))
	assert(source.contains("ChatEntryCursor.latest_entry_text("))
	assert(source.contains("ChatEntry.KIND_AGENT"))
	assert(source.contains("set_shader_parameter(\"elapsed\""))
	assert(not source.contains("build_row"))
	assert(not source.contains("queue_redraw"))
	assert(not source.contains("SubViewport"))
	pass


static func ramp_and_streamed_slots_test() -> void:
	var effect := AsciiCloudBanner.new()
	Engine.get_main_loop().root.add_child.call_deferred(effect)
	await effect.ready
	assert(effect.ready_slots == AsciiCloudBanner.RAMP.length())
	assert(effect.cloud_material.get_shader_parameter("text_length") == 0.0)
	for index in AsciiCloudBanner.RAMP.length():
		assert(effect.glyph_slots[AsciiCloudBanner.RAMP[index]] == index)
	effect.ingest_sentence("云A云")
	var prefix := effect.text_image.get_region(Rect2i(0, 0, 3, 1))
	assert(prefix.get_pixel(0, 0) == prefix.get_pixel(2, 0))
	assert(prefix.get_pixel(0, 0).r == effect.ready_slots)
	effect.rasterize_batch(1)
	assert(effect.ready_slots == prefix.get_pixel(1, 0).r)
	effect.ingest_sentence("浪")
	assert(effect.text_image.get_region(Rect2i(0, 0, 3, 1)).get_data() == prefix.get_data())
	assert(effect.cloud_material.get_shader_parameter("text_length") == 5.0)
	effect.rasterize_batch(4)
	assert(effect.ready_slots == AsciiCloudBanner.RAMP.length() + 3)
	assert(effect.cloud_material.get_shader_parameter("ready_slots") == float(effect.ready_slots))
	effect.queue_free()
	pass


static func long_answer_replaces_only_the_oldest_cell_test() -> void:
	var effect := AsciiCloudBanner.new()
	Engine.get_main_loop().root.add_child.call_deferred(effect)
	await effect.ready
	var answer := "云浪".repeat(AsciiCloudBanner.MAX_DISPLAY_CHARACTERS >> 1)
	effect.update_answer(answer)
	var before := effect.text_image.get_data().to_float32_array()
	effect.elapsed = 1.5
	effect.update_answer(answer + "风")
	var after := effect.text_image.get_data().to_float32_array()
	assert(effect.display_text == answer.substr(1) + "风")
	assert(before.slice(2) == after.slice(2))
	assert(after[1] == effect.elapsed)
	assert(after[0] == effect.glyph_slots["风"])
	effect.update_answer("新回复")
	assert(effect.text_offset == 0)
	assert(effect.text_image.get_pixel(0, 0).r == effect.glyph_slots["新"])
	effect.queue_free()
	pass


static func compact_atlas_preserves_visible_glyphs_test() -> void:
	var effect := AsciiCloudBanner.new()
	Engine.get_main_loop().root.add_child.call_deferred(effect)
	await effect.ready
	effect.update_answer("A云")
	effect.rasterize_batch(2)
	var original := effect.slot_origin(effect.glyph_slots["云"])
	var tile := effect.atlas_image.get_region(Rect2i(original, AsciiCloudBanner.ATLAS_CELL_SIZE))
	var answer := "云"
	for index in AsciiCloudBanner.MAX_GLYPHS:
		answer += String.chr(0x5200 + index)
	effect.update_answer(answer.left(AsciiCloudBanner.MAX_DISPLAY_CHARACTERS))
	effect.elapsed = 5.0
	effect.update_answer("云" + answer.right(AsciiCloudBanner.MAX_DISPLAY_CHARACTERS - 1))
	assert(not effect.glyph_slots.has("A"))
	assert(effect.glyph_slots["云"] == AsciiCloudBanner.RAMP.length())
	assert(effect.ready_slots == AsciiCloudBanner.RAMP.length() + 1)
	var origin := effect.slot_origin(effect.glyph_slots["云"])
	assert(effect.atlas_image.get_region(Rect2i(origin, AsciiCloudBanner.ATLAS_CELL_SIZE)).get_data() == tile.get_data())
	assert(effect.glyph_slots.size() == AsciiCloudBanner.MAX_DISPLAY_CHARACTERS + AsciiCloudBanner.RAMP.length())
	assert(effect.text_image.get_pixel(AsciiCloudBanner.MAX_DISPLAY_CHARACTERS - 2, 0).r > 255.0)
	assert(effect.text_image.get_pixel(0, 0).r == effect.glyph_slots["云"])
	assert(effect.text_image.get_pixel(0, 0).g == 0.0)
	effect.queue_free()
	pass


static func completed_model_sentence_rebuilds_the_text_map_test() -> void:
	var effect := AsciiCloudBanner.new()
	effect.ingest_sentence("The model writes this cloud. 模型正在生成云浪。")
	assert(effect.display_text.contains("The model"))
	assert(effect.display_text.contains("模型正在生成云浪"))
	assert(effect.display_text.length() <= AsciiCloudBanner.MAX_DISPLAY_CHARACTERS)
	effect.free()
	pass


static func event_energy_updates_without_render_rebuild_test() -> void:
	var effect := AsciiCloudBanner.new()
	effect.on_agent_start(1)
	var initial := effect.event_energy
	effect.on_message_update(1, "smooth shader animation", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.event_energy > initial)
	effect.elapsed = 7.5
	effect.on_tool_execution_start(1, "tool", "read_file", {})
	assert(effect.event_energy == 1.6)
	assert(effect.pulse_start == effect.elapsed)
	effect.free()
	pass


static func restarting_during_dissolve_restores_the_wave_test() -> void:
	var effect := AsciiCloudBanner.new()
	Engine.get_main_loop().root.add_child.call_deferred(effect)
	await effect.ready
	effect.ingest_sentence("云浪")
	effect.on_agent_end.call_deferred(1, "")
	await Engine.get_main_loop().process_frame
	var dissolve := effect.completion_tween
	assert(dissolve != null and dissolve.is_valid())
	effect.set_completion_fade(0.4)
	effect.on_agent_start(1)
	assert(not dissolve.is_valid())
	assert(effect.cloud_material.get_shader_parameter("completion_fade") == 1.0)
	assert(effect.cloud_material.get_shader_parameter("text_length") == 0.0)
	assert(effect.cloud_material.get_shader_parameter("pulse_age") == 0.0)
	effect.queue_free()
	pass


static func presentation_uses_live_theme_accent_test() -> void:
	var effect := AsciiCloudBanner.new()
	Engine.get_main_loop().root.add_child.call_deferred(effect)
	await effect.ready
	var original_theme := ThemeColor.current_theme
	var original_color := ThemeColor.theme_color
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	AgentEvents.events.theme_changed.emit()
	var light: float = effect.cloud_material.get_shader_parameter("light_mode")
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	AgentEvents.events.theme_changed.emit()
	var dark: float = effect.cloud_material.get_shader_parameter("light_mode")
	ThemeColor.theme_color = Color("#703fdc")
	AgentEvents.events.theme_color_changed.emit()
	var purple: Color = effect.cloud_material.get_shader_parameter("ink_color")
	ThemeColor.theme_color = Color("#0ec0a8")
	AgentEvents.events.theme_color_changed.emit()
	var teal: Color = effect.cloud_material.get_shader_parameter("ink_color")
	effect.queue_free()
	ThemeColor.theme_color = original_color
	ThemeColor.current_theme = original_theme
	assert(light > dark)
	assert(not is_equal_approx(purple.h, teal.h))
	assert(teal.is_equal_approx(VisualColor.neon_color(Color("#0ec0a8"))))
	pass


static func locale_names_exist_test() -> void:
	for locale_path in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_ascii_cloud_banner\""))
	pass
