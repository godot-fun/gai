const Crane := OrigamiWorld.PaperCrane
const RATIOS := [9.0 / 16.0, 1.0, 16.0 / 9.0, 32.0 / 9.0]


## An internal crease has exactly two oppositely wound faces. Every open
## edge lies on the perimeter of the original window.
static func single_uncut_sheet_test() -> void:
	var crane := Crane.new()
	var area := 0.0
	var perimeter := 0.0
	var spans := {}
	for face in crane.faces:
		var a := crane.uv[int(face.x)]
		var b := crane.uv[int(face.y)]
		var c := crane.uv[int(face.z)]
		var signed_area := (b - a).cross(c - a) * 0.5
		assert(signed_area < 0.0)
		area -= signed_area
		for j in 3:
			var edge := Vector2i(int(face[j]), int(face[(j + 1) % 3]))
			assert(not spans.has(edge))
			spans[edge] = true
	for edge: Vector2i in spans:
		if spans.has(Vector2i(edge.y, edge.x)):
			continue
		var a := crane.uv[edge.x]
		var b := crane.uv[edge.y]
		assert((a.x == b.x and a.x in [0.0, 1.0]) or (a.y == b.y and a.y in [0.0, 1.0]))
		perimeter += a.distance_to(b)
	assert(is_equal_approx(area, 1.0) and is_equal_approx(perimeter, 4.0))
	assert(crane.uv[Crane.BEAK] == Vector2.RIGHT and crane.uv[Crane.TAIL] == Vector2.DOWN)
	assert(crane.uv[Crane.FAR_WING] == Vector2.ZERO and crane.uv[Crane.NEAR_WING] == Vector2.ONE)
	pass


static func crane_returns_every_vertex_to_its_pixel_test() -> void:
	var crane := Crane.new()
	for ratio: float in RATIOS:
		for time: float in [0.0, Crane.DURATION]:
			crane.configure(ratio, Crane.folding_time(time), Crane.flight_time(time))
			assert(crane.formed == 0.0 and crane.airborne == 0.0)
			for i in crane.uv.size():
				var p := crane.projected[i]
				var original := (crane.uv[i] - Vector2(0.5, 0.5)) * Vector2(ratio, 1.0)
				assert(Vector2(p.x, p.y).distance_to(original) < 0.00001)
				assert(is_equal_approx(p.z, 1.0))
	pass


## Reconstruct the print at an interior point just as the GPU does. The
## projected barycentric weights must undo the camera's foreshortening.
static func perspective_keeps_text_on_the_same_facet_test() -> void:
	var crane := Crane.new()
	for time: float in [0.0, 0.75, 1.8, 3.45, 5.2, 7.2, 10.3, 13.5, 15.71]:
		crane.configure(1.6, Crane.folding_time(time), Crane.flight_time(time))
		for i in crane.faces.size():
			var face := crane.faces[i]
			var centre := Vector3.ZERO
			for j in 3:
				var p := crane.projected[int(face[j])]
				centre += Vector3(p.x, p.y, 1) / p.z
			centre /= centre.z
			var weights := Vector3.ZERO
			for j in 3:
				var plane := crane.edges[3 * i + j]
				weights[j] = Vector3(plane.x, plane.y, plane.z).dot(centre) * plane.w
			assert(weights.is_finite() and weights.x > 0.0)
			assert(weights.normalized().distance_to(Vector3.ONE.normalized()) < 0.003)
	pass


static func all_tips_remain_framed_and_reopen_in_reverse_test() -> void:
	var crane := Crane.new()
	for ratio: float in RATIOS:
		for i in 241:
			var t := Crane.DURATION * i / 240.0
			crane.configure(ratio, Crane.folding_time(t), Crane.flight_time(t))
			var box := crane.screen_bounds
			for p in crane.projected:
				assert(p.is_finite() and p.z > 0.0)
				assert(p.x >= box.x - 0.00001 and p.x <= box.z + 0.00001)
				assert(p.y >= box.y - 0.00001 and p.y <= box.w + 0.00001)
				assert(absf(p.x) <= 0.5 * ratio + 0.00001 and absf(p.y) <= 0.50001)
			if t <= Crane.FOLD_TIME:
				var before := crane.projected.duplicate()
				var reverse := Crane.DURATION - t * Crane.OPEN_RATE
				crane.configure(ratio, Crane.folding_time(reverse), Crane.flight_time(reverse))
				for j in before.size():
					assert(before[j].distance_to(crane.projected[j]) < 0.00001)
	pass


static func crane_flaps_without_losing_its_beak_or_tail_test() -> void:
	var crane := Crane.new()
	crane.configure(1.6, Crane.FOLD_TIME, 0.0)
	var perched := crane.projected.duplicate()
	assert(perched[Crane.BEAK].x > perched[20].x and perched[Crane.BEAK].y > perched[20].y)
	assert(perched[Crane.TAIL].x < perched[1].x and perched[Crane.TAIL].y < perched[1].y)
	var high := 0.0
	var low := 0.0
	for i in 121:
		crane.configure(1.6, Crane.FOLD_TIME, i / 120.0)
		high = maxf(high, crane.stroke)
		low = minf(low, crane.stroke)
		var far := crane.points[Crane.FAR_WING]
		var near := crane.points[Crane.NEAR_WING]
		var shoulder := (crane.points[1] + crane.points[2]) * 0.5
		var opposite := (crane.points[3] + crane.points[4]) * 0.5
		assert(is_equal_approx(far.distance_to(shoulder), near.distance_to(opposite)))
	assert(high > 0.8 and low < -0.8)
	for i in perched.size():
		assert(perched[i].distance_to(crane.projected[i]) < 0.00001)
	pass


static func explicit_stop_reverses_a_fold_or_finishes_the_flight_test() -> void:
	for time: float in [1.3, 3.6, 5.3, 7.6, 14.5]:
		var effect := OrigamiWorld.new()
		effect.on_agent_start(1)
		effect.pattern = OrigamiWorld.Pattern.CRANE
		effect.elapsed = time
		var depth := effect.turn_depth()
		effect.on_agent_end(1, "Stop.")
		assert(is_equal_approx(effect.turn_depth(), depth))
		if Crane.flight_time(time) > 0.0:
			assert(effect.elapsed == time)
		for frame in 120:
			effect.step_fold(1.0 / 60.0)
			assert(effect.turn_depth() <= depth + 0.00001)
			depth = effect.turn_depth()
		assert(not effect.running and effect.elapsed == Crane.DURATION and depth == 0.0)
		effect.free()
	pass


func layer_resizes_and_waits_for_the_crane_to_land_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var layer := VisualLayer.new()
	stage.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.ORIGAMI_WORLD) as OrigamiWorld
	effect.on_agent_start(-1)
	effect.pattern = OrigamiWorld.Pattern.CRANE
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.elapsed = 2.42
	layer.on_session_stop(-1, "")
	assert(layer.finishing and not effect.running)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(8, 15)
	motion.relative = Vector2(2, 5)
	var resized := false
	for frame in ceili(Crane.DURATION * 10.0):
		stage.push_input(motion, true)
		effect._process(0.1)
		if effect.elapsed >= effect.duration():
			break
		assert(effect.sheet.material == effect.crane_material)
		assert(effect.sheet.visible and effect.fade_tween == null)
		if effect.crane.airborne == 1.0 and not resized:
			var elapsed := effect.elapsed
			stage.size = Vector2i(720, 1280)
			await tree.process_frame
			effect.apply_shader_state()
			assert(effect.elapsed == elapsed and effect.crane.airborne == 1.0)
			assert(is_equal_approx(effect.crane.aspect, 9.0 / 16.0))
			assert(effect.sheet.get_global_rect() == Rect2(Vector2.ZERO, Vector2(stage.size)))
			resized = true
	await tree.process_frame
	await tree.process_frame
	assert(resized and not effect.sheet.visible and effect.fade_tween != null)
	if effect.fade_tween.is_valid():
		effect.fade_tween.custom_step(effect.fade_out_seconds() + 0.1)
	assert(not effect.visible)
	stage.queue_free()
	await tree.process_frame
	pass
