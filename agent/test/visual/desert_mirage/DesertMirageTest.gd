extends RefCounted


static func visual_type_is_registered_test() -> void:
	var effect := Visuals.create(Visuals.Type.DESERT_MIRAGE)
	assert(effect is DesertMirage)
	effect.free()
	pass


func streams_drive_independent_layers_test() -> void:
	var effect := DesertMirage.new()
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.mirage_is_idle())
	effect.on_message_update(1, "reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_mirage > 0.0 and effect.target_flow == 0.0)
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.mirage_strength > 0.0 and effect.flow_strength == 0.0)
	var lift := effect.target_mirage
	for i in 100:
		effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_mirage == lift)
	assert(effect.target_flow > 0.9 and effect.target_flow <= 1.0)
	assert(effect.field_energy <= 1.0)
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.flow_strength > 0.0 and effect.flow_strength < effect.target_flow)
	effect.free()
	pass


## The same input schedule drives refraction, cloud advection and the ship
## at 30, 60 or 144 Hz. Include a target reaching zero partway through a step.
func motion_is_frame_rate_independent_test() -> void:
	var reference := sample_motion(60)
	for fps in [30, 144]:
		var result := sample_motion(fps)
		assert(result.size() == reference.size())
		for i in reference.size():
			assert(absf(reference[i] - result[i]) < 0.000001, str(fps, " Hz sample ", i))
	pass


func sample_motion(fps: int) -> PackedFloat64Array:
	var effect := DesertMirage.new()
	effect.on_agent_start(1)
	var samples := PackedFloat64Array()
	for section in 9:
		if section < 3:
			effect.on_message_update(1, "refracting distant towers", OpenAiClient.STREAM_KIND_REASONING)
		elif section < 6:
			effect.on_message_update(1, "the wind picks up", OpenAiClient.STREAM_KIND_CONTENT)
		elif section == 6:
			effect.on_turn_end(1)
		for frame in range(fps >> 1):
			effect.step_mirage_field(1.0 / fps)
		samples.append_array(PackedFloat64Array([effect.flow_phase, effect.mirage_strength, effect.suspension,
			effect.flow_strength, effect.radiance, effect.solar_time, effect.reveal, effect.rise_phase, effect.inversion_phase]))
	effect.free()
	return samples


func light_cycle_and_restart_test() -> void:
	var cycle := DesertMirage.ORBIT_SECONDS
	var day := DesertMirage.sun_and_moon(0.0)
	var night := DesertMirage.sun_and_moon(cycle * 0.5)
	assert(day.is_equal_approx(DesertMirage.sun_and_moon(cycle)))
	assert(day.y > 0.14 and day.w < -0.1)
	assert(night.y < -0.14 and night.w > 0.1)
	var effect := DesertMirage.new()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.solar_time = cycle - 0.025
	effect.step_mirage_field(0.05)
	assert(is_equal_approx(effect.solar_time, 0.025))
	effect.solar_time = cycle * 0.5
	var lift := effect.rise_phase
	var duct := effect.inversion_phase
	assert(lift > 0.0 and duct > 0.0)
	await effect.on_agent_end(1, "")
	effect.on_agent_start(2)
	assert(effect.solar_time == cycle * 0.5)
	assert(effect.rise_phase == lift and effect.inversion_phase == duct)
	effect.set_visual_visible(false, false)
	effect.on_agent_start(3)
	assert(effect.solar_time == 0.0 and effect.suspension == 0.0 and effect.flow_phase == 0.0)
	assert(effect.rise_phase == 0.0 and effect.inversion_phase == 0.0)
	effect.free()
	pass


func overlapping_fronts_keep_their_origins_test() -> void:
	var effect := DesertMirage.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.step_mirage_field(0.1)
	var first := effect.fronts[0]
	effect.on_tool_execution_start(2, "b", "write", {})
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	assert(first.y > 0.0 and first.z > 0.0)
	assert(effect.fronts.size() == 3 and effect.fronts[0] == first)
	assert(effect.fronts[1].x != first.x)
	assert(effect.fronts[2].x == first.x and effect.fronts[2].y == 0.0)
	assert(effect.fronts[2].w == 1.0 and effect.fronts[0].w == 0.0)
	effect.on_tool_execution_end(2, "b", "write", AgentToolResult.ok("ok"))
	assert(effect.fronts.size() == DesertMirage.FRONT_COUNT)
	assert(effect.fronts[0].x == effect.fronts[2].x and effect.fronts[2].w == 0.0)
	for i in 120:
		effect.step_mirage_field(1.0 / 60.0)
	assert(effect.fronts.is_empty())
	effect.free()
	pass


func waiting_for_a_tool_keeps_air_moving_test() -> void:
	var effect := DesertMirage.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t", "grep", {})
	for i in 300:
		effect.step_mirage_field(1.0 / 60.0)
	assert(effect.fronts.is_empty() and not effect.mirage_is_idle())
	var phase := effect.flow_phase
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.flow_phase > phase and effect.reveal == 1.0)
	await effect.on_agent_end(1, "Stop...")
	assert(effect.fronts.is_empty())
	for i in 240:
		effect.step_mirage_field(1.0 / 60.0)
	assert(effect.mirage_is_idle() and effect.reveal == 0.0)
	phase = effect.flow_phase
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.flow_phase == phase)
	effect.free()
	pass


func restart_during_the_last_wave_test() -> void:
	var effect := DesertMirage.new()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for i in 12:
		effect.step_mirage_field(0.1)
	await effect.on_agent_end(1, "network failure")
	assert(effect.fronts.size() == 1 and effect.fronts[0].w == 1.0)
	effect.step_mirage_field(0.1)
	var phase := effect.flow_phase
	var reveal := effect.reveal
	effect.on_agent_start(2)
	assert(effect.fronts.is_empty() and effect.running)
	assert(effect.flow_phase == phase and effect.reveal == reveal)
	await effect.on_agent_end(2, "")
	assert(effect.fronts[0].w == 0.0)
	effect.free()
	pass


## A queued run can start before the previous session's completion timer fires.
func previous_session_cannot_fade_the_new_run_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 450))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.DESERT_MIRAGE)
	layer.on_agent_start(-91)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	var effect := layer.current_effect as DesertMirage
	layer.on_session_stop(-91, "")
	assert(layer.finishing and not effect.running)
	layer.on_agent_start(-92)
	assert(layer.current_effect == effect and effect.running)
	await tree.create_timer(DesertMirage.CLOSE_SECONDS + 0.08).timeout
	assert(effect.visible and effect.modulate.a == 1.0)
	assert(not layer.finishing and effect.fronts.is_empty())
	view.free()
	pass


func mount_resize_and_theme_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1024, 640))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.DESERT_MIRAGE) as DesertMirage
	assert(not effect.visible and not effect.is_processing())
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.mirage_material.shader == DesertMirage.MIRAGE_SHADER)
	var city: Texture2D = effect.sky_material.get_shader_parameter("city")
	var mountains: Texture2D = effect.sky_material.get_shader_parameter("stone")
	assert(city != null and mountains != null)
	assert(effect.ray_material.get_shader_parameter("horizon") == effect.horizon.get_texture())
	assert(effect.mirage_material.get_shader_parameter("photograph") == effect.negative.get_texture())
	assert(effect.dust.multimesh.visible_instance_count == 0)
	assert(effect.horizon.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.negative.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	assert(effect.is_processing())
	for i in 8:
		effect.on_tool_execution_start(1, str(i), "read", {})
	effect.step_mirage_field(0.1)
	effect.apply_shader_state()
	assert(effect.dust.multimesh.visible_instance_count == DesertMirage.FRONT_COUNT * DesertMirage.GRAINS_PER_FRONT)
	var phase := effect.flow_phase
	for bounds: Vector2i in [Vector2i(3840, 2160), Vector2i(620, 990), Vector2i(1280, 720)]:
		view.size = bounds
		await tree.process_frame
		effect.on_theme_changed()
		effect.on_theme_color_changed()
		assert(effect.size == Vector2(bounds) and effect.screen_rect.size == effect.size)
		assert(effect.mirage_material.get_shader_parameter("resolution") == effect.size)
		assert(effect.negative.size == bounds)
		assert(effect.sky_material.get_shader_parameter("city") == city)
		assert(effect.ray_material.get_shader_parameter("city") == city)
		assert(effect.ray_material.get_shader_parameter("duct") == effect.sky_material.get_shader_parameter("duct"))
		assert(effect.ray_material.get_shader_parameter("camera") == effect.film_material.get_shader_parameter("camera"))
		assert(effect.sky_material.get_shader_parameter("stone") == mountains)
		assert(effect.horizon.size.x >= bounds.x and effect.horizon.size.y > bounds.y * 0.63)
		var sky: Vector4 = effect.sky_material.get_shader_parameter("sky_bounds")
		assert(sky == effect.mirage_material.get_shader_parameter("sky_bounds"))
		assert(sky == effect.grains.get_shader_parameter("sky_bounds"))
		assert(sky.z > 1.0 and sky.w > 0.6)
		assert(effect.mirage_material.get_shader_parameter("paper") == Colors.app_background)
		assert(effect.flow_phase >= phase)
	for i in 18:
		effect.step_mirage_field(0.1)
	effect.apply_shader_state()
	assert(effect.dust.multimesh.visible_instance_count == 0)
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing())
	assert(effect.horizon.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.negative.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	phase = effect.flow_phase
	await tree.process_frame
	assert(effect.flow_phase == phase)
	view.free()
	pass


## A paused preview can change light and framing without advancing the wind.
## The desktop theme is restored when the preview is closed.
func preview_controls_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 450))
	var theme := ThemeColor.current_theme
	var preview := preload("res://agent/test/visual/desert_mirage/DesertMiragePreview.tscn").instantiate() as ColorRect
	view.add_child(preview)
	var effect := preview.get_node("DesertMirage") as DesertMirage
	press_key(preview, KEY_SPACE)
	assert(not effect.is_processing() and effect.mirage_material.get_shader_parameter("full_frame"))
	var phase := effect.flow_phase
	var angle: Vector3 = effect.film_material.get_shader_parameter("camera")
	var low: Vector3 = effect.ray_material.get_shader_parameter("lantern")
	press_key(preview, KEY_H)
	var raised: Vector3 = effect.ray_material.get_shader_parameter("lantern")
	assert(raised.y < low.y and raised.z > 0.99)
	assert(is_equal_approx(effect.traveller.hook.distance_to(effect.traveller.lantern), 12.0))
	var crest: Vector2 = effect.sky_material.get_shader_parameter("duct")
	assert(crest.y > 0.99 and cos(crest.x) > 0.98)
	assert(effect.ray_material.get_shader_parameter("duct") == crest)
	assert(effect.film_material.get_shader_parameter("duct") == crest)
	assert(effect.film_material.get_shader_parameter("camera") == angle)
	press_key(preview, KEY_H)
	assert(effect.inversion_phase == 0.0)
	assert(effect.ray_material.get_shader_parameter("lantern") == low)
	press_key(preview, KEY_V)
	press_key(preview, KEY_N)
	press_key(preview, KEY_L)
	await tree.process_frame
	assert(not effect.mirage_material.get_shader_parameter("full_frame"))
	assert(effect.flow_phase == phase and effect.solar_time == DesertMirage.ORBIT_SECONDS * 0.5)
	assert(effect.sky_material.get_shader_parameter("midnight") == 0.0)
	assert(effect.mirage_material.get_shader_parameter("night") == 1.0)
	assert(ThemeColor.current_theme != theme)
	press_key(preview, KEY_R)
	assert(effect.is_processing() and effect.solar_time == 0.0)
	assert(effect.mirage_material.get_shader_parameter("night") == 0.0)
	view.free()
	assert(ThemeColor.current_theme == theme)
	pass


func press_key(preview: ColorRect, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	preview._unhandled_key_input(event)
	pass


## Exercise the screen-texture pass with the compatibility renderer. Headless
## Godot has no framebuffer to sample.
func rendered_ink_and_fade_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var initial_theme := ThemeColor.current_theme
	for theme: ThemeColor.ThemeEnum in [ThemeColor.ThemeEnum.DARK, ThemeColor.ThemeEnum.LIGHT]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		await check_rendered_frame()
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func check_rendered_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 450))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	view.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "海市蜃楼   0123   Desert Mirage"
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.title_large)
	label.add_theme_color_override("font_color", Colors.primary_text)
	view.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var effect := DesertMirage.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	for i in 16:
		effect.step_mirage_field(0.1)
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var calm := view.get_texture().get_image()
	effect.on_tool_execution_start(1, "a", "read", {})
	for i in 4:
		effect.step_mirage_field(0.1)
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var wave := view.get_texture().get_image()
	# Hold the optics fixed and remove only the instanced grains. They
	# should have contributed to both the sky and its inverted image.
	effect.dust.multimesh.visible_instance_count = 0
	effect.refresh_sky()
	await RenderingServer.frame_post_draw
	var clear := view.get_texture().get_image()
	effect.inversion_phase = 5.14
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var hot := view.get_texture().get_image()
	effect.solar_time = DesertMirage.ORBIT_SECONDS * 0.5
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var moonlit := view.get_texture().get_image()
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == moonlit.get_data())
	var ink := 0
	var shifted := 0
	var airborne := 0
	var reflected := 0
	var animated := 0
	for y in range(0, view.size.y, 2):
		for x in range(0, view.size.x, 2):
			var source := original.get_pixel(x, y)
			if absf(source.get_luminance() - paper.color.get_luminance()) > 0.15:
				ink += 1
				assert(source == wave.get_pixel(x, y) and source == calm.get_pixel(x, y))
				assert(source == hot.get_pixel(x, y) and source == moonlit.get_pixel(x, y))
			elif absf(calm.get_pixel(x, y).get_luminance() - wave.get_pixel(x, y).get_luminance()) > 0.055:
				animated += 1
			var lit := wave.get_pixel(x, y).get_luminance()
			if absf(lit - moonlit.get_pixel(x, y).get_luminance()) > 0.08:
				shifted += 1
			if lit - clear.get_pixel(x, y).get_luminance() > 0.021:
				if y < view.size.y * 0.635:
					airborne += 1
				else:
					reflected += 1
	assert(ink > 40 and animated > 150)
	assert(shifted > 1000)
	assert(airborne > 14 and reflected > 4, str("Dust in air ", airborne, " and reflection ", reflected))
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == original.get_data())
	view.free()
	pass


## Keep the camera, noise, sunlight and clock identical. Removing the
## elevation from one optical path at a time isolates its contribution.
func rendered_inversion_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var preview := preload("res://agent/test/visual/desert_mirage/DesertMiragePreview.tscn").instantiate() as ColorRect
	view.add_child(preview)
	var effect := preview.get_node("DesertMirage") as DesertMirage
	press_key(preview, KEY_SPACE)
	for frame in 22:
		effect.step_mirage_field(0.1)
	effect.inversion_phase = 0.0
	effect.apply_shader_state()
	var mask := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var direct := await skyline_contrast(effect, mask)
	press_key(preview, KEY_H)
	var hidden := await skyline_contrast(effect, mask)
	assert(direct > 0.015 and hidden < direct * 0.56, str("Direct skyline ", direct, " at peak ", hidden))

	effect.refresh_sky()
	await RenderingServer.frame_post_draw
	var inverted := effect.negative.get_texture().get_image()
	effect.ray_material.set_shader_parameter("city", mask)
	effect.refresh_sky()
	await RenderingServer.frame_post_draw
	var empty := effect.negative.get_texture().get_image()
	var below := brightness_delta(inverted, empty, Rect2i(487, 367, 190, 79))
	var above := brightness_delta(inverted, empty, Rect2i(487, 115, 190, 154))
	assert(below > 0.008 and above < 0.1 * below, str("Inverted skyline ", below, " above ", above))
	view.free()
	pass


func skyline_contrast(effect: DesertMirage, mask: Texture2D) -> float:
	var city: Texture2D = effect.sky_material.get_shader_parameter("city")
	await RenderingServer.frame_post_draw
	var occupied := effect.horizon.get_texture().get_image()
	effect.sky_material.set_shader_parameter("city", mask)
	effect.refresh_sky()
	await RenderingServer.frame_post_draw
	var empty := effect.horizon.get_texture().get_image()
	effect.sky_material.set_shader_parameter("city", city)
	var bounds: Vector4 = effect.sky_material.get_shader_parameter("sky_bounds")
	var unit := occupied.get_width() / bounds.z
	var corner := Vector2(-0.12 - bounds.x, bounds.y - 0.40) * unit
	return brightness_delta(occupied, empty, Rect2i(Vector2i(corner), Vector2i(Vector2(0.33, 0.39) * unit)))


func brightness_delta(a: Image, b: Image, area: Rect2i) -> float:
	var delta := 0.0
	var count := 0
	for y in range(area.position.y, area.end.y, 3):
		for x in range(area.position.x, area.end.x, 3):
			delta += absf(a.get_pixel(x, y).get_luminance() - b.get_pixel(x, y).get_luminance())
			count += 1
	return delta / count
