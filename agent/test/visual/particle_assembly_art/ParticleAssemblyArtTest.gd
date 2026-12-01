func particle_assembly_factory_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PARTICLE_ASSEMBLY_ART)
	assert(effect is ParticleAssemblyArt)
	effect.free()
	pass


func particle_assembly_source_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/ui/visuals/particle_assembly_art/ParticleAssemblyArt.gd")
	assert(source.contains("const PARTICLE_COUNT := 3000"))
	assert(source.contains("func build_helix() -> Array:"))
	assert(source.contains("func build_neural() -> Array:"))
	assert(source.contains("func form_for_tool("))
	assert(source.contains("func change_form("))
	assert(source.contains("func draw_shockwaves("))
	assert(source.contains("ParticleAssemblyArt.gdshader"))
	pass


func particle_shader_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/ui/visuals/particle_assembly_art/ParticleAssemblyArt.gdshader")
	assert(source.contains("shader_type canvas_item"))
	assert(source.contains("render_mode unshaded, blend_add"))
	assert(source.contains("uniform float activity"))
	assert(source.contains("transition_wave"))
	assert(source.contains("filament"))
	pass


func particle_shader_runtime_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := ParticleAssemblyArt.new()
	effect.size = Vector2(960.0, 540.0)
	tree.current_scene.add_child(effect)
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	assert(effect.field != null)
	assert(effect.field.material is ShaderMaterial)
	assert(effect.field_material.get_shader_parameter("viewport_size") == Vector2(960.0, 540.0))
	effect.queue_free()
	await tree.process_frame
	pass


func tool_semantic_form_test() -> void:
	var effect := ParticleAssemblyArt.new()
	assert(effect.form_for_tool("web_search") == ParticleAssemblyArt.Form.SEARCH)
	assert(effect.form_for_tool("read_file") == ParticleAssemblyArt.Form.DOCUMENT)
	assert(effect.form_for_tool("exec_command") == ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.form_for_tool("git_commit") == ParticleAssemblyArt.Form.BRANCH)
	assert(effect.form_for_tool("unknown_tool") == ParticleAssemblyArt.Form.CORE)
	effect.free()
	pass


func rapid_form_requests_are_coalesced_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	effect.build_particles()
	effect.target_form = ParticleAssemblyArt.Form.CORE
	effect.morph = 0.35
	effect.request_form(ParticleAssemblyArt.Form.SEARCH)
	effect.request_form(ParticleAssemblyArt.Form.DOCUMENT)
	effect.request_form(ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.target_form == ParticleAssemblyArt.Form.CORE)
	assert(effect.pending_form == ParticleAssemblyArt.Form.TERMINAL)
	effect.morph = 1.0
	effect.form_hold = ParticleAssemblyArt.MORPH_SECONDS + ParticleAssemblyArt.FORM_SETTLE_SECONDS
	effect.try_start_pending_form()
	assert(effect.target_form == ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.pending_form == -1)
	assert(effect.morph == 0.0)
	for index in range(8):
		effect.burst(0.3 + float(index) * 0.05)
	assert(effect.shockwaves.size() == 1)
	assert(effect.shader_flash_target > 0.6)
	effect.free()
	pass
