extends RefCounted

func starry_swirl_factory_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.STARRY_SWIRL)
	assert(effect is StarrySwirl)
	effect.free()
	pass

func starry_swirl_shader_resource_test() -> void:
	var shader := load("res://agent/views/visuals/nature/starry_swirl/StarrySwirl.gdshader")
	assert(shader is Shader)
	pass

func starry_swirl_readability_parameters_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := StarrySwirl.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	assert(effect.swirl_material.shader == StarrySwirl.SWIRL_SHADER)
	assert(is_equal_approx(effect.swirl_material.get_shader_parameter("dark_alpha"), StarrySwirl.DARK_ALPHA))
	assert(is_equal_approx(effect.swirl_material.get_shader_parameter("bright_alpha"), StarrySwirl.BRIGHT_ALPHA))
	effect.free()
	pass

func starry_swirl_preview_and_locale_test() -> void:
	var preview_source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	var nature_source := FileAccess.get_file_as_string("res://agent/views/visuals/nature/NatureVisuals.gd")
	assert(preview_source.contains("NatureVisuals.DARK_TYPES"))
	assert(nature_source.contains("VisualControl.Type.STARRY_SWIRL"))
	var english_locale := FileAccess.get_file_as_string("res://agent/i18n/locale/en.json")
	var chinese_locale := FileAccess.get_file_as_string("res://agent/i18n/locale/zh.json")
	assert(english_locale.contains("visual_starry_swirl"))
	assert(chinese_locale.contains("visual_starry_swirl"))
	pass
