static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.BACKLANDS_MOONLIGHT)
	assert(effect is BacklandsMoonlight)
	effect.free()
	pass


func canvas_and_silhouette_layer_use_the_scene_shader_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := BacklandsMoonlight.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.layer != null)
	assert(effect.shader_material.shader == BacklandsMoonlight.SCENE_SHADER)
	assert(effect.layer.host == effect)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), BacklandsMoonlight.OVERLAY_OPACITY))
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("dark_alpha"), BacklandsMoonlight.DARK_ALPHA))
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("bright_alpha"), BacklandsMoonlight.BRIGHT_ALPHA))
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("horizon"), BacklandsMoonlight.HORIZON))
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size.max(Vector2.ONE))
	effect.free()
	pass


func agent_start_reseeds_the_whole_scene_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := BacklandsMoonlight.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var first_moon := effect.moon_center
	var first_sky_seed := effect.sky_seed
	var first_cacti := effect.cacti.duplicate()
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.cacti.size() >= BacklandsMoonlight.CACTUS_MIN_COUNT and effect.cacti.size() <= BacklandsMoonlight.CACTUS_MAX_COUNT)
	assert(effect.fireflies.size() == BacklandsMoonlight.FIREFLY_COUNT)
	assert(effect.tufts.size() == 42)
	assert(effect.moon_center.x >= 0.24 and effect.moon_center.x <= 0.72)
	assert(effect.moon_center.y >= 0.16 and effect.moon_center.y <= 0.32)
	assert(effect.moon_radius >= BacklandsMoonlight.MOON_MIN_RADIUS and effect.moon_radius <= BacklandsMoonlight.MOON_MAX_RADIUS)
	assert(effect.windmill_offset >= 0.12 and effect.windmill_offset <= 0.30 or effect.windmill_offset >= 0.66 and effect.windmill_offset <= 0.86)
	assert(effect.shader_material.get_shader_parameter("moon_center") == effect.moon_center)
	assert(effect.shader_material.get_shader_parameter("sky_seed") == effect.sky_seed)
	# The source's "Regenerate" button reseeds everything, so a second run differs.
	var changed := first_moon != effect.moon_center or not is_equal_approx(first_sky_seed, effect.sky_seed)
	for spec: BacklandsMoonlight.Cactus in first_cacti:
		changed = changed or not is_equal_approx(spec.x_fraction, effect.cacti[0].x_fraction)
	assert(changed)
	effect.free()
	pass


func silhouettes_sit_inside_the_source_layout_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := BacklandsMoonlight.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	for spec: BacklandsMoonlight.Cactus in effect.cacti:
		assert(spec.x_fraction >= 0.06 and spec.x_fraction <= 0.94)
		assert(spec.ground_y >= 0.87 and spec.ground_y <= 0.91)
		assert(spec.width < spec.height)
	for firefly: BacklandsMoonlight.Firefly in effect.fireflies:
		assert(firefly.home.x >= 0.05 and firefly.home.x <= 0.95)
		assert(firefly.home.y >= BacklandsMoonlight.FIREFLY_MIN_Y and firefly.home.y <= BacklandsMoonlight.FIREFLY_MAX_Y)
		assert(firefly.brightness >= 0.45 and firefly.brightness <= 1.0)
	effect.free()
	pass


func agent_activity_drives_the_night_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := BacklandsMoonlight.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var idle_speed := effect.rotor_speed()
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	assert(effect.rotor_gust == 1.0)
	assert(effect.rotor_speed() > idle_speed)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_backlands_moonlight\""))
	pass
