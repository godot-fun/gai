static func visual_type_is_registered_test() -> void:
	var effect := Visuals.create(Visuals.Type.FALLS_ABOVE_THE_CLOUDS)
	assert(effect is FallsAboveTheClouds)
	effect.free()
	pass


func shader_canvas_builds_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := FallsAboveTheClouds.new()
	await tree.process_frame
	tree.root.add_child(effect)
	assert(effect.canvas != null)
	assert(effect.shader_material != null)
	assert(effect.shader_material.shader == FallsAboveTheClouds.LANDSCAPE_SHADER)
	assert(effect.terrain.transparent_bg)
	assert(effect.terrain.own_world_3d)
	assert(effect.terrain.gui_disable_input)
	assert(effect.terrain.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE)
	assert(effect.shader_material.get_shader_parameter("landscape") == effect.terrain.get_texture())
	for layer: ShaderMaterial in [effect.needles, effect.falls, effect.spray, effect.masonry, effect.lanterns]:
		assert(effect.surface.get_shader_parameter("relief") == layer.get_shader_parameter("relief"))
	var horizon: Texture2D = effect.air.get_shader_parameter("horizon")
	assert(horizon != null and horizon == effect.surface.get_shader_parameter("horizon_map"))
	assert(horizon == effect.needles.get_shader_parameter("horizon_map"))
	assert(horizon == effect.mist.get_shader_parameter("horizon"))
	assert(horizon == effect.clouds.get_shader_parameter("horizon"))
	var field := effect.terrain.get_node("CloudField") as SubViewport
	assert(field.get_texture() == effect.clouds.get_shader_parameter("cloud_field"))
	assert(field.get_texture() == effect.mist.get_shader_parameter("cloud_field"))
	assert(effect.canvas.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.response_energy, 0.0))
	effect.free()
	pass


func frame_fits_resizes_without_restarting_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var host := Control.new()
	await tree.process_frame
	tree.root.add_child(host)
	var effect := FallsAboveTheClouds.new()
	host.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	effect._process(0.05)
	var phase := effect.noise_phase
	var relief: Texture2D = effect.surface.get_shader_parameter("relief")
	var field: Texture2D = effect.clouds.get_shader_parameter("cloud_field")
	for extent: Vector2 in [Vector2(400, 900), Vector2(900, 600), Vector2(1400, 360), Vector2(3840, 2160)]:
		host.size = extent
		var rect := effect.canvas.get_rect()
		assert(rect.get_center().is_equal_approx(extent * 0.5))
		var expected := clampf(extent.aspect(), FallsAboveTheClouds.MIN_ASPECT, FallsAboveTheClouds.MAX_ASPECT)
		assert(is_equal_approx(rect.size.aspect(), expected))
		assert(is_equal_approx(rect.size.x, extent.x) or is_equal_approx(rect.size.y, extent.y))
		assert(is_equal_approx(effect.span * FallsAboveTheClouds.BASE_WIDTH, expected * FallsAboveTheClouds.FRAME_HEIGHT))
		assert(absf(effect.terrain.size.aspect() - expected) < 0.01)
		assert(effect.terrain.size.x * effect.terrain.size.y <= FallsAboveTheClouds.MAX_PIXELS)
		assert(rect.size.x <= extent.x + 0.01 and rect.size.y <= extent.y + 0.01)
		assert(effect.terrain.size.x <= FallsAboveTheClouds.MAX_WIDTH)
		assert(effect.surface.get_shader_parameter("relief") == relief)
		assert(effect.clouds.get_shader_parameter("cloud_field") == field)
		assert(effect.mist.get_shader_parameter("cloud_field") == field)
		assert(is_equal_approx(effect.clouds.get_shader_parameter("span"), effect.span))
		assert(is_equal_approx(effect.mist.get_shader_parameter("span"), effect.span))
		assert(effect.noise_phase == phase)
	effect.set_visual_visible(false, false)
	effect._process(0.1)
	assert(effect.noise_phase == phase)
	host.free()
	pass


## Exercise the actual fragment alpha and the parent fade on a graphics driver.
## A headless dummy renderer has no frame buffer to read.
func transparent_composite_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	var target := SubViewport.new()
	target.size = Vector2i(600, 400)
	target.transparent_bg = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await tree.process_frame
	tree.root.add_child(target)
	var effect := FallsAboveTheClouds.new()
	target.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := target.get_texture().get_image()
	for x in [0, 599]:
		for y in [0, 399]:
			assert(frame.get_pixel(x, y).a == 0.0)
	var bounds := frame.get_used_rect()
	assert(bounds.size.x >= 540 and bounds.size.y >= 320)
	assert(bounds.position.y > 0 and bounds.end.y < frame.get_height())
	var center := frame.get_pixel(300, 200)
	assert(center.a > 0.75 and center.a < 1.0)
	assert(center.v > 0.04)
	effect.modulate.a = 0.5
	await RenderingServer.frame_post_draw
	var faded := target.get_texture().get_image().get_pixel(300, 200)
	assert(absf(faded.a - center.a * 0.5) < 0.02)
	target.free()
	pass


func stationary_terrain() -> FallsAboveTheClouds:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := FallsAboveTheClouds.new()
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(800, 450)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.terrain.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return effect


## Decode the fixed-point elevation from the baked RG channels.
static func ground_height(pixel: Color) -> float:
	return (pixel.r + pixel.g / 255.0) * 1.6 - 0.35


## The four outermost rows must lie below the mesh cutoff. Just past the
## river lip, a transect on each flank must cross both spurs and inlets.
func submerged_perimeter_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var effect := await stationary_terrain()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var texture := effect.surface.get_shader_parameter("relief") as Texture2D
	var relief := texture.get_image()
	var last := relief.get_width() - 1
	for i in range(last + 1):
		assert(ground_height(relief.get_pixel(i, 0)) < -0.224)
		assert(ground_height(relief.get_pixel(i, last)) < -0.224)
		assert(ground_height(relief.get_pixel(0, i)) < -0.224)
		assert(ground_height(relief.get_pixel(last, i)) < -0.224)
	var cross_section := roundi(last * 0.85)
	for right: bool in [false, true]:
		var ridges := 0
		var inlets := 0
		for i in range(50):
			var offset := roundi(last * (0.06 + 0.014 * i))
			var position := Vector2i(cross_section, offset) if right else Vector2i(offset, cross_section)
			var altitude := ground_height(relief.get_pixelv(position))
			if altitude > 0.025:
				ridges += 1
			elif altitude < -0.07:
				inlets += 1
		assert(ridges >= 5 and inlets >= 5)
	effect.free()
	pass


## Compare the same opaque foothills with and without the deck. Advancing
## only the low wind should hide some rock and uncover other rock on both sides.
func drifting_clouds_reveal_foothills_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var effect := await stationary_terrain()
	var viewport := effect.terrain
	var sea := viewport.get_node("CloudSea") as MeshInstance3D
	var mist := viewport.get_node("MountainMist") as MeshInstance3D
	mist.hide()
	sea.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var bare := viewport.get_texture().get_image()
	sea.show()
	await RenderingServer.frame_post_draw
	var still := viewport.get_texture().get_image()
	effect.clouds.set_shader_parameter("elapsed", 8.0)
	await RenderingServer.frame_post_draw
	var moved := viewport.get_texture().get_image()

	for right: bool in [false, true]:
		var veiled := 0
		var revealed := 0
		for u in range(roundi(viewport.size.x * 0.08), roundi(viewport.size.x * 0.40), 6):
			var x := viewport.size.x - 1 - u if right else u
			for y in range(roundi(viewport.size.y * 0.55), roundi(viewport.size.y * 0.81), 6):
				var rock := bare.get_pixel(x, y)
				if rock.a < 0.98:
					continue
				var before := absf(still.get_pixel(x, y).b - rock.b)
				var after := absf(moved.get_pixel(x, y).b - rock.b)
				if after - before > 0.10:
					veiled += 1
				elif before - after > 0.10:
					revealed += 1
		assert(veiled > 40 and revealed > 40)
	effect.free()
	pass


## Compare the actual alpha outside the rock and advance only the high
## clouds. The camera, water and light stay still during this check.
func cloud_fringe_and_drifting_mist_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var effect := await stationary_terrain()
	var viewport := effect.terrain
	var clouds := viewport.get_node("CloudSea") as MeshInstance3D
	var mist := viewport.get_node("MountainMist") as MeshInstance3D
	mist.hide()
	clouds.hide()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var land := viewport.get_texture().get_image()
	clouds.show()
	await RenderingServer.frame_post_draw
	var sea := viewport.get_texture().get_image()
	mist.show()
	await RenderingServer.frame_post_draw
	var still := viewport.get_texture().get_image()
	effect.mist.set_shader_parameter("elapsed", 4.0)
	await RenderingServer.frame_post_draw
	var moved := viewport.get_texture().get_image()

	var rock := land.get_used_rect()
	var bank := sea.get_used_rect()
	var extension := mini(rock.position.x - bank.position.x, bank.end.x - rock.end.x)
	assert(extension > 0.04 * viewport.size.x)
	assert(bank.position.x > 0 and bank.end.x < viewport.size.x)
	assert(bank.end.y < viewport.size.y)
	for right: bool in [false, true]:
		var translucent := 0
		var drifting := 0
		for u in range(0, roundi(viewport.size.x * 0.46), 8):
			var x := viewport.size.x - 1 - u if right else u
			for y in range(0, bank.end.y, 8):
				var alpha := sea.get_pixel(x, y).a
				if u < extension and alpha > 0.04 and alpha < 0.75:
					translucent += 1
				if y < 0.55 * viewport.size.y and land.get_pixel(x, y).a > 0.95:
					if absf(still.get_pixel(x, y).r - moved.get_pixel(x, y).r) > 0.05:
						drifting += 1
		assert(translucent > 20)
		assert(drifting > 20)
	effect.free()
	pass


## Isolate the water and clouds on the GPU. The very last rows of the
## waterfall must be indistinguishable from the cloud bank without it.
func cloud_sea_occludes_waterfall_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var effect := await stationary_terrain()
	var viewport := effect.terrain
	var clouds := viewport.get_node("CloudSea") as MeshInstance3D
	var falls := viewport.get_node("Waterfall") as MeshInstance3D
	for time: float in [0.0, 9.0, 27.0]:
		effect.elapsed = time
		effect.update_shader_uniforms()
		clouds.hide()
		falls.show()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var exposed := viewport.get_texture().get_image()
		clouds.show()
		await RenderingServer.frame_post_draw
		var combined := viewport.get_texture().get_image()
		falls.hide()
		await RenderingServer.frame_post_draw
		var sea := viewport.get_texture().get_image()

		var tip := exposed.get_used_rect().end.y - 5
		assert(tip > viewport.size.y * 0.87)
		var upper := tip - roundi(viewport.size.y * 0.10)
		var visible_jets := 0
		for x in range(viewport.size.x):
			if exposed.get_pixel(x, tip).a < 0.85:
				continue
			assert(sea.get_pixel(x, tip).a > 0.95)
			assert(absf(combined.get_pixel(x, tip).b - sea.get_pixel(x, tip).b) < 0.03)
			if absf(combined.get_pixel(x, upper).b - sea.get_pixel(x, upper).b) > 0.10:
				visible_jets += 1
		assert(visible_jets > 0)

		# Move only the wind. Both flanks should change even with a fixed camera.
		effect.clouds.set_shader_parameter("elapsed", time + 3.0)
		await RenderingServer.frame_post_draw
		var moved := viewport.get_texture().get_image()
		for u: float in [0.17, 0.83]:
			var x := roundi(u * viewport.size.x)
			var moving_pixels := 0
			for y in range(roundi(viewport.size.y * 0.5), viewport.size.y):
				if exposed.get_pixel(x, y).a < 0.01 and sea.get_pixel(x, y).a > 0.35:
					if absf(moved.get_pixel(x, y).r - sea.get_pixel(x, y).r) > 0.04:
						moving_pixels += 1
			assert(moving_pixels > 5)
	effect.free()
	pass


func model_events_drive_distinct_energies_test() -> void:
	var effect := FallsAboveTheClouds.new()
	effect.on_message_update(1, "reasoning response", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	assert(is_equal_approx(effect.response_energy, 0.0))
	effect.on_message_update(1, "final response", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_tool_execution_start(1, "call", "test", {})
	assert(is_equal_approx(effect.target_tool_pulse, 1.0))
	assert(is_equal_approx(effect.tool_pulse, 0.0))
	effect.on_tool_execution_end(1, "call", "test", AgentToolResult.ok("done"))
	assert(is_equal_approx(effect.target_success_pulse, 1.0))
	effect.on_tool_execution_end(1, "call", "test", AgentToolResult.error("failed"))
	assert(is_equal_approx(effect.target_failure_pulse, 1.0))
	assert(effect.result_sign < 0.0)
	assert(effect.result_age == 0.0 and effect.sweep_age == 0.0)
	effect.on_agent_start(2)
	assert(effect.sweep_age == FallsAboveTheClouds.SWEEP_DURATION)
	assert(effect.result_age == FallsAboveTheClouds.ECHO_DURATION)
	assert(effect.target_failure_pulse == 0.0 and effect.target_success_pulse == 0.0)
	effect.free()
	pass


func bursts_keep_propagating_and_preserve_failures_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := FallsAboveTheClouds.new()
	await tree.process_frame
	tree.root.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_tool_execution_start(1, "first", "test", {})
	effect.on_tool_execution_end(1, "first", "test", AgentToolResult.error("failed"))
	effect._process(0.05)
	effect.on_tool_execution_start(2, "second", "test", {})
	effect.on_tool_execution_end(2, "second", "test", AgentToolResult.ok("done"))
	assert(effect.sweep_age > 0.0 and effect.result_age > 0.0)
	assert(effect.result_sign < 0.0)
	for i in range(20):
		effect._process(0.1)
	effect.on_tool_execution_start(2, "third", "test", {})
	effect.on_tool_execution_end(2, "third", "test", AgentToolResult.ok("done"))
	assert(effect.sweep_age == 0.0 and effect.result_age == 0.0)
	assert(effect.result_sign > 0.0)
	effect.free()
	pass


static func event_energy_changes_continuously_test() -> void:
	var first := FallsAboveTheClouds.smooth_energy(0.0, 1.0, 1.0 / 60.0, FallsAboveTheClouds.PULSE_RISE_SPEED, FallsAboveTheClouds.PULSE_FALL_SPEED)
	var second := FallsAboveTheClouds.smooth_energy(first, 1.0, 1.0 / 60.0, FallsAboveTheClouds.PULSE_RISE_SPEED, FallsAboveTheClouds.PULSE_FALL_SPEED)
	assert(first > 0.0 and first < 1.0)
	assert(second > first and second < 1.0)
	var falling := FallsAboveTheClouds.smooth_energy(second, 0.0, 1.0 / 60.0, FallsAboveTheClouds.PULSE_RISE_SPEED, FallsAboveTheClouds.PULSE_FALL_SPEED)
	assert(falling > 0.0 and falling < second)
	pass


static func mouse_interaction_is_absent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/falls_above_the_clouds/FallsAboveTheClouds.gd")
	assert(not source.contains("func _input("))
	assert(not source.contains("InputEventMouse"))
	assert(not source.contains("dragging"))
	assert(not source.contains("previous_pointer"))
	pass


static func full_screen_background_is_absent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/falls_above_the_clouds/FallsAboveTheClouds.gd")
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/falls_above_the_clouds/FallsAboveTheClouds.gdshader")
	assert(not source.contains("func draw_background("))
	assert(not source.contains("draw_background()"))
	assert(shader_source.contains("COLOR = vec4(0.0)"))
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_falls_above_the_clouds\""))
	pass
