class_name LiquidMercuryTest

## Physical and rendering checks for the mercury pass. One isolated engine
## is advanced with real elapsed seconds, independently of the display rate.

const STEP := 1.0 / 60.0
const Preview := preload("res://agent/test/visual/liquid_frequency/LiquidFrequencyPreview.gd")
const PREVIEW_SCENE := preload("res://agent/test/visual/liquid_frequency/LiquidFrequencyPreview.tscn")


func sample_engine() -> LiquidFrequencyEngine:
	var engine := LiquidFrequencyEngine.new()
	engine.mode = LiquidFrequencyEngine.MODE_MERCURY_OCEAN
	engine.mode_w = PackedFloat32Array([0.0, 1.0, 0.0, 0.0])
	engine.update(0.0)
	return engine


func pull_and_rejoin_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	model.advance(engine)
	var bead := model.sites[0]
	var narrowest := 1.0
	var previous_throat := 1.0
	var maximum_gap := 0.0
	var detached_at := -1.0
	var touched_at := -1.0
	var release_normal := Vector3.ZERO
	var impact_normal := Vector3.ZERO
	var lowest := 1.0
	var highest := 0.0
	var recoiled := false
	var satellite := false
	for frame in 325:
		engine.update(STEP)
		model.advance(engine)
		match bead.phase:
			LiquidMercury.Phase.DRAW:
				assert(bead.throat <= previous_throat)
				previous_throat = bead.throat
				narrowest = minf(narrowest, bead.throat)
			LiquidMercury.Phase.FLIGHT:
				if detached_at < 0.0:
					detached_at = engine.time
					release_normal = bead.origin
					assert(bead.speed > 0.0 and bead.stretch > 1.2)
				assert(bead.origin == release_normal)
				recoiled = recoiled or bead.stretch < 0.94
				maximum_gap = maxf(maximum_gap, bead.height - bead.stretch * bead.radius)
				satellite = satellite or (model.satellite.w > 0.01 and bead.throat <= -0.99)
			LiquidMercury.Phase.MERGE:
				if touched_at < 0.0:
					touched_at = engine.time
					impact_normal = bead.origin
					assert(impact_normal.distance_to(release_normal) > 0.06)
					assert(bead.speed < 0.0)
				assert(bead.origin == impact_normal)
				lowest = minf(lowest, bead.pressure)
				highest = maxf(highest, bead.pressure)
	assert(narrowest < 0.12 and detached_at > 1.2)
	assert(maximum_gap > 0.35 and touched_at > detached_at + 0.75)
	assert(recoiled and satellite and lowest < -0.03 and highest > 0.01)
	assert(bead.phase == LiquidMercury.Phase.REST)
	pass


func mercury_frame_rate_test() -> void:
	var reference := PackedVector3Array()
	for hz: int in [120, 24, 30, 60, 144]:
		var engine := sample_engine()
		var model := LiquidMercury.new()
		model.advance(engine)
		for frame in (hz * 4):
			engine.update(1.0 / hz)
			model.advance(engine)
			if (frame + 1) % (hz / 6) != 0:
				continue
			var center := model.sites[0].center
			if hz == 120:
				reference.append(center)
			else:
				var index := (frame + 1) * 6 / hz - 1
				assert(center.distance_to(reference[index]) < 0.04)
	pass


func mercury_volume_and_balance_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	var largest := 0.0
	for frame in 420:
		if frame % 82 == 0:
			engine.signals.on_tool_start()
		if frame < 200 and frame % 5 == 0:
			engine.signals.on_stream("stream")
		engine.update(STEP)
		model.advance(engine)
		assert(model.center_offset.is_finite() and model.center_offset.length() < 0.18)
		assert(model.active_count > 0 and model.active_count <= LiquidMercury.COUNT)
		assert(model.radius_scale > 0.88 and model.radius_scale < 1.12)
		for i in model.active_count:
			var p := model.drops[i]
			var stretch := model.necks[i].x
			largest = maxf(largest, Vector3(p.x, p.y, p.z).length() + p.w * maxf(stretch, 1.0 / sqrt(stretch)))
			assert(p.is_finite() and model.necks[i].is_finite() and stretch > 0.6)
		if frame % 21 != 0:
			continue
		# An independent set of directions catches drift in the coarser
		# quadrature, including while mass is split between several beads.
		var volume := 0.0
		for j in 512:
			var y := (j + 0.5) / 256.0 - 1.0
			var a := 1.43 - j * 2.39996323
			var r := sqrt(1.0 - y * y)
			var distance := model.radial_profile(Vector3(r * cos(a), y, r * sin(a))) * model.radius_scale
			volume += distance * distance * distance
		assert(absf(volume / 512.0 + model.free_volume + model.bridge_volume - 1.0) < 0.012)
	assert(largest > 1.44 and largest < LiquidSculpture.BOUND_RADIUS)
	pass


## A short stroke can be withdrawn. A longer one pinches off cleanly.
## Crossing empty space and camera orbit input cannot initiate a stroke.
func outward_stroke_test() -> void:
	for scenario in 4:
		var engine := sample_engine()
		var model := LiquidMercury.new()
		var held_once := false
		var detached := false
		var index := -1
		engine.mouse.ray_o = Vector3(0.0, 0.0, 7.0)
		for frame in 370:
			var reach := 1.82 if scenario != 1 else 1.14
			if scenario != 2:
				reach *= smoothstep(0.0, 117.0, frame)
			var x := -reach / 7.0
			engine.mouse.ray_d = Vector3(x, 0.0, -sqrt(1.0 - x * x))
			engine.mouse.inside = frame < 148
			engine.mouse.last_move = engine.time
			engine.update(STEP)
			model.advance(engine, scenario != 3)
			if model.held != null:
				held_once = true
				index = model.sites.find(model.held)
			if index >= 0 and model.sites[index].phase == LiquidMercury.Phase.FLIGHT:
				detached = true
		assert(held_once == (scenario <= 1))
		assert(detached == (scenario == 0))
		assert(model.held == null and model.grip < 0.001)
		if index >= 0:
			assert(model.sites[index].phase == LiquidMercury.Phase.REST)
	pass


## A long quiet take covers several passes through the storage slots.
## Bound the spread of actual pinch times without prescribing a timeline.
func mercury_rhythm_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	var camera := Camera3D.new()
	var rig := LiquidFrequencyCamera.new()
	rig.configure(camera)
	var slope := tan(deg_to_rad(camera.fov * 0.5))
	var phases := PackedInt32Array()
	phases.resize(LiquidMercury.COUNT)
	var intervals := PackedFloat64Array()
	var last_release := -1.0
	var retreats := 0
	var shortest_return := INF
	var longest_return := 0.0
	for frame in 90 * 30:
		engine.update(1.0 / 30.0)
		rig.update(camera, engine, 1.0 / 30.0, Vector2(960.0, 960.0), false, true)
		model.advance(engine)
		var to_camera := camera.transform.basis.transposed() * engine.rot
		for i in LiquidMercury.COUNT:
			var drop := model.sites[i]
			if phases[i] == LiquidMercury.Phase.DRAW:
				if drop.phase == LiquidMercury.Phase.FLIGHT:
					if last_release >= 0.0:
						intervals.append(engine.time - last_release)
					last_release = engine.time
				elif drop.phase == LiquidMercury.Phase.MERGE:
					retreats += 1
			elif phases[i] == LiquidMercury.Phase.FLIGHT and drop.phase == LiquidMercury.Phase.MERGE:
				shortest_return = minf(shortest_return, 1.0 / drop.return_rate)
				longest_return = maxf(longest_return, 1.0 / drop.return_rate)
			phases[i] = drop.phase
			if drop.phase == LiquidMercury.Phase.REST or drop.height <= 0.0:
				continue
			# In a square gate, both axes are as tight as the short side
			# of a wide or tall frame. Include the entire stretched tip.
			var p := to_camera * (model.center_offset + drop.center)
			var reach := drop.radius * maxf(drop.stretch, 1.0 / sqrt(drop.stretch))
			var edge := maxf(absf(p.x), absf(p.y)) + reach * sqrt(1.0 + slope * slope)
			assert(edge < (rig.distance - p.z) * slope)
	camera.free()
	assert(intervals.size() > 22 and retreats > 0)
	intervals.sort()
	var tail := intervals.size() / 10
	assert(intervals[tail] < 1.75 and intervals[-tail - 1] > 2.95)
	assert(intervals[-1] < 8.0)
	assert(longest_return > 1.22 * shortest_return)
	pass


## Compare successive displacements in sculpture space. A clipped last
## step or an immediate switch to the bath velocity produces a one-frame
## kink even if the stored radial speeds look continuous.
func mercury_contact_velocity_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	model.advance(engine)
	var bead := model.sites[0]
	var previous := bead.center
	var velocity := Vector3.ZERO
	var transitions := 0
	for frame in 235:
		var phase := bead.phase
		engine.update(STEP)
		model.advance(engine)
		var motion := (bead.center - previous) / STEP
		if phase != bead.phase:
			assert(motion.distance_to(velocity) < 0.14)
			transitions += 1
		velocity = motion
		previous = bead.center
	assert(transitions == 2)
	pass


## A visit after a morph keeps the random stream moving. Only starting a
## fresh take with the same seed should reproduce the first crest.
func mercury_flow_seed_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	model.start_run(437)
	model.advance(engine)
	var first := model.sites[0].axis
	var size := model.sites[0].radius
	var duration := model.sites[0].duration
	for frame in 18:
		engine.update(STEP)
	model.advance(engine)
	assert(model.sites[0].axis.distance_to(first) > 0.01)
	model.start_run(437)
	engine = sample_engine()
	model.advance(engine)
	assert(model.sites[0].axis == first and model.sites[0].radius == size)
	assert(model.sites[0].duration == duration)
	model.start_run(818)
	model.advance(engine)
	assert(model.sites[0].axis.distance_to(first) > 0.01)
	pass


## Strength and position of the pressure front follow the same return
## time as the rendered wave. A light withdrawal leaves a much fainter rim.
func mercury_return_wave_test() -> void:
	var model := LiquidMercury.new()
	var bead := model.sites[0]
	bead.begin(Vector3.UP, 0.18, LiquidMercury.Phase.FLIGHT)
	model.land(bead, 1.0)
	bead.elapsed = 0.4
	var chord := 1.12 * bead.elapsed + 0.82 * bead.radius
	var front := Vector3.UP.rotated(Vector3.RIGHT, 2.0 * asin(0.5 * chord))
	var far := model.surface_head(Vector3.DOWN)
	var crest := model.surface_head(front) - far
	assert(crest > 0.06 and model.surface_head(Vector3.UP) - far < 0.01)
	bead.elapsed = 1.4
	assert(model.surface_head(front) - far < 0.01)
	bead.begin(Vector3.UP, 0.18, LiquidMercury.Phase.DRAW)
	model.land(bead, 0.22)
	bead.elapsed = 0.4
	assert(model.surface_head(front) - far < 0.3 * crest)
	model.pack_surfaces()
	assert(is_equal_approx(model.wave_strengths[0], 0.22))
	pass


func mercury_reentry_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	for i in 160:
		engine.update(STEP)
		model.advance(engine)
	assert(model.sites[0].phase == LiquidMercury.Phase.FLIGHT)
	for i in 120:
		engine.update(STEP)
	model.advance(engine)
	assert(model.active_count == 1 and model.sites[0].phase == LiquidMercury.Phase.DRAW)
	assert(model.free_volume == 0.0 and model.satellite.w == 0.0)
	var first_direction := model.sites[0].axis
	engine.seed_value += 1
	model.advance(engine)
	assert(model.sites[0].axis.distance_to(first_direction) > 0.1)
	assert(model.held == null and model.center_offset.is_finite())
	pass


## Read the actual silhouette along a side view of the changing bridge.
## This catches a broken neck, a bead that never detaches, or one left
## hovering just above the surface even when the CPU phases are correct.
func mercury_bridge_silhouette_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.size = Vector2i(512, 320)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(stage)
	var camera := Camera3D.new()
	camera.fov = LiquidFrequencyCamera.FOV
	stage.add_child(camera)
	var body := LiquidSculpture.new()
	body.build(LiquidFrequencyQuality.low())
	stage.add_child(body)
	var engine := sample_engine()
	var islands := PackedInt32Array()
	for frame in 246:
		engine.update(STEP)
		body.advance(engine, camera, stage.size.y)
		if frame not in [100, 138, 159, 205, 245]:
			continue
		var axis := engine.rot * body.mercury.sites[0].direction
		var side := axis.cross(Vector3.UP).normalized()
		var basis := Basis(axis, side.cross(axis), side)
		camera.transform = Transform3D(basis, side * 7.2 + engine.rot * body.mercury.center_offset)
		await RenderingServer.frame_post_draw
		var image := stage.get_texture().get_image()
		var count := 0
		var inside := false
		for x in range(256, 512):
			var solid := image.get_pixel(x, 160).a > 0.5
			if solid and not inside:
				count += 1
			inside = solid
		islands.append(count)
	stage.free()
	assert(islands[0] == 1 and islands[1] >= 2 and islands[2] == 2, str(islands))
	assert(islands[3] == 1 and islands[4] == 1, str(islands))
	pass


func landing_patch_and_slot_test() -> void:
	var engine := sample_engine()
	var model := LiquidMercury.new()
	model.advance(engine)
	var first := model.sites[0]
	assert(model.occupied(first.direction))
	assert(not model.occupied(-first.direction))
	# A previous stroke is still dissipating in the preferred slot.
	var index := (model.next_site + LiquidMercury.COUNT / 2) % LiquidMercury.COUNT
	var fading := model.sites[index]
	fading.begin(Vector3.UP, 0.14, LiquidMercury.Phase.MERGE)
	fading.height = -2.0 * fading.radius
	fading.elapsed = 0.9
	assert(model.vacant_site(index) != null and model.vacant_site(index) != fading)
	engine.mouse.ray_o = Vector3(0.0, 0.0, 7.0)
	engine.mouse.inside = true
	engine.mouse.strength = 1.0
	engine.mouse.last_move = engine.time
	model.sample_pointer(engine, true)
	assert(model.armed)
	engine.mouse.ray_d = Vector3(-0.16, 0.0, -1.0).normalized()
	model.sample_pointer(engine, true)
	assert(model.held != null and model.held != fading)
	assert(model.sites[0].phase == LiquidMercury.Phase.DRAW)
	pass


func chrome_pressure_lag_test() -> void:
	var body := LiquidSculpture.new()
	body.build(LiquidFrequencyQuality.low())
	var engine := LiquidFrequencyEngine.new()
	body.update_ribbons(engine)
	engine.signals.on_tool_start()
	var peak := 0.0
	var impulse_time := 0.0
	var pressure_peak := 0.0
	var peak_time := 0.0
	for frame in 120:
		engine.update(STEP)
		body.update_ribbons(engine)
		if engine.pressure > pressure_peak:
			pressure_peak = engine.pressure
			impulse_time = engine.time
		if body.ribbon_pressure > peak:
			peak = body.ribbon_pressure
			peak_time = engine.time
	assert(peak_time > impulse_time + 0.065)
	assert(peak > 0.35 and peak < 0.8)
	assert(absf(body.ribbon_pressure) < 0.001)
	body.free()
	pass


## A newly constructed overlay must fill the preview before the first
## stroke. Inject window coordinates so this also exercises ray projection.
func mercury_preview_controls_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var stage := SubViewport.new()
	stage.size = Vector2i(640, 360)
	stage.disable_3d = true
	await tree.process_frame
	tree.root.add_child(stage)
	var preview := PREVIEW_SCENE.instantiate() as Preview
	stage.add_child(preview)
	preview.set_process(false)
	for i in LiquidFrequency.PREWARM_FRAMES + 1:
		await tree.process_frame
	assert(preview.effect.size == Vector2(stage.size))
	assert(preview.effect.engine.mode_weight.y > 0.99)
	var picked_up := false
	for frame in 75:
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(320.0, 180.0) - Vector2(201.0, 0.0) * smoothstep(0.0, 64.0, frame)
		stage.push_input(motion, true)
		preview.advance_preview(STEP)
		picked_up = picked_up or preview.effect.sculpture.mercury.held != null
	assert(picked_up)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_M
	stage.push_input(key, true)
	for i in LiquidFrequency.PREWARM_FRAMES + 1:
		await tree.process_frame
	assert(preview.close_up and not preview.effect.is_processing_input())
	key.keycode = KEY_RIGHT
	stage.push_input(key, true)
	assert(preview.paused and is_equal_approx(preview.effect.engine.time, Preview.STEP))
	var camera := preview.effect.camera
	assert(camera.projection == Camera3D.PROJECTION_FRUSTUM)
	var width := camera.size
	stage.size = Vector2i(360, 640)
	await tree.process_frame
	assert(camera.size > width and is_equal_approx(preview.effect.engine.time, Preview.STEP))
	key.keycode = KEY_N
	stage.push_input(key, true)
	for i in LiquidFrequency.PREWARM_FRAMES + 1:
		await tree.process_frame
	preview.advance_preview(STEP)
	var fresh := preview.wide_seed
	var axis := preview.effect.sculpture.mercury.sites[0].axis
	assert(fresh != 0 and not preview.close_up and preview.effect.is_processing_input())
	key.keycode = KEY_R
	stage.push_input(key, true)
	for i in LiquidFrequency.PREWARM_FRAMES + 1:
		await tree.process_frame
	preview.advance_preview(STEP)
	assert(preview.effect.sculpture.mercury.run_seed == fresh)
	assert(preview.effect.sculpture.mercury.sites[0].axis == axis)
	stage.free()
	pass
