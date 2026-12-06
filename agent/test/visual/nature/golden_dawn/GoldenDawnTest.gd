static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.GOLDEN_DAWN)
	assert(effect is GoldenDawn)
	effect.free()
	pass


func the_scene_composites_once_above_the_chat_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenDawn.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.layer != null)
	assert(effect.layer.host == effect)
	assert(effect.shader_material.shader == GoldenDawn.SKY_SHADER)
	assert(effect.canvas.get_parent() == effect.composite_viewport)
	assert(effect.layer.get_parent() == effect.composite_viewport)
	# Sky and land paint opaque into the composite; the transcript only sees the painting through
	# the display's brightness-weighted alpha, which keeps the dark lower half see-through.
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), GoldenDawn.BUFFER_OPACITY))
	assert(effect.composite_viewport.size == Vector2i(1280, 600))
	assert(effect.display.texture == effect.composite_viewport.get_texture())
	var overlay: ShaderMaterial = effect.display.material
	assert(overlay != null)
	assert(overlay.shader == GoldenDawn.OVERLAY_SHADER)
	assert(is_equal_approx(overlay.get_shader_parameter("bright_alpha"), GoldenDawn.SKY_OPACITY))
	assert(is_equal_approx(overlay.get_shader_parameter("dark_alpha"), GoldenDawn.LAND_OPACITY))
	assert(GoldenDawn.LAND_OPACITY < GoldenDawn.SKY_OPACITY)
	assert(GoldenDawn.SKY_OPACITY < 1.0)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.unit_scale(), effect.size.y / GoldenDawn.SOURCE_SIZE))
	assert(effect.shader_material.get_shader_parameter("star_center") == Vector2(effect.star_fraction, effect.star_height_fraction))
	effect.set_visual_visible(false, false)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func the_landscape_spans_the_visible_width_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenDawn.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1200.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	# One source pixel per screen pixel, so 1200px of overlay is 1200 source px of landscape.
	assert(is_equal_approx(effect.frame_source_width(), 1200.0))
	assert(effect.mountains.size() > 100)
	assert(is_equal_approx(effect.mountains[0].x, 0.0))
	assert(effect.mountains[effect.mountains.size() - 1].x <= effect.frame_source_width())
	# The source lerps the ridge between H * 0.08 and H * 0.28 and never lets it reach the ground.
	var horizon := GoldenDawn.HORIZON * GoldenDawn.SOURCE_SIZE
	for point: Vector2 in effect.mountains:
		assert(point.y <= horizon - GoldenDawn.MOUNTAIN_PEAK_MIN + 0.001)
		assert(point.y >= horizon - GoldenDawn.MOUNTAIN_PEAK_MAX - 0.001)
	assert(effect.ridge.size() == GoldenDawn.RIDGE_X_POINTS.size())
	assert(effect.pines.size() >= GoldenDawn.PINE_MIN_COUNT)
	assert(effect.pines.size() <= GoldenDawn.PINE_MAX_COUNT - 1)
	for pine: GoldenDawn.Pine in effect.pines:
		assert(is_equal_approx(pine.base_y, GoldenDawn.TERRAIN * GoldenDawn.SOURCE_SIZE))
		assert(pine.height >= GoldenDawn.PINE_HEIGHT_MIN)
		assert(pine.height <= GoldenDawn.PINE_HEIGHT_MAX)
		assert(pine.x >= effect.frame_source_width() * GoldenDawn.PINE_CLAMP)
		assert(pine.x <= effect.frame_source_width() * (1.0 - GoldenDawn.PINE_CLAMP))
	assert(effect.birds.size() >= GoldenDawn.BIRD_MIN_COUNT)
	assert(effect.birds.size() <= GoldenDawn.BIRD_MAX_COUNT - 1)
	for bird: GoldenDawn.Bird in effect.birds:
		assert(bird.position.y >= GoldenDawn.BIRD_Y_RANGE.x * GoldenDawn.SOURCE_SIZE)
		assert(bird.position.y <= GoldenDawn.BIRD_Y_RANGE.y * GoldenDawn.SOURCE_SIZE)
		assert(bird.size >= GoldenDawn.BIRD_SIZE_RANGE.x)
		assert(bird.size <= GoldenDawn.BIRD_SIZE_RANGE.y)
	effect.free()
	pass


func pines_stand_either_side_of_the_cabin_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenDawn.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var cabin_x := effect.cabin_center_x()
	assert(cabin_x >= 0.38 * effect.frame_source_width())
	assert(cabin_x <= 0.62 * effect.frame_source_width())
	var half := effect.pines.size() / 2
	for index in range(effect.pines.size()):
		var pine: GoldenDawn.Pine = effect.pines[index]
		# Pines are kept clear of the cabin itself, whichever side of it they land on.
		if index < half:
			assert(pine.x <= cabin_x - 0.09 * effect.frame_source_width() + 0.001)
		else:
			assert(pine.x >= cabin_x + 0.08 * effect.frame_source_width() - 0.001)
	# The star hangs in the upper sky, clear of the mountains.
	assert(effect.star_fraction >= 0.12)
	assert(effect.star_fraction <= 0.45)
	assert(effect.star_height_fraction >= 0.06)
	assert(effect.star_height_fraction <= 0.22)
	assert(effect.star_height_fraction < GoldenDawn.HORIZON)
	effect.free()
	pass


func agent_start_regenerates_the_scene_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenDawn.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var first_sky_seed := effect.sky_seed
	var first_mountain_seed := effect.mountain_seed
	var first_cabin := effect.cabin_fraction
	var first_mountains := effect.mountains.duplicate()
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.smoke_time == 0.0)
	assert(effect.success_pulse == 0.0)
	assert(effect.shader_material.get_shader_parameter("sky_seed") == effect.sky_seed)
	# The source's "Regenerate" reseeds everything, so a second run is a different dawn.
	var changed := not is_equal_approx(first_sky_seed, effect.sky_seed) or first_mountain_seed != effect.mountain_seed
	changed = changed or not is_equal_approx(first_cabin, effect.cabin_fraction)
	for index in range(mini(first_mountains.size(), effect.mountains.size())):
		changed = changed or not is_equal_approx(first_mountains[index].y, effect.mountains[index].y)
	assert(changed)
	effect.free()
	pass


func resizing_keeps_the_same_landscape_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenDawn.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(600.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var seed_before := effect.mountain_seed
	var sky_before := effect.sky_seed
	var first_mountains := effect.mountains.duplicate()
	var first_pines := effect.pines.size()
	effect.size = Vector2(1000.0, 800.0)
	effect.on_resized()
	await tree.process_frame
	assert(effect.mountain_seed == seed_before)
	assert(is_equal_approx(effect.sky_seed, sky_before))
	# The same seeded noise line simply extends to the new width.
	for index in range(mini(first_mountains.size(), effect.mountains.size())):
		assert(is_equal_approx(first_mountains[index].y, effect.mountains[index].y))
	assert(effect.mountains.size() > first_mountains.size())
	assert(effect.mountains[effect.mountains.size() - 1].x <= 1000.0)
	assert(effect.pines.size() == first_pines)
	effect.free()
	pass


func agent_activity_drives_the_dawn_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenDawn.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var calm_brightness := effect.window_brightness()
	effect.on_turn_start(1)
	assert(effect.target_reasoning_energy >= 0.30)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.30)
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	effect.on_tool_execution_end(1, "call-1", "read_file", AgentToolResult.new())
	assert(effect.target_success_pulse == 1.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_message_complete(1, null)
	assert(effect.target_success_pulse > 0.0)
	effect.tool_pulse = 1.0
	effect.success_pulse = 1.0
	assert(effect.window_brightness() > calm_brightness)
	effect.tool_pulse = 0.0
	effect.success_pulse = 0.0
	effect.failure_pulse = 1.0
	assert(effect.window_brightness() < calm_brightness)
	# A streamed reply hurries the chimney and the wings along.
	effect.failure_pulse = 0.0
	effect.response_energy = 1.0
	var phase_before := effect.birds[0].phase
	effect.step_birds(0.5)
	assert(effect.birds[0].phase > phase_before)
	effect.free()
	pass


func smoke_wisps_follow_the_sources_curves_test() -> void:
	# A wisp is the source's control points splined, so it is longer than its control curve.
	var control := PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(0.0, -7.0),
		Vector2(6.0, -15.0),
		Vector2(3.0, -24.0),
		Vector2(-4.0, -32.0)])
	var points := GoldenDawn.curve_points(control, 10)
	assert(points.size() == 2 * 10 + 1)
	assert(points[0].is_equal_approx(control[1]))
	assert(points[points.size() - 1].is_equal_approx(control[control.size() - 2]))
	assert(points[points.size() - 1].y < control[1].y)
	# Fewer than four control points cannot steer a spline, so the source's shape passes through.
	assert(GoldenDawn.curve_points(PackedVector2Array([Vector2.ZERO]), 10).size() == 1)
	pass


func the_painting_has_no_vignette_ring_test() -> void:
	# The source's stepped edge vignette is dropped: a full-window overlay must not darken the
	# frame border, or the sidebar and toolbar icons behind it disappear.
	var shader_code := FileAccess.get_file_as_string("res://agent/views/visuals/nature/golden_dawn/GoldenDawnSky.gdshader")
	assert(not shader_code.contains("vignette"))
	assert(not shader_code.contains("VIGNETTE"))
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_golden_dawn\""))
	pass
