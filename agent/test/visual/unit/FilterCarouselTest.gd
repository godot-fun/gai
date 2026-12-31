extends RefCounted


static func visual_type_test() -> void:
	var effect := Visuals.create(Visuals.Type.FILTER_CAROUSEL)
	assert(effect != null)
	effect.free()
	pass


static func preset_catalog_test() -> void:
	assert(FilterCarousel.PRESETS.size() >= 180)
	var names: Dictionary[String, bool] = {}
	var treatments: Dictionary[Vector2i, bool] = {}
	var families: Dictionary[int, int] = {}
	for family: Array in FilterCarousel.FAMILIES:
		for mode: int in family:
			assert(not families.has(mode))
			families[mode] = 0
	for preset: Dictionary in FilterCarousel.PRESETS:
		var name := str(preset["name"])
		assert(not names.has(name))
		var mode := int(preset["mode"])
		var key := Vector2i(mode, int(preset.get("treatment", 0)))
		assert(families.has(mode) and not treatments.has(key))
		treatments[key] = true
		families[mode] += 1
		names[name] = true
	assert(not families.values().has(0))
	pass


static func shader_and_presets_load_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	assert(effect.filter_material.shader != null)
	for index in range(FilterCarousel.PRESETS.size()):
		effect.apply_preset(index)
		assert(not effect.current_preset_name.is_empty())
		var expected := int(FilterCarousel.PRESETS[index].get("treatment", 0))
		assert(int(effect.filter_material.get_shader_parameter("treatment")) == expected)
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
	var visuals := VisualLayer.new()
	view.add_child(visuals)
	var effect := SimulateAgent.prepare_effect(visuals, Visuals.Type.FILTER_CAROUSEL) as FilterCarousel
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


static func deck_covers_catalog_and_rotates_opening_styles_test() -> void:
	var effect := FilterCarousel.new()
	var mode_count := 0
	for family: Array in FilterCarousel.FAMILIES:
		mode_count += family.size()
	for cycle in range(12):
		effect.rebuild_preset_order()
		var order := effect.preset_order.duplicate()
		var seen: Dictionary[int, bool] = {}
		var families := FilterCarousel.FAMILIES.duplicate()
		var has_showcase := false
		for slot in range(mode_count):
			var mode := int(FilterCarousel.PRESETS[order[slot]]["mode"])
			assert(not seen.has(mode))
			seen[mode] = true
			if slot < FilterCarousel.FAMILIES.size():
				for family: Array in families:
					if family.has(mode):
						has_showcase = has_showcase or mode == family.back()
						families.erase(family)
						break
		assert(families.is_empty() and has_showcase)
		for slot in range(order.size()):
			assert(FilterCarousel.PRESETS[order[slot]]["mode"] != FilterCarousel.PRESETS[order[slot - 1]]["mode"])
		order.sort()
		assert(order.size() == FilterCarousel.PRESETS.size())
		for i in range(order.size()):
			assert(order[i] == i)
	effect.free()
	pass


## With one neutral palette, two treatments of a mode must still make
## different marks. Local luminance differences ignore a uniform brightness shift.
func treatments_survive_a_shared_palette_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(240, 144)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var paper := Colors.DARK_BACKGROUND
	for i in range(4):
		var panel := ColorRect.new()
		panel.color = paper.lerp(Color.WHITE, [0.0, 0.07, 0.18, 1.0][i])
		panel.position = Vector2(21 * i, 15 * i)
		panel.size = Vector2(240 - 46 * i, 144 - 46 * i)
		view.add_child(panel)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.filter_material.set_shader_parameter("paper", paper)
	var patterns: Dictionary[int, Array] = {}
	for preset: Dictionary in FilterCarousel.PRESETS:
		var neutral := preset.duplicate()
		# Midtones leave room for both light-emitting and ink-absorbing processes.
		neutral.merge({"ink": Color("303030"), "paper": Color("d0d0d0"), "tint": Color("999999"), "grain": 0.0, "vignette": 0.0}, true)
		effect.configure_preset(effect.filter_material, neutral)
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		var pattern := PackedFloat32Array()
		for y in range(4, 137, 7):
			for x in range(3, 229, 7):
				pattern.append(frame.get_pixel(x, y).get_luminance() - frame.get_pixel(x + 9, y + 5).get_luminance())
		var mode := int(preset["mode"])
		if not patterns.has(mode):
			patterns[mode] = []
		for other: PackedFloat32Array in patterns[mode]:
			var difference := 0.0
			for i in range(pattern.size()):
				difference += absf(other[i] - pattern[i])
			assert(difference / pattern.size() > 1.0 / 255.0, str(preset["name"]))
		patterns[mode].append(pattern)
	view.free()
	pass


static func rapid_turns_complete_the_current_reveal_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	var initial := effect.current_preset_name
	effect._process(FilterCarousel.HOLD_SECONDS)
	assert(not effect.incoming.visible)
	effect.on_turn_start(1)
	effect._process(0.01)
	var destination := effect.next_index
	assert(destination == effect.preset_order[1])
	for i in range(10):
		effect.on_turn_start(1)
	effect._process(FilterCarousel.TRANSITION_SECONDS * 0.5)
	assert(effect.incoming.visible and effect.current_preset_name == initial)
	assert(is_equal_approx(effect.current_strength(), FilterCarousel.PLAYBACK_STRENGTH))
	assert(is_equal_approx(effect.progress, 0.5))
	effect._process(FilterCarousel.TRANSITION_SECONDS * 0.5)
	assert(not effect.incoming.visible)
	assert(effect.current_preset_name == FilterCarousel.PRESETS[destination]["name"])
	effect._process(FilterCarousel.HOLD_SECONDS)
	assert(effect.next_index == effect.preset_order[2])
	effect.free()
	pass


static func transient_feedback_preserves_preset_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	effect.on_agent_start(1)
	var name := effect.current_preset_name
	effect.on_message_update(1, "An incoming message", "content")
	effect.on_tool_execution_end(1, "call", "example", AgentToolResult.error("failure"))
	effect._process(0.05)
	assert(effect.fault > 0.0 and effect.activity > 0.0)
	for frame in range(180):
		effect._process(1.0 / 60.0)
	assert(effect.fault == 0.0 and effect.activity == 0.0)
	assert(effect.current_preset_name == name and not effect.is_processing())
	var resting_time := effect.signal_time
	assert(resting_time > 0.0)
	effect._process(1.0)
	assert(effect.signal_time == resting_time)
	effect.set_filter_strength(0.42)
	effect.show_next_preset()
	effect._process(0.1)
	assert(effect.signal_time > resting_time)
	for material: ShaderMaterial in [effect.filter_material, effect.incoming_material]:
		assert(is_equal_approx(float(material.get_shader_parameter("strength")), 0.42))
		assert(is_equal_approx(float(material.get_shader_parameter("signal_time")), effect.signal_time))
	effect.free()
	pass


## The next run gets a new node. Its deck should start immediately after the
## last consumed preset, even if the previous node was destroyed mid-reveal.
func short_runs_share_only_their_own_layers_deck_test() -> void:
	var layer := VisualLayer.new()
	var first := FilterCarousel.new()
	layer.add_child(first)
	first._ready()
	first.on_agent_start(1)
	first.show_next_preset()
	var remaining := first.preset_order.slice(2)
	await first.on_agent_end(1, "")
	first.free()

	var independent := VisualLayer.new()
	var other := FilterCarousel.new()
	independent.add_child(other)
	other._ready()
	other.on_agent_start(2)
	assert(other.preset_order.size() == FilterCarousel.PRESETS.size())
	independent.free()

	var second := FilterCarousel.new()
	layer.add_child(second)
	second._ready()
	second.on_agent_start(3)
	assert(second.preset_order == remaining)
	assert(second.current_preset_name == FilterCarousel.PRESETS[remaining[0]]["name"])
	second.preset_cursor = remaining.size() - 1
	second.show_next_preset()
	assert(second.preset_cursor == 0 and second.preset_order.size() == FilterCarousel.PRESETS.size())
	layer.free()
	pass


## The text colour can match the global theme background on an inverted panel.
## Verify both polarities and make sure a solid, saturated fill is still filtered.
func inverted_panel_keeps_ink_and_receives_texture_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(192, 112)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var panel := ColorRect.new()
	panel.size = view.size
	view.add_child(panel)
	var glyph := ColorRect.new()
	glyph.position = Vector2(44, 18)
	glyph.size = Vector2(2, 60)
	view.add_child(glyph)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
		effect.set_shared("paper", paper)
		panel.color = Color("ebc359") if paper.r < 0.5 else Color("24549a")
		glyph.color = paper
		for mode: int in [14, 78, 90, 93, 95, 97, 99]:
			effect.apply_preset(effect.find_first_mode(mode))
			await RenderingServer.frame_post_draw
			var frame := view.get_texture().get_image()
			var delta := frame.get_pixel(45, 40) - glyph.color
			assert(Vector3(delta.r, delta.g, delta.b).length() < 0.012, effect.current_preset_name)
			var change := 0.0
			for x in range(84, 168, 7):
				var diff := frame.get_pixel(x, 63) - panel.color
				change += Vector3(diff.r, diff.g, diff.b).length()
			assert(change > 0.28, effect.current_preset_name)
	# A bright negative can wash out gray type even if the stem itself is
	# untouched. Compare the space beside the stem with equally exposed paper.
	panel.color = Colors.DARK_BACKGROUND
	glyph.color = Color("999999")
	effect.set_shared("paper", panel.color)
	effect.set_shared("pattern_scale", 1.0)
	effect.apply_preset(effect.find_first_mode(5))
	await RenderingServer.frame_post_draw
	var negative := view.get_texture().get_image()
	var adjacent := negative.get_pixel(42, 40).get_luminance()
	var exposed := negative.get_pixel(149, 40).get_luminance()
	assert(exposed - adjacent > 0.09)
	assert(absf(negative.get_pixel(45, 40).r - glyph.color.r) < 0.012)
	view.free()
	pass


## The same filtered frame should keep its inherited opacity throughout a crossfade.
func reveal_preserves_glyphs_and_parent_opacity_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(240, 120)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var background := ColorRect.new()
	background.color = Colors.app_background
	background.size = view.size
	view.add_child(background)
	var glyph := ColorRect.new()
	glyph.color = Color.WHITE if background.color.r < 0.5 else Color.BLACK
	glyph.position = Vector2(49, 24)
	glyph.size = Vector2(2, 72)
	view.add_child(glyph)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.apply_preset(effect.find_first_mode(5))
	effect.set_process(false)
	effect.modulate.a = 0.5
	await RenderingServer.frame_post_draw
	var before := view.get_texture().get_image()
	var target := effect.find_first_mode(90)
	effect.preset_order[1] = target
	effect.show_next_preset()
	effect._process(FilterCarousel.TRANSITION_SECONDS * 0.5)
	effect.set_process(false)
	effect.incoming_material.set_shader_parameter("grain_strength", 0.0)
	await RenderingServer.frame_post_draw
	var middle := view.get_texture().get_image()
	effect.apply_preset(target)
	effect.filter_material.set_shader_parameter("grain_strength", 0.0)
	await RenderingServer.frame_post_draw
	var after := view.get_texture().get_image()
	assert(absf(middle.get_pixel(49, 60).r - glyph.color.r) < 0.04)
	for pos: Vector2i in [Vector2i(10, 8), Vector2i(230, 9), Vector2i(120, 60), Vector2i(10, 110), Vector2i(230, 110)]:
		var start := before.get_pixelv(pos)
		var finish := after.get_pixelv(pos)
		var difference := finish - start
		assert(Vector3(difference.r, difference.g, difference.b).length() > 0.04)
		var error := middle.get_pixelv(pos) - start.lerp(finish, 0.5)
		assert(Vector3(error.r, error.g, error.b).length() < 0.015)
	view.free()
	pass


## Check the entire frame, then change the underlying panel to prove the grade follows it.
func full_frame_prints_follow_the_ui_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(background)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for bounds: Vector2i in [Vector2i(240, 144), Vector2i(144, 240)]:
		view.size = bounds
		for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
			effect.filter_material.set_shader_parameter("paper", paper)
			var opposite := Color.BLACK if paper.r > 0.5 else Color.WHITE
			for mode in range(88, 100):
				background.color = paper
				effect.apply_preset(effect.find_first_mode(mode))
				effect.filter_material.set_shader_parameter("grain_strength", 0.0)
				await RenderingServer.frame_post_draw
				var frame := view.get_texture().get_image()
				for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE, Vector2(0.5, 0.5)]:
					var pos := Vector2i(uv * Vector2(bounds - Vector2i.ONE))
					var diff := frame.get_pixelv(pos) - paper
					assert(Vector3(diff.r, diff.g, diff.b).length() > 0.018)
				background.color = paper.lerp(opposite, 0.18)
				await RenderingServer.frame_post_draw
				var center := Vector2i(Vector2(bounds) * 0.5)
				var delta := view.get_texture().get_image().get_pixelv(center) - frame.get_pixelv(center)
				assert(Vector3(delta.r, delta.g, delta.b).length() > 0.04)
	view.free()
	pass


## The same logical area at double density should carry the same number of
## lines, threads and optical folds. Allow for subpixel coverage at the edges.
func texture_spacing_follows_ui_scale_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var paper := ColorRect.new()
	paper.color = Colors.DARK_BACKGROUND
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(paper)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_shared("paper", paper.color)
	var size := Vector2i(192, 112)
	for mode: int in [14, 43, 95, 96, 97, 98, 99]:
		effect.apply_preset(effect.find_first_mode(mode))
		effect.set_shared("grain_strength", 0.0)
		view.size = size
		effect.set_shared("pattern_scale", 1.0)
		await RenderingServer.frame_post_draw
		var normal := view.get_texture().get_image()
		view.size = size * 2
		effect.set_shared("pattern_scale", 2.0)
		await RenderingServer.frame_post_draw
		var dense := view.get_texture().get_image()
		dense.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
		var difference := 0.0
		for y in range(0, size.y, 4):
			for x in range(0, size.x, 4):
				var delta := dense.get_pixel(x, y) - normal.get_pixel(x, y)
				difference += maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b)))
		assert(difference * 16.0 / (size.x * size.y) < 0.055, effect.current_preset_name)
	view.free()
	pass


func takeover_during_fade_preserves_opacity_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := FilterCarousel.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	await tree.process_frame
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	await effect.on_agent_end(1, "")
	effect.set_visual_visible(false, true)
	var fade := effect.fade_tween
	fade.pause()
	fade.custom_step(effect.fade_out_seconds() * 0.5)
	assert(is_equal_approx(effect.modulate.a, 0.5))
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(not fade.is_valid() and is_equal_approx(effect.modulate.a, 0.5))
	effect.fade_tween.pause()
	effect.fade_tween.custom_step(effect.fade_in_seconds())
	assert(effect.visible and is_equal_approx(effect.modulate.a, 1.0))
	effect.free()
	pass


static func takeover_during_reveal_keeps_the_next_deck_intact_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	effect.on_turn_start(1)
	effect._process(FilterCarousel.HOLD_SECONDS)
	var destination := effect.next_index
	assert(destination >= 0)
	effect._process(FilterCarousel.TRANSITION_SECONDS * 0.4)
	effect.on_agent_start(2)
	effect.on_turn_start(2)
	assert(effect.next_index == destination)
	effect._process(FilterCarousel.TRANSITION_SECONDS)
	assert(effect.current_preset_name == FilterCarousel.PRESETS[destination]["name"])
	effect._process(FilterCarousel.HOLD_SECONDS)
	assert(effect.next_index == effect.preset_order[0])
	effect.free()
	pass
