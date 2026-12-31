## Exercise the mechanical stops, projected optics and live text geometry.
## Pixel checks run on the rendering path. The motion and layout checks also
## run with the dummy headless renderer.

static func leaves_focus_and_pullback_share_a_continuous_clock_test() -> void:
	for fps: int in [24, 60, 144]:
		var effect := ReadingLoupe.new()
		effect.on_agent_start(1)
		var docked := false
		var locked_zoom := 0.0
		for frame in fps:
			var before := effect.iris_opening()
			effect.step_shot(1.0 / fps)
			assert(effect.iris_opening() >= before)
			if effect.engagement > 0.78 and effect.engagement < 0.85:
				assert(effect.iris_opening() == 1.0 and effect.pose.dial_turn == 0.0)
				if docked:
					assert(is_equal_approx(effect.zoom, locked_zoom))
				docked = true
				locked_zoom = effect.zoom
		assert(docked and effect.zoom > locked_zoom)
		effect.begin_pullback()
		for frame in fps:
			var before := effect.iris_opening()
			effect.step_shot(1.0 / fps)
			assert(effect.iris_opening() <= before)
		assert(effect.iris_opening() == 0.0 and effect.engagement == 0.0)
		effect.free()
	pass


static func partial_aperture_can_reverse_twice_without_a_jump_test() -> void:
	var effect := ReadingLoupe.new()
	effect.on_agent_start(1)
	for frame in 29:
		effect.step_shot(1.0 / 60.0)
	assert(effect.iris_opening() > 0.5 and effect.iris_opening() < 1.0)
	effect.begin_pullback()
	effect.step_shot(0.11)
	var previous := effect.iris_opening()
	var turn := effect.pose.dial_turn
	effect.on_agent_start(2)
	assert(effect.iris_opening() == previous and effect.pose.dial_turn == turn)
	effect.step_shot(1.0 / 60.0)
	assert(effect.iris_opening() > previous)
	effect.free()
	pass


static func tilt_depends_on_velocity_and_settles_at_rest_test() -> void:
	for fps: int in [24, 60, 144]:
		var pose := ReadingLoupe.LensPose.new()
		var dt := 1.0 / fps
		var pos := Vector2(600, 440)
		for frame in fps:
			pose.step(pos, 240.0, 1.0, dt)
		assert(pose.tilt.length() < 0.0001)
		var mark := Vector2(0.0, 0.96)
		assert(pose.project(mark).is_equal_approx(mark))
		for frame in floori(fps * 0.5):
			pos.x += 480.0 * dt
			pose.step(pos, 240.0, 1.0, dt)
			assert(pose.tilt.length() <= ReadingLoupe.LensPose.MAX_SINE + 0.00001)
		assert(absf(pose.tilt.x - 0.104) < 0.001)
		pos.y += 800.0
		pose.step(pos, 240.0, 1.0, dt)
		assert(pose.project(mark).distance_to(mark) > 0.0001)
		for frame in ceili(0.32 * fps):
			pose.step(pos, 240.0, 1.0, dt)
		assert(pose.tilt.length() < 0.003 and pose.motion < 0.01)
		assert(pose.still_seconds < 0.4)
	pass


static func height_follows_speed_and_settles_independently_of_tilt_test() -> void:
	for fps: int in [24, 60, 144]:
		var pose := ReadingLoupe.LensPose.new()
		var dt := 1.0 / fps
		pose.step(Vector2.ZERO, 240.0, 1.0, dt)
		for i in fps:
			pose.step(Vector2.RIGHT * (720.0 * (i + 1) * dt), 240.0, 1.0, dt)
		assert(absf(pose.suspension - 1.0) < 0.001 and pose.tilt.x > 0.1)
		for i in fps:
			pose.step(Vector2.RIGHT * (720.0 * (fps - i - 1) * dt), 240.0, 1.0, dt)
			assert(absf(pose.suspension - 1.0) < 0.001)
		assert(pose.tilt.x < -0.1)
		var lowest := 1.0
		for i in fps:
			pose.step(Vector2.ZERO, 240.0, 1.0, dt)
			lowest = minf(lowest, pose.suspension)
		assert(lowest > -0.16 and lowest < -0.04)
		assert(absf(pose.suspension) < 0.001 and absf(pose.vertical_speed) < 0.001)
	pass


static func idle_light_holds_position_between_events_test() -> void:
	var effect := ReadingLoupe.new()
	effect.on_agent_start(1)
	for i in 20:
		effect.step_shot(0.1)
	assert(effect.phase == 0.0)
	effect.on_message_update(1, "focus", OpenAiClient.STREAM_KIND_REASONING)
	for i in 20:
		effect.step_shot(0.1)
	var after_text := effect.phase
	assert(after_text > 0.0)
	effect.step_shot(0.1)
	assert(effect.phase == after_text)
	effect.on_tool_execution_start(1, "tool", "read", {})
	effect.step_shot(0.1)
	assert(effect.phase > after_text)
	effect.free()
	pass


static func tool_light_is_scoped_to_concurrent_sessions_test() -> void:
	var effect := ReadingLoupe.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", "Read", {})
	effect.on_tool_execution_start(2, "a", "Read", {})
	for frame in 20:
		effect.step_shot(1.0 / 60.0)
	assert(effect.tool_light == 1.0)
	effect.on_session_detached(1)
	assert(effect.active_tools.size() == 1)
	effect.on_tool_execution_end(2, "a", "Read", null)
	for frame in 20:
		effect.step_shot(1.0 / 60.0)
	assert(effect.tool_light == 0.0)
	effect.on_message_complete(2, null)
	assert(effect.completion == 1.0)
	effect.begin_pullback()
	assert(effect.active_tools.is_empty())
	effect.free()
	pass


func visible_lines_and_code_declarations_drive_framing_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1440, 900))
	var bubble := AgentBubble.new()
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, "Moon\n\nRiver\nDawn", true)
	bubble.markdown_label = label
	bubble.add_child(label)
	bubble.position = Vector2(226, 120)
	bubble.size = Vector2(980, 360)
	view.add_child(bubble)
	await tree.process_frame
	await tree.process_frame
	var field := ReadingLoupe.ReadingField.new()
	var clip := Rect2(Vector2.ZERO, view.size)
	var preferred := Vector2(640, 420)
	field.measure(bubble, label, clip, preferred, 270.0)
	assert(field.lines.size() == 3 and field.radius_factor < 1.0)
	assert(field.anchor.x < label.size.x * 0.25)
	var anchor := field.anchor
	var start := field.line.position
	for frame in 90:
		field.advance(1.0 / 60.0, true)
	assert(field.line.position.y > start.y and field.anchor == anchor)
	var code := "## Camera\n\n```gdscript\n# lens\nfunc focus():\n    return 1\n```\n\nDone"
	MarkdownHelper.update_rich_text_label_text(label, code, true)
	await tree.process_frame
	await tree.process_frame
	field.measure(bubble, label, clip, preferred, 270.0)
	assert(field.code_focus.has_area() and field.radius_factor > 1.0)
	assert(field.code_focus.has_point(field.anchor))
	var stride := Fonts.code().get_height(Typography.body_medium) + MarkdownStyle.line_spacing()
	assert(is_equal_approx(field.code_focus.position.y, field.code_cell.position.y + Margin.ma_2 + stride))
	clip.position.y = bubble.global_position.y + field.code_focus.end.y
	field.measure(bubble, label, clip, preferred, 270.0)
	assert(field.code_focus.has_area() and (field.anchor + bubble.global_position).y >= clip.position.y)
	view.free()
	pass


func reasoning_preview_uses_wrapped_plain_text_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var bubble := ThinkingBubble.new()
	bubble.body = BubbleContainer.create_plain_text_edit("Reading a long paragraph. ".repeat(6))
	bubble.add_child(bubble.body)
	bubble.size = Vector2(410, 240)
	view.add_child(bubble)
	await tree.process_frame
	await tree.process_frame
	var field := ReadingLoupe.ReadingField.new()
	var body := ReadingLoupe.ReadingField.text_body(bubble)
	field.measure(bubble, body, Rect2(Vector2.ZERO, view.size), Vector2(220, 80), 220.0)
	assert(field.lines.size() >= 2)
	assert(field.lines[0].size.x <= body.size.x and field.lines[0].size.x > 1.0)
	assert(field.lines[1].position.y > field.lines[0].position.y)
	view.free()
	pass


static func compact_reply_keeps_both_ends_in_the_clear_aperture_test() -> void:
	var field := ReadingLoupe.ReadingField.new()
	var sentence := Rect2(30, 60, 312, 39)
	var radius := 216.0
	field.lines.append(sentence)
	field.compose(80.0, radius)
	assert(field.anchor == sentence.get_center())
	assert(field.zoom_limit > ReadingLoupe.MIN_FRAME_ZOOM and field.zoom_limit < ReadingLoupe.MAX_ZOOM)
	var clear := 0.78 * radius * field.radius_factor
	assert(field.anchor.distance_to(sentence.position) * field.zoom_limit < clear)
	assert(field.anchor.distance_to(sentence.end) * field.zoom_limit < clear)
	field.clear_layout()
	assert(is_inf(field.zoom_limit) and field.radius_factor == 1.0)
	pass


func wrapped_code_can_focus_below_the_first_source_line_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 960))
	var bubble := AgentBubble.new()
	var code := "```\nreturn " + "point + vector + ".repeat(20) + "origin\n```"
	var label := MarkdownHelper.create_rich_text_label(Colors.primary_text, code, true)
	bubble.markdown_label = label
	bubble.add_child(label)
	bubble.size = Vector2(370, 800)
	view.add_child(bubble)
	await tree.process_frame
	await tree.process_frame
	var field := ReadingLoupe.ReadingField.new()
	var clip := Rect2(Vector2.ZERO, view.size)
	field.measure(bubble, label, clip, Vector2(240, 160), 216.0)
	var stride := Fonts.code().get_height(Typography.body_medium) + MarkdownStyle.line_spacing()
	assert(field.code_cell.size.y > 3.0 * stride)
	clip.position.y = bubble.global_position.y + field.code_cell.position.y + 2.0 * stride
	field.measure(bubble, label, clip, clip.position + Vector2(130, 40), 216.0)
	assert(field.code_focus.has_area())
	assert(field.code_focus.position.y + bubble.global_position.y >= clip.position.y)
	view.free()
	pass


func resting_lens_wakes_and_adapts_to_palette_and_viewport_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1260, 780))
	var effect := ReadingLoupe.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_agent_start(1)
	for frame in 220:
		effect._process(1.0 / 60.0)
	var material := effect.loupe_material
	assert(material.get_shader_parameter("resting") == 1.0)
	var before := effect.zoom
	var theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
	effect.on_theme_changed()
	var light: bool = material.get_shader_parameter("light_theme")
	ThemeColor.current_theme = theme
	effect.on_theme_changed()
	assert(light != ThemeColor.is_light_theme() and material.get_shader_parameter("light_theme") != light)
	assert(effect.zoom == before and effect.iris_opening() == 1.0)
	effect.guide_pointer(effect.screen_rect.get_rect().get_center())
	effect._process(1.0 / 60.0)
	assert(effect.following and material.get_shader_parameter("resting") == 0.0)
	view.size = Vector2i(680, 1000)
	await tree.process_frame
	assert(not effect.following and effect.size == Vector2(view.size))
	var radius_uv: Vector2 = material.get_shader_parameter("radius_uv")
	assert(is_equal_approx(radius_uv.x * effect.size.x, radius_uv.y * effect.size.y))
	assert(effect.iris_opening() == 1.0 and effect.zoom >= before)
	view.free()
	pass


## Two samples a degree apart catch the light on the leading edge of each
## blade. Merge adjacent pixels of the same bevel before counting the seams.
static func blade_seams(image: Image, center: Vector2, radius: float) -> PackedInt32Array:
	var seams := PackedInt32Array()
	for i in 720:
		var left := center + Vector2.from_angle(TAU * i / 720.0) * radius
		var right := center + Vector2.from_angle(TAU * (i + 2) / 720.0) * radius
		var contrast := image.get_pixelv(Vector2i(right)).g - image.get_pixelv(Vector2i(left)).g
		if contrast > 0.12 and (seams.is_empty() or i > seams[-1] + 10):
			seams.append(i)
	return seams


## Measure the angular centroid of light outside the physical housing.
static func crescent_direction(image: Image, center: Vector2, radius: float) -> Vector2:
	var centroid := Vector2.ZERO
	for i in 100:
		var ray := Vector2.from_angle(PI * 0.5 * i / 100.0)
		for step in 40:
			var p := center + ray * radius * (1.03 + step * 0.005)
			centroid += ray * maxf(0.0, image.get_pixelv(Vector2i(p)).g - 0.18)
	return centroid.normalized()


## Bring a two-pixel stroke into focus. Its edges should gain contrast
## without shifting the centre of light, even by a fraction of a pixel.
func focusing_sharpens_a_stroke_without_displacing_it_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var page := ColorRect.new()
	page.color = Color.BLACK
	page.size = view.size
	view.add_child(page)
	var stroke := ColorRect.new()
	stroke.position = Vector2(319, 286)
	stroke.size = Vector2(2, 28)
	stroke.color = Color.WHITE
	view.add_child(stroke)
	var effect := ReadingLoupe.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var contrasts: Array[float] = []
	for stage: float in [0.42, 0.56, 0.78, 1.0]:
		effect.engagement = stage
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		var moment := 0.0
		var energy := 0.0
		for x in range(314, 326):
			var luma := image.get_pixel(x, 300).g
			moment += (x + 0.5 - 320.0) * luma
			energy += luma
		assert(energy > 1.5 and absf(moment / energy) < 0.02)
		contrasts.append(image.get_pixel(320, 300).g - image.get_pixel(321, 300).g)
	assert(contrasts[0] < contrasts[1] and contrasts[1] < contrasts[2])
	assert(contrasts[2] > 0.98 and contrasts[2] == contrasts[3])
	view.free()
	pass


static func mount_paper(view: SubViewport) -> ColorRect:
	var page := ColorRect.new()
	page.color = Colors.DARK_BACKGROUND
	page.size = view.size
	view.add_child(page)
	return page


static func mount_glass(view: SubViewport, paper: Color) -> ReadingLoupe:
	var effect := ReadingLoupe.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.pose.tilt = Vector2.ZERO
	effect.loupe_material.set_shader_parameter("paper", paper)
	effect.loupe_material.set_shader_parameter("light_theme", false)
	effect.loupe_material.set_shader_parameter("accent", Colors.teal)
	effect.engagement = 1.0
	return effect


## Follow the projected dial and sample halfway between tick marks.
## Average three neighbours to avoid sampling a single knurl or cut.
static func track_level(image: Image, effect: ReadingLoupe, track: float, notch: int) -> float:
	var center := effect.size * ReadingLoupe.LENS_CENTER_UV
	var radius := effect.size.y * ReadingLoupe.LENS_RADIUS
	var level := 0.0
	for i in range(notch - 1, notch + 2):
		var theta := TAU * (i + 0.5) / 120.0
		var q := Vector2(sin(theta), -cos(theta)) * lerpf(0.918, 1.0, track)
		var point := Vector2i(center + effect.pose.project(q) * radius)
		level += image.get_pixelv(point).g
	return level / 3.0


func brushed_dial_and_polished_cut_reflect_independently_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 800))
	var page := mount_paper(view)
	var effect := mount_glass(view, page.color)
	var highlights: Array[Vector2] = []
	for lean: float in [-0.11, 0.0, 0.11]:
		effect.pose.tilt = Vector2(lean, 0.0)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		var left := track_level(frame, effect, 0.55, -17)
		var top := track_level(frame, effect, 0.55, -5)
		highlights.append(Vector2(left, top))
		if is_zero_approx(lean):
			var cut := track_level(frame, effect, 0.826, -2)
			var dial := track_level(frame, effect, 0.55, -2)
			var unlit := track_level(frame, effect, 0.826, 13)
			assert(cut > dial + 0.27 and cut > unlit + 0.29, str([cut, dial, unlit]))
			assert(track_level(frame, effect, 0.55, -11) > dial + 0.18)
	# The same group of ticks goes from bright to dark as the ring leans.
	assert(highlights[0].y > highlights[2].y + 0.23 and highlights[2].x > highlights[0].x + 0.14, str(highlights))
	view.free()
	pass


func clear_field_retains_neutral_and_coloured_paper_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 800))
	var page := mount_paper(view)
	var effect := mount_glass(view, page.color)
	var center := effect.size * ReadingLoupe.LENS_CENTER_UV
	var radius := effect.size.y * ReadingLoupe.LENS_RADIUS
	effect.apply_shader_state()
	for paper: Color in [Colors.DARK_BACKGROUND, Color(0.22, 0.50, 0.69), Color(0.87, 0.87, 0.87)]:
		page.color = paper
		effect.loupe_material.set_shader_parameter("paper", paper)
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		# This meridian runs between the specular images of the lamps.
		for fraction: float in [0.0, 0.5, 0.64, 0.75]:
			var p := Vector2i(center + Vector2.RIGHT * (fraction * radius))
			var sample := image.get_pixelv(p)
			var delta := sample - paper
			assert(maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) < 0.026, str([fraction, sample, paper]))
	view.free()
	pass


func nine_blades_lock_and_dynamic_caustic_pixels_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 800))
	var page := mount_paper(view)
	var effect := mount_glass(view, page.color)
	var center := effect.size * ReadingLoupe.LENS_CENTER_UV
	var radius := effect.size.y * ReadingLoupe.LENS_RADIUS
	var first_edge := -1
	for stage: float in [0.31, 0.38]:
		effect.engagement = stage
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		var radius_uv: Vector2 = effect.loupe_material.get_shader_parameter("radius_uv")
		var seams := blade_seams(image, center, radius_uv.y * effect.size.y * 0.60)
		assert(seams.size() == 9, str(seams))
		for i in range(1, seams.size()):
			assert(absi(seams[i] - seams[i - 1] - 80) <= 4)
		if first_edge >= 0:
			assert(seams[0] > first_edge + 5)
		first_edge = seams[0]
	effect.engagement = 0.795
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var locked := view.get_texture().get_image()
	effect.engagement = 1.0
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var settled := view.get_texture().get_image()
	for side: float in [-1.0, 1.0]:
		var witness := Vector2i(center + Vector2(side * radius * 0.883, 0.0))
		assert(locked.get_pixelv(witness).g > settled.get_pixelv(witness).g + 0.45)
		# A small, bright core must not blow out the glass/metal boundary.
		var clipped := 0
		for offset in range(-12, 13):
			var c := locked.get_pixelv(witness + Vector2i(offset, 0))
			if minf(c.r, minf(c.g, c.b)) > 0.985:
				clipped += 1
		assert(clipped <= 2, str(clipped))
	assert(blade_seams(settled, center, radius * 0.60).is_empty())
	var rays: Array[Vector2] = []
	for side: float in [-1.0, 1.0]:
		effect.pose.tilt = Vector2(side * ReadingLoupe.LensPose.MAX_SINE, 0.0)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		rays.append(crescent_direction(image, center, radius))
		assert(image.get_pixelv(Vector2i(center)) == settled.get_pixelv(Vector2i(center)))
	assert(rays[0].y > 0.0 and rays[1].y > 0.0)
	assert(rays[0].x > rays[1].x + 0.35, str(rays))
	view.free()
	pass


## Check the production surface equations before any exposure, enamel
## or antireflection tint can mask a wrong normal or a reversed index.
static func probe_lens(coated: bool) -> Image:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(256, 16))
	var probe := ColorRect.new()
	probe.size = view.size
	var material := ShaderMaterial.new()
	material.shader = preload("res://agent/test/visual/reading_loupe/LensProbe.gdshader")
	material.set_shader_parameter("coated", coated)
	probe.material = material
	view.add_child(probe)
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.free()
	return image


func dielectric_fresnel_and_two_surface_refraction_test() -> void:
	if OSUtils.is_headless():
		return
	var image := await probe_lens(false)
	var normal := image.get_pixel(0, 4)
	var grazing := image.get_pixel(255, 4)
	# Approximately 4.26% reflection at normal incidence in either direction.
	assert(absf(normal.r - 0.0426) < 0.004 and absf(normal.g - normal.r) < 0.004, str(normal))
	assert(absf(image.get_pixel(127, 4).r - 0.092) < 0.007 and grazing.r > 0.97)
	# Total internal reflection begins between cosines 0.76 and 0.74.
	assert(image.get_pixel(61, 4).g < 0.70 and image.get_pixel(67, 4).g > 0.99)
	assert(normal.b > 0.42 and grazing.b > 0.11 and grazing.b < 0.14)
	var chief := image.get_pixel(0, 12)
	var marginal := image.get_pixel(255, 12)
	assert(chief.r < 0.005 and chief.g < 0.005 and chief.b < 0.005)
	assert(marginal.r > 0.13 and marginal.g > marginal.r * 2.0)
	assert(marginal.b > 0.60 and marginal.b < 0.66, str(marginal))
	pass


## The bright side of the softbox moves across the lens, independently
## of both the image and the dial. Sample inside the turned edge.
static func reflection_center(image: Image, center: Vector2, radius: float) -> Vector2:
	var energy := 0.0
	var moment := Vector2.ZERO
	for y in range(-80, -25, 2):
		for x in range(-80, 15, 2):
			var q := Vector2(x, y) * 0.01
			if q.length() > 0.80:
				continue
			var weight := maxf(0.0, image.get_pixelv(Vector2i(center + q * radius)).b - 0.18)
			energy += weight
			moment += weight * q
	return moment / maxf(energy, 0.001)


func reflection_moves_while_the_reading_plane_stays_put_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 800))
	var page := mount_paper(view)
	var effect := mount_glass(view, page.color)
	var center := effect.size * ReadingLoupe.LENS_CENTER_UV
	var radius := effect.size.y * ReadingLoupe.LENS_RADIUS
	var positions: Array[Vector2] = []
	for step in range(-4, 5):
		var lean := step * 0.03
		effect.pose.tilt = Vector2(lean, 0.0)
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		positions.append(reflection_center(image, center, radius))
		assert(absf(image.get_pixelv(Vector2i(center)).g - page.color.g) < 0.007)
	assert(positions[1].x > positions[4].x + 0.03 and positions[4].x > positions[7].x + 0.03, str(positions))
	for i in range(1, positions.size()):
		assert(positions[i].x < positions[i - 1].x, str(positions))
	page.color = Color(0.97, 0.97, 0.97)
	effect.loupe_material.set_shader_parameter("paper", page.color)
	effect.loupe_material.set_shader_parameter("light_theme", true)
	effect.pose.tilt = Vector2.ZERO
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var silver := view.get_texture().get_image()
	var flag := 1.0
	for i in range(55, 80):
		flag = minf(flag, silver.get_pixelv(Vector2i(center + Vector2.RIGHT * (radius * i * 0.01))).r)
	assert(silver.get_pixelv(Vector2i(center)).r > 0.96 and flag < 0.92, str(flag))
	view.free()
	pass


## Locate the narrow, bright caustic on the page beyond the barrel.
static func ridge(image: Image, center: Vector2, radius: float) -> Vector2i:
	var axis := Vector2(0.57, 0.82164).rotated(-0.06)
	var peak := Vector2i(center + axis * radius * 1.025)
	for i in range(26, 270):
		var p := Vector2i(center + axis * radius * (1.0 + 0.001 * i))
		if image.get_pixelv(p).g > image.get_pixelv(peak).g:
			peak = p
	return peak


func projected_caustic_moves_with_height_and_preserves_ink_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 800))
	var page := mount_paper(view)
	var stroke := ColorRect.new()
	stroke.color = Color.WHITE
	stroke.size = Vector2(3, 36)
	page.add_child(stroke)
	var effect := mount_glass(view, page.color)
	var center := effect.size * ReadingLoupe.LENS_CENTER_UV
	var radius := effect.size.y * ReadingLoupe.LENS_RADIUS
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var settled := view.get_texture().get_image()
	var hit := ridge(settled, center, radius)
	assert(settled.get_pixelv(hit).g > 0.67)
	effect.pose.suspension = 1.0
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var raised := view.get_texture().get_image()
	var lifted := ridge(raised, center, radius)
	assert(Vector2(lifted).distance_to(center) > Vector2(hit).distance_to(center) + 6.0, str([hit, lifted]))
	assert(raised.get_pixelv(lifted).g > raised.get_pixelv(hit).g + 0.24)
	effect.pose.suspension = 0.0
	effect.apply_shader_state()
	for offset: int in [-6, -3, 0, 3, 6]:
		stroke.position = Vector2(hit) + Vector2(offset - 1, -18)
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		var ink := image.get_pixelv(hit + Vector2i(offset, 0))
		assert(ink.r > 0.92, str([offset, ink]))
		assert(image.get_pixelv(hit).g > 0.30, str([offset, image.get_pixelv(hit)]))
	# Both extreme tilts along the key should cast light beyond the case.
	stroke.hide()
	effect.pose.suspension = 1.0
	var near_distance := 0.0
	for lean: float in [1.0, -1.0]:
		effect.pose.tilt = Vector2(0.57, 0.82164).normalized() * ReadingLoupe.LensPose.MAX_SINE * lean
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		var peak := ridge(frame, center, radius)
		var distance := Vector2(peak).distance_to(center)
		assert(frame.get_pixelv(peak).g > 0.40 and distance > radius * 1.03, str([lean, peak, frame.get_pixelv(peak)]))
		if lean > 0.0:
			near_distance = distance
		else:
			assert(distance > near_distance + radius * 0.08)
	view.free()
	pass


func multilayer_coating_reflects_less_head_on_and_converges_at_grazing_test() -> void:
	if OSUtils.is_headless():
		return
	var image := await probe_lens(true)
	# Independent s/p amplitude calculation at 630, 543 and 458 nm.
	var normal := image.get_pixel(0, 4)
	assert(absf(normal.r - 0.151) < 0.01 and absf(normal.g - 0.271) < 0.01 and absf(normal.b - 0.250) < 0.01, str(normal))
	var oblique := image.get_pixel(74, 4)
	assert(oblique.r > normal.r * 3.0 and oblique.r > oblique.g and oblique.b > oblique.g, str(oblique))
	var grazing := image.get_pixel(255, 12)
	assert(minf(grazing.r, minf(grazing.g, grazing.b)) > 0.965, str(grazing))
	pass


## At a fixed housing pose a turning focus cam must translate the light
## on the page without moving the reading axis or casting a second barrel.
func zoom_alone_moves_the_caustic_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1200, 800))
	var page := mount_paper(view)
	var effect := mount_glass(view, page.color)
	var center := effect.size * ReadingLoupe.LENS_CENTER_UV
	var radius := effect.size.y * ReadingLoupe.LENS_RADIUS
	var previous := 0.0
	var first := 0.0
	for zoom: float in [1.0, 1.25, 1.45, ReadingLoupe.MAX_ZOOM]:
		effect.zoom = zoom
		effect.apply_shader_state()
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		var crest := ridge(image, center, radius)
		var distance := Vector2(crest).distance_to(center)
		assert(distance > previous + 1.0 and image.get_pixelv(crest).g > 0.63, str([zoom, previous, distance]))
		assert(absf(image.get_pixelv(Vector2i(center)).g - page.color.g) < 0.007)
		if previous == 0.0:
			first = distance
		previous = distance
	assert(previous - first > radius * 0.044)
	view.free()
	pass


func text_tile_follows_the_visible_bubble_and_bypasses_selection_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1100, 700))
	var page := mount_paper(view)
	var transcript := Control.new()
	page.add_child(transcript)
	var list := VBoxContainer.new()
	transcript.add_child(list)
	list.position = Vector2(140, 180)
	list.size = Vector2(800, 260)
	for text: String in ["The older reply", "## Detail\n\nReading at `1.75×`\n\n```gdscript\nvar x := 3\n```"]:
		var row := AgentBubble.new()
		row.add_theme_stylebox_override("panel", row.message_panel_style(row.panel_color()))
		row.markdown_label = MarkdownHelper.create_rich_text_label(Colors.primary_text, text, true)
		row.add_child(row.markdown_label)
		list.add_child(row)
	await tree.process_frame
	await tree.process_frame
	var effect := mount_glass(view, page.color)
	effect.transcript = transcript
	effect.refresh_frame_control()
	var card := list.get_child(1) as AgentBubble
	var body := card.markdown_label
	effect.focus_uv = (body.global_position + Vector2(120, 68)) / effect.size
	effect.zoom = ReadingLoupe.MAX_ZOOM
	for frame in 4:
		effect.apply_shader_state(0.05)
		await RenderingServer.frame_post_draw
		if frame == 2:
			var amount: float = effect.loupe_material.get_shader_parameter("detail_weight")
			assert(amount > 0.0 and amount < 1.0)
	var sheet := effect.detail
	assert(is_instance_valid(sheet) and sheet.gui_disable_input)
	assert(is_equal_approx(sheet.get_oversampling(), 2.0))
	assert(sheet.same_layout(body) and sheet.revision == body.raw_text)
	assert(sheet.get_texture().get_size() == sheet.sheet_rect.size * 2)
	assert(effect.loupe_material.get_shader_parameter("detail_weight") == 1.0)
	var original := sheet.sheet_rect.position
	list.position.y -= 12.0
	effect.apply_shader_state(0.01)
	assert(is_equal_approx(sheet.sheet_rect.position.y, original.y - 12.0))
	body.select_all()
	effect.apply_shader_state(0.01)
	assert(effect.loupe_material.get_shader_parameter("detail_weight") == 0.0)
	body.deselect()
	MarkdownHelper.update_rich_text_label_text(body, "Changed", true)
	effect.apply_shader_state(0.01)
	assert(effect.loupe_material.get_shader_parameter("detail_weight") == 0.0)
	effect.following = true
	effect.pointer_weight = 1.0
	var first := list.get_child(0) as AgentBubble
	effect.pointer_uv = first.get_global_rect().get_center() / effect.size
	assert(effect.detail_target() == first)
	effect.carriage_uv = effect.pointer_uv
	effect.apply_shader_state(0.1)
	assert(sheet.revision == first.markdown_label.raw_text and sheet.typeset == null)
	assert(effect.loupe_material.get_shader_parameter("detail_weight") == 0.0)
	for frame in 4:
		effect.apply_shader_state(0.05)
		await RenderingServer.frame_post_draw
	assert(effect.loupe_material.get_shader_parameter("detail_weight") == 1.0)
	MarkdownHelper.update_rich_text_label_text(first.markdown_label, sheet.revision, false)
	effect.apply_shader_state(0.01)
	assert(not sheet.formatted and effect.loupe_material.get_shader_parameter("detail_weight") == 0.0)
	effect.on_theme_changed()
	assert(sheet.body_id == 0 and sheet.typeset == null)
	effect.set_visual_visible(false, false)
	assert(effect.detail == null and sheet.is_queued_for_deletion())
	view.free()
	pass



func plain_text_tile_rejects_edits_and_reflows_on_font_change_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var row := ThinkingBubble.new()
	row.apply_panel_style(row.panel_color())
	var body := BubbleContainer.create_plain_text_edit("Reading a wrapped line. ".repeat(7))
	row.body = body
	row.add_child(body)
	row.size = Vector2(470, 350)
	view.add_child(row)
	var sheet := ReadingLoupe.ReadingDetail.new()
	view.add_child(sheet)
	await tree.process_frame
	await tree.process_frame
	var clip := Rect2(Vector2.ZERO, view.size)
	var region := Rect2(64.0, 8.0, 320.0, 156.0)
	assert(not sheet.prepare(row, region, clip, 0.1))
	for frame in 4:
		sheet.prepare(row, region, clip, 0.05)
		await tree.process_frame
	assert(sheet.prepare(row, region, clip, 0.05))
	assert(sheet.typeset is TextEdit and sheet.same_layout(body))
	assert(sheet.blend() == 1.0 and sheet.revision == body.text)
	body.select_all()
	assert(not sheet.prepare(row, region, clip, 0.05))
	body.deselect()
	body.editable = true
	assert(not sheet.prepare(row, region, clip, 0.05))
	body.editable = false
	var next_size := sheet.point_size + 2
	body.add_theme_font_size_override("font_size", next_size)
	assert(not sheet.prepare(row, region, clip, 0.05))
	assert(sheet.typeset == null and sheet.point_size == next_size)
	for frame in 8:
		body.text += "x"
		assert(not sheet.prepare(row, region, clip, 0.05))
		assert(sheet.typeset == null and sheet.blend() == 0.0)
	view.free()
	pass
