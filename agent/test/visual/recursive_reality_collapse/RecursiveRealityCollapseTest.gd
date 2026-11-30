extends RefCounted


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.RECURSIVE_REALITY_COLLAPSE)
	assert(effect is RecursiveRealityCollapse)
	effect.free()
	pass


static func energy_combines_without_exceeding_one_test() -> void:
	assert(is_equal_approx(RecursiveRealityCollapse.combine_energy(0.5, 0.5), 0.75))
	assert(is_equal_approx(RecursiveRealityCollapse.combine_energy(1.0, 0.8), 1.0))
	pass


static func text_echo_waits_for_phrase_or_length_test() -> void:
	assert(not RecursiveRealityCollapse.should_emit_echo("short", 0.0))
	assert(RecursiveRealityCollapse.should_emit_echo("A complete phrase.", 0.0))
	assert(RecursiveRealityCollapse.should_emit_echo("这是一个完整的递归现实句子。", 0.0))
	assert(not RecursiveRealityCollapse.should_emit_echo("A complete phrase.", 0.1))
	assert(RecursiveRealityCollapse.should_emit_echo("x".repeat(RecursiveRealityCollapse.ECHO_MAX_CHARACTERS), 0.0))
	pass


static func echo_origin_stays_near_screen_center_test() -> void:
	var viewport_size := Vector2(1200.0, 800.0)
	var origin := RecursiveRealityCollapse.echo_origin(6.0, viewport_size, 2.0, 1.0)
	assert(origin.distance_to(viewport_size * 0.5) < 100.0)
	pass


func depth_spring_opens_and_collapse_returns_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.target_depth = 4.0
	for _index in range(30):
		effect.step_reality(1.0 / 60.0)
	assert(effect.depth > 2.0)
	effect.begin_collapse(1.0)
	for _index in range(90):
		effect.step_reality(1.0 / 60.0)
	assert(effect.depth < 0.05)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.reality_material != null)
	assert(effect.reality_material.shader != null)
	effect.queue_free()
	await scene_tree.process_frame
	pass
