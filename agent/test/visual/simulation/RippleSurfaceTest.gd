extends RefCounted


static func create_stage(parent: Node, bounds: Vector2i) -> SubViewport:
	var stage := SubViewport.new()
	stage.size = bounds
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	parent.add_child(stage)
	return stage


static func clear_impulses(effect: RippleSurface) -> void:
	effect.impulse_shapes.clear()
	effect.impulse_vectors.clear()
	pass


func splash_rebounds_and_returns_once_test() -> void:
	var effect := RippleSurface.new()
	effect.on_agent_start(1)
	var point := RippleSurface.OPENING
	effect.splash(Vector2(0.1, 0.1), 0.0)
	effect.advance_splashes(0.95 * RippleSurface.FALL_SECONDS)
	assert(effect.splash_count == 1 and effect.impulse_shapes.is_empty())
	effect.advance_splashes(0.10 * RippleSurface.FALL_SECONDS)
	assert(effect.splashes[0].w >= 0.0 and effect.impulse_shapes[0].w < 0.0)
	var contact_radius := effect.impulse_shapes[0].z
	effect.advance_splashes(RippleSurface.IMPACT_PHASE * RippleSurface.SPLASH_SECONDS)
	assert(effect.impulse_shapes[-1].z > contact_radius)
	clear_impulses(effect)
	effect.advance_splashes(0.21 * RippleSurface.SPLASH_SECONDS)
	assert(effect.impulse_shapes.size() == 1 and effect.impulse_shapes[0].w > 0.0)
	clear_impulses(effect)
	effect.advance_splashes(0.71 * RippleSurface.SPLASH_SECONDS)
	effect.advance_splashes(0.1)
	assert(effect.splash_count == 0 and effect.impulse_shapes.size() == 1)
	var landing := effect.impulse_shapes[0]
	assert(landing.w < 0.0 and Vector2(landing.x, landing.y).is_equal_approx(point))
	effect.free()
	pass


func splash_overflow_still_moves_the_field_test() -> void:
	var effect := RippleSurface.new()
	for i in range(RippleSurface.MAX_SPLASHES + 2):
		effect.splash(Vector2(0.1 + 0.1 * i, 0.4), 0.6)
	assert(effect.splash_count == RippleSurface.MAX_SPLASHES)
	assert(effect.impulse_shapes.size() == RippleSurface.MAX_SPLASHES + 2)
	effect.free()
	pass


func saturated_streams_keep_their_own_cadence_test() -> void:
	for fps: int in [20, 30, 60, 144]:
		var effect := RippleSurface.new()
		effect.on_agent_start(1)
		clear_impulses(effect)
		effect.splash_count = 0
		var answer := 0
		var rain := 0
		var chunk := "water".repeat(20)
		for frame in range(2 * fps):
			effect.on_message_update(1, chunk, OpenAiClient.STREAM_KIND_CONTENT)
			effect.on_message_update(1, chunk, OpenAiClient.STREAM_KIND_REASONING)
			effect.step_field(1.0 / fps)
			assert(effect.impulse_shapes.size() <= RippleSurface.MAX_DROPS_PER_FRAME)
			for hit in effect.impulse_shapes:
				var point := Vector2(hit.x, hit.y)
				assert(Rect2(Vector2.ZERO, Vector2.ONE).has_point(point))
				if point.is_equal_approx(effect.caret):
					answer += 1
				else:
					rain += 1
			clear_impulses(effect)
		assert(answer == ceili(2.0 / RippleSurface.SKIP_INTERVAL))
		assert(rain == ceili(2.0 / RippleSurface.RAIN_INTERVAL))
		await effect.on_agent_end(1, "")
		effect.step_field(0.05)
		assert(effect.impulse_shapes.is_empty() and effect.content_rain == 0.0 and effect.reasoning_rain == 0.0)
		effect.free()
	pass


func tool_echoes_belong_to_their_session_test() -> void:
	var effect := RippleSurface.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "id", "grep", {})
	effect.on_tool_execution_start(2, "id", "read", {})
	effect.on_tool_execution_start(3, "id", "bash", {})
	effect.on_session_detached(1)
	effect.on_tool_execution_end(3, "id", "bash", AgentToolResult.ok(""))
	assert(effect.tool_wakes.size() == 1 and effect.tool_wakes[0].session_id == 2)
	effect.advance_splashes(RippleSurface.FALL_SECONDS + RippleSurface.SPLASH_SECONDS + 0.1)
	clear_impulses(effect)
	for frame in range(ceili(RippleSurface.STILL_SECONDS * 60.0) + 1):
		effect.step_field(1.0 / 60.0)
	assert(effect.impulse_shapes.size() == 1)
	var hit := effect.impulse_shapes[0]
	var anchor := VisualEffect.tool_anchor("read")
	assert(Vector2(hit.x, hit.y).is_equal_approx(anchor))
	effect.on_tool_execution_end(2, "id", "read", AgentToolResult.error("preview"))
	assert(effect.tool_wakes.is_empty() and effect.fault_position == anchor and effect.failure_tint == 1.0)
	await effect.on_agent_end(2, "Stop.")
	assert(effect.activity_floor == 0.0 and effect.failure_tint == 0.0)
	effect.on_agent_start(4)
	assert(effect.splash_count == 1 and effect.splashes[0].w == -1.0 and effect.impulse_shapes.is_empty())
	assert(effect.damping == RippleSurface.RUN_DAMPING and effect.activity_floor == 1.0)
	effect.free()
	pass


func mouse_ripples_leave_clicks_and_text_selection_intact_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := create_stage(tree.root, Vector2i(800, 450))
	var button := Button.new()
	button.toggle_mode = true
	button.position = Vector2(42, 105)
	button.size = Vector2(144, 60)
	stage.add_child(button)
	var line := LineEdit.new()
	line.text = "Select these words while the water is moving"
	line.position = Vector2(72, 238)
	line.size = Vector2(500, 52)
	stage.add_child(line)
	var effect := RippleSurface.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	await tree.process_frame
	clear_impulses(effect)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_rect().get_center()
	click.pressed = true
	stage.push_input(click, true)
	click.pressed = false
	stage.push_input(click, true)
	assert(button.button_pressed and effect.impulse_shapes.size() == 1)
	var hit := effect.impulse_shapes[0]
	assert(Vector2(hit.x, hit.y).is_equal_approx(click.position / effect.size))
	click.position = line.position + Vector2(12, 26)
	click.pressed = true
	stage.push_input(click, true)
	effect.field_time += 0.12
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(175, 0)
	drag.position = click.position + drag.relative
	stage.push_input(drag, true)
	stage.push_input(drag, true)
	click.position = drag.position
	click.pressed = false
	stage.push_input(click, true)
	assert(line.has_selection() and effect.impulse_shapes.size() == 3)
	effect.set_visual_visible(false, false)
	click.pressed = true
	stage.push_input(click, true)
	assert(effect.impulse_shapes.size() == 3)
	stage.free()
	pass


func pool_size_and_wave_speed_do_not_depend_on_display_density_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := create_stage(tree.root, Vector2i(1280, 720))
	var effect := RippleSurface.new()
	stage.add_child(effect)
	var grid := effect.compute_field_size()
	assert(grid.y == RippleSurface.FIELD_ROWS)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.reset_frames = 0
	stage.size = Vector2i(2560, 1440)
	assert(effect.compute_field_size() == grid and effect.reset_frames == 0)
	for fps: int in [20, 60, 90, 144, 240]:
		var advances := 0
		for frame in range(fps):
			effect.step_field(1.0 / fps)
			assert(effect.steps <= effect.chain.pass_count())
			advances += effect.steps
		effect.apply_field_state()
		var travel: float = effect.chain.materials[0].get_shader_parameter("travel")
		assert(travel > 0.0 and travel < 0.8)
		assert(is_equal_approx(travel * advances / grid.y, RippleSurface.WAVE_SPEED))
	clear_impulses(effect)
	effect.queue_impulse(Vector2(0.4, 0.4), 0.04, -0.7)
	effect._process(1.0 / 240.0)
	assert(effect.steps == 0 and effect.impulse_shapes.size() == 1)
	effect._process(1.0 / 240.0)
	assert(effect.steps == 1 and effect.impulse_shapes.is_empty())
	stage.size = Vector2i(460, 800)
	assert(effect.compute_field_size().x < grid.x)
	stage.free()
	pass


## The renderer is needed to check subpixel screen sampling. Both sides
## of the comparison come from the same viewport and rendering backend.
func rendered_wave_preserves_ink_and_returns_to_the_original_image_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := create_stage(tree.root, Vector2i(960, 540))
	var background := ColorRect.new()
	background.color = Colors.app_background
	background.size = stage.size
	stage.add_child(background)
	var text := Label.new()
	text.text = "Ripple 123"
	text.position = Vector2(420, 232)
	text.add_theme_color_override("font_color", Colors.primary_text)
	stage.add_child(text)
	var effect := RippleSurface.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	await RenderingServer.frame_post_draw
	var original := stage.get_texture().get_image()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for frame in range(46):
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
	var active := stage.get_texture().get_image()
	var ink := 0
	var changed := 0
	var paper := original.get_pixel(0, 0)
	for y in range(160, 340):
		for x in range(370, 780):
			var before := original.get_pixel(x, y)
			var after := active.get_pixel(x, y)
			if absf(before.r - paper.r) > 0.25:
				assert(before == after)
				ink += 1
			elif absf(before.g - after.g) > 0.05:
				changed += 1
	assert(ink > 50 and changed > 500)
	await effect.on_agent_end(1, "Stop.")
	effect.step_activity(2.0)
	effect._process(1.0 / 60.0)
	await RenderingServer.frame_post_draw
	assert(not effect.chain.running)
	assert(original.get_data() == stage.get_texture().get_image().get_data())
	stage.free()
	pass


func rendered_wave_survives_aspect_change_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := create_stage(tree.root, Vector2i(960, 540))
	var effect := RippleSurface.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	# Use a single pulse. No later impact should hide loss of the old texture.
	effect.splash_count = 0
	effect.queue_impulse(RippleSurface.OPENING, 0.030, -0.95)
	var previous := effect.chain
	for frame in range(40):
		if frame in [14, 17, 19]:
			stage.size.x -= 100
		effect._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
		if frame == 20:
			assert(effect.chain == previous)
	assert(effect.chain.get_texture().get_size() == Vector2(effect.compute_field_size()))
	assert(not is_instance_valid(previous))
	var state := effect.chain.get_texture().get_image()
	var peak := 0.0
	for y in range(0, state.get_height(), 4):
		for x in range(0, state.get_width(), 4):
			peak = maxf(peak, absf(state.get_pixel(x, y).r))
	assert(peak > 0.02)
	stage.free()
	pass


## Compare the field itself after the fall, impact and rebound. A fixed
## wave speed alone would not catch applying every impact to the first pass.
func rendered_impact_matches_across_frame_rates_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := create_stage(tree.root, Vector2i(640, 400))
	var effect := RippleSurface.new()
	stage.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var reference: Image
	for fps: int in [20, 60, 144]:
		effect.on_agent_start(1)
		for frame in range(fps + SimulationEffect.RESET_FRAMES):
			effect._process(1.0 / fps)
			await RenderingServer.frame_post_draw
		var state := effect.chain.get_texture().get_image()
		if reference == null:
			reference = state
			continue
		var difference := 0.0
		var movement := 0.0
		for y in range(0, state.get_height(), 4):
			for x in range(0, state.get_width(), 4):
				var h := state.get_pixel(x, y).r
				difference += absf(h - reference.get_pixel(x, y).r)
				movement += absf(h)
		assert(movement > 1.0 and difference < 0.005 * movement)
	stage.free()
	pass
