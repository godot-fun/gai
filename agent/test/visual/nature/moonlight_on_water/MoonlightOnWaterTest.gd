static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.MOONLIGHT_ON_WATER)
	assert(effect is MoonlightOnWater)
	effect.free()
	pass


func painted_buffer_and_water_split_the_rect_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := MoonlightOnWater.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 720.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.sky_viewport != null)
	assert(effect.sky_material.shader == MoonlightOnWater.SKY_SHADER)
	assert(effect.mirror_material.shader == MoonlightOnWater.MIRROR_SHADER)
	assert(effect.water_material.shader == MoonlightOnWater.WATER_SHADER)
	assert(effect.sky_canvas.material == effect.sky_material)
	assert(effect.figure_layer.host == effect)
	assert(effect.mirror_material.get_shader_parameter("sky_texture") == effect.sky_viewport.get_texture())
	assert(effect.water_material.get_shader_parameter("sky_texture") == effect.sky_viewport.get_texture())
	assert(is_equal_approx(effect.mirror_material.get_shader_parameter("overlay_opacity"), MoonlightOnWater.OVERLAY_OPACITY))
	# The painted buffer covers the sky only; the water canvas must start exactly at the waterline
	# and both canvases together must tile the whole effect without a gap or an overlap.
	assert(is_equal_approx(effect.mirror_canvas.size.y + effect.water_canvas.size.y, effect.size.y))
	assert(is_equal_approx(effect.water_canvas.position.y, effect.mirror_canvas.size.y))
	assert(is_equal_approx(effect.mirror_canvas.size.x, effect.size.x))
	assert(is_equal_approx(effect.water_canvas.size.x, effect.size.x))
	assert(effect.sky_viewport.size == Vector2i(roundi(effect.size.x), roundi(effect.size.y * MoonlightOnWater.HORIZON)))
	assert(effect.sky_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.set_visual_visible(false, false)
	assert(effect.sky_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func agent_start_reseeds_the_night_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := MoonlightOnWater.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var first_seed := effect.night_seed
	var first_moon := Vector2(effect.moon_x, effect.moon_y)
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.moon_x >= 0.2 and effect.moon_x <= 0.8)
	assert(effect.moon_y >= 0.16 and effect.moon_y <= 0.4)
	assert(effect.moon_radius >= MoonlightOnWater.MOON_RADIUS_MIN and effect.moon_radius <= MoonlightOnWater.MOON_RADIUS_MAX)
	assert(effect.crescent >= 0.45 and effect.crescent <= 0.8)
	assert(effect.figure_x >= 0.42 and effect.figure_x <= 0.58)
	assert(effect.head_unit >= MoonlightOnWater.HEAD_UNIT_MIN and effect.head_unit <= MoonlightOnWater.HEAD_UNIT_MAX)
	assert(absf(effect.parasol_tilt) <= MoonlightOnWater.PARASOL_TILT)
	assert(effect.sky_material.get_shader_parameter("seed") == effect.night_seed)
	assert(effect.sky_material.get_shader_parameter("moon_radius") == effect.moon_radius)
	# "Each load a new night": a second run reseeds the moon and the tree-line.
	var changed := not is_equal_approx(first_seed, effect.night_seed) or first_moon != Vector2(effect.moon_x, effect.moon_y)
	assert(changed)
	effect.free()
	pass


func figure_geometry_is_head_relative_test() -> void:
	var feet := Vector2(400.0, 528.0)
	var head := 26.0
	assert(MoonlightOnWater.figure_point(feet.x, feet.y, head, 0.0, 7.0) == Vector2(400.0, 528.0 - 7.0 * head))
	assert(MoonlightOnWater.figure_point(feet.x, feet.y, head, -1.0, 0.0) == Vector2(400.0 - head, 528.0))
	# The torso curve must stay inside the figure's silhouette box and stay smooth.
	var torso := PackedVector2Array([
		MoonlightOnWater.figure_point(feet.x, feet.y, head, -1.32, 6.0),
		MoonlightOnWater.figure_point(feet.x, feet.y, head, -0.72, 4.5),
		MoonlightOnWater.figure_point(feet.x, feet.y, head, -0.9, 3.3),
		MoonlightOnWater.figure_point(feet.x, feet.y, head, 0.9, 3.3),
		MoonlightOnWater.figure_point(feet.x, feet.y, head, 1.32, 6.0),
		MoonlightOnWater.figure_point(feet.x, feet.y, head, 0.45, 6.25),
		MoonlightOnWater.figure_point(feet.x, feet.y, head, -0.45, 6.25)])
	var curve := MoonlightOnWater.curve_through(torso, 8)
	assert(curve.size() > torso.size())
	assert(Geometry2D.triangulate_polygon(curve).size() > 0)
	for point: Vector2 in curve:
		assert(point.x > feet.x - 1.6 * head and point.x < feet.x + 1.6 * head)
		assert(point.y < feet.y)
	pass


func agent_activity_drives_the_moonlight_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := MoonlightOnWater.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.wobble_phase, fmod(effect.night_seed, TAU)))
	assert(effect.water_material.get_shader_parameter("wobble_phase") == effect.wobble_phase)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_moonlight_on_water\""))
	pass
