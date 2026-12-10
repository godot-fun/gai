static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.OPEN_OCEAN)
	assert(effect != null)
	assert(effect.get_script() == OpenOcean)
	effect.free()
	pass


static func source_shader_keeps_open_ocean_layers_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/nature/open_ocean/OpenOcean.gdshader")
	assert(source.contains("float ocean_waves"))
	assert(source.contains("float wispy_clouds"))
	assert(source.contains("float horizon_blend"))
	assert(source.contains("COLOR = vec4(color, overlay_opacity)"))
	assert(source.contains("vec2 uv = UV;"))
	assert(not source.contains("vec2 uv = vec2(UV.x, 1.0 - UV.y)"))
	pass


static func overlay_is_not_opaque_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/nature/open_ocean/OpenOcean.gd")
	assert(source.contains("const OVERLAY_OPACITY := 0.80"))
	pass


static func nature_selector_keeps_open_ocean_on_light_backgrounds_test() -> void:
	assert(VisualControl.Type.OPEN_OCEAN not in NatureVisuals.DARK_TYPES)
	assert(VisualControl.Type.OPEN_OCEAN in NatureVisuals.LIGHT_TYPES)
	pass


func shader_enters_tree_and_receives_uniforms_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := OpenOcean.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 720.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.canvas.get_parent() == effect)
	assert(effect.shader_material.shader == OpenOcean.OCEAN_SHADER)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), OpenOcean.OVERLAY_OPACITY))
	effect.on_agent_start(1)
	assert(effect.shader_material.get_shader_parameter("elapsed") == 0.0)
	effect.free()
	pass
