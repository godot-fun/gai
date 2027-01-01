extends RefCounted

const Mirrors := RecursiveRealityCollapse.MirrorStack
const Timeline := RecursiveRealityCollapse.TimeLayers
const Reading := RecursiveRealityCollapse.ReadingSpace


## The detached copy must start exactly on the corresponding screen pixels,
## even if the aperture has moved to make room for a dense block of text.
static func lift_begins_in_registration_and_reveals_panes_in_order_test() -> void:
	for extent: Vector2 in [Vector2(390, 844), Vector2(1440, 900), Vector2(3840, 1080)]:
		var stack := Mirrors.new()
		stack.bias = Vector2(0.056, -0.049)
		stack.age = 0.0
		stack.configure(extent, 0.0, 0.0, 0.0, 0.0, Vector2.ZERO)
		assert(stack.first == 1 and stack.count == 2)
		assert(stack.peel == 0.0 and stack.reveal == 0.0)
		assert(stack.facets[1] == Vector4(0, 0, 0, 1))
		for corner: Vector3 in Mirrors.CORNERS:
			var point := Vector2(corner.x, corner.y)
			var screen := (point + Vector2.ONE) * 0.5 * extent
			assert(stack.project(1, point).distance_to(screen) < 0.002)
		var previous := 0.0
		for tick in 91:
			stack.age = tick / 60.0
			stack.configure(extent, 11.0, stack.age, 0.5, 0.0, Vector2.ZERO)
			assert(stack.peel >= previous and stack.peel >= stack.reveal)
			previous = stack.peel
			if stack.age < 0.41:
				assert(stack.count == 2)
			if stack.age > 0.80:
				assert(stack.count >= 5)
		assert(stack.peel == 1.0 and stack.reveal == 1.0 and stack.count >= 12)
	pass


static func back_faces_intersect_the_same_camera_ray_test() -> void:
	var stack := Mirrors.new()
	stack.configure(Vector2(1920, 1080), 11.0, 2.71, 0.3, 0.0, Vector2.ZERO, Vector2.DOWN)
	for i in stack.count:
		var projection := stack.projections[i]
		var delta := stack.facets[i]
		assert(delta.z > 0.0 and delta.z < 0.05)
		var rear := projection
		rear.z += projection * Vector3(delta.x, delta.y, delta.z)
		var front := Vector2(0.7, -0.9)
		var back := front * (1.0 + delta.z) - Vector2(delta.x, delta.y)
		var hit := rear * Vector3(back.x, back.y, 1.0)
		var eye := stack.project(i, front) - stack.focus
		assert(eye.distance_to(Vector2(hit.x, hit.y) / hit.z) < 0.001)
	pass


static func historic_samples_interpolate_at_all_refresh_rates_test() -> void:
	for rate: int in [24, 60, 144]:
		var timeline := Timeline.new(Mirrors.COUNT)
		var delays := [0.0, 0.15, 0.35, 0.65]
		for i in range(rate * 9 + 1):
			var t := float(i + 1) / rate
			timeline.advance(1.0 / rate, Vector4(t, t * 0.2, 0.0, t * 0.5))
		for i in delays.size():
			var lag: float = delays[i]
			assert(is_equal_approx(Timeline.delay(i), lag))
			timeline.sample_plane(i, i)
			var sample := timeline.states[i]
			assert(absf(sample.x - (timeline.now - lag)) < 0.00001)
			assert(absf(sample.w * 2.0 - sample.x) < 0.00001)
		assert(timeline.history.size() == Timeline.SAMPLES)
		assert(absf(timeline.read(100.0).x - timeline.now + Timeline.MAX_DELAY) < 0.00001)
		assert(Timeline.delay(8.3) - Timeline.delay(8.0) > Timeline.delay(0.3))
	pass


static func a_long_frame_can_replace_the_entire_history_without_a_gap_test() -> void:
	var timeline := Timeline.new(4)
	timeline.advance(18.37, Vector4(18.37, 1.0, 1.0, 1.0))
	for i in 61:
		var lag := i * 0.1
		assert(absf(timeline.read(lag).x - (18.37 - lag)) < 0.00001)
	timeline.clear_signals()
	assert(timeline.read(0.65).z == 0.0 and timeline.latest.w == 0.0)
	assert(absf(timeline.read(0.65).x - 17.72) < 0.00001)
	timeline.clear()
	assert(timeline.latest == Vector4.ZERO and timeline.frame == 0)
	assert(timeline.now == 0.0 and timeline.read(2.0) == Vector4.ZERO)
	pass


static func a_single_event_reaches_each_layer_on_its_own_clock_test() -> void:
	var timeline := Timeline.new(4)
	timeline.send(2, Timeline.Kind.TURN, 1.0)
	for layer in 4:
		var due := Timeline.delay(layer)
		timeline.advance(due - timeline.now, Vector4.ZERO)
		timeline.sample_plane(layer, layer)
		assert(timeline.light[layer].x == 0.0)
		timeline.advance(0.10, Vector4.ZERO)
		timeline.sample_plane(layer, layer)
		assert(timeline.light[layer].x > 0.8)
		assert(absf(timeline.tracks[layer * Timeline.TRACKS].y - 0.1) < 0.00001)
	pass


static func tools_are_grouped_by_their_visible_action_test() -> void:
	assert(Timeline.family(WebFetchTool.NAME) == Timeline.Kind.READ)
	assert(Timeline.family(ReadImageTool.NAME) == Timeline.Kind.READ)
	assert(Timeline.family(GrepTool.NAME) == Timeline.Kind.SEARCH)
	assert(Timeline.family(GlobTool.NAME) == Timeline.Kind.SEARCH)
	assert(Timeline.family(WriteTool.NAME) == Timeline.Kind.WRITE)
	assert(Timeline.family(EditTool.NAME) == Timeline.Kind.EDIT)
	assert(Timeline.family(BashTool.NAME) == Timeline.Kind.COMMAND)
	assert(Timeline.family("future_action") == Timeline.Kind.OTHER)
	pass


static func short_calls_turn_around_at_the_depth_they_reached_test() -> void:
	var timeline := Timeline.new(4)
	var ray := timeline.send(1, Timeline.Kind.READ, 1.17)
	timeline.advance(0.16, Vector4.ZERO)
	timeline.finish(1, Timeline.Kind.READ, ray, false)
	timeline.advance(0.10, Vector4.ZERO)
	timeline.sample_plane(0, 0.0)
	timeline.sample_plane(1, 1.0)
	assert(timeline.tracks[0].x == Timeline.Kind.READ)
	assert(timeline.tracks[Timeline.TRACKS].x == -Timeline.Kind.READ)
	assert(is_equal_approx(timeline.tracks[Timeline.TRACKS].z, ray.angle))
	timeline.advance(0.20, Vector4.ZERO)
	timeline.sample_plane(0, 0.0)
	timeline.sample_plane(2, 2.0)
	assert(timeline.tracks[0].x == -Timeline.Kind.READ)
	assert(timeline.light[2] == Vector2.ZERO)
	timeline.advance(0.42, Vector4.ZERO)
	timeline.sample_plane(3, 3.0)
	assert(timeline.light[3] == Vector2.ZERO)
	pass


static func parallel_signals_keep_owner_direction_and_failure_test() -> void:
	var timeline := Timeline.new(3)
	var read := timeline.send(1, Timeline.Kind.READ, 1.17)
	var edit := timeline.send(2, Timeline.Kind.EDIT, 1.17)
	assert(not is_equal_approx(read.angle, edit.angle))
	timeline.advance(0.21, Vector4.ZERO)
	timeline.finish(2, Timeline.Kind.EDIT, edit, true)
	for i in 4:
		timeline.send(3, Timeline.Kind.SEARCH, 1.17)
	timeline.advance(0.14, Vector4.ZERO)
	timeline.sample_plane(0, 0.0)
	var slot := timeline.tracks[Timeline.TRACKS - 1]
	assert(slot.x == Timeline.Kind.FAULT and is_equal_approx(slot.z, edit.angle))
	assert(timeline.light[0].y > 0.9)
	timeline.detach(2)
	timeline.sample_plane(0, 0.0)
	assert(timeline.light[0].y == 0.0 and timeline.light[0].x > 0.9)
	timeline.detach(3)
	timeline.sample_plane(0, 0.0)
	assert(timeline.tracks[0].x == Timeline.Kind.READ and timeline.tracks[1] == Vector4.ZERO)
	for i in 100:
		timeline.send(i, Timeline.Kind.TEXT, 0.64)
	assert(timeline.signals_in_flight.size() == Timeline.MAX_SIGNALS)
	timeline.advance(8.0, Vector4.ZERO)
	timeline.sample_plane(0, 0.0)
	assert(timeline.signals_in_flight.is_empty() and timeline.light[0] == Vector2.ZERO)
	pass



func intensity_tracks_activity_and_sustained_frame_pressure_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.intensity, 0.85))
	for i in 180:
		effect.step_reality(1.0 / 60.0)
	assert(absf(effect.intensity - 0.35) < 0.01)
	for i in 60:
		effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
		effect.step_reality(1.0 / 60.0)
	assert(absf(effect.intensity - 0.45) < 0.01)
	effect.on_tool_execution_start(1, "pending", ReadTool.NAME, {})
	effect.step_reality(0.4)
	assert(effect.intensity > 0.68 and effect.detail == 1.0)
	for i in 96:
		effect.step_reality(1.0 / 24.0)
	assert(absf(effect.intensity - 0.20) < 0.005 and effect.detail < 0.06)
	effect.on_tool_execution_end(1, "pending", ReadTool.NAME, AgentToolResult.ok(""))
	effect.reading.quiet = 1.0
	for i in 864:
		effect.step_reality(1.0 / 144.0)
	assert(absf(effect.intensity - 0.15) < 0.005 and effect.detail == 1.0)
	effect.reading.quiet = 0.0
	effect.begin_collapse(1.0)
	for i in 50:
		effect.step_reality(1.0 / 60.0)
	assert(effect.intensity > 0.97)
	effect.free()
	pass


func collapse_freezes_then_swallows_outer_panes_and_stops_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.on_agent_start(2)
	effect.target_depth = RecursiveRealityCollapse.MAX_DEPTH
	effect.step_reality(3.0)
	effect.begin_collapse(1.0)
	var prior_phase := effect.phase
	var quickest := 0.0
	var first_eaten := -1
	var previous := -2.0
	var extent := Vector2(1920.0, 1080.0)
	for frame in range(1, 89):
		effect.step_reality(1.0 / 60.0)
		var stack := effect.stack
		stack.configure(extent, effect.depth, effect.phase, effect.energy, effect.closure, Vector2.ZERO)
		assert(stack.sink >= previous)
		previous = stack.sink
		var movement := effect.phase - prior_phase
		if frame >= 5 and frame <= 9:
			assert(absf(movement) < 0.001)
		quickest = maxf(quickest, movement)
		prior_phase = effect.phase
		if stack.first >= 0:
			first_eaten = maxi(first_eaten, stack.first)
			for i in stack.first:
				assert(stack.facets[i].w < 0.00011)
		if frame >= 69:
			assert(stack.first == -1 and stack.count == 0)
	assert(first_eaten >= 7 and quickest > 0.04 and effect.closing)
	effect.step_reality(1.0 / 60.0)
	assert(not effect.closing and effect.stack.timeline.now == 0.0 and effect.phase == 0.0)
	effect.free()
	pass


func reading_bias_respects_visibility_clipping_and_input_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1000, 720))
	var host := Control.new()
	view.add_child(host)
	host.size = Vector2(view.size)
	var clip := Control.new()
	view.add_child(clip)
	clip.clip_contents = true
	clip.position = Vector2(270, 135)
	clip.size = Vector2(220, 180)
	var text := RichTextLabel.new()
	clip.add_child(text)
	text.size = Vector2(600, 480)
	var reading := Reading.new()
	reading.refresh(host)
	assert(reading.target_bias.x > 0.0 and reading.target_bias.y > 0.0)
	assert(reading.coverage.y == 0.0 and reading.coverage.w == 0.0)
	clip.position = Vector2(650, 418)
	reading.refresh(host)
	assert(reading.target_bias.x < 0.0 and reading.target_bias.y < 0.0)
	clip.hide()
	var editor := LineEdit.new()
	view.add_child(editor)
	editor.size = Vector2(480, 60)
	editor.position = Vector2(380, 310)
	editor.text = "preview"
	editor.grab_focus()
	await tree.process_frame
	reading.refresh(host)
	assert(reading.coverage == Vector4.ZERO)
	var key := InputEventKey.new()
	key.pressed = true
	reading.observe(key, view)
	reading.tick(host, 0.4)
	assert(reading.quiet > 0.95 and reading.editor == Vector4(380, 310, 860, 370))
	editor.select_all()
	reading.tick(host, 2.0)
	assert(reading.selected and reading.hold == 0.0 and reading.editor.z != 0.0)
	editor.deselect()
	editor.release_focus()
	reading.tick(host, 3.0)
	assert(not reading.selected and reading.quiet < 0.01 and reading.editor == Vector4.ZERO)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	reading.observe(wheel, view)
	assert(reading.hold > 1.0 and reading.cooldown == 0.0)
	view.free()
	pass



func replies_finishing_during_the_lift_still_reach_the_crystal_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.on_agent_start(1)
	effect.step_reality(1.0 / 120.0)
	assert(effect.depth > 0.0 and effect.depth < 0.1)
	effect.begin_collapse(1.0)
	effect.step_reality(0.48)
	var stack := effect.stack
	stack.configure(Vector2(1024, 768), effect.depth, effect.phase, effect.energy, effect.closure, Vector2.ZERO)
	assert(stack.peel == 1.0 and stack.count >= 5 and stack.first >= 0)
	effect.step_reality(1.01)
	assert(not effect.closing and effect.depth == 0.0 and stack.first == -1)
	effect.free()
	pass


func preview_cues_can_be_isolated_and_stepped_without_advancing_the_script_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 800))
	var preview := preload("RecursiveRealityCollapsePreview.tscn").instantiate() as ColorRect
	view.add_child(preview)
	preview.audition(KEY_T)
	var effect: RecursiveRealityCollapse = preview.effect
	var script_frame: int = preview.script_frame
	assert(effect.stack.age == 1.5 and effect.tools.is_empty())
	assert(effect.stack.timeline.signals_in_flight.back().kind == Timeline.Kind.TURN)
	var moment := effect.stack.timeline.now
	for i in 20:
		preview.step_frame()
	assert(preview.paused and preview.script_frame == script_frame)
	assert(is_equal_approx(effect.stack.timeline.now - moment, 20.0 / 60.0))
	preview.audition(KEY_6)
	assert(effect.tools[preview.SESSION].size() == 3)
	preview.audition(KEY_C)
	assert(effect.closing and effect.tools.is_empty())
	preview.step_frame()
	assert(is_equal_approx(effect.closure, 1.0 / (60.0 * effect.COLLAPSE_SECONDS)))
	preview.replay()
	assert(effect.stack.timeline.now == 0.0 and not effect.visible and preview.calls.is_empty())
	view.free()
	pass



static func long_calls_can_return_from_deep_layers_without_a_long_wait_test() -> void:
	var timeline := Timeline.new(Mirrors.COUNT)
	var outbound := timeline.send(1, Timeline.Kind.COMMAND, 1.17)
	timeline.advance(12.0, Vector4.ZERO)
	assert(timeline.signals_in_flight.is_empty())
	timeline.finish(1, Timeline.Kind.COMMAND, outbound, false)
	timeline.advance(0.32, Vector4.ZERO)
	timeline.sample_plane(10, 14.0)
	timeline.sample_plane(0, 0.0)
	assert(timeline.tracks[10 * Timeline.TRACKS].x == -Timeline.Kind.COMMAND)
	assert(timeline.light[0] == Vector2.ZERO)
	timeline.advance(Timeline.MAX_RETURN_SECONDS, Vector4.ZERO)
	timeline.sample_plane(0, 0.0)
	assert(timeline.tracks[0].x == -Timeline.Kind.COMMAND)
	assert(is_equal_approx(timeline.tracks[0].z, outbound.angle))
	pass


func isolated_stalls_do_not_disable_detail_but_sustained_stalls_do_test() -> void:
	var effect := RecursiveRealityCollapse.new()
	effect.adapt_detail(0.65)
	assert(effect.detail == 1.0)
	effect.adapt_detail(1.0 / 60.0)
	assert(effect.stalled_frames == 0)
	for i in 14:
		effect.adapt_detail(0.25)
	assert(effect.detail == 0.0)
	for i in 120:
		effect.adapt_detail(1.0 / 60.0)
	assert(effect.detail < 0.5)
	for i in 480:
		effect.adapt_detail(1.0 / 60.0)
	assert(effect.detail == 1.0)
	effect.free()
	pass
