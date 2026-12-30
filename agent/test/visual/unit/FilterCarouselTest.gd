extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.FILTER_CAROUSEL)
	assert(effect != null)
	effect.free()
	pass


static func preset_catalog_test() -> void:
	assert(FilterCarousel.PRESETS.size() >= 180)
	var names: Dictionary[String, bool] = {}
	for preset: Dictionary in FilterCarousel.PRESETS:
		var name := str(preset["name"])
		assert(not names.has(name))
		assert(int(preset["mode"]) > 0)
		names[name] = true
	pass


static func shader_and_presets_load_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	assert(effect.filter_material.shader != null)
	for index in range(FilterCarousel.PRESETS.size()):
		effect.apply_preset(index)
		assert(not effect.current_preset_name.is_empty())
	effect.free()
	pass


## A screen filter must retain the parent fade while it replaces the UI's RGB.
func screen_filter_follows_parent_fade_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(64, 64)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var paper := ColorRect.new()
	paper.color = Color("183978")
	paper.size = view.size
	view.add_child(paper)
	var visuals := VisualControl.new()
	view.add_child(visuals)
	var effect := SimulateAgent.prepare_effect(visuals, VisualControl.Type.FILTER_CAROUSEL) as FilterCarousel
	effect.apply_preset(effect.find_first_mode(5))
	effect.set_filter_strength(1.0)
	effect.set_visual_visible(true, false)
	await RenderingServer.frame_post_draw
	var filtered := view.get_texture().get_image().get_pixel(32, 32)
	assert(absf(filtered.r - paper.color.r) > 0.5)
	effect.modulate.a = 0.5
	await RenderingServer.frame_post_draw
	var half := view.get_texture().get_image().get_pixel(32, 32)
	var error := half - paper.color.lerp(filtered, 0.5)
	assert(maxf(absf(error.r), maxf(absf(error.g), absf(error.b))) < 0.01)
	view.free()
	pass
