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


static func completed_model_sentence_rebuilds_the_text_map_test() -> void:
	var effect := AsciiCloudBanner.new()
	effect.display_text = "..."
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
	effect.on_tool_execution_start(1, "tool", "read_file", {})
	assert(effect.event_energy == 1.6)
	effect.free()
	pass


static func presentation_uses_live_theme_accent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/ascii_cloud_banner/AsciiCloudBanner.gd")
	assert(source.contains("VisualColor.appearance_color(ThemeColor.accent_theme_color())"))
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
	assert(not source.contains("Color(\"f5654a\")"))
	pass


static func locale_names_exist_test() -> void:
	for locale_path in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_ascii_cloud_banner\""))
	pass
