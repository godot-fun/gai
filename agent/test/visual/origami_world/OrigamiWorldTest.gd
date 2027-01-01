static func visual_script_instantiates_test() -> void:
	var effect: Variant = OrigamiWorld.new()
	assert(effect.get_script() == OrigamiWorld)
	effect.free()
	pass


static func streamed_chunks_keep_fold_restrained_test() -> void:
	var effect := OrigamiWorld.new()
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.fold_energy, 0.003))
	effect.fold_energy = 0.0
	effect.on_message_update(1, "a".repeat(10), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.fold_energy, 0.015))
	effect.fold_energy = 0.0
	effect.on_message_update(1, "a".repeat(1000), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.fold_energy, 0.036))
	effect.free()
	pass


static func flat_sheet_preserves_screen_coordinates_test() -> void:
	var pose := OrigamiWorld.PaperPose.new()
	pose.configure(16.0 / 9.0, 0.0, 1.0, 2.0)
	for x in [-0.5, -0.25, 0.0, 0.25, 0.5]:
		for y in [-0.5, 0.0, 0.5]:
			var p := Vector2(x * pose.aspect, y)
			assert(pose.fold(p).is_equal_approx(Vector3(p.x, p.y, 0.0)))
			assert(pose.project(p).is_equal_approx(p))
	pass


## The cut edges and both diagonals of each panel must keep their lengths.
static func map_fold_preserves_paper_lengths_test() -> void:
	var pose := OrigamiWorld.PaperPose.new()
	for amount in [0.25, 0.7, 1.0]:
		pose.configure(1.6, amount, 1.0, 1.0)
		for column in range(-2, 2):
			for row in range(-2, 2):
				var corners: Array[Vector2] = []
				for i in [column, column + 1]:
					var x := clampf(i * pose.pitch, -0.8, 0.8)
					for j in [row, row + 1]:
						var y := clampf(j * OrigamiWorld.PaperPose.STRIDE + pose.skew * pose.zigzag(x), -0.5, 0.5)
						corners.append(Vector2(x, y))
				for i in corners.size():
					for j in range(i + 1, corners.size()):
						var a := corners[i]
						var b := corners[j]
						assert(is_equal_approx(a.distance_to(b), pose.fold(a).distance_to(pose.fold(b))))
	pass


static func camera_keeps_all_crease_tips_on_screen_test() -> void:
	var pose := OrigamiWorld.PaperPose.new()
	for aspect in [1.0, 1.6, 16.0 / 9.0, 32.0 / 9.0]:
		for phase in 24:
			for amount in [0.12, 0.52, 1.0]:
				pose.configure(aspect, amount, 1.0, TAU * phase / 12.0)
				var half := Vector2(aspect, 1.0) * 0.5
				for column in range(-2, 3):
					var u := clampf(column * pose.pitch, -half.x, half.x)
					for row in range(-2, 3):
						var v := row * OrigamiWorld.PaperPose.STRIDE + pose.skew * pose.zigzag(u)
						var tip := pose.project(Vector2(u, clampf(v, -half.y, half.y)))
						assert(tip.is_finite() and absf(tip.x) < half.x and absf(tip.y) < half.y)
	pass


static func perimeter_tracks_the_projected_cut_edges_test() -> void:
	var pose := OrigamiWorld.PaperPose.new()
	pose.configure(1.6, 1.0, 1.0, 2.2)
	var corners := [Vector2(-0.8, -0.5), Vector2(0.8, -0.5), Vector2(0.8, 0.5), Vector2(-0.8, 0.5)]
	for i in corners.size():
		var projected := pose.perimeter[i * 4] * pose.scale + pose.offset
		assert(projected.is_equal_approx(pose.project(corners[i])))
	for i in pose.perimeter.size():
		assert(pose.perimeter[i].is_finite())
		assert(not pose.perimeter[i].is_equal_approx(pose.perimeter[i - 1]))
	pass


func fold_spring_opens_and_returns_to_source_test() -> void:
	var effect: Variant = OrigamiWorld.new()
	effect.fold_energy = 1.0
	for _index in range(12):
		effect.step_fold(1.0 / 60.0)
	assert(effect.fold_amount > 0.0)
	assert(effect.fold_energy < 1.0)
	effect.fold_energy = 0.0
	for _index in range(180):
		effect.step_fold(1.0 / 60.0)
	assert(effect.fold_amount < 0.01)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect: Variant = OrigamiWorld.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.fold_material != null)
	assert(effect.fold_material.shader != null)
	effect.queue_free()
	await scene_tree.process_frame
	pass


static func active_run_breathes_and_restarts_without_snapping_test() -> void:
	var effect := OrigamiWorld.new()
	effect.on_agent_start(1)
	for frame in 300:
		effect.step_fold(1.0 / 60.0)
	assert(effect.fold_energy == 0.0)
	assert(effect.fold_amount > 0.3 and effect.fold_amount < 0.5)
	var idle := effect.fold_amount
	effect.on_tool_execution_start(1, "call", "test", {})
	for frame in 30:
		effect.step_fold(1.0 / 60.0)
	assert(effect.fold_amount > idle + 0.3)
	var peak := effect.fold_amount
	var phase := effect.fold_phase
	effect.on_agent_start(2)
	assert(effect.fold_amount == peak and effect.fold_phase == phase)
	effect.free()
	pass


static func tool_bursts_extend_facets_without_restarting_test() -> void:
	var effect := OrigamiWorld.new()
	effect.on_agent_start(1)
	assert(effect.facet_mix == 0.0)
	effect.on_tool_execution_start(1, "first", "test", {})
	for frame in 24:
		effect.step_fold(1.0 / 60.0)
	var partial := effect.facet_mix
	assert(partial > 0.0 and partial < 1.0)
	effect.on_tool_execution_start(1, "second", "test", {})
	assert(effect.facet_mix == partial)
	for frame in 60:
		effect.step_fold(1.0 / 60.0)
	assert(effect.facet_mix == 1.0)
	for frame in 90:
		effect.step_fold(1.0 / 60.0)
	assert(effect.facet_mix == 0.0 and effect.fold_amount > 0.0)
	effect.free()
	pass


func one_sheet_covers_every_panel_and_resizes_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(900, 600))
	var layer := VisualLayer.new()
	stage.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.ORIGAMI_WORLD) as OrigamiWorld
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.pattern = OrigamiWorld.Pattern.MAP
	for frame in 42:
		effect._process(1.0 / 60.0)
	assert(effect.get_child_count() == 1)
	assert(effect.sheet.mouse_filter == Control.MOUSE_FILTER_IGNORE and effect.sheet.visible)
	assert(effect.sheet.get_global_rect() == Rect2(Vector2.ZERO, Vector2(stage.size)))
	var phase := effect.fold_phase
	stage.size = Vector2i(600, 1200)
	await tree.process_frame
	effect.apply_shader_state()
	assert(effect.sheet.get_global_rect() == Rect2(Vector2.ZERO, Vector2(stage.size)))
	assert(is_equal_approx(effect.pose.aspect, 2.0))
	assert(effect.fold_phase == phase)
	stage.queue_free()
	await tree.process_frame
	pass


## Send input through Godot itself. The controls beneath the paper must
## still get the click, and the animation must keep its original clock.
func mouse_input_does_not_interrupt_the_sheet_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1152, 720))
	var button := Button.new()
	button.toggle_mode = true
	button.size = Vector2(160, 70)
	stage.add_child(button)
	var effect := OrigamiWorld.new()
	stage.add_child(effect)
	effect.size = stage.size
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_agent_start(1)
	await tree.process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(12, 15)
	motion.relative = Vector2(1, 0)
	var click := InputEventMouseButton.new()
	click.position = motion.position
	click.button_index = MOUSE_BUTTON_LEFT
	var wheel := InputEventMouseButton.new()
	wheel.position = motion.position
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	for mode in OrigamiWorld.OPENINGS:
		effect.pattern = mode
		effect.elapsed = 2.13 if mode == OrigamiWorld.Pattern.PLANE else 0.54
		effect._process(1.0 / 60.0)
		var start := effect.elapsed
		var was_pressed := button.button_pressed
		stage.push_input(motion, true)
		click.pressed = true
		stage.push_input(click, true)
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		stage.push_input(motion, true)
		click.pressed = false
		stage.push_input(click, true)
		assert(button.button_pressed != was_pressed)
		motion.button_mask = 0
		stage.push_input(wheel, true)
		for frame in 24:
			stage.push_input(motion, true)
			effect._process(1.0 / 60.0)
			assert(effect.sheet.visible and effect.pattern == mode)
		assert(is_equal_approx(effect.elapsed, start + 0.4))
	effect.modulate.a = 0.0
	effect.apply_shader_state()
	assert(not effect.sheet.visible)
	stage.queue_free()
	await tree.process_frame
	pass


## Each new hinge begins exactly where the previous layer landed. Check
## both the spatial position and the live screen sample on the outer face.
static func closed_turns_preserve_projection_and_print_test() -> void:
	for variant in OrigamiWorld.FoldStack.DIRECTION_COUNT:
		for reversed: bool in [false, true]:
			for step in range(1, 3):
				var before := OrigamiWorld.FoldStack.new()
				var after := OrigamiWorld.FoldStack.new()
				before.configure(1.6, step - 0.0001, false, variant, 1.7, reversed)
				after.configure(1.6, float(step), false, variant, 1.7, reversed)
				assert(before.progress == 1.0 and after.progress == 0.0)
				assert(after.layers == 1 << step)
				assert(is_equal_approx(after.thickness, 2.0 * before.thickness))
				assert(is_equal_approx(before.footprint.x * before.footprint.y, 2.0 * after.footprint.x * after.footprint.y))
				var shift := before.footprint * before.normal * 0.25
				for point: Vector2 in [Vector2.ZERO, Vector2(-0.49, -0.49), Vector2(0.49, 0.49)]:
					var q := after.footprint * point
					var fixed := q - shift
					var moving := q * (Vector2.ONE - 2.0 * before.normal.abs()) + shift
					var z := before.thickness * before.bend * 0.5
					var flipped := before.turn(Vector3(moving.x, moving.y, -z))
					assert(before.project(flipped).distance_to(after.project(Vector3(q.x, q.y, 2.0 * z))) < 0.0002)
					var old_print := before.back if before.bend > 0.0 else before.front
					var new_print := after.front if before.bend > 0.0 else after.back
					var fixed_print := after.back if before.bend > 0.0 else after.front
					assert(print_point(old_print, moving).is_equal_approx(print_point(new_print, q)))
					assert(print_point(old_print, fixed).is_equal_approx(print_point(fixed_print, q)))
	pass


static func print_point(mapping: Vector4, point: Vector2) -> Vector2:
	return Vector2(mapping.x, mapping.y) + point * Vector2(mapping.z, mapping.w)


static func slanted_turn_keeps_its_hinge_when_fully_closed_test() -> void:
	var stack := OrigamiWorld.FoldStack.new()
	for variant in OrigamiWorld.FoldStack.DIRECTION_COUNT:
		stack.configure(1.9, 0.5, true, variant, 0.7)
		var n := stack.normal
		assert(absf(n.x) > 0.1 and absf(n.y) > 0.1)
		for depth: float in [0.999, 1.0, 0.998, 0.7, 0.25]:
			stack.configure(1.9, depth, true, variant, 0.7)
			assert(stack.normal == n and stack.layers == 1)
			assert(stack.footprint == stack.extent)
			if depth >= 0.999:
				assert(stack.progress == 1.0)
			var spine := Vector3(-n.y * 0.25, n.x * 0.25, stack.thickness * 0.5)
			assert(stack.turn(spine).is_equal_approx(spine))
	pass


static func stack_camera_keeps_cut_edges_on_screen_test() -> void:
	var stack := OrigamiWorld.FoldStack.new()
	for variant in OrigamiWorld.FoldStack.DIRECTION_COUNT:
		for ratio: float in [1.0, 1.6, 32.0 / 9.0]:
			for pattern in 3:
				for index in range(21 if pattern == 1 else 61):
					stack.configure(ratio, index * 0.05, pattern == 1, variant, index * 0.17, pattern == 2)
					for p in stack.outline:
						var screen := (p * stack.scale + stack.offset).abs() / stack.extent
						assert(screen.is_finite() and maxf(screen.x, screen.y) <= 0.50001)
	pass


static func short_replies_rotate_openings_even_in_the_same_chat_test() -> void:
	var openings := {}
	var directions := {}
	for i in OrigamiWorld.OPENINGS.size():
		var effect := OrigamiWorld.new()
		effect.on_agent_start(123)
		openings[effect.pattern] = true
		directions[effect.variation] = true
		effect.free()
	assert(openings.size() == OrigamiWorld.OPENINGS.size() and directions.size() == openings.size())
	assert(openings.has(OrigamiWorld.Pattern.PLANE) and openings.has(OrigamiWorld.Pattern.CRANE))
	pass


static func three_turns_reopen_in_order_and_change_direction_test() -> void:
	var effect := OrigamiWorld.new()
	effect.on_agent_start(1)
	effect.pattern = OrigamiWorld.Pattern.CROSS
	var start := effect.variation
	var turns: Array[int] = [0]
	var diagonal := false
	var map := false
	var plane := false
	var crane := false
	var flights := OrigamiWorld.PaperPlane.DURATION + OrigamiWorld.PaperCrane.DURATION + 2.0 * OrigamiWorld.FLIGHT_REST
	for frame in 720 + ceili(60.0 * flights):
		if frame in [42, 95, 166, 223, 311]:
			effect.on_tool_execution_start(1, "call", "test", {})
		effect.step_fold(1.0 / 60.0)
		if effect.pattern == OrigamiWorld.Pattern.DIAGONAL:
			diagonal = true
		elif effect.pattern == OrigamiWorld.Pattern.PLANE:
			plane = true
			continue
		elif effect.pattern == OrigamiWorld.Pattern.CRANE:
			crane = true
			continue
		elif effect.pattern == OrigamiWorld.Pattern.MAP:
			map = true
		elif map:
			break
		var completed := floori(effect.turn_depth())
		if turns.back() != completed:
			turns.append(completed)
	# Three turns out and back, then the separate diagonal out and back.
	assert(turns == [0, 1, 2, 3, 2, 1, 0, 1, 0])
	assert(diagonal and plane and map and crane and effect.pattern == OrigamiWorld.Pattern.CROSS)
	assert(effect.reverse_first and effect.variation != start)
	effect.free()
	pass


static func unfolding_remembers_only_pressed_creases_test() -> void:
	var effect := OrigamiWorld.new()
	effect.on_agent_start(1)
	effect.pattern = OrigamiWorld.Pattern.CROSS
	for frame in 80:
		effect.step_fold(1.0 / 60.0)
	assert(effect.crease_memory(0.5) == Vector2.ZERO)
	for frame in 50:
		effect.step_fold(1.0 / 60.0)
	assert(effect.crease_memory(0.5) == Vector2.RIGHT)
	for frame in 60:
		effect.step_fold(1.0 / 60.0)
	assert(effect.crease_memory(2.5) == Vector2.ZERO)
	assert(effect.crease_memory(1.5) == Vector2.DOWN)
	assert(effect.crease_memory(0.5) == Vector2.ONE)
	effect.free()
	pass


## A normal end can arrive halfway through any turn. It must neither
## change playback speed nor start another pattern after the last frame.
static func reply_end_finishes_the_current_pattern_test() -> void:
	for mode in OrigamiWorld.OPENINGS:
		var effect := OrigamiWorld.new()
		effect.on_agent_start(1)
		effect.pattern = mode
		for frame in 39:
			effect.step_fold(1.0 / 60.0)
		var start := effect.elapsed
		effect.on_agent_end(1, "")
		var peak := 0.0
		var end := effect.duration()
		for frame in ceili(end * 60.0):
			effect.step_fold(1.0 / 60.0)
			assert(is_equal_approx(effect.elapsed, minf(end, start + (frame + 1) / 60.0)))
			peak = maxf(peak, effect.turn_depth())
		assert(effect.pattern == mode and not effect.running and effect.turn_depth() == 0.0)
		if mode == OrigamiWorld.Pattern.CROSS:
			assert(peak == OrigamiWorld.FoldStack.TURNS and effect.deepest == peak)
		elif mode == OrigamiWorld.Pattern.DIAGONAL:
			assert(peak == 1.0)
		effect.free()
	pass


## A session can end while a corner is still turning. VisualLayer may
## start its fade only after the plane has landed and the sheet lies flat.
func layer_waits_for_the_whole_flight_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 800))
	var layer := VisualLayer.new()
	stage.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.ORIGAMI_WORLD) as OrigamiWorld
	effect.on_agent_start(-1)
	effect.pattern = OrigamiWorld.Pattern.PLANE
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	for frame in 21:
		effect._process(0.1)
	layer.on_session_stop(-1, "")
	assert(layer.finishing and not effect.running)
	var flying := false
	for frame in ceili(OrigamiWorld.PaperPlane.DURATION * 10.0):
		effect._process(0.1)
		if effect.elapsed >= effect.duration():
			break
		flying = flying or effect.plane.airborne == 1.0
		if frame % 12 == 0:
			await tree.process_frame
		assert(effect.sheet.visible and effect.fade_tween == null)
	await tree.process_frame
	await tree.process_frame
	assert(flying and not effect.sheet.visible and effect.fade_tween != null)
	if effect.fade_tween.is_valid():
		effect.fade_tween.custom_step(effect.fade_out_seconds() + 0.1)
	assert(not effect.visible)
	stage.queue_free()
	await tree.process_frame
	pass


static func stop_during_any_turn_unwinds_only_the_folded_layers_test() -> void:
	for time: float in [0.66, 1.5, 2.35, 3.14, 4.71]:
		for message: String in ["Stop.", "Stop..", "Stop..."]:
			var effect := OrigamiWorld.new()
			effect.on_agent_start(1)
			effect.pattern = OrigamiWorld.Pattern.CROSS
			effect.elapsed = time
			var depth := effect.turn_depth()
			effect.on_agent_end(1, message)
			assert(is_equal_approx(effect.turn_depth(), depth))
			for frame in 85:
				effect.step_fold(1.0 / 60.0)
				assert(effect.turn_depth() <= depth)
				depth = effect.turn_depth()
			assert(depth == 0.0 and not effect.running)
			effect.free()
	pass


func input_and_resize_during_the_third_turn_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 800))
	var effect := OrigamiWorld.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.pattern = OrigamiWorld.Pattern.CROSS
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	for frame in 150:
		effect._process(1.0 / 60.0)
	assert(effect.sheet.material == effect.stack_material)
	assert(effect.stack.layers == 4 and is_equal_approx(effect.stack.progress, 0.5))
	var depth := effect.turn_depth()
	var axis := effect.stack.normal
	stage.size = Vector2i(640, 1280)
	await tree.process_frame
	effect.apply_shader_state()
	assert(effect.turn_depth() == depth and effect.stack.normal == axis)
	assert(effect.stack.extent == Vector2(2, 1))
	assert(effect.sheet.get_global_rect() == Rect2(Vector2.ZERO, Vector2(stage.size)))
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_DOWN
	scroll.pressed = true
	stage.push_input(scroll, true)
	for frame in 15:
		effect._process(1.0 / 60.0)
	assert(effect.running and effect.sheet.visible and is_equal_approx(effect.turn_depth(), depth + 0.25))
	assert(effect.stack.layers == 4 and effect.stack.normal == axis)
	stage.queue_free()
	await tree.process_frame
	pass
