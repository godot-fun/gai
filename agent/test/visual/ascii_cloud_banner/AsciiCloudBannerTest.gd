static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.ASCII_CLOUD_BANNER)
	assert(effect != null)
	assert(effect.get_script() == AsciiCloudBanner)
	effect.free()
	pass


static func shader_owns_the_full_ascii_pipeline_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/ui/visuals/ascii_cloud_banner/AsciiCloudBanner.gdshader")
	assert(source.contains("shader_type canvas_item"))
	assert(source.contains("uniform sampler2D glyph_atlas"))
	assert(source.contains("float glyph_alpha("))
	assert(source.contains("distance_to_center"))
	assert(source.contains("float wave ="))
	assert(source.contains("vertical_mask"))
	assert(source.contains("vec2 cell_size"))
	pass


static func cpu_only_rasterizes_the_real_ramp_once_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/ui/visuals/ascii_cloud_banner/AsciiCloudBanner.gd")
	assert(source.contains("ShaderMaterial.new()"))
	assert(source.contains("const RAMP := \" .:-=+xX#8@\""))
	assert(source.contains("SubViewport.UPDATE_ONCE"))
	assert(source.contains("set_shader_parameter(\"glyph_atlas\""))
	assert(source.contains("set_shader_parameter(\"elapsed\""))
	assert(not source.contains("build_row"))
	assert(not source.contains("queue_redraw"))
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
	var source := FileAccess.get_file_as_string("res://agent/ui/visuals/ascii_cloud_banner/AsciiCloudBanner.gd")
	assert(source.contains("VisualColor.appearance_color(ThemeColor.accent_theme_color())"))
	assert(source.contains("gdf.events.theme_changed.connect(update_theme_presentation)"))
	assert(source.contains("gdf.events.theme_color_changed.connect(update_theme_presentation)"))
	assert(not source.contains("Color(\"f5654a\")"))
	pass


static func locale_names_exist_test() -> void:
	for locale_path in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_ascii_cloud_banner\""))
	pass
