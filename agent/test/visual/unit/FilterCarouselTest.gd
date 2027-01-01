extends RefCounted


static func visual_type_test() -> void:
	var effect := Visuals.create(Visuals.Type.FILTER_CAROUSEL)
	assert(effect != null)
	effect.free()
	pass


static func preset_catalog_test() -> void:
	assert(FilterCarousel.PRESETS.size() == 36)
	var names: Dictionary[String, bool] = {}
	var modes: Dictionary[int, bool] = {}
	var families := FilterCarousel.Catalog.Family.values()
	for preset: Dictionary in FilterCarousel.PRESETS:
		var name := str(preset["name"])
		var mode := int(preset["mode"])
		assert(not name.is_empty() and not names.has(name))
		assert(mode > 0 and not modes.has(mode), name)
		assert(FilterCarousel.Catalog.Family.values().has(preset["family"]))
		families.erase(preset["family"])
		names[name] = true
		modes[mode] = true
	assert(families.is_empty())
	pass


static func shader_and_presets_load_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	assert(effect.filter_material.shader != null)
	for index in range(FilterCarousel.PRESETS.size()):
		effect.apply_preset(index)
		var preset := FilterCarousel.PRESETS[index]
		assert(effect.current_preset_name == preset["name"])
		assert(effect.find_first_mode(preset["mode"]) == index, effect.current_preset_name)
		assert(int(effect.filter_material.get_shader_parameter("mode")) == preset["mode"])
		assert(effect.filter_material.get_shader_parameter("ink_color") == preset["ink"])
		assert(is_equal_approx(float(effect.filter_material.get_shader_parameter("surface_mix")), preset["surface"]))
		assert(is_equal_approx(float(effect.filter_material.get_shader_parameter("grain_strength")), preset["grain"]))
		assert(is_equal_approx(float(effect.filter_material.get_shader_parameter("vignette_strength")), preset["vignette"]))
	assert(effect.find_first_mode(-1) == -1)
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
	effect.apply_preset(effect.find_first_mode(94))
	effect.set_filter_strength(1.0)
	effect.set_visual_visible(true, false)
	effect.set_process(false) # Compare the same emulsion at two opacities.
	await RenderingServer.frame_post_draw
	var filtered := view.get_texture().get_image().get_pixel(32, 32)
	var shift := filtered - paper.color
	assert(Vector3(shift.r, shift.g, shift.b).length() > 0.3)
	effect.modulate.a = 0.5
	await RenderingServer.frame_post_draw
	var half := view.get_texture().get_image().get_pixel(32, 32)
	var error := half - paper.color.lerp(filtered, 0.5)
	assert(maxf(absf(error.r), maxf(absf(error.g), absf(error.b))) < 0.01)
	view.free()
	pass


## At fractional scale a bilinear read can stray into a neighbour by one
## colour step. Check the whole raster including high-contrast one-pixel lines.
func zero_strength_preserves_original_pixels_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(3841, 57)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var image := Image.create_empty(view.size.x, view.size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	for x in range(1, view.size.x, 2):
		image.fill_rect(Rect2i(x, 0, 1, view.size.y), Color.WHITE)
	image.fill_rect(Rect2i(0, 12, view.size.x, 1), Color("39bf75"))
	var panel := TextureRect.new()
	panel.texture = ImageTexture.create_from_image(image)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.add_child(panel)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	assert(original.get_pixel(1, 4).r > 0.99 and original.get_pixel(2, 4).r < 0.01)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_shared("pattern_scale", 1.25)
	effect.set_filter_strength(0.0)
	for index in range(FilterCarousel.PRESETS.size()):
		effect.apply_preset(index)
		await RenderingServer.frame_post_draw
		assert(view.get_texture().get_image().get_data() == original.get_data(), effect.current_preset_name)
	view.free()
	pass


static func deck_covers_catalog_and_rotates_opening_styles_test() -> void:
	var effect := FilterCarousel.new()
	var previous := -1
	for cycle in range(24):
		effect.rebuild_preset_order()
		var order := effect.preset_order.duplicate()
		assert(order.size() == FilterCarousel.PRESETS.size())
		var remaining: Dictionary[int, int] = {}
		for preset: Dictionary in FilterCarousel.PRESETS:
			var family := int(preset["family"])
			remaining[family] = remaining.get(family, 0) + 1
		var round_order := remaining.keys()
		for index in order:
			var family := int(FilterCarousel.PRESETS[index]["family"])
			assert(family != previous)
			previous = family
			assert(round_order.has(family))
			round_order.erase(family)
			remaining[family] -= 1
			if remaining[family] == 0:
				remaining.erase(family)
			if round_order.is_empty():
				round_order = remaining.keys()
		assert(remaining.is_empty())
		effect.preset_cursor = order.size() - 1
		order.sort()
		for i in range(order.size()):
			assert(order[i] == i)
	effect.free()
	pass


## Remove colour, grain and vignette. Normalised luminance differences
## reject both flat tints and the same pattern at another contrast or polarity.
func distinct_screen_patterns_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(384, 240)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var background := ColorRect.new()
	background.size = view.size
	view.add_child(background)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_shared("pattern_scale", 1.0)
	for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
		background.color = paper
		effect.set_shared("paper", paper)
		var patterns: Array[PackedFloat32Array] = []
		for index in range(FilterCarousel.PRESETS.size()):
			effect.apply_preset(index)
			effect.set_shared("grain_strength", 0.0)
			effect.set_shared("vignette_strength", 0.0)
			await RenderingServer.frame_post_draw
			var frame := view.get_texture().get_image()
			var pattern := PackedFloat32Array()
			var power := 0.0
			for y in range(5, 221, 11):
				for x in range(3, 358, 13):
					var step := frame.get_pixel(x, y).get_luminance() - frame.get_pixel(x + 23, y + 17).get_luminance()
					pattern.append(step)
					power += step * step
			var norm := sqrt(power)
			var rms := norm / sqrt(pattern.size())
			assert(rms > 0.04, effect.current_preset_name)
			for i in range(pattern.size()):
				pattern[i] /= norm
			for other in range(patterns.size()):
				var correlation := 0.0
				var earlier := patterns[other]
				for i in range(pattern.size()):
					correlation += earlier[i] * pattern[i]
				assert(absf(correlation) < 0.75, "%s / %s" % [FilterCarousel.PRESETS[other]["name"], effect.current_preset_name])
			patterns.append(pattern)
	view.free()
	pass


## Measure local contrast on a flat, motionless screen. Subtracting
## neighbouring samples removes uniform exposure changes. With all finishing
## controls off, the movement must come from the material itself.
func material_motion_survives_without_grain_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(512, 320)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var background := ColorRect.new()
	background.size = view.size
	view.add_child(background)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_shared("pattern_scale", 1.0)
	for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
		background.color = paper
		effect.set_shared("paper", paper)
		for index in range(FilterCarousel.PRESETS.size()):
			effect.apply_preset(index)
			effect.set_shared("grain_strength", 0.0)
			effect.set_shared("vignette_strength", 0.0)
			# Include the hour boundary to catch time wrapping and precision loss.
			for start: float in [0.4, 3599.99]:
				var label := "%s @ %.2fs" % [effect.current_preset_name, start]
				var first := await material_frame(view, effect, start)
				var adjacent := await material_frame(view, effect, start + 1.0 / 60.0)
				var second := await material_frame(view, effect, start + 1.11)
				var later := await material_frame(view, effect, start + 2.87)
				var replay := await material_frame(view, effect, start)
				assert(first.get_data() == replay.get_data(), label)
				var change := material_difference(first, second)
				assert(minf(change, material_difference(second, later)) > 0.022, label)
				assert(material_difference(first, adjacent) < 0.26 * change, label)
	view.free()
	pass


func material_frame(view: SubViewport, effect: FilterCarousel, time: float) -> Image:
	effect.set_shared("signal_time", time)
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


func material_difference(first: Image, second: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(5, first.get_height() - 23, 9):
		for x in range(3, first.get_width() - 37, 11):
			var a := first.get_pixel(x, y).get_luminance() - first.get_pixel(x + 37, y + 23).get_luminance()
			var b := second.get_pixel(x, y).get_luminance() - second.get_pixel(x + 37, y + 23).get_luminance()
			total += absf(a - b)
			count += 1
	return total / count


static func advance_reveal(effect: FilterCarousel, fraction: float) -> void:
	# Simulate 60 Hz playback without hitting the slow-frame clamp on longer reveals.
	var duration := FilterCarousel.TRANSITION_SECONDS * fraction
	var frames := ceili(duration * 60.0)
	for frame in range(frames):
		effect._process(duration / frames)
	pass


static func stalled_frame_does_not_skip_reveal_test() -> void:
	var effect := FilterCarousel.new()
	effect._ready()
	effect.on_agent_start(1)
	effect.show_next_preset()
	advance_reveal(effect, 0.5)
	effect._process(3.0)
	assert(effect.incoming.visible and effect.progress > 0.5)
	assert(float(effect.incoming_material.get_shader_parameter("reveal")) < 0.65)
	effect.free()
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
	assert(effect.filter_material.get_shader_parameter("peer_mode") == FilterCarousel.PRESETS[destination]["mode"])
	assert(effect.incoming_material.get_shader_parameter("peer_mode") == effect.filter_material.get_shader_parameter("mode"))
	for i in range(10):
		effect.on_turn_start(1)
	advance_reveal(effect, 0.5)
	assert(effect.incoming.visible and effect.current_preset_name == initial)
	assert(is_equal_approx(effect.current_strength(), FilterCarousel.PLAYBACK_STRENGTH))
	assert(is_equal_approx(effect.progress, 0.5))
	advance_reveal(effect, 0.5)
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


## Material motion outlives the last stream event. Hiding an ancestor
## suspends it, and a reveal after the pause must use one phase on both layers.
func visible_surface_keeps_time_between_messages_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var layer := Control.new()
	tree.root.add_child.call_deferred(layer)
	await layer.ready
	var effect := FilterCarousel.new()
	layer.add_child(effect)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect._process(FilterCarousel.HOLD_SECONDS)
	assert(effect.hold == 0.0 and effect.activity == 0.0)
	var start := effect.signal_time
	for frame in range(60):
		effect._process(1.0 / 60.0)
	assert(effect.is_processing() and is_equal_approx(effect.signal_time - start, 1.0))
	layer.hide()
	assert(not effect.is_processing())
	var suspended := effect.signal_time
	effect.on_message_update(1, "Incoming while hidden", "content")
	assert(not effect.is_processing())
	await tree.process_frame
	assert(effect.signal_time == suspended)
	layer.show()
	assert(effect.is_processing())
	effect._process(3.0)
	assert(effect.signal_time > suspended and effect.signal_time - suspended < 0.1)
	effect.on_message_update(1, "New material", "content")
	effect.show_next_preset()
	var before := effect.signal_time
	effect._process(1.0 / 60.0)
	assert(effect.signal_time - before > 1.0 / 60.0)
	for material: ShaderMaterial in [effect.filter_material, effect.incoming_material]:
		assert(is_equal_approx(float(material.get_shader_parameter("signal_time")), effect.signal_time))
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing())
	layer.free()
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


## Ending on the final card still hands a fresh, correctly spaced deck
## to a new node. Retain the family boundary even when the old node is freed.
func short_run_at_end_of_deck_test() -> void:
	var layer := VisualLayer.new()
	var first := FilterCarousel.new()
	layer.add_child(first)
	first._ready()
	first.on_agent_start(1)
	first.preset_cursor = first.preset_order.size() - 1
	var last := int(first.preset_order.back())
	first.apply_preset(last)
	await first.on_agent_end(1, "")
	var saved := first.preset_order.duplicate()
	first.free()
	var second := FilterCarousel.new()
	layer.add_child(second)
	second._ready()
	second.on_agent_start(2)
	assert(saved.size() == FilterCarousel.PRESETS.size())
	assert(second.preset_order == saved)
	var opening := int(second.preset_order.front())
	assert(FilterCarousel.PRESETS[last]["family"] != FilterCarousel.PRESETS[opening]["family"])
	assert(second.current_preset_name == FilterCarousel.PRESETS[opening]["name"])
	assert(not layer.has_meta(FilterCarousel.UNUSED_PRESETS))
	layer.free()
	pass


## Follow a two-pixel stem within the reach of the refracted image.
func stem_column(frame: Image, x: int, y: int, polarity: float) -> int:
	var centre := x
	var peak := polarity * frame.get_pixel(x, y).get_luminance()
	for column in range(x - 8, x + 10):
		var value := polarity * frame.get_pixel(column, y).get_luminance()
		if value > peak:
			centre = column
			peak = value
	return centre


func check_stem(frame: Image, original: Color, light_ink: bool, preset: String) -> float:
	var polarity := 1.0 if light_ink else -1.0
	var change := 0.0
	var rows := range(25, 71)
	for y in rows:
		var centre := stem_column(frame, 44, y, polarity)
		var ink := frame.get_pixel(centre, y)
		var adjacent := 0.5 * (frame.get_pixel(centre - 3, y).get_luminance() + frame.get_pixel(centre + 3, y).get_luminance())
		assert(polarity * (ink.get_luminance() - adjacent) > 0.31, preset)
		var delta := ink - original
		change += Vector3(delta.r, delta.g, delta.b).length()
	return change / rows.size()


## A neutral glyph should acquire the preset's ink. An inverted glyph
## can match the global background and must stay legible on a coloured panel.
func live_screen_filters_ink_and_panels_test() -> void:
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
	effect.set_process(false)
	effect.set_shared("pattern_scale", 1.0)
	for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
		effect.set_shared("paper", paper)
		panel.color = Color("ebc359") if paper.r < 0.5 else Color("24549a")
		glyph.color = paper
		for index in range(FilterCarousel.PRESETS.size()):
			effect.apply_preset(index)
			await RenderingServer.frame_post_draw
			var frame := view.get_texture().get_image()
			check_stem(frame, glyph.color, paper.r > 0.5, effect.current_preset_name)
			var change := 0.0
			for x in range(84, 168, 7):
				var diff := frame.get_pixel(x, 63) - panel.color
				change += Vector3(diff.r, diff.g, diff.b).length()
			assert(change > 0.28, effect.current_preset_name)
	# Sweep a highlight across the stem in both themes, including a long run.
	for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
		panel.color = paper
		glyph.color = Color("999999") if paper.r < 0.5 else Color("666666")
		effect.set_shared("paper", paper)
		for index in range(FilterCarousel.PRESETS.size()):
			effect.apply_preset(index)
			for time: float in [0.0, 1.18, 2.61, 3600.45]:
				effect.set_shared("signal_time", time)
				await RenderingServer.frame_post_draw
				var ink_change := check_stem(view.get_texture().get_image(), glyph.color, paper.r < 0.5, effect.current_preset_name)
				assert(ink_change > 0.08, effect.current_preset_name)
	view.free()
	pass


## Locate a bright five-pixel mark by its centre of light. Ignore the dimmer
## substrate so a moving pattern behind stationary marks cannot pass the test.
func marker_offset(frame: Image, point: Vector2i, preset: String) -> Vector2:
	var centre := Vector2.ZERO
	var total := 0.0
	for y in range(-16, 17):
		for x in range(-16, 17):
			var weight := maxf(0.0, frame.get_pixel(point.x + x, point.y + y).get_luminance() - 0.54)
			centre += Vector2(x, y) * weight
			total += weight
	assert(total > 0.5, preset)
	return centre / total


## Sample both sides of the handoff. A return to the flat UI loses travel,
## a frozen projection loses motion, and a hard cut moves the marks too far.
func check_reveal_motion(view: SubViewport, effect: FilterCarousel, points: Array[Vector2i]) -> void:
	var previous: Array[Vector2] = []
	for progress: float in [0.4, 0.5, 0.6]:
		effect.set_shared("reveal", FilterCarousel.transition_weight(progress))
		var frame := await material_frame(view, effect, 1.2 + progress * FilterCarousel.TRANSITION_SECONDS)
		var travel := 0.0
		var movement := 0.0
		var offsets: Array[Vector2] = []
		for i in range(points.size()):
			var offset := marker_offset(frame, points[i], effect.current_preset_name)
			travel += offset.length()
			if not previous.is_empty():
				movement += offset.distance_to(previous[i])
			offsets.append(offset)
		assert(travel / points.size() > 4.0, effect.current_preset_name)
		if not previous.is_empty():
			var step := movement / points.size()
			assert(step > 0.5 and step < 4.0, effect.current_preset_name)
		previous = offsets
	pass


## Every preset must deform the live screen across the window and keep
## moving even when the UI is still. Radial effects can pin their centre.
func wide_motion_deforms_live_content_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(720, 400)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await view.ready
	var image := Image.create_empty(view.size.x, view.size.y, false, Image.FORMAT_RGBA8)
	image.fill(Colors.DARK_BACKGROUND)
	var points: Array[Vector2i] = []
	for y in [72, 200, 328]:
		for x in [80, 220, 360, 500, 640]:
			var point := Vector2i(x, y)
			image.fill_rect(Rect2i(point - Vector2i(2, 2), Vector2i(5, 5)), Color.WHITE)
			points.append(point)
	var panel := TextureRect.new()
	panel.texture = ImageTexture.create_from_image(image)
	view.add_child(panel)
	var effect := FilterCarousel.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_shared("pattern_scale", 1.0)
	effect.set_shared("paper", Colors.DARK_BACKGROUND)
	for index in range(FilterCarousel.PRESETS.size()):
		effect.apply_preset(index)
		var first := await material_frame(view, effect, 0.4)
		var second := await material_frame(view, effect, 1.83)
		var name := effect.current_preset_name
		var moved := 0
		var changed := 0
		var travel := 0.0
		var sum := Vector2.ZERO
		var squared := 0.0
		for point in points:
			var start := marker_offset(first, point, name)
			var finish := marker_offset(second, point, name)
			var furthest := maxf(start.length(), finish.length())
			# 3% of a 400 px viewport, plus a pixel for the lit edge of the mark.
			assert(furthest <= 13.0, name)
			travel += 0.5 * (start.length() + finish.length())
			if furthest > 3.0:
				moved += 1
			if start.distance_to(finish) > 2.0:
				changed += 1
			sum += start
			squared += start.length_squared()
		# A uniform pan moves all points, but has no variance across the frame.
		var variance := squared / points.size() - (sum / points.size()).length_squared()
		assert(moved >= 11 and changed >= 9, name)
		assert(travel / points.size() > 4.0, name)
		assert(variance > 4.0, name)

	# Compare against the same exposure without the centre mark. Leave room
	# for diffuse glow, but no stationary copy during a fade or a dissolve.
	var centre := Vector2i(360, 200)
	var full := panel.texture
	image.fill_rect(Rect2i(centre - Vector2i(2, 2), Vector2i(5, 5)), Colors.DARK_BACKGROUND)
	var blank := ImageTexture.create_from_image(image)
	for pair: Vector2i in [Vector2i(43, 94), Vector2i(61, 32)]:
		effect.apply_preset(effect.find_first_mode(pair.x))
		effect.preset_order[effect.preset_cursor + 1] = effect.find_first_mode(pair.y)
		effect.show_next_preset()
		await check_reveal_motion(view, effect, points)
		for weight: float in [0.0, 0.22, 0.78, 1.0]:
			effect.modulate.a = 0.8 if weight == 0.0 else 1.0
			effect.set_shared("reveal", weight)
			panel.texture = blank
			var reference := await material_frame(view, effect, 0.0)
			panel.texture = full
			var blended := await material_frame(view, effect, 0.0)
			assert(marker_offset(blended, centre, "reveal").length() > 4.0)
			assert(absf(blended.get_pixelv(centre).get_luminance() - reference.get_pixelv(centre).get_luminance()) < 0.08)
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
	effect.apply_preset(effect.find_first_mode(94))
	effect.set_process(false)
	effect.modulate.a = 0.5
	effect.set_shared("grain_strength", 0.0)
	await RenderingServer.frame_post_draw
	var before := view.get_texture().get_image()
	var target := effect.find_first_mode(43)
	effect.preset_order[1] = target
	effect.show_next_preset()
	advance_reveal(effect, 0.5)
	effect.set_process(false)
	# Hold the material clock at the reference exposure through all three samples.
	effect.set_shared("signal_time", 0.0)
	effect.incoming_material.set_shader_parameter("grain_strength", 0.0)
	await RenderingServer.frame_post_draw
	var middle := view.get_texture().get_image()
	effect.apply_preset(target)
	effect.filter_material.set_shader_parameter("grain_strength", 0.0)
	await RenderingServer.frame_post_draw
	var after := view.get_texture().get_image()
	assert(absf(middle.get_pixel(49, 60).get_luminance() - middle.get_pixel(46, 60).get_luminance()) > 0.5)
	for pos: Vector2i in [Vector2i(49, 60), Vector2i(10, 8), Vector2i(230, 9), Vector2i(120, 60), Vector2i(10, 110), Vector2i(230, 110)]:
		var start := before.get_pixelv(pos)
		var finish := after.get_pixelv(pos)
		var difference := finish - start
		assert(Vector3(difference.r, difference.g, difference.b).length() > 0.04)
		var error := middle.get_pixelv(pos) - start.lerp(finish, 0.5)
		assert(Vector3(error.r, error.g, error.b).length() < 0.015)

	# Scroll the glyph across the screen during the dissolve. Both inks must
	# follow its new position while the shared projection keeps moving.
	effect.modulate.a = 1.0
	effect.set_shared("pattern_scale", 1.0)
	effect.apply_preset(effect.find_first_mode(61))
	var chrome := await material_frame(view, effect, 1.8)
	var polarity := 1.0 if glyph.color == Color.WHITE else -1.0
	var displaced := 0
	for y in range(34, 86):
		if absf(stem_column(chrome, 49, y, polarity) - 49.5) > 1.5:
			displaced += 1
	assert(displaced > 12)
	effect.preset_order[2] = effect.find_first_mode(99)
	effect.show_next_preset()
	advance_reveal(effect, 0.5)
	glyph.position.x = 151
	var mixed := await material_frame(view, effect, 1.8)
	var later := await material_frame(view, effect, 3.6)
	var moving_rows := 0
	for y in range(34, 86):
		var x := stem_column(mixed, 151, y, polarity)
		var next_x := stem_column(later, 151, y, polarity)
		if absi(next_x - x) >= 2:
			moving_rows += 1
		assert(polarity * (mixed.get_pixel(x, y).get_luminance() - mixed.get_pixel(49, y).get_luminance()) > 0.45)
		assert(polarity * (later.get_pixel(next_x, y).get_luminance() - later.get_pixel(49, y).get_luminance()) > 0.45)
	assert(moving_rows > 26)
	view.free()
	pass


## Test the same full-strength pass used in playback. No unfiltered RGB
## contribution can carry a change of the source through a fixed overlay.
func full_frame_filters_follow_the_ui_test() -> void:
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
	effect.set_process(false)
	effect.set_shared("pattern_scale", 1.0)
	assert(is_equal_approx(effect.current_strength(), 1.0))
	for bounds: Vector2i in [Vector2i(240, 144), Vector2i(144, 240)]:
		view.size = bounds
		for paper: Color in [Colors.DARK_BACKGROUND, Colors.LIGHT_BACKGROUND]:
			effect.filter_material.set_shader_parameter("paper", paper)
			var opposite := Color.BLACK if paper.r > 0.5 else Color.WHITE
			for index in range(FilterCarousel.PRESETS.size()):
				background.color = paper
				effect.apply_preset(index)
				effect.set_shared("grain_strength", 0.0)
				effect.set_shared("vignette_strength", 0.0)
				await RenderingServer.frame_post_draw
				var frame := view.get_texture().get_image()
				# A single pixel may land between threads or on a dark cut.
				# Check a small area at each corner and one at the centre.
				for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE, Vector2(0.5, 0.5)]:
					var origin := Vector2i(uv * Vector2(bounds - Vector2i(32, 32)))
					var coverage := 0.0
					for dy in range(0, 32, 5):
						for dx in range(0, 32, 5):
							var diff := frame.get_pixelv(origin + Vector2i(dx, dy)) - paper
							coverage += Vector3(diff.r, diff.g, diff.b).length()
					assert(coverage / 49.0 > 0.025, effect.current_preset_name)
				background.color = paper.lerp(opposite, 0.18)
				await RenderingServer.frame_post_draw
				var changed := view.get_texture().get_image()
				var change := 0.0
				var samples := 0
				for y in range(5, bounds.y, 15):
					for x in range(5, bounds.x, 15):
						var delta := changed.get_pixel(x, y) - frame.get_pixel(x, y)
						change += Vector3(delta.r, delta.g, delta.b).length()
						samples += 1
				assert(change / samples > 0.04, effect.current_preset_name)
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
	for index in range(FilterCarousel.PRESETS.size()):
		effect.apply_preset(index)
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


func fade_and_reveal_share_easing_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := FilterCarousel.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	await tree.process_frame
	effect.on_agent_start(1)
	effect.set_visual_visible(true, true)
	effect.fade_tween.pause()
	effect.show_next_preset()
	for weight in [0.15625, 0.5, 0.84375]:
		effect.fade_tween.custom_step(effect.fade_in_seconds() * 0.25)
		advance_reveal(effect, 0.25)
		assert(is_equal_approx(effect.modulate.a, weight))
		assert(is_equal_approx(float(effect.incoming_material.get_shader_parameter("reveal")), weight))
	effect.fade_tween.custom_step(effect.fade_in_seconds() * 0.25)
	effect.set_visual_visible(false, true)
	effect.fade_tween.pause()
	effect.fade_tween.custom_step(effect.fade_out_seconds() * 0.25)
	assert(is_equal_approx(effect.modulate.a, 0.84375))
	effect.fade_tween.custom_step(effect.fade_out_seconds())
	assert(not effect.visible and is_equal_approx(effect.modulate.a, 1.0))
	effect.free()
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
	advance_reveal(effect, 0.4)
	effect.on_agent_start(2)
	effect.on_turn_start(2)
	assert(effect.next_index == destination)
	advance_reveal(effect, 1.0)
	assert(effect.current_preset_name == FilterCarousel.PRESETS[destination]["name"])
	effect._process(FilterCarousel.HOLD_SECONDS)
	assert(effect.next_index == effect.preset_order[0])
	effect.free()
	pass
