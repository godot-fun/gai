static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.GOLDEN_TRUMPET_TREE)
	assert(effect is GoldenTrumpetTree)
	effect.free()
	pass


func painted_scene_is_baked_above_the_sky_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenTrumpetTree.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 720.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.sky_material.shader == GoldenTrumpetTree.SKY_SHADER)
	var overlay_material := effect.display.material as ShaderMaterial
	assert(overlay_material != null)
	assert(overlay_material.shader == GoldenTrumpetTree.OVERLAY_SHADER)
	assert(is_equal_approx(overlay_material.get_shader_parameter("dark_alpha"), GoldenTrumpetTree.LAND_OPACITY))
	assert(is_equal_approx(overlay_material.get_shader_parameter("bright_alpha"), GoldenTrumpetTree.SKY_OPACITY))
	assert(effect.scene_viewport != null)
	assert(effect.static_canvas.texture == effect.scene_viewport.get_texture())
	# The painted buffer is opaque inside the composite; the display shader makes its dark ground
	# translucent so the transcript remains readable beneath it.
	assert(is_equal_approx(effect.static_canvas.modulate.a, 1.0))
	assert(is_equal_approx(effect.sky_material.get_shader_parameter("overlay_opacity"), GoldenTrumpetTree.BUFFER_OPACITY))
	assert(effect.composite_viewport.size == Vector2i(1280, 720))
	assert(effect.display.texture == effect.composite_viewport.get_texture())
	assert(is_equal_approx(effect.display.modulate.a, 1.0))
	assert(effect.sky_canvas.get_parent() == effect.composite_viewport)
	assert(effect.animated_layer.get_parent() == effect.composite_viewport)
	assert(effect.scene_viewport.size == Vector2i(1280, 720))
	assert(effect.bake_layer.size == Vector2(1280.0, 720.0))
	assert(effect.scene_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.sky_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.sky_material.get_shader_parameter("unit_scale"), effect.size.y / GoldenTrumpetTree.SOURCE_SIZE))
	effect.set_visual_visible(false, false)
	assert(effect.scene_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


func agent_start_grows_a_different_tree_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenTrumpetTree.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.branches.size() > 40)
	assert(effect.blossoms.size() > 20)
	assert(effect.puffs.size() > effect.blossoms.size() * 4)
	assert(effect.mounds.size() >= 1 and effect.mounds.size() <= 5)
	assert(effect.grass.size() == 60)
	assert(effect.falling_petals.size() >= 26 and effect.falling_petals.size() <= 40)
	assert(effect.settled_petals.size() == 46)
	assert(effect.birds.size() >= 3 and effect.birds.size() <= 6)
	assert(effect.tree_xf >= 0.30 and effect.tree_xf <= 0.42 or effect.tree_xf >= 0.58 and effect.tree_xf <= 0.70)
	var first_seed := effect.sky_seed
	var first_branches := effect.branches.size()
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.sky_material.get_shader_parameter("sky_seed") == effect.sky_seed)
	assert(not is_equal_approx(first_seed, effect.sky_seed) and first_branches > 40)
	effect.free()
	pass


func crown_never_dives_below_the_hand_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenTrumpetTree.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	# Limbs only ever reach above the fork point: the crown grows upward from the trunk kink.
	var lowest := 0.0
	for branch: GoldenTrumpetTree.Branch in effect.branches:
		lowest = maxf(lowest, branch.from.y)
	assert(lowest <= 0.0)
	# Blossom clusters ride on the crown, so they stay above the trunk's foot as well.
	for blossom: GoldenTrumpetTree.Blossom in effect.blossoms:
		assert(blossom.position.y < 0.0)
		assert(blossom.scale >= 0.5 and blossom.scale <= 1.3)
	effect.free()
	pass


func tool_activity_shakes_petals_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenTrumpetTree.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	var speed_before := effect.falling_petals[0].speed
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	assert(effect.falling_petals[0].speed > speed_before)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_tool_execution_end(1, "call-1", "read_file", AgentToolResult.new())
	assert(effect.target_success_pulse == 1.0)
	effect.free()
	pass




func birds_glide_instead_of_fluttering_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenTrumpetTree.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	for bird: GoldenTrumpetTree.Bird in effect.birds:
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
	var effect := GoldenTrumpetTree.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	var bird := effect.birds[0]
	bird.size = 4.0
	bird.wing_sign = 1.0
	bird.phase = 0.0
	assert(is_equal_approx(GoldenTrumpetTree.bird_flap(bird), 0.0))
	bird.phase = PI * 0.5
	var raised := GoldenTrumpetTree.bird_flap(bird)
	bird.phase = PI * 1.5
	var lowered := GoldenTrumpetTree.bird_flap(bird)
	assert(is_equal_approx(raised, 1.0))
	assert(is_equal_approx(lowered, -1.0))
	assert(signf(raised) != signf(lowered))
	effect.free()
	pass


## A bird must travel exactly its own speed per step. The earlier wrap formula shifted every bird
## by a tenth of the width on every frame, which read as birds shooting across the sky.
func birds_drift_without_teleporting_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoldenTrumpetTree.new()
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
	bird.position.x = 1.0 + GoldenTrumpetTree.BIRD_MARGIN - 0.0001
	effect.step_birds(1.0)
	assert(bird.position.x < 0.0)
	bird.direction = -1.0
	bird.position.x = -GoldenTrumpetTree.BIRD_MARGIN + 0.0001
	effect.step_birds(1.0)
	assert(bird.position.x > 1.0)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_golden_trumpet_tree\""))
	pass
