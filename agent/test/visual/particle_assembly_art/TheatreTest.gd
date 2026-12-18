extends RefCounted

const Art = preload("res://agent/views/visuals/particle_assembly_art/ParticleAssemblyArt.gd")
const Score = Art.Score
const Reel = Score.Reel
const Stage = Reel.Stage
const Performer = Stage.Performer
const Tapestry = Stage.Tapestry
const Ledges = Art.Lens.Ledges
const Sample = preload("preview/SampleRun.gd")
const Gallery = preload("preview/TheatreGallery.tscn")


## Test the entire step, not just the extremes of the jump.
func wire_contact_test() -> void:
	var body := Performer.new()
	var peak := 0.0
	for index in range(520):
		body.dance(index * 0.01)
		if body.phase <= Performer.CONTACT:
			assert(body.toes[0].distance_to(body.anchor) < 0.001)
			assert(body.toes[1].y < Performer.WIRE_Y + body.weight * 58.0)
		else:
			assert(body.toes[0].y < Performer.WIRE_Y + 0.01)
			assert(body.toes[1].y < Performer.WIRE_Y + 0.01)
		peak = maxf(peak, body.weight)
		assert(absf(body.anchor.y - Performer.WIRE_Y - body.weight * 58.0) < 0.001)
	assert(peak > 0.99)
	body.dance(0)
	var start := body.hip
	body.dance(Performer.CYCLE - 0.0001)
	assert(start.distance_to(body.hip) < 0.1)
	pass


func articulated_lengths_test() -> void:
	var body := Performer.new()
	for move: Performer.Move in Performer.Move.values():
		for frame in range(157):
			body.pose(move, frame / 30.0)
			assert(absf(body.shoulder.distance_to(body.hip) - 101.0) < 0.002)
			for leg in range(2):
				assert(absf(body.hip.distance_to(body.knees[leg]) - Performer.THIGH) < 0.003)
				assert(absf(body.knees[leg].distance_to(body.ankles[leg]) - Performer.CALF) < 0.003, str([move, frame, leg]))
				assert(absf(body.ankles[leg].distance_to(body.toes[leg]) - Performer.FOOT) < 0.003)
				assert(absf(body.arm_root(leg).distance_to(body.elbows[leg]) - Performer.ARM) < 0.003)
				assert(absf(body.elbows[leg].distance_to(body.wrists[leg]) - Performer.FOREARM) < 0.003)
				assert(absf(body.wrists[leg].distance_to(body.palms[leg]) - 11.5) < 0.003)
	pass


func momentum_test() -> void:
	var rig := Performer.new()
	rig.pose(Performer.Move.BOW, Reel.RELEASE)
	var release := rig.anchor
	assert(absf(release.x - rig.palms[0].x) < 0.01)
	rig.pose(Performer.Move.BOW, Reel.RELEASE + 0.1)
	assert(absf(rig.anchor.x - release.x - 69.3) < 0.01)
	assert(absf(rig.anchor.y - release.y) < 1.5)
	rig.pose(Performer.Move.DRIFT, 1.53)
	var cube := rig.anchor
	var hip := rig.hip
	rig.pose(Performer.Move.DRIFT, 1.531)
	assert(cube.distance_to(rig.anchor) < 0.14)
	rig.pose(Performer.Move.DRIFT, 2.53)
	assert(rig.anchor.x > cube.x and rig.hip.x < hip.x)
	rig.pose(Performer.Move.SWORD, 2.2)
	var cut := rig.trail[0]
	var earlier := rig.trail[4]
	assert(cut.distance_to(earlier) > 50.0)
	rig.pose(Performer.Move.SWORD, 2.2 - 4 * 0.047)
	assert(earlier.distance_to(rig.trail[0]) < 0.001)
	pass


func loom_history_and_retry_test() -> void:
	var record := Tapestry.new()
	record.reset()
	for i in range(317):
		record.stream(true)
	assert(record.picks.size() == 2)
	record.begin("A/1", 100, Tapestry.Dye.WRITE)
	record.begin("B/1", 200, Tapestry.Dye.READ)
	record.begin("B/1", 200, Tapestry.Dye.READ)
	record.advance(0.73)
	record.sample()
	assert(record.shuttle_count == 2 and record.picks.size() == 4)
	var failed := record.active["A/1"]
	var concurrent := record.active["B/1"]
	record.resolve("A/1", true)
	record.advance(0.53)
	record.sample()
	assert(record.history[1].y > 0.1 and record.history[1].y < 0.9)
	assert(record.history[1].z < 0.0 and record.history[0].z == 0.0)
	assert(concurrent.state == Tapestry.State.RUNNING)
	record.advance(0.6)
	assert(failed.coverage(record.clock) == 0.0 and concurrent.coverage(record.clock) == 1.0)
	record.begin("A/2", 100, Tapestry.Dye.WRITE)
	assert(record.active["A/2"] == failed and record.picks.size() == 4)
	record.resolve("A/2", false)
	record.advance(0.25)
	assert(failed.coverage(record.clock) > 0.0 and failed.coverage(record.clock) < 1.0)
	record.advance(0.56)
	assert(failed.repaired and failed.coverage(record.clock) == 1.0)
	record.detach("B/1")
	assert(not record.picks.has(concurrent) and record.active.is_empty())
	record.finish(true)
	assert(record.picks[0].kind == Tapestry.Dye.FINISH)
	pass


func bounded_record_test() -> void:
	var tape := Tapestry.new()
	tape.reset()
	tape.begin("slow", 81, Tapestry.Dye.READ)
	for i in range(200):
		tape.begin(str(i), 82, Tapestry.Dye.TOOL)
		tape.resolve(str(i), false)
	assert(tape.picks.size() == Tapestry.DEPTH and tape.picks.has(tape.active["slow"]))
	for i in range(10):
		tape.begin(str(i), 83, Tapestry.Dye.WRITE)
	tape.sample()
	assert(tape.shuttle_count == Tapestry.LOOMS)
	var sig := tape.signature
	tape.reset()
	tape.stream(false)
	assert(tape.signature != sig and tape.active.is_empty() and not tape.finished)
	assert(tape.picks.size() == 2)
	pass


func parallel_overflow_test() -> void:
	var tape := Tapestry.new()
	tape.reset()
	var count := Tapestry.DEPTH * 3
	for i in range(count):
		tape.begin(str(i), i, Tapestry.Dye.TOOL)
	assert(tape.active.size() == count)
	for i in range(Tapestry.DEPTH):
		assert(tape.picks[i] == tape.active[str(count - i - 1)])
	for i in range(count):
		tape.resolve(str(i), false)
	tape.sample()
	assert(tape.active.is_empty() and tape.shuttle_count == 0)
	pass


func new_overlay_variety_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var previous := Score.recent_openings.duplicate()
	Score.recent_openings.clear()
	var stage := Control.new()
	tree.current_scene.add_child(stage)
	var picked: Array[int] = []
	for n in range(5):
		var score := Score.new()
		score.reel.stage.canvas = stage
		score.reset(241)
		score.stream(true)
		score.advance(6.0)
		score.offer(0)
		assert(not picked.has(score.current))
		picked.append(score.current)
		score.advance(1.0)
	assert(picked[0] == Reel.Act.THREAD)
	assert(Score.recent_openings.size() == 4)
	Score.recent_openings.assign(previous)
	stage.free()
	pass


func score_timing_and_variety_test() -> void:
	var score := Score.new()
	score.reset(81)
	score.stream(true)
	score.offer(0)
	assert(score.current == Score.REST)
	score.advance(6.0)
	score.offer(0)
	assert(score.current == Reel.Act.THREAD)
	score.advance(0.89)
	assert(score.amount == 1.0)
	score.start_tool("P/1", 3, Tapestry.Dye.READ)
	score.advance(0.33)
	assert(score.current == Score.REST)
	score.start_tool("P/2", 4, Tapestry.Dye.SEARCH)
	score.advance(1.22)
	score.offer(2)
	assert(score.current == Reel.Act.BROCADE)
	score.end(false)
	score.advance(0.5)
	assert(score.current == Score.REST and score.record.active.is_empty())
	score.reset(196)
	var seen: Array[int] = []
	for i in range(Score.REPERTOIRE.size()):
		score.advance(8.0)
		score.offer(0)
		assert(score.current != Score.REST and not seen.has(score.current))
		seen.append(score.current)
		score.advance(Reel.duration(score.current) + 0.03)
	assert(score.remaining.is_empty())
	pass


func interruption_strength_test() -> void:
	for instant: float in [0.12, 0.29, 0.51, 0.95]:
		var score := Score.new()
		score.reset(41)
		score.play(Reel.Act.THREAD)
		score.advance(instant)
		var strength := score.amount
		score.reel.track = Vector2(599.0, 419.0)
		score.interrupt()
		score.advance(0.0)
		assert(score.amount == strength)
		if strength > 0.5:
			assert(score.focus_point() == score.reel.track)
		for i in range(21):
			score.advance(0.016)
			assert(score.amount <= strength)
			strength = score.amount
		assert(score.current == Score.REST)
	pass


func handoff_positions_test() -> void:
	var art := Art.new()
	var reel := Reel.new()
	var record := Tapestry.new()
	record.reset()
	record.sample()
	reel.stage.mount(art, art.make_batch(1), art.make_batch(1))
	var glint := Reel.TAUT + 0.26 * (Reel.duration(Reel.Act.THREAD) - Reel.TAUT)
	for at: float in [Reel.DROP, Reel.SPLASH, Reel.CATCH, Reel.THROW, Reel.LOOM, Reel.TAUT, glint]:
		reel.draw(Reel.Act.THREAD, at - 0.0001, record)
		var from := reel.track
		reel.draw(Reel.Act.THREAD, at + 0.0001, record)
		assert(from.distance_to(reel.track) < 0.16, str([at, from, reel.track]))
	reel.draw(Reel.Act.THREAD, Reel.SPLASH - 0.0001, record)
	assert(reel.track.distance_to(Vector2(600, 482)) < 0.12)
	reel.draw(Reel.Act.ARROW_INK, Reel.RELEASE - 0.0001, record)
	var nock := reel.track
	reel.draw(Reel.Act.ARROW_INK, Reel.RELEASE + 0.0001, record)
	assert(nock.distance_to(reel.track) < 0.15)
	assert(Reel.slow_time(2.5, 1.5, 1.0, 0.5) == 2.0)
	art.free()
	pass


func boundary_collision_test() -> void:
	var contacts := Ledges.new()
	contacts.begin_layout(Rect2(0, 0, 960, 640))
	contacts.input = Rect2(0, 560, 960, 80)
	contacts.add_card(1, Rect2(50, 200, 824, 105), 18.0, false)
	contacts.end_layout()
	assert(contacts.safe.end.y == 560.0)
	var surface := contacts.cards[0]
	assert(Ledges.surface(surface, 52) > Ledges.surface(surface, 96) + 6.0)
	var bead := contacts.grains[0]
	bead.position = Vector2(520, 183)
	bead.velocity = Vector2(9, 96)
	bead.life = 4.0
	var bounced := false
	for frame in range(100):
		contacts.integrate(bead, 1.0 / 90.0, 0.0)
		assert(bead.position.y <= Ledges.surface(surface, bead.position.x) + 0.01)
		if bead.velocity.y < 0.0:
			bounced = true
	assert(bounced and bead.supported == 1)
	contacts.begin_layout(Rect2(0, 0, 800, 580))
	contacts.add_card(1, Rect2(200, 168, 510, 112), 18.0, false)
	contacts.end_layout()
	assert(bead.velocity.y < 0.0 and bead.position.y < 170.0)
	contacts.noticed = true
	contacts.begin_layout(Rect2(0, 0, 800, 580))
	for i in range(16):
		contacts.add_card(100 + i, Rect2(10, 12 + 28 * i, 640, 25), 7.0, true)
	contacts.end_layout()
	assert(contacts.cards.size() == Ledges.MAX_CARDS and contacts.cards.back().code)
	assert(contacts.cards.back().impulse > 0.9 and contacts.next == 9)
	pass


func timing_changes_the_stitch_test() -> void:
	var record := Tapestry.new()
	var patterns: Array[int] = []
	var signatures: Array[int] = []
	for elapsed: float in [0.33, 6.7, 0.33]:
		record.reset()
		record.begin("work", 123, Tapestry.Dye.READ)
		record.advance(elapsed)
		record.resolve("work", false)
		patterns.append(record.picks[0].pattern)
		signatures.append(record.signature)
	assert(patterns[0] != patterns[1] and patterns[0] == patterns[2])
	assert(signatures[0] != signatures[1] and signatures[0] == signatures[2])
	pass


func message_span_test() -> void:
	var ledges := Ledges.new()
	var span := ledges.crossing
	for clearance: float in [43.0, 148.0, 241.0]:
		ledges.begin_layout(Rect2(0, 0, 1110, 620))
		ledges.add_card(1, Rect2(86, 197, 913, 77), 11.0, false)
		ledges.add_card(2, Rect2(63, 274 + clearance, 923, 103), 12.0, true)
		ledges.end_layout()
		if clearance < 78.0:
			assert(span.index == -1)
			continue
		assert(span.index == 0)
		var previous := Vector2.ZERO
		for i in range(199):
			span.step(i / 40.0, 1.0)
			if span.body.phase < Performer.CONTACT:
				assert(span.contact.x > 0.0 and span.contact.x < 1.0)
				var deflection := span.body.weight * 58.0 * span.scale
				assert(absf(span.contact.y - deflection) < 0.001)
				assert(span.foot.y < 274.0 + clearance + 4.0)
			if i > 0:
				assert(span.foot.distance_to(previous) < 9.0)
			previous = span.foot
	ledges.grains[0].life = 1.5
	ledges.begin_layout(Rect2(0, 0, 700, 238))
	ledges.end_layout()
	assert(ledges.grains[0].life == 0.0 and span.index == -1)
	pass


func chat_frame_respects_input_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var art := Art.new()
	art.size = Vector2(1100, 660)
	tree.current_scene.add_child(art)
	art.set_visual_visible(true, false)
	art.set_process(false)
	if art.lens == null:
		art.lens = Art.Lens.new()
		art.lens.mount(art)
	var bar := CodeEdit.new()
	tree.current_scene.add_child(bar)
	art.lens.input_bar = bar
	for top: float in [535.0, 390.0, 90.0, 0.0]:
		bar.position = Vector2(0, top)
		bar.size = Vector2(1100, 660 - top)
		art.lens.refresh(art)
		assert(art.framing().end.y == top)
		assert(art.has_drawing_space() == (top >= 120.0))
		assert(art.lens.regions.get_pixel(128, 138).r > 0.99)
		assert(art.lens.ledges.cards.is_empty())
		if top > 120.0:
			assert(absf(art.camera_center().y - top * 0.5) < 0.01)
	bar.hide()
	art.lens.invalidate()
	art.lens.refresh(art)
	assert(art.framing().size == art.size)
	bar.free()
	art.queue_free()
	await tree.process_frame
	pass


func projection_to_workshop_test() -> void:
	var art := Art.new()
	art.size = Vector2(960, 540)
	art.setup_shader_field()
	art.build_particles()
	art.on_agent_start(44)
	art.on_turn_start(44)
	for frame in range(36):
		art._process(0.05)
	art.on_message_update(44, "A", OpenAiClient.STREAM_KIND_CONTENT)
	for frame in range(201):
		art._process(0.05)
		if art.score.current == Reel.Act.TIMEPIECE:
			break
	assert(art.score.current == Reel.Act.TIMEPIECE)
	assert(art.target_form == Art.Form.DNA)
	assert(not art.score.remaining.has(Reel.Act.TIMEPIECE))
	art.on_agent_end(44, "")
	art._process(0.33)
	assert(art.score.current == Score.REST)
	art.free()
	pass


func loom_branch_and_iris_test() -> void:
	var score := Score.new()
	score.reset(17)
	score.play(Reel.Act.THREAD)
	score.advance(Reel.LOOM + 1.25)
	var shuttle := Reel.shuttle_point(score.time - Reel.LOOM)
	score.start_tool("17/edit", 56, Tapestry.Dye.WRITE)
	assert(score.current == Reel.Act.LIBRARY and not score.closing)
	var after := Reel.shuttle_point(score.time - Reel.LOOM - Reel.OVERTURE)
	assert(after.distance_to(shuttle) < 0.005)
	score.end_tool("17/edit", true)
	assert(not score.closing and score.record.picks[0].state == Tapestry.State.PULL)
	score.advance(4.1)
	assert(not score.in_loom())
	score.start_tool("17/retry", 56, Tapestry.Dye.WRITE)
	assert(score.closing)
	score.advance(0.4)
	assert(score.current == Score.REST)
	var art := Art.new()
	var reel := score.reel
	reel.stage.mount(art, art.make_batch(1), art.make_batch(1))
	var roll := Reel.OVERTURE + Reel.TAUT
	for boundary: float in [Reel.OVERTURE, roll, roll + Reel.WIND]:
		reel.draw(Reel.Act.LIBRARY, boundary - 0.0001, score.record)
		var start := reel.track
		reel.draw(Reel.Act.LIBRARY, boundary + 0.0001, score.record)
		assert(start.distance_to(reel.track) < 0.15, str([boundary, start, reel.track]))
	reel.draw(Reel.Act.LIBRARY, roll + Reel.WIND, score.record)
	assert(reel.track.distance_to(Vector2(600, 542)) < 0.01)
	art.free()
	pass


func preview_seek_test() -> void:
	var demo := Sample.new()
	demo.seek(4.09)
	demo.record.sample()
	var pattern := demo.record.history.duplicate()
	assert(demo.record.shuttle_count == 1)
	demo.seek(5.83)
	assert(demo.record.finished)
	demo.seek(0.79)
	demo.record.sample()
	assert(demo.record.shuttle_count == 2 and not demo.record.finished)
	demo.seek(4.09)
	demo.record.sample()
	assert(demo.record.history == pattern)
	pass


func gallery_transport_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var gallery := Gallery.instantiate()
	var original := ThemeColor.current_theme
	tree.current_scene.add_child(gallery)
	gallery.set_process(false)
	assert(gallery.TITLES.size() == Reel.Act.size())
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_F
	gallery._input(key)
	assert(gallery.selected == Reel.Act.LIBRARY)
	key.keycode = KEY_PERIOD
	gallery._input(key)
	assert(gallery.paused and is_equal_approx(gallery.cursor, 1.0 / 60.0))
	key.keycode = KEY_COMMA
	gallery._input(key)
	assert(gallery.cursor == 0.0)
	var bar: Rect2 = gallery.rail()
	gallery.seek_at(bar.get_center().x)
	assert(is_equal_approx(gallery.cursor, Reel.duration(Reel.Act.LIBRARY) * 0.5))
	key.keycode = KEY_T
	gallery._input(key)
	assert(ThemeColor.current_theme != original)
	gallery.queue_free()
	await tree.process_frame
	assert(ThemeColor.current_theme == original)
	pass


func live_events_and_restart_test() -> void:
	var art := Art.new()
	art.size = Vector2(960, 540)
	art.setup_shader_field()
	art.build_particles()
	art.on_agent_start(971)
	art.on_turn_start(971)
	art.director.rng.seed = 181
	for i in range(600):
		art._process(0.05)
		if art.score.current == Reel.Act.THREAD:
			break
	assert(art.score.current == Reel.Act.THREAD)
	art._process(0.85)
	assert(not art.cloud.visible)
	art.on_tool_execution_start(971, "dup", "edit", {})
	art.on_tool_execution_start(972, "dup", "read", {})
	var record := art.score.record
	assert(record.active.size() == 2)
	assert(record.active["971/dup"].kind == Score.Dye.WRITE)
	assert(record.active["972/dup"].kind == Score.Dye.READ)
	art._process(0.34)
	assert(art.cloud.visible)
	for frame in range(91):
		art._process(0.05)
		if art.score.current == Reel.Act.BROCADE:
			break
	assert(art.score.current == Reel.Act.BROCADE)
	art.on_session_detached(972)
	assert(record.active.size() == 1 and record.active.has("971/dup"))
	var pick := record.active["971/dup"]
	art.on_tool_execution_end(971, "dup", "edit", AgentToolResult.error("failed"))
	assert(pick.state == Tapestry.State.PULL)
	art.on_tool_execution_start(971, "retry", "edit", {})
	assert(record.active["971/retry"] == pick)
	art.on_tool_execution_end(971, "retry", "edit", AgentToolResult.new())
	assert(pick.state == Tapestry.State.MEND)
	art.on_agent_end(971, "Stop.")
	art._process(0.4)
	assert(art.score.current == Score.REST and record.finished)
	art.on_agent_start(973)
	assert(not record.finished and record.picks.size() == 1 and art.score.amount == 0.0)
	assert(art.target_form == Art.Form.WORDMARK)
	art.free()
	pass


## Read back the isolated pre-composite image with the backdrop and existing
## cloud hidden. Each material must supply visible pixels on both GPU paths.
func theatre_renderer_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	var art := Art.new()
	art.size = Vector2(768, 432)
	tree.current_scene.add_child(art)
	art.set_visual_visible(true, false)
	art.set_process(false)
	var timeout := Time.get_ticks_msec() + 5000
	while art.preparing and Time.get_ticks_msec() < timeout:
		await tree.process_frame
	assert(not art.preparing)
	var times := [8.38, 3.34, 6.18, 3.91, 2.28, 2.34, 2.2, 2.31, 4.54, 2.41, 2.01, 2.44, 2.45, 4.03, 4.93, 4.72, 5.19, 4.14, 4.63, 5.71, 1.03, 7.53, 24.1]
	assert(times.size() == Reel.LENGTHS.size() and times.size() == Reel.Act.size())
	var demo := Sample.new()
	art.score.record = demo.record
	for i in range(times.size()):
		art.set_quality(Art.Quality.Tier.ECO if i % 2 == 0 else Art.Quality.Tier.HIGH)
		demo.seek(times[i])
		art.score.seek(i, times[i])
		art.update_shader_field()
		art.field.hide()
		await RenderingServer.frame_post_draw
		assert(not art.cloud.visible and art.lens.composite.visible)
		var display := art.lens.viewport.get_texture().get_image()
		assert(not display.is_empty())
		var painted := display.get_used_rect().size
		assert(painted.x > 21 and painted.y > 21, str([i, painted]))
		assert(art.score.reel.stage.mesh.visible_instance_count == Stage.COUNTS[art.quality.tier])
	art.queue_free()
	await tree.process_frame
	pass
