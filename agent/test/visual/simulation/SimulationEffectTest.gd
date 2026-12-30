static func create_simulation_effects() -> Array[SimulationEffect]:
	return [
		TuringBloom.new(), ChladniPlate.new(), PhysarumNetwork.new(), ChromaFluidField.new(),
		FallingSand.new(), GameOfLife.new(), DoomFire.new(),
		RippleSurface.new(), ThermalTrace.new(), InkFluid.new(), GlassRain.new(), Datamosh.new(), Darkroom.new(),
	]


static func every_effect_chains_at_least_two_passes_test() -> void:
	for effect: SimulationEffect in create_simulation_effects():
		assert(effect.pass_kinds().size() >= 2)
		assert(effect.field_downscale() >= 1.0)
		effect.free()
	pass


static func field_size_follows_downscale_with_floor_test() -> void:
	assert(SimulationEffect.field_size_for_screen(Vector2(2560, 1440), 4.0) == Vector2i(640, 360))
	assert(SimulationEffect.field_size_for_screen(Vector2(10, 10), 4.0) == Vector2i(16, 16))
	pass


func impulse_queue_caps_per_frame_test() -> void:
	var effect := RippleSurface.new()
	for index in range(SimulationEffect.MAX_IMPULSES + 4):
		effect.queue_impulse(Vector2(0.5, 0.5), 0.01, 1.0)
	assert(effect.impulse_shapes.size() == SimulationEffect.MAX_IMPULSES)
	assert(effect.impulse_vectors.size() == SimulationEffect.MAX_IMPULSES)
	effect.free()
	pass


func activity_holds_during_run_and_decays_after_end_test() -> void:
	var effect := InkFluid.new()
	effect.on_agent_start(1)
	for _index in range(120):
		effect.step_activity(1.0 / 60.0)
	assert(is_equal_approx(effect.activity, 1.0))
	await effect.on_agent_end(1, "")
	for _index in range(240):
		effect.step_activity(1.0 / 60.0)
	assert(effect.activity == 0.0)
	effect.free()
	pass


func chain_builds_one_viewport_per_pass_in_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	for effect: SimulationEffect in create_simulation_effects():
		scene_tree.root.add_child.call_deferred(effect)
		await scene_tree.process_frame
		assert(effect.chain.pass_count() == effect.pass_kinds().size())
		assert(effect.display_material.shader != null)
		assert(not effect.chain.running)
		effect.on_agent_start(1)
		effect.set_visual_visible(true, false)
		await scene_tree.process_frame
		await scene_tree.process_frame
		assert(effect.chain.running)
		effect.queue_free()
	await scene_tree.process_frame
	pass


func palette_changes_preserve_the_running_field_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TuringBloom.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	var field := effect.chain.get_texture()
	var elapsed := effect.field_time
	var theme := ThemeColor.current_theme
	var accent := ThemeColor.theme_color
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_changed.emit()
	var light: float = effect.display_material.get_shader_parameter("light_mode")
	var expected_light := 1.0 if ThemeColor.is_light_theme() else 0.0
	ThemeColor.theme_color = Color("d9467b")
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_color_changed.emit()
	var tint: Color = effect.display_material.get_shader_parameter("tissue_color")
	var expected_tint := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.0, 0.9, 1.0)
	ThemeColor.current_theme = theme
	ThemeColor.theme_color = accent
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_changed.emit()
	AgentEvents.events.theme_color_changed.emit()
	assert(light == expected_light and tint == expected_tint)
	assert(effect.chain.running and effect.chain.get_texture() == field)
	assert(elapsed > 0.0 and effect.field_time == elapsed)
	effect.free()
	pass
