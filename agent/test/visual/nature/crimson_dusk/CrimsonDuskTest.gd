static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.CRIMSON_DUSK)
	assert(effect is CrimsonDusk)
	effect.free()
	pass


func canvas_uses_the_dusk_shader_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 720.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.layer != null)
	assert(effect.layer.host == effect)
	assert(effect.shader_material.shader == CrimsonDusk.SCENE_SHADER)
	# The buffer is opaque and the whole scene is drawn once, so the dark shore is never fully opaque.
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), CrimsonDusk.BUFFER_OPACITY))
	assert(effect.display.texture == effect.composite_viewport.get_texture())
	assert(is_equal_approx(effect.display.modulate.a, CrimsonDusk.OVERLAY_OPACITY))
	assert(effect.canvas.get_parent() == effect.composite_viewport)
	assert(effect.layer.get_parent() == effect.composite_viewport)
	assert(effect.composite_viewport.size == Vector2i(1280, 720))
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.set_visual_visible(false, false)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("unit_scale"), effect.size.y / CrimsonDusk.SOURCE_SIZE))
	effect.free()
	pass


func agent_start_reseeds_the_dusk_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var first_sky := effect.sky_seed
	var first_boat := Vector2(effect.boat_x, effect.boat_water_y)
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.boat_x >= 0.18 and effect.boat_x <= 0.50)
	assert(effect.boat_water_y >= CrimsonDusk.HORIZON * CrimsonDusk.SOURCE_SIZE + 28.0)
	assert(effect.boat_water_y <= CrimsonDusk.HORIZON * CrimsonDusk.SOURCE_SIZE + 58.0)
	assert(effect.boat_scale >= 0.55 and effect.boat_scale <= 0.95)
	assert(effect.birds.size() >= 4 and effect.birds.size() <= 7)
	assert(effect.terrain.size() == 11)
	assert(effect.shader_material.get_shader_parameter("sky_seed") == effect.sky_seed)
	# "Each render is unique": a second run reseeds the sky, the shore and the boat.
	var changed := not is_equal_approx(first_sky, effect.sky_seed) or first_boat != Vector2(effect.boat_x, effect.boat_water_y)
	assert(changed)
	effect.free()
	pass


func silhouettes_sit_in_the_source_bands_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	# The boat floats inside the ocean band, above the foreground shore.
	assert(effect.boat_water_y > CrimsonDusk.HORIZON * CrimsonDusk.SOURCE_SIZE)
	assert(effect.boat_water_y < CrimsonDusk.OCEAN_BOTTOM * CrimsonDusk.SOURCE_SIZE)
	# The shore never rises above the ocean floor.
	for point: Vector2 in effect.terrain:
		assert(point.y >= CrimsonDusk.OCEAN_BOTTOM - 0.05)
	for bird: CrimsonDusk.Bird in effect.birds:
		assert(bird.position.y >= 0.10 and bird.position.y <= 0.42)
		assert(bird.position.x >= 0.10 and bird.position.x <= 0.80)
	effect.free()
	pass


func agent_activity_drives_the_glow_and_waves_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_tool_execution_end(1, "call-1", "read_file", AgentToolResult.new())
	assert(effect.target_success_pulse == 1.0)
	effect.free()
	pass




func birds_glide_instead_of_fluttering_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	for bird: CrimsonDusk.Bird in effect.birds:
		# A slow wing beat, one per three to five seconds, and a gentle drift across the frame.
		assert(bird.flap_rate >= 0.15 and bird.flap_rate <= 0.40)
		assert(bird.speed <= 0.0065)
		assert(absf(bird.wing_sign) == 1.0)
	var before := effect.birds[0].phase
	effect.step_birds(1.0)
	var advance := absf(effect.birds[0].phase - before)
	assert(advance <= TAU * 0.5)
	assert(advance >= TAU * 0.15)
	effect.free()
	pass


## The silhouette has to invert between the up and the down stroke, otherwise the bird reads as a
## frozen dash instead of a flapping bird.
func bird_posture_beats_up_and_down_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	var bird := effect.birds[0]
	bird.size = 4.0
	bird.wing_sign = 1.0
	bird.phase = 0.0
	assert(is_equal_approx(CrimsonDusk.bird_flap(bird), 0.0))
	bird.phase = PI * 0.5
	var raised := CrimsonDusk.bird_flap(bird)
	bird.phase = PI * 1.5
	var lowered := CrimsonDusk.bird_flap(bird)
	assert(is_equal_approx(raised, 1.0))
	assert(is_equal_approx(lowered, -1.0))
	assert(signf(raised) != signf(lowered))
	effect.free()
	pass


## A bird must travel exactly its own speed per step. The earlier wrap formula shifted every bird
## by a tenth of the width on every frame, which read as birds shooting across the sky.
func birds_drift_without_teleporting_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := CrimsonDusk.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var bird := effect.birds[0]
	bird.direction = 1.0
	bird.speed = 0.002
	bird.position.x = 0.5
	effect.step_birds(1.0)
	assert(is_equal_approx(bird.position.x, 0.502))
	effect.step_birds(1.0)
	assert(is_equal_approx(bird.position.x, 0.504))
	# Leaving the frame wraps to the far side, never to a visible spot on the other edge.
	bird.position.x = 1.0 + CrimsonDusk.BIRD_MARGIN - 0.0001
	effect.step_birds(1.0)
	assert(bird.position.x < 0.0)
	bird.direction = -1.0
	bird.position.x = -CrimsonDusk.BIRD_MARGIN + 0.0001
	effect.step_birds(1.0)
	assert(bird.position.x > 1.0)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_crimson_dusk\""))
	pass
