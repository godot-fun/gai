static func visual_script_instantiates_test() -> void:
	var effect := InterfaceDelamination.new()
	assert(effect.get_script() == InterfaceDelamination)
	effect.free()
	pass


static func streamed_chunks_keep_separation_restrained_test() -> void:
	var effect := InterfaceDelamination.new()
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.delamination_energy, 0.003))
	effect.delamination_energy = 0.0
	effect.on_message_update(1, "a".repeat(10), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.delamination_energy, 0.015))
	effect.delamination_energy = 0.0
	effect.on_message_update(1, "a".repeat(1000), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.delamination_energy, 0.038))
	effect.free()
	pass


func layer_spring_separates_and_reattaches_test() -> void:
	var effect := InterfaceDelamination.new()
	effect.delamination_energy = 1.0
	for _index in range(12):
		effect.step_delamination(1.0 / 60.0)
	assert(effect.layer_separation > 0.0)
	assert(effect.delamination_energy < 1.0)
	effect.delamination_energy = 0.0
	for _index in range(180):
		effect.step_delamination(1.0 / 60.0)
	assert(effect.layer_separation < 0.01)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect := InterfaceDelamination.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.delamination_material != null)
	assert(effect.delamination_material.shader != null)
	effect.queue_free()
	await scene_tree.process_frame
	pass


static func motion_matches_across_frame_rates_test() -> void:
	var reference := InterfaceDelamination.new()
	reference.on_agent_start(1)
	for i in 120:
		reference.step_delamination(1.0 / 120.0)
	for fps: int in [10, 24, 60, 144]:
		var effect := InterfaceDelamination.new()
		effect.on_agent_start(1)
		for i in fps:
			effect.step_delamination(1.0 / fps)
		assert(absf(effect.layer_separation - reference.layer_separation) < 0.005)
		assert(absf(effect.phase - reference.phase) < 0.025)
		effect.free()
	reference.free()
	pass


static func release_is_monotonic_and_interruptible_test() -> void:
	var effect := InterfaceDelamination.new()
	effect.on_agent_start(1)
	effect.step_delamination(0.45)
	effect.step_delamination(0.2)
	assert(effect.layer_separation > 0.6)
	effect.begin_release(InterfaceDelamination.RELEASE_SECONDS)
	effect.step_delamination(0.32)
	var halfway := effect.layer_separation
	var phase := effect.phase
	effect.on_agent_start(2)
	assert(effect.layer_separation == halfway and effect.phase == phase)
	effect.step_delamination(0.3)
	assert(effect.layer_separation > halfway)
	effect.begin_release(InterfaceDelamination.STOP_SECONDS)
	for i in 24:
		var previous := effect.layer_separation
		effect.step_delamination(1.0 / 60.0)
		assert(effect.layer_separation <= previous)
	assert(effect.layer_separation == 0.0 and effect.delamination_energy == 0.0)
	effect.free()
	pass


func mount_effect(view: SubViewport) -> InterfaceDelamination:
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.INTERFACE_DELAMINATION) as InterfaceDelamination
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	return effect


func visual_layer_continues_a_queued_run_and_stops_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var effect := mount_effect(view)
	var layer := effect.get_parent() as VisualLayer
	effect.set_process(true)
	effect._process(0.4)
	layer.on_session_stop(-411, "")
	assert(layer.finishing and effect.release_duration == InterfaceDelamination.RELEASE_SECONDS)
	effect._process(0.22)
	var height := effect.layer_separation
	layer.on_agent_start(-412)
	assert(layer.current_effect == effect and effect.layer_separation == height)
	await tree.process_frame
	assert(effect.visible and effect.running and not layer.finishing)
	await layer.on_session_stop(-412, "Stop.")
	assert(effect.release_duration == InterfaceDelamination.STOP_SECONDS)
	assert(effect.layer_separation == 0.0 and not effect.screen_rect.visible)
	effect.fade_tween.custom_step(1.0)
	assert(not effect.visible)
	view.free()
	pass


func pointer_tilts_the_layers_without_moving_the_controls_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var button := Button.new()
	button.position = Vector2(180, 90)
	button.size = Vector2(170, 46)
	view.add_child(button)
	var bounds := button.get_global_rect()
	var effect := mount_effect(view)
	var motion := InputEventMouseMotion.new()
	motion.position = bounds.get_center()
	effect._input(motion)
	effect._process(0.12)
	assert(effect.tilt.x > 0.0 and effect.tilt.y > 0.0)
	motion.position = Vector2(750, 405)
	effect._input(motion)
	effect._process(0.24)
	assert(effect.tilt.x < 0.0 and effect.tilt.y < 0.0)
	assert(button.get_global_rect() == bounds)
	for frame in 210:
		effect.step_delamination(1.0 / 60.0)
	assert(effect.tilt.length() < 0.001)
	view.free()
	pass


static func four_planes_open_in_order_and_fit_viewport_test() -> void:
	var effect := InterfaceDelamination.new()
	var center := Vector2(0.5, 0.5)
	for aspect: float in [0.55, 1.0, 1.6, 2.4]:
		effect.project_stack(0.0, aspect)
		var probe := Vector2(0.19, 0.73)
		assert(InterfaceDelamination.project_point(effect.text_map, probe).is_equal_approx(probe))
		effect.project_stack(0.18, aspect)
		assert(effect.icon_map.is_equal_approx(effect.panel_map))
		assert(not effect.text_map.is_equal_approx(effect.icon_map))
		effect.project_stack(0.44, aspect)
		assert(not effect.icon_map.is_equal_approx(effect.panel_map))
		assert(effect.back_map.is_equal_approx(effect.panel_map))
		assert(not effect.text_map.is_equal_approx(effect.panel_map))
		for pointer: Vector2 in [Vector2.ZERO, Vector2.ONE, -Vector2.ONE]:
			effect.tilt = pointer
			effect.project_stack(1.0, aspect)
			var last := Vector2.ZERO
			for layer: Basis in [effect.back_map, effect.panel_map, effect.icon_map, effect.text_map]:
				var forward := layer.inverse()
				var current := InterfaceDelamination.project_point(forward, center)
				assert(current.distance_to(last) > 0.075)
				last = current
				for corner: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
					var shown := InterfaceDelamination.project_point(forward, corner)
					assert(Rect2(0.025, 0.025, 0.95, 0.95).has_point(shown))
					assert(InterfaceDelamination.project_point(layer, shown).distance_to(corner) < 0.0001)
	effect.free()
	pass


func projected_button_is_clickable_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var button := Button.new()
	button.toggle_mode = true
	button.size = Vector2(90, 40)
	button.position = Vector2(90, 50)
	view.add_child(button)
	var effect := mount_effect(view)
	effect._process(0.5)
	effect._process(0.3)
	var center := button.get_rect().get_center()
	var target := InterfaceDelamination.project_point(effect.panel_map.inverse(), center / effect.size) * effect.size
	assert(not button.get_rect().has_point(target))
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = target
		click.pressed = down
		view.push_input(click, true)
		assert(effect.dragging == down)
	assert(button.button_pressed)
	# The unprojected location is now empty space, not a second hit target.
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = center
		click.pressed = down
		view.push_input(click, true)
	assert(button.button_pressed)
	view.free()
	pass


static func pointer_parallax_separates_planes_and_idles_flat_test() -> void:
	var effect := InterfaceDelamination.new()
	effect.on_agent_start(1)
	var center := Vector2(0.5, 0.5)
	var gaps: Array[Vector2] = []
	for direction: Vector2 in [Vector2(-0.75, 0.45), Vector2(0.75, -0.45)]:
		effect.tilt = direction
		effect.project_stack(1.0, 1.6)
		var front := InterfaceDelamination.project_point(effect.text_map.inverse(), center)
		var back := InterfaceDelamination.project_point(effect.back_map.inverse(), center)
		gaps.append(front - back)
	assert(gaps[0].distance_to(gaps[1]) > 0.1)
	for frame in 240:
		effect.step_delamination(1.0 / 60.0)
	assert(effect.layer_separation < 0.025)
	effect.on_tool_execution_start(1, "call", "Read", {})
	for frame in 65:
		effect.step_delamination(1.0 / 60.0)
	assert(effect.layer_separation > 0.9)
	effect.free()
	pass


func projected_selection_holds_the_camera_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var field := LineEdit.new()
	field.text = "Select text on the projected viewport."
	field.editable = false
	field.position = Vector2(205, 220)
	field.size = Vector2(390, 40)
	view.add_child(field)
	var effect := mount_effect(view)
	effect._process(0.5)
	var forward := effect.text_map.inverse()
	var start := InterfaceDelamination.project_point(forward, Vector2(220, 240) / effect.size) * effect.size
	var finish := InterfaceDelamination.project_point(forward, Vector2(380, 240) / effect.size) * effect.size
	var press := InputEventMouseButton.new()
	press.position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	view.push_input(press, true)
	var drag := InputEventMouseMotion.new()
	drag.position = finish
	drag.relative = finish - start
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	view.push_input(drag, true)
	effect._process(0.35)
	assert(effect.text_map.inverse().is_equal_approx(forward))
	press.position = finish
	press.pressed = false
	view.push_input(press, true)
	assert(not field.get_selected_text().is_empty())
	assert(not effect.dragging)
	view.free()
	pass


func make_swatch(color: Color, extent: Vector2i = Vector2i(22, 22)) -> ImageTexture:
	var image := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func make_button(view: SubViewport) -> Button:
	var button := Button.new()
	button.text = "Edit"
	button.icon = make_swatch(Color.ORANGE)
	button.size = Vector2(120, 48)
	button.position = Vector2(280, 160)
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.14, 0.32, 0.37)
	box.content_margin_left = 6.0
	box.set_corner_radius_all(9)
	button.add_theme_stylebox_override("normal", box)
	view.add_child(button)
	return button


func icon_and_caption_hit_the_same_button_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var button := make_button(view)
	var effect := mount_effect(view)
	effect._process(0.5)
	effect._process(0.35)
	effect.content.refresh()
	assert(effect.content.icon_areas.size() == 1)
	var icon := effect.content.icon_areas.front() as Rect2
	assert(icon.size.x < button.size.x * 0.4)
	for projection: Basis in [effect.icon_map, effect.text_map, effect.panel_map]:
		var center := icon.get_center() if projection == effect.icon_map else button.get_rect().get_center()
		var target := InterfaceDelamination.project_point(projection.inverse(), center / effect.size)
		assert(effect.projection_at(target).is_equal_approx(projection))
		var old := button.button_pressed
		for down: bool in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = target * effect.size
			click.pressed = down
			view.push_input(click, true)
		assert(button.button_pressed != old)
	view.free()
	pass


func changing_layout_and_clipping_refresh_the_masks_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var clip := Control.new()
	clip.position = Vector2(30, 140)
	clip.size = Vector2(130, 75)
	clip.clip_contents = true
	view.add_child(clip)
	var label := Label.new()
	label.size = Vector2(120, 40)
	label.position = Vector2(80, 50)
	label.text = "Clipped"
	clip.add_child(label)
	var effect := mount_effect(view)
	effect._process(0.4)
	effect.content.refresh()
	assert(effect.content.ink_areas == [Rect2(110, 190, 50, 25)])
	label.position = Vector2(0, 0)
	effect.content.refresh()
	assert(effect.content.ink_areas == [Rect2(30, 140, 120, 40)])
	clip.hide()
	effect.content.refresh()
	assert(effect.content.ink_areas.is_empty())
	clip.show()
	label.free()
	var icon := TextureRect.new()
	icon.texture = make_swatch(Color.WHITE)
	clip.add_child(icon)
	effect.content.refresh()
	assert(effect.content.icon_areas == [icon.get_global_rect()])
	view.free()
	pass


## Compare two real GPU frames while changing only one source. An embossed
## copy or a blurred duplicate on any other plane must fail this check.
func assert_isolated(effect: InterfaceDelamination, a: Image, b: Image, probe: Vector2, owner: Basis) -> void:
	for plane: Basis in [effect.back_map, effect.panel_map, effect.icon_map, effect.text_map]:
		var uv := InterfaceDelamination.project_point(plane.inverse(), probe / effect.size)
		var center := Vector2i(uv * effect.size)
		var region := Rect2i(center - Vector2i(13, 11), Vector2i(26, 22))
		var changed := a.get_region(region).get_data() != b.get_region(region).get_data()
		assert(changed == (plane == owner), str("Unexpected projection at ", center, " for ", probe))
	pass


func a_live_change_has_one_owner_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var wall := TextureRect.new()
	wall.texture = make_swatch(Colors.app_background, view.size)
	wall.size = view.size
	view.add_child(wall)
	# The effect must see the completed frame even when another control
	# captured just the background for its own screen-reading shader.
	var earlier_copy := BackBufferCopy.new()
	earlier_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	view.add_child(earlier_copy)
	var panel := Panel.new()
	panel.position = Vector2(75, 65)
	panel.size = Vector2(70, 40)
	var style := StyleBoxFlat.new()
	style.bg_color = Color.ORANGE
	panel.add_theme_stylebox_override("panel", style)
	view.add_child(panel)
	var button := make_button(view)
	var effect := mount_effect(view)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	effect._process(0.5)
	effect._process(0.3)
	await RenderingServer.frame_post_draw
	var first := view.get_texture().get_image()
	var wall_image := wall.texture.get_image()
	wall_image.fill_rect(Rect2i(45, 310, 46, 46), Color.SKY_BLUE)
	wall.texture = ImageTexture.create_from_image(wall_image)
	await RenderingServer.frame_post_draw
	var changed := view.get_texture().get_image()
	assert_isolated(effect, first, changed, Vector2(68, 333), effect.back_map)
	first = changed
	style.bg_color = Color.MEDIUM_PURPLE
	await RenderingServer.frame_post_draw
	changed = view.get_texture().get_image()
	assert_isolated(effect, first, changed, panel.get_rect().get_center(), effect.panel_map)
	first = changed
	button.add_theme_color_override(&"font_color", Color.MAGENTA)
	await RenderingServer.frame_post_draw
	changed = view.get_texture().get_image()
	assert_isolated(effect, first, changed, button.position + Vector2(72, 24), effect.text_map)
	first = changed
	button.icon = make_swatch(Color.GREEN)
	await RenderingServer.frame_post_draw
	changed = view.get_texture().get_image()
	assert_isolated(effect, first, changed, button.position + Vector2(17, 24), effect.icon_map)

	# Keep all four passes enabled and check actual recomposition, including
	# antialiased lettering and button corners, before bypassing at rest.
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	var live := view.get_texture().get_image()
	assert(live.get_data() != original.get_data())
	effect.modulate.a = 1.0
	for key: StringName in [&"back_map", &"panel_map", &"icon_map", &"text_map"]:
		effect.delamination_material.set_shader_parameter(key, Basis.IDENTITY)
	effect.delamination_material.set_shader_parameter("opening", 0.0)
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == live.get_data())
	await effect.on_agent_end(1, "Stop.")
	await RenderingServer.frame_post_draw
	assert(not effect.screen_rect.visible and not effect.snapshot.visible and not effect.content.active)
	assert(view.get_texture().get_image().get_data() == live.get_data())
	view.free()
	pass
