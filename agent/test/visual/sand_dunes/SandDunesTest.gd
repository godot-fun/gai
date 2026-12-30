static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SAND_DUNES)
	assert(effect is SandDunes)
	effect.free()
	pass


func canvas_uses_dunes_shader_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SandDunes.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.shader_material != null)
	assert(effect.shader_material.shader == SandDunes.DUNES_SHADER)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), SandDunes.OVERLAY_OPACITY))
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size.max(Vector2.ONE))
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.elapsed, SandDunes.START_TIME))
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_sand_dunes\""))
	pass


func local_parallax_and_reset_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SandDunes.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	effect.position = Vector2(90, 60)
	effect.size = Vector2(480, 720)
	effect.scale = Vector2(0.75, 0.75)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(effect.shader_material.get_shader_parameter("light_theme") == (not ThemeColor.is_dark_theme()))
	var motion := InputEventMouseMotion.new()
	motion.position = effect.get_global_transform_with_canvas() * (effect.size * Vector2(0.75, 0.25))
	effect._input(motion)
	assert(effect.pointer_target.is_equal_approx(Vector2(0.25, -0.25)))
	motion.position = effect.get_global_transform_with_canvas() * Vector2(-50, 800)
	effect._input(motion)
	assert(effect.pointer_target == Vector2(-0.5, 0.5))
	effect._process(0.05)
	assert(effect.pointer.x < 0.0 and effect.pointer.x > -0.5)
	assert(effect.shader_material.get_shader_parameter("pointer") == effect.pointer)
	effect.on_agent_start(2)
	assert(effect.pointer == Vector2.ZERO and effect.pointer_target == Vector2.ZERO)
	assert(effect.shader_material.get_shader_parameter("pointer") == Vector2.ZERO)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("elapsed"), SandDunes.START_TIME))
	effect.free()
	pass


func wind_and_meteor_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SandDunes.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(7)
	effect.on_message_update(7, "", "content")
	effect._process(0.1)
	assert(is_zero_approx(effect.gust))
	effect.on_message_update(7, "wind", "content")
	effect.on_tool_execution_start(7, "first", "search", {})
	effect._process(0.1)
	assert(effect.gust > 0.0 and effect.gust < 1.0)
	assert(effect.wind_offset > 0.0)
	var age := effect.meteor_age
	assert(age > 0.0 and age < SandDunes.METEOR_SECONDS)
	effect.on_tool_execution_start(7, "second", "search", {})
	assert(effect.meteor_age == age)
	for index in range(30):
		effect._process(0.1)
	assert(effect.gust < 0.01)
	assert(effect.shader_material.get_shader_parameter("meteor") == 1.0)
	effect.on_tool_execution_start(7, "third", "search", {})
	assert(is_zero_approx(effect.meteor_age))
	effect.on_agent_start(8)
	assert(is_zero_approx(effect.wind_offset))
	assert(is_zero_approx(effect.wind_time))
	assert(is_zero_approx(effect.gust))
	var samples: PackedFloat32Array = effect.shader_material.get_shader_parameter("gust_history")
	assert(samples.size() == SandDunes.HISTORY_SAMPLES)
	for sample in samples:
		assert(is_zero_approx(sample))
	assert(effect.shader_material.get_shader_parameter("meteor") == 1.0)
	effect.free()
	pass


func wind_distance_is_frame_rate_independent_test() -> void:
	var effect := SandDunes.new()
	var reference := Vector2.ZERO
	for fps: int in [30, 60, 120]:
		effect.on_agent_start(1)
		effect.on_message_update(1, "gust", "content")
		for frame in range(fps):
			var before := effect.wind_offset
			effect.advance_wind(1.0 / fps)
			assert(effect.wind_offset > before)
		var state := Vector2(effect.gust, effect.wind_offset)
		if fps == 30:
			reference = state
		else:
			assert(state.is_equal_approx(reference))
	effect.free()
	pass


## The breeze at the lip can already be dying out while sand carried by
## an earlier gust is still in flight. Resampling should survive FPS changes.
func launch_history_test() -> void:
	var effect := SandDunes.new()
	var reference := PackedFloat32Array()
	for fps: int in [30, 60, 120]:
		effect.on_agent_start(1)
		effect.on_message_update(1, "gust", "content")
		for frame in range(2 * fps):
			effect.advance_wind(1.0 / fps)
		assert(effect.gust < 0.02)
		assert(effect.gust_history[0] < 0.05)
		assert(effect.gust_history[6] > 0.3)
		assert(is_zero_approx(effect.gust_history[-1]))
		if reference.is_empty():
			reference = effect.gust_history.duplicate()
		else:
			for i in range(reference.size()):
				assert(absf(reference[i] - effect.gust_history[i]) < 0.002)
		for frame in range(6 * fps):
			effect.advance_wind(1.0 / fps)
		for sample in effect.gust_history:
			assert(sample < 0.01)
	effect.free()
	pass


func tide_cycle_and_reset_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := create_stage(tree)
	var viewport := effect.get_parent() as SubViewport
	for time: float in [10.0, 10.0 + SandDunes.TIDE_SECONDS]:
		effect.elapsed = time
		effect.update_animation()
		assert(is_equal_approx(effect.shader_material.get_shader_parameter("phase"), 10.0))
		assert(is_equal_approx(effect.shader_material.get_shader_parameter("tide"), 1.0))
		assert(is_equal_approx(effect.whale.surface.get_shader_parameter("phase"), 10.0))
		assert(is_equal_approx(effect.whale.dust.get_shader_parameter("elapsed"), time))
		assert(effect.whale.grains.visible_instance_count == SandDunes.SandWhale.RAIN_COUNT)
	effect.elapsed = 20.0
	effect.pointer = Vector2(0.39, -0.14)
	effect.update_animation()
	assert(effect.whale.grains.visible_instance_count == SandDunes.SandWhale.GRAIN_COUNT)
	assert(effect.whale.dust.get_shader_parameter("pointer") == effect.pointer)
	assert(is_equal_approx(effect.whale.dust.get_shader_parameter("phase"), 20.0))
	assert(is_equal_approx(effect.whale.dust.get_shader_parameter("aspect"), effect.size.aspect()))
	effect.elapsed = 28.0
	effect.update_animation()
	assert(is_zero_approx(effect.shader_material.get_shader_parameter("tide")))
	effect.on_agent_start(5)
	assert(is_zero_approx(effect.whale.surface.get_shader_parameter("phase")))
	assert(is_zero_approx(effect.whale.dust.get_shader_parameter("elapsed")))
	assert(effect.whale.dust.get_shader_parameter("pointer") == Vector2.ZERO)
	viewport.free()
	pass


## Verify the real render targets, including the handoff to the returning
## grains and the phase wrap during the quiet part of the crossing.
func migration_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := create_stage(tree)
	var viewport := effect.get_parent() as SubViewport
	await RenderingServer.frame_post_draw
	var empty_sky := effect.whale.stars.get_texture().get_image()
	var bounds: Array[Rect2i] = []
	for time: float in [7.8, 12.2]:
		effect.elapsed = time
		effect.update_animation()
		await RenderingServer.frame_post_draw
		var rect := effect.whale.get_texture().get_image().get_used_rect()
		assert(rect.size.x > effect.whale.size.x / 2.0)
		assert(rect.position.y > 0 and rect.end.y < effect.whale.size.y)
		bounds.append(rect)
	assert(bounds.front() != bounds.back())
	effect.elapsed = 19.97
	effect.update_animation()
	await RenderingServer.frame_post_draw
	var shower := effect.whale.stars.get_texture().get_image()
	assert(region_delta(empty_sky, shower, Rect2i(920, 336, 418, 230)) > 0.001)
	var frames: Array[Image] = []
	for time: float in [31.999, 32.001]:
		effect.elapsed = time
		effect.update_animation()
		await RenderingServer.frame_post_draw
		frames.append(viewport.get_texture().get_image())
	assert(effect.whale.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.whale.stars.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(region_delta(frames[0], frames[1], Rect2i(Vector2i.ZERO, viewport.size)) < 0.003)
	viewport.free()
	pass


func create_stage(tree: SceneTree) -> SandDunes:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	var background := ColorRect.new()
	background.color = Colors.app_background
	background.size = viewport.size
	viewport.add_child(background)
	var effect := SandDunes.new()
	viewport.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.shader_material.set_shader_parameter("light_theme", false)
	return effect


## Hold the view, sky and grain exposure fixed. Only the transport clock
## advances, so the test detects both a frozen plume and full-frame flicker.
func crest_transport_render_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := create_stage(tree)
	var viewport := effect.get_parent() as SubViewport
	await RenderingServer.frame_post_draw
	var frames: Array[Image] = []
	for phase: float in [0.0, 1.0 / 60.0, 0.75]:
		effect.shader_material.set_shader_parameter("wind_time", phase)
		await RenderingServer.frame_post_draw
		frames.append(viewport.get_texture().get_image())
	# Only change the old gusts. This must affect airborne sand even
	# when the instantaneous wind and transport clock stay constant.
	effect.gust_history.fill(0.94)
	effect.shader_material.set_shader_parameter("gust_history", effect.gust_history)
	await RenderingServer.frame_post_draw
	var wake := viewport.get_texture().get_image()
	viewport.free()
	var crest := Rect2i(78, 142, 104, 57)
	var sky := Rect2i(100, 30, 104, 57)
	var step := region_delta(frames[0], frames[1], crest)
	var drift := region_delta(frames[0], frames[2], crest)
	assert(drift > 0.005)
	assert(step > 0.0 and step < drift * 0.65)
	assert(region_delta(frames[0], frames[2], sky) < 0.0001)
	assert(region_delta(frames[2], wake, crest) > 0.002)
	assert(region_delta(frames[2], wake, sky) < 0.0001)
	pass


func region_delta(a: Image, b: Image, region: Rect2i) -> float:
	var total := 0.0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			total += absf(a.get_pixel(x, y).r - b.get_pixel(x, y).r)
	return total / region.get_area()
