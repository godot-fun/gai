static func visual_script_instantiates_test() -> void:
	var effect: Variant = PhaseWeave.new()
	assert(effect.get_script() == PhaseWeave)
	effect.free()
	pass


static func slice_count_adapts_to_viewport_width_test() -> void:
	assert(PhaseWeave.slice_count_for_width(0.0) == 28.0)
	assert(PhaseWeave.slice_count_for_width(800.0) == 28.0)
	assert(PhaseWeave.slice_count_for_width(1920.0) == 51.0)
	assert(PhaseWeave.slice_count_for_width(2560.0) == 67.0)
	assert(PhaseWeave.slice_count_for_width(3840.0) == 96.0)
	pass


func active_events_add_energy_without_replacing_phase_test() -> void:
	var effect: Variant = PhaseWeave.new()
	effect.temporal_energy = 0.5
	effect.temporal_phase = 2.4
	effect.temporal_direction = -1.0
	effect.pulse(0.5)
	assert(effect.temporal_energy > 0.5)
	assert(is_equal_approx(effect.temporal_phase, 2.4))
	assert(is_equal_approx(effect.temporal_direction, -1.0))
	effect.free()
	pass


func temporal_field_decays_to_original_frame_test() -> void:
	var effect: Variant = PhaseWeave.new()
	effect.temporal_energy = 0.8
	effect.step_temporal_field(1.0 / 60.0)
	assert(effect.temporal_energy < 0.8)
	assert(effect.temporal_phase > 0.0)
	effect.temporal_energy = 0.0001
	effect.step_temporal_field(1.0 / 60.0)
	assert(effect.temporal_energy == 0.0)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect: Variant = PhaseWeave.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.weave_material != null)
	assert(effect.weave_material.shader != null)
	effect.queue_free()
	await scene_tree.process_frame
	pass
