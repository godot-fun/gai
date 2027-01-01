const PaperPlane := OrigamiWorld.PaperPlane
const ASPECTS := [1.0, 4.0 / 3.0, 16.0 / 9.0, 21.0 / 9.0, 32.0 / 9.0]


static func plane_opens_to_the_exact_window_test() -> void:
	var plane := PaperPlane.new()
	for ratio: float in ASPECTS:
		for time: float in [0.0, PaperPlane.DURATION]:
			plane.configure(ratio, PaperPlane.folding_time(time), PaperPlane.flight_time(time))
			assert(plane.keel == 0.0 and plane.airborne == 0.0)
			for side in 2:
				for point: Vector2 in [Vector2.ZERO, Vector2(0.0, 0.5), Vector2(ratio, 0.5), Vector2(ratio, 0.0)]:
					var expected := Vector2(0.5 * ratio - point.x, (2 * side - 1) * point.y)
					var panel := 2 * side + int(point.y > point.x)
					assert(plane.project(plane.point_on_panel(panel, point)).distance_to(expected) < 0.00001)
	pass


static func hinges_stay_connected_and_panels_are_rigid_test() -> void:
	var plane := PaperPlane.new()
	for ratio: float in ASPECTS:
		for i in 101:
			plane.configure(ratio, PaperPlane.FOLD_TIME * i / 100.0, 0.0)
			assert(plane.limit > plane.crease)
			var end := plane.cut_end(plane.crease)
			for side in 2:
				var hinge := plane.point_on_panel(2 * side, end)
				assert(hinge.distance_to(plane.point_on_panel(2 * side + 1, end)) < 0.00001)
			assert(plane.axes[0].is_equal_approx(plane.axes[4]))
			for panel in 4:
				var a := plane.axes[2 * panel]
				var b := plane.axes[2 * panel + 1]
				assert(a.is_normalized() and b.is_normalized() and absf(a.dot(b)) < 0.00001)
	pass


## At the end of a turn the reflected print replaces the moving flap.
## Both descriptions of the flap must project to the same screen point.
static func landed_flaps_match_their_reflections_test() -> void:
	var before := PaperPlane.new()
	var after := PaperPlane.new()
	for ratio: float in ASPECTS:
		for step in range(1, 4):
			var time: float = PaperPlane.TURNS[step]
			before.configure(ratio, time - 0.00001, 0.0)
			after.configure(ratio, time, 0.0)
			var axis := after.bevels[step - 1]
			assert(before.stage == step - 1 and after.stage == step)
			for fraction: float in [0.1, 0.5, 0.9]:
				var flap := before.cut_end(lerpf(before.crease, before.limit, fraction)) * 0.83
				var reflected := 2.0 * flap.dot(axis) * axis - flap
				for side in 2:
					var p := before.point_on_panel(2 * side + 1, flap)
					var q := after.point_on_panel(2 * side, reflected)
					assert(p.distance_to(q) < 0.0001)
					assert(before.project(p).distance_to(after.project(q)) < 0.0001)
	pass


static func one_closed_banked_lap_follows_its_tangent_test() -> void:
	var ratio := 1.8
	var start := PaperPlane.orbit(ratio, 0.0)
	assert(start.is_equal_approx(PaperPlane.orbit(ratio, 1.0)))
	var arc := 0.0
	var previous := start.origin
	var bounds := AABB(previous, Vector3.ZERO)
	for i in range(1, 181):
		var t := i / 180.0
		var pose := PaperPlane.orbit(ratio, t)
		var tangent := PaperPlane.orbit(ratio, t + 0.0001).origin - PaperPlane.orbit(ratio, t - 0.0001).origin
		assert(pose.basis.x.dot(tangent.normalized()) > 0.999)
		assert(is_equal_approx(pose.basis.determinant(), 1.0))
		bounds = bounds.expand(pose.origin)
		arc += Vector2(previous.x, previous.y).angle_to(Vector2(pose.origin.x, pose.origin.y))
		previous = pose.origin
	assert(absf(absf(arc) - TAU) < 0.0001 and bounds.size.z > ratio)
	pass


static func plane_and_both_wingtips_remain_in_frame_test() -> void:
	var plane := PaperPlane.new()
	for ratio: float in ASPECTS:
		for i in 301:
			var time := i * PaperPlane.DURATION / 300.0
			plane.configure(ratio, PaperPlane.folding_time(time), PaperPlane.flight_time(time))
			var offset := Vector2(plane.camera.x, plane.camera.y)
			for p in plane.outline:
				var screen := (p * plane.camera.z + offset).abs() / plane.extent
				assert(screen.is_finite() and maxf(screen.x, screen.y) <= 0.50001)
			if plane.airborne > 0.0:
				var tail := Vector2(ratio, 0.5)
				var left := plane.project(plane.point_on_panel(1, tail))
				var right := plane.project(plane.point_on_panel(3, tail))
				assert(plane.wake[0].distance_to(Vector4(left.x, left.y, right.x, right.y)) < 0.00001)
				assert(plane.wake_bounds.has_point(left) and plane.wake_bounds.has_point(right))
	pass


static func quick_reply_completes_flight_and_cancel_reverses_partial_folds_test() -> void:
	for message: String in ["", "Stop.", "Stop...", "error"]:
		var effect := OrigamiWorld.new()
		effect.on_agent_start(1)
		effect.pattern = OrigamiWorld.Pattern.PLANE
		effect.elapsed = 1.8
		var depth := effect.turn_depth()
		var cancelled := VisualEffect.is_user_stop(message)
		effect.on_agent_end(1, message)
		assert(is_equal_approx(effect.turn_depth(), depth))
		var flying := false
		for i in ceili(PaperPlane.DURATION * 60.0):
			effect.step_fold(1.0 / 60.0)
			var t := PaperPlane.flight_time(effect.elapsed)
			flying = flying or (t > 0.0 and t < 1.0)
			if cancelled:
				assert(effect.turn_depth() <= depth + 0.00001)
			depth = effect.turn_depth()
		assert(flying == (not cancelled))
		assert(not effect.running and effect.turn_depth() == 0.0)
		effect.free()
	pass


static func airborne_finish_and_restart_keep_position_test() -> void:
	var effect := OrigamiWorld.new()
	effect.on_agent_start(1)
	effect.pattern = OrigamiWorld.Pattern.PLANE
	effect.elapsed = PaperPlane.FOLD_TIME + PaperPlane.HOLD + 1.25
	var at_stop := effect.elapsed
	effect.on_agent_end(1, "")
	assert(effect.elapsed == at_stop)
	effect.step_fold(1.0 / 60.0)
	var at_restart := effect.elapsed
	effect.on_agent_start(2)
	assert(at_restart > at_stop and effect.elapsed == at_restart and effect.running)
	effect.on_agent_end(2, "Stop..")
	for i in 120:
		var time := effect.elapsed
		effect.step_fold(1.0 / 60.0)
		assert(effect.elapsed >= time)
	assert(effect.turn_depth() == 0.0 and PaperPlane.flight_time(effect.elapsed) == 1.0)
	effect.free()
	pass


func resizing_and_input_during_flight_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1440, 900))
	var effect := OrigamiWorld.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.pattern = OrigamiWorld.Pattern.PLANE
	effect.elapsed = PaperPlane.FOLD_TIME + PaperPlane.HOLD + 1.0
	for i in 60:
		effect._process(1.0 / 60.0)
	assert(effect.sheet.material == effect.plane_material and effect.plane.airborne == 1.0)
	assert(effect.plane.wake[0] != effect.plane.wake[-1])
	var time := effect.elapsed
	stage.size = Vector2i(720, 1440)
	await tree.process_frame
	effect.apply_shader_state()
	assert(effect.elapsed == time and effect.plane.extent == Vector2(2.0, 1.0))
	assert(effect.plane.wake[0] == effect.plane.wake[-1])
	assert(effect.sheet.get_global_rect() == Rect2(Vector2.ZERO, Vector2(stage.size)))
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(120, 85)
	motion.relative = Vector2(3, 2)
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	stage.push_input(key, true)
	for frame in 120:
		stage.push_input(motion, true)
		effect._process(1.0 / 60.0)
		assert(effect.sheet.visible and effect.plane.stage == 3 and effect.plane.airborne == 1.0)
	assert(is_equal_approx(effect.elapsed, time + 2.0))
	stage.queue_free()
	await tree.process_frame
	pass
