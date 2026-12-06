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

func starry_swirl_nature_selection_test() -> void:
	assert(VisualControl.Type.STARRY_SWIRL in NatureVisuals.DARK_TYPES)
	pass

func starry_swirl_preview_and_locale_test() -> void:
	var preview_source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(preview_source.contains("VisualControl.Type.STARRY_SWIRL"))
	var english_locale := FileAccess.get_file_as_string("res://agent/config/locale/en.json")
	var chinese_locale := FileAccess.get_file_as_string("res://agent/config/locale/zh.json")
	assert(english_locale.contains("visual_starry_swirl"))
	assert(chinese_locale.contains("visual_starry_swirl"))
	pass
