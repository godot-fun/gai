extends RefCounted


func factory_and_locale_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.AURORA_FJORD)
	assert(effect is AuroraFjord)
	for locale in ["en", "zh"]:
		var text := FileAccess.get_file_as_string("res://agent/i18n/locale/%s.json" % locale)
		assert(text.contains("\"visual_aurora_fjord\""))
	effect.free()
	pass


func streams_drive_independent_layers_test() -> void:
	var effect := AuroraFjord.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.activity == 0.0)
	for _index in range(60):
		effect.on_message_update(1, "considering choices", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.thinking == 1.0 and effect.activity == 0.0)
	effect.advance(0.3)
	assert(effect.mist > 0.0 and effect.radiance == 0.0)
	for _index in range(60):
		effect.on_message_update(1, "streamed response", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.activity == 1.0)
	effect.advance(0.3)
	assert(effect.radiance > 0.0 and effect.radiance < 1.0)
	effect.on_message_complete(1, null)
	assert(effect.pulse == 1.0)
	for _index in range(300):
		effect.advance(0.1)
	assert(effect.radiance < 0.001 and effect.mist < 0.001 and effect.pulse == 0.0)
	effect.free()
	pass


func concurrent_tools_with_identical_ids_test() -> void:
	var effect := AuroraFjord.new()
	for session in [1, 2]:
		effect.on_tool_execution_start(session, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.stars.size() == 2)
	assert(effect.stars[0].origin != effect.stars[1].origin)
	effect.on_tool_execution_end(2, "t1", "grep", AgentToolResult.error("failed"))
	assert(effect.stars[0].flight < 0.0 and effect.stars[1].failed)
	assert(effect.ember == 1.0)
	effect.advance(AuroraFjord.FLIGHT_SECONDS)
	assert(effect.stars.size() == 1 and effect.stars[0].session == 1)
	effect.on_session_detached(1)
	effect.advance(AuroraFjord.FLIGHT_SECONDS)
	assert(effect.stars.is_empty())
	effect.free()
	pass


func tool_capacity_and_late_result_test() -> void:
	var effect := AuroraFjord.new()
	for i in range(AuroraFjord.MAX_STARS + 1):
		effect.on_tool_execution_start(1, str(i), "read_file", {} as Dictionary[String, Variant])
	assert(effect.stars.size() == AuroraFjord.MAX_STARS)
	assert(effect.stars.front().key == "1")
	effect.on_tool_execution_end(1, "0", "read_file", AgentToolResult.ok("ok"))
	assert(effect.stars.size() == AuroraFjord.MAX_STARS)
	assert(effect.stars.back().flight == 0.0 and not effect.stars.back().failed)
	effect.free()
	pass


func stop_and_failure_test() -> void:
	var effect := AuroraFjord.new()
	await effect.on_agent_end(1, "Stop...")
	assert(effect.ember == 0.0 and effect.pulse == 0.0)
	await effect.on_agent_end(1, "network error")
	assert(effect.ember == 1.0 and effect.pulse == 1.0)
	effect.on_agent_start(2)
	assert(effect.ember == 0.0 and effect.pulse == 0.0)
	effect.free()
	pass


func mounted_restart_during_release_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "task", "grep", {} as Dictionary[String, Variant])
	await tree.process_frame
	assert(effect.sky.get_shader_parameter("star_count") == 1)
	assert(effect.sky.get_shader_parameter("dawn") == ThemeColor.is_light_theme())
	var grid := effect.sky.get_shader_parameter("noise_grid") as ViewportTexture
	assert(grid != null and grid == effect.lake.get_shader_parameter("noise_grid"))
	assert(grid == effect.overlay.get_shader_parameter("noise_grid"))
	assert(effect.overlay.get_shader_parameter("dawn") == ThemeColor.is_light_theme())
	assert(effect.overlay.get_shader_parameter("paper") == Colors.app_background)
	assert(effect.find_children("*", "BackBufferCopy", true, false).is_empty())
	effect.on_agent_end(1, "")
	effect.on_agent_start(2)
	effect.on_tool_execution_start(2, "next", "grep", {} as Dictionary[String, Variant])
	await tree.create_timer(AuroraFjord.RELEASE_SECONDS + 0.1).timeout
	assert(effect.visible and effect.stars.size() == 1)
	assert(effect.stars[0].key == "next" and effect.stars[0].flight < 0.0)
	assert(effect.pulse == 0.0)
	effect.free()
	pass


func reflection_and_landscape_stay_aligned_on_resize_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var panorama := effect.landscape.get_texture()
	var scenery := effect.scenery.get_texture()
	var air := effect.landscape.get_node("MistField") as SubViewport
	var source := air.get_child(0) as ColorRect
	assert((source.material as ShaderMaterial).shader == AuroraFjord.MIST_FIELD)
	assert(air.size == Vector2i(256, 256))
	for rect: Vector2 in [Vector2(1280, 720), Vector2(520, 880), Vector2(3840, 2160), Vector2(7680, 4320), Vector2(1451, 967)]:
		effect.size = rect
		await tree.process_frame
		assert(effect.landscape.size.x <= mini(roundi(rect.x), AuroraFjord.MAX_VIEW_WIDTH))
		assert(effect.landscape.size.x >= mini(roundi(rect.x), 1728))
		assert(effect.landscape.size.x * (effect.landscape.size.y + effect.scenery.size.y) <= AuroraFjord.MAX_ANIMATED_PIXELS)
		var ratio := rect.x / rect.y
		assert(effect.landscape.size.y == roundi(effect.landscape.size.x * AuroraFjord.SHORE_LINE / ratio))
		assert(effect.lake.get_shader_parameter("landscape") == panorama)
		assert(effect.sky.get_shader_parameter("mist_field") == air.get_texture())
		assert(effect.lake.get_shader_parameter("mist_field") == air.get_texture())
		assert(air.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED])
		assert(effect.overlay.get_shader_parameter("scenery") == scenery)
		var rows := roundi(rect.y * (1.0 - AuroraFjord.SHORE_LINE))
		assert(effect.scenery.size == effect.landscape.size + Vector2i(0, mini(rows, AuroraFjord.MAX_WATER_ROWS)))
		var split := float(effect.landscape.size.y) / effect.scenery.size.y
		assert(is_equal_approx(effect.overlay.get_shader_parameter("split"), split))
		assert(is_equal_approx(effect.overlay.get_shader_parameter("water_span"), rows / rect.y))
		for key in ["shore_line", "split", "water_span", "dawn", "detail", "view_aspect", "mist", "time_s", "wind"]:
			assert(effect.lake.get_shader_parameter(key) == effect.overlay.get_shader_parameter(key))
		assert(is_equal_approx(effect.sky.get_shader_parameter("view_aspect"), ratio))
		for key in ["shore_line", "view_aspect", "dawn", "time_s", "mist", "mist_time", "detail"]:
			assert(effect.sky.get_shader_parameter(key) == effect.lake.get_shader_parameter(key))
		assert(effect.sky.get_shader_parameter("wind") == effect.overlay.get_shader_parameter("wind"))
	assert(effect.wind > 0.0)
	assert(effect.sky.get_shader_parameter("mist_time") > 0.0)
	effect.free()
	pass


func frozen_effect(tree: SceneTree) -> AuroraFjord:
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(960, 540)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.radiance = 0.75
	return effect


## Compare small samples of the same rows without any saved reference images.
func green_difference(first: Image, second: Image, start_row: int, end_row: int) -> float:
	var total := 0.0
	var samples := 0
	for y in range(start_row, end_row, 5):
		for x in range(0, first.get_width(), 5):
			total += absf(first.get_pixel(x, y).g - second.get_pixel(x, y).g)
			samples += 1
	return total / samples


## Freeze every other layer so a change in the lower part of Scenery can
## only come from the sky reflected in the water. No saved reference frames.
func moving_curtains_reach_the_lake_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := frozen_effect(tree)
	var frames: Array[Image] = []
	for phase: float in [0.0, AuroraFjord.ACTIVE_INTERVAL, 3.0]:
		effect.render_scenery()
		effect.sky.set_shader_parameter("wind", phase)
		await RenderingServer.frame_post_draw
		frames.append(effect.scenery.get_texture().get_image())
	var waterline := effect.landscape.size.y
	effect.free()

	# One frame of drift should be small compared to a change in the whole arc.
	for rows: Vector2i in [Vector2i(0, waterline), Vector2i(waterline, frames[0].get_height())]:
		var drift := green_difference(frames[0], frames[1], rows.x, rows.y)
		var sweep := green_difference(frames[0], frames[2], rows.x, rows.y)
		assert(sweep > 0.01)
		assert(drift > 0.0 and drift < 0.25 * sweep)
	pass


## Isolate the reflection of the valley from the vapour in front of it.
## Neither the aurora nor the water normals change between these draws.
func valley_and_water_mist_drift_independently_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := frozen_effect(tree)
	effect.mist = 0.63
	var frames: Array[Image] = []
	for phase: Vector2 in [Vector2.ZERO, Vector2.ONE * AuroraFjord.ACTIVE_INTERVAL, Vector2(3.0, 0.0), Vector2(0.0, 3.0)]:
		effect.render_scenery()
		effect.sky.set_shader_parameter("mist_time", phase.x)
		effect.lake.set_shader_parameter("mist_time", phase.y)
		await RenderingServer.frame_post_draw
		frames.append(effect.scenery.get_texture().get_image())
	var shore := effect.landscape.size.y
	effect.free()

	var valley := green_difference(frames[0], frames[2], shore - 80, shore - 40)
	var reflection := green_difference(frames[0], frames[2], shore, shore + 50)
	var lake := green_difference(frames[0], frames[3], shore, shore + 50)
	assert(valley > 0.01 and reflection > 0.005 and lake > 0.01)
	var valley_drift := green_difference(frames[0], frames[1], shore - 80, shore - 40)
	var lake_drift := green_difference(frames[0], frames[1], shore, shore + 50)
	assert(valley_drift > 0.0 and valley_drift < 0.25 * valley)
	assert(lake_drift > 0.0 and lake_drift < 0.25 * lake)
	assert(green_difference(frames[0], frames[3], 0, shore - 40) < 0.0001)
	assert(green_difference(frames[0], frames[3], shore + 75, frames[0].get_height()) < 0.0001)
	pass


func stream_accelerates_wind_then_settles_test() -> void:
	var effect := AuroraFjord.new()
	effect.on_agent_start(1)
	effect.advance(1.0)
	var baseline := effect.wind
	for _index in range(40):
		effect.on_message_update(1, "streamed response", OpenAiClient.STREAM_KIND_CONTENT)
	for _frame in range(60):
		effect.advance(1.0 / 60.0)
	assert(effect.wind - baseline > baseline)
	for _frame in range(300):
		effect.advance(0.1)
	var before := effect.wind
	effect.advance(1.0)
	assert(is_equal_approx(effect.wind - before, baseline))
	effect.free()
	pass


func scenery_frame_budget_test() -> void:
	var effect := AuroraFjord.new()
	for hz: int in [30, 60, 120, 144, 165, 240]:
		for focused: bool in [true, false]:
			effect.on_agent_start(1)
			var frames := 0
			for _frame in range(hz * 2):
				if effect.frame_due(1.0 / hz, focused):
					frames += 1
			assert(frames == 2 * mini(hz, 60 if focused else 24))
	assert(effect.frame_due(1.0, true))
	assert(not effect.frame_due(0.001, true))
	effect.free()
	pass


func hidden_parent_and_portrait_budget_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var parent := Control.new()
	tree.root.add_child(parent)
	var effect := AuroraFjord.new()
	parent.add_child(effect)
	effect.set_process(false)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(2160, 3840)
	effect.set_visual_visible(true, false)
	assert(effect.landscape.size == Vector2i(1080, roundi(1920 * AuroraFjord.SHORE_LINE)))
	assert(effect.scenery.size.y == effect.landscape.size.y + AuroraFjord.MAX_WATER_ROWS)
	effect._process(0.01)
	var first_time := effect.elapsed
	assert(first_time > 0.0)
	parent.hide()
	effect._process(0.1)
	assert(effect.elapsed == first_time)
	parent.show()
	effect._process(0.001)
	assert(is_equal_approx(effect.sky.get_shader_parameter("time_s"), first_time + 0.001))
	assert(effect.sky.get_shader_parameter("time_s") == effect.lake.get_shader_parameter("time_s"))
	parent.free()
	pass


func procedural_terrain_is_shared_across_themes_and_resizes_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(3840, 2160)
	var peaks := effect.sky.get_shader_parameter("mountains") as ViewportTexture
	var pines := effect.overlay.get_shader_parameter("pines") as ViewportTexture
	assert(peaks != null and pines != null)
	var mountains := effect.landscape.get_node("Mountains") as SubViewport
	var coast := effect.landscape.get_node("Pines") as SubViewport
	var bounds := mountains.get_node("Bounds") as SubViewport
	var elevation := bounds.get_node("Elevation") as SubViewport
	assert(peaks == mountains.get_texture() and pines == coast.get_texture())
	assert(effect.overlay.get_shader_parameter("mountains") == peaks)
	var terrain_material := (mountains.get_child(0) as ColorRect).material as ShaderMaterial
	assert(terrain_material.get_shader_parameter("elevation") == elevation.get_texture())
	assert(terrain_material.get_shader_parameter("bounds") == bounds.get_texture())
	var ranges := (bounds.get_child(0) as ColorRect).material as ShaderMaterial
	assert(ranges.get_shader_parameter("elevation") == elevation.get_texture())
	assert(bounds.size.x == elevation.size.x)
	assert(bounds.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED])
	for layer: SubViewport in [mountains, coast, elevation]:
		assert(layer.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED])
		var shader := (layer.get_child(0) as ColorRect).material as ShaderMaterial
		assert(shader.get_shader_parameter("noise_grid") == effect.sky.get_shader_parameter("noise_grid"))
	effect.on_theme_changed()
	effect.on_agent_start(1)
	effect.size = Vector2(540, 960)
	assert(effect.sky.get_shader_parameter("mountains") == peaks)
	assert(effect.overlay.get_shader_parameter("pines") == pines)
	effect.free()
	pass


func native_relief_and_water_budget_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(1920, 1080)
	assert(effect.landscape.size == Vector2i(1920, 740))
	assert(effect.overlay.get_shader_parameter("detail") == 0.0)
	effect.size = Vector2(3840, 2160)
	var detail: float = effect.overlay.get_shader_parameter("detail")
	assert(detail > 0.0 and detail == effect.lake.get_shader_parameter("detail"))
	assert(effect.scenery.size.y - effect.landscape.size.y == 680)
	assert(effect.landscape.size.x >= 1728)
	for rect: Vector2 in [Vector2(2560, 1440), Vector2(3440, 1440), Vector2(5120, 2160), Vector2(2160, 3840), Vector2(7680, 4320)]:
		effect.size = rect
		assert(effect.scenery.size.x == effect.landscape.size.x)
		assert(effect.landscape.size.x * (effect.landscape.size.y + effect.scenery.size.y) <= AuroraFjord.MAX_ANIMATED_PIXELS)
		assert(effect.scenery.size.y - effect.landscape.size.y <= AuroraFjord.MAX_WATER_ROWS)
	effect.free()
	pass


func spruces_are_instanced_once_for_both_shores_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	var coast := effect.landscape.get_node("Pines") as SubViewport
	var grove := coast.get_node("Spruces") as MultiMeshInstance2D
	var needles := grove.material as ShaderMaterial
	var trees: PackedVector4Array = needles.get_shader_parameter("trees")
	var branching: Vector2i = needles.get_shader_parameter("branching")
	assert(trees.size() == AuroraFjord.SPRUCES.size() and branching.x % 2 == 0)
	assert(grove.multimesh.instance_count == trees.size() * (1 + branching.x * branching.y))
	assert(needles.get_shader_parameter("noise_grid") == effect.sky.get_shader_parameter("noise_grid"))
	assert(needles.get_shader_parameter("field_size") == Vector2(coast.size))
	var batch := grove.multimesh
	effect.on_theme_changed()
	effect.set_visual_visible(true, false)
	effect.advance(0.1)
	effect.render_scenery()
	assert(coast.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED])
	assert(grove.multimesh == batch)
	assert(effect.overlay.get_shader_parameter("wind") == effect.wind)
	effect.free()
	pass


func moon_relief_and_lighting_are_built_once_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var moon := effect.landscape.get_node("Moon") as SubViewport
	var terrain := moon.get_node("LunarTerrain") as SubViewport
	var shade := (moon.get_child(0) as ColorRect).material as ShaderMaterial
	var surface := (terrain.get_child(0) as ColorRect).material as ShaderMaterial
	assert(shade.get_shader_parameter("terrain") == terrain.get_texture())
	assert(surface.get_shader_parameter("noise_grid") == effect.sky.get_shader_parameter("noise_grid"))
	var lunar_surface := moon.get_texture()
	for rect: Vector2 in [Vector2(1920, 1080), Vector2(3840, 2160), Vector2(2160, 3840)]:
		effect.size = rect
		effect.on_agent_start(1)
		effect.on_theme_changed()
		effect.advance(0.07)
		effect.render_scenery()
		assert(effect.sky.get_shader_parameter("lunar_surface") == lunar_surface)
		assert(effect.overlay.get_shader_parameter("lunar_surface") == lunar_surface)
		for layer: SubViewport in [moon, terrain]:
			assert(layer.size.x == layer.size.y and layer.size.x <= 640)
			assert(layer.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED])
	effect.free()
	pass


func wave_spectrum_is_shared_across_themes_and_resizes_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var waves := effect.landscape.get_node("Waves") as SubViewport
	var spectrum := waves.get_texture()
	var builder := waves.get_child(0) as ColorRect
	assert((builder.material as ShaderMaterial).shader == AuroraFjord.WAVES)
	for rect: Vector2 in [Vector2(3840, 2160), Vector2(520, 880), Vector2(1920, 1080)]:
		effect.size = rect
		effect.on_agent_start(1)
		effect.on_turn_start(1)
		effect.on_theme_changed()
		effect.advance(0.1)
		effect.render_scenery()
		assert(effect.lake.get_shader_parameter("waves") == spectrum)
		assert(effect.lake.get_shader_parameter("wind") == effect.wind)
		assert(waves.size == Vector2i(128, 128))
		assert(waves.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED])
	effect.free()
	pass


func completed_surfaces_outlive_their_builders_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := AuroraFjord.new()
	tree.root.add_child(effect)
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var peaks := effect.landscape.get_node("Mountains") as SubViewport
	var coast := effect.landscape.get_node("Pines") as SubViewport
	var grid := peaks.get_node("Bounds/Elevation/NoiseGrid") as SubViewport
	var ranges := peaks.get_node("Bounds") as SubViewport
	var grove := coast.get_node("Spruces") as MultiMeshInstance2D
	var moon := effect.landscape.get_node("Moon") as SubViewport
	var terrain := moon.get_node("LunarTerrain") as SubViewport
	var waves := effect.landscape.get_node("Waves") as SubViewport
	var spectrum_builder := waves.get_child(0)
	var air := effect.landscape.get_node("MistField") as SubViewport
	var mist_builder := air.get_child(0)
	# Exercise the post-draw cleanup explicitly with the headless renderer.
	effect.release_landform_sources(grid, [peaks, coast, moon, waves, air])
	assert(grid.get_parent() == effect.landscape)
	assert(ranges.is_queued_for_deletion() and grove.is_queued_for_deletion())
	assert(terrain.is_queued_for_deletion() and spectrum_builder.is_queued_for_deletion())
	assert(mist_builder.is_queued_for_deletion())
	effect.size = Vector2(3840, 2160)
	effect.on_theme_changed()
	effect.render_scenery()
	for surface: SubViewport in [grid, peaks, coast, moon, waves, air]:
		assert(surface.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.sky.get_shader_parameter("noise_grid") == grid.get_texture())
	assert(effect.lake.get_shader_parameter("waves") == waves.get_texture())
	assert(effect.overlay.get_shader_parameter("pines") == coast.get_texture())
	assert(effect.overlay.get_shader_parameter("mountains") == peaks.get_texture())
	assert(effect.overlay.get_shader_parameter("lunar_surface") == moon.get_texture())
	assert(effect.sky.get_shader_parameter("lunar_surface") == moon.get_texture())
	effect.free()
	pass
