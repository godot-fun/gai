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
	assert(effect.form_for_tool("browser_act") == ParticleAssemblyArt.Form.SEARCH)
	assert(effect.form_for_tool("read") == ParticleAssemblyArt.Form.DOCUMENT)
	assert(effect.form_for_tool("edit") == ParticleAssemblyArt.Form.DOCUMENT)
	assert(effect.form_for_tool("read_image") == ParticleAssemblyArt.Form.IMAGE)
	assert(effect.form_for_tool("grep") == ParticleAssemblyArt.Form.RADAR)
	assert(effect.form_for_tool("list_dir") == ParticleAssemblyArt.Form.RADAR)
	assert(effect.form_for_tool("bash") == ParticleAssemblyArt.Form.TERMINAL)
	assert(effect.form_for_tool("bash_process") == ParticleAssemblyArt.Form.HOURGLASS)
	assert(effect.form_for_tool("memory_write") == ParticleAssemblyArt.Form.MEMORY)
	assert(effect.form_for_tool("git_commit") == ParticleAssemblyArt.Form.BRANCH)
	assert(effect.form_for_tool("mcp__notes__create") == ParticleAssemblyArt.Form.GEAR)
	effect.free()
	pass


func sculpture_geometry_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	assert(effect.forms.size() == ParticleAssemblyArt.Form.size())
	for form: ParticleAssemblyArt.Form in effect.forms.keys():
		var targets: Array = effect.forms[form]
		assert(not targets.is_empty())
		for data: Dictionary in targets:
			var position: Vector3 = data["point"]
			# Authored shapes stay inside the draw box: COMPLETE reaches 1.08, DUST 1.28.
			assert(absf(position.x) <= 1.35)
			assert(absf(position.y) <= 1.15)
			assert(float(data["weight"]) > 0.0)
	effect.free()
	pass


func idle_form_rotation_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.target_form = ParticleAssemblyArt.Form.CORE
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.DNA)
	effect.target_form = ParticleAssemblyArt.Form.DNA
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.GLOBE)
	effect.target_form = ParticleAssemblyArt.Form.GLOBE
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.GAI)
	effect.target_form = ParticleAssemblyArt.Form.GAI
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.WORDMARK)
	effect.target_form = ParticleAssemblyArt.Form.WORDMARK
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.CORE)
	# A work shape is not part of the calm cycle, so idle restarts at CORE instead of guessing.
	effect.target_form = ParticleAssemblyArt.Form.TERMINAL
	assert(effect.next_idle_form() == ParticleAssemblyArt.Form.CORE)
	effect.free()
	pass


func brand_mark_test() -> void:
	var effect := ParticleAssemblyArt.new()
	effect.build_forms()
	var targets: Array = effect.forms[ParticleAssemblyArt.Form.GAI]
	assert(not targets.is_empty())
	# Cog teeth over the top half, plain round badge underneath, as in the logo.
	assert(effect.gai_outline_radius(deg_to_rad(90.0)) > effect.gai_outline_radius(deg_to_rad(270.0)))
	assert(is_equal_approx(effect.gai_outline_radius(deg_to_rad(270.0)), 0.86))
	var pixel_points := 0
	for data: Dictionary in targets:
		if float(data["weight"]) > 1.25:
			pixel_points += 1
	assert(pixel_points > 500)
	var min_x := 1e9
	var max_x := -1e9
	var wordmark: Array = effect.forms[ParticleAssemblyArt.Form.WORDMARK]
	for data: Dictionary in wordmark:
		var position: Vector3 = data["point"]
		min_x = minf(min_x, position.x)
		max_x = maxf(max_x, position.x)
	# The name spans the full width of the dust cloud and stays centred on the control.
	assert(wordmark.size() > 1000)
	assert(absf(min_x + max_x) < 0.001)
	assert(max_x > 1.0)
	effect.free()
	pass


## The palette is fixed on purpose, so each swatch must carry its own contrast on both backgrounds.
func palette_contrast_test() -> void:
	var palette: Array[Color] = [
		ParticleAssemblyArt.COLOR_PRIMARY,
		ParticleAssemblyArt.COLOR_HOT,
		ParticleAssemblyArt.COLOR_NEUTRAL,
		ParticleAssemblyArt.COLOR_SUCCESS,
		ParticleAssemblyArt.COLOR_WARNING,
		ParticleAssemblyArt.COLOR_ERROR,
	]
	for color: Color in palette:
		var luminance := 0.2126 * pow(color.r, 2.2) + 0.7152 * pow(color.g, 2.2) + 0.0722 * pow(color.b, 2.2)
		# Mid band: at least ~3:1 contrast against white and against a near-black desktop.
		assert(luminance >= 0.08 and luminance <= 0.26)
	# Tiny squares fade into white at low alpha whatever the hue, so specks start high.
	assert(ParticleAssemblyArt.SPECK_ALPHA_FLOOR >= 0.6)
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
