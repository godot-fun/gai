class_name Murmuration
extends VisualEffect

## A rolling flock above the chat. The distant birds and the individually
## steered swifts share a flight path, with three close passes in front.

const Trail := preload("res://agent/views/visuals/murmuration/MurmurationTrail.gd")
const Flight := preload("res://agent/views/visuals/murmuration/MurmurationFlight.gd")
const Roosts := preload("res://agent/views/visuals/murmuration/MurmurationRoosts.gd")
const Atlas := preload("res://agent/views/visuals/murmuration/MurmurationAtlas.gd")
const Sculpt := preload("res://agent/views/visuals/murmuration/MurmurationSwiftMesh.gd")
const Passage := preload("res://agent/views/visuals/murmuration/MurmurationPassage.gd")
const FlockSky := preload("res://agent/views/visuals/murmuration/MurmurationSky.gd")
const BIRD_SHADER := preload("res://agent/views/visuals/murmuration/MurmurationBird.gdshader")
const FLOCK_SHADER := preload("res://agent/views/visuals/murmuration/MurmurationFlock.gdshader")
const FLOCK_SIZE := 131072
const START_BIRDS := 54
const MAX_BIRDS := 128
const NEIGHBOR_RADIUS := 66.0
const SEPARATION_RADIUS := 27.0
const MIN_SPEED := 55.0
const CRUISE_SPEED := 230.0
const STREAM_SPEED := 440.0
const MAX_TURN_RATE := TAU
const COHESION_WEIGHT := 0.74
const HATCH_COST := 0.022
const MAX_HAWKS := 4
const WIND_SAMPLES := 12
const RELEASE_SECONDS := 1.55
const EXIT_SECONDS := 1.5

var flight := Flight.new()
var positions := PackedVector2Array()
var velocities := PackedVector2Array()
var next_velocities := PackedVector2Array()
var tags := PackedFloat32Array()
var depths := PackedFloat32Array()
var distances := PackedFloat32Array()
var banks := PackedFloat32Array()
var lanes := PackedVector3Array()
var grid_heads := PackedInt32Array()
var grid_next := PackedInt32Array()
var grid_columns := 1
var grid_rows := 1
var cell_size := NEIGHBOR_RADIUS
var rng := RandomNumberGenerator.new()

## Keys include the session because concurrent tool calls can share an ID.
var roosts: Dictionary[String, Vector2] = {}
var satellites := Roosts.new()
var primary := Vector2.ZERO
var secondary := Vector2.ZERO
## Normalized position, strength and age in seconds.
var hawks := PackedVector4Array()
var pulses := PackedVector4Array()
var running := false
var leaving := false
var completed := false
var exit_time := 0.0
var reasoning := false
var stream_heat := 0.0
var hatch_charge := 0.0
var extent := Vector2.ZERO
var population := 0.0
var pointer := Vector2.ZERO
var pointer_primed := false
var breeze := Vector3.ZERO
var wind_path := Trail.new(WIND_SAMPLES, 1.0 / 22.0)
var wind := PackedVector4Array()

var bird_instances: MultiMeshInstance2D
var sky: FlockSky
var passage: Passage
var atlas: Atlas
var bird_multimesh: MultiMesh
var flock_instances: MultiMeshInstance2D
var bird_material := ShaderMaterial.new()
var flock_material := ShaderMaterial.new()
var flight_texture: ImageTexture
var suspended := false


func _ready() -> void:
	super._ready()
	create_bird_renderer()
	visibility_changed.connect(on_visibility_changed)
	pass


## VisualControl retains the last hidden effect until the next session. Return
## the oversampled targets to the driver when our own fade completes. Hiding
## a parent temporarily, or interrupting a departure, keeps the stages intact.
func on_visibility_changed() -> void:
	if not visible and not suspended:
		suspended = true
		var idle := Vector2i(2, 2)
		sky.view.size = idle
		sky.sun.size = idle
		atlas.size = idle
		for swift in passage.swifts:
			swift.stage.size = idle
			swift.sunlight.size = idle
	elif visible and suspended:
		suspended = false
		on_resized()
	pass


func create_bird_renderer() -> void:
	# On first use, build the feather geometry while the renderer prepares
	# the flock shaders and instance buffer. Only the main thread touches the GPU.
	var sculpt := Sculpt.new()
	var task := -1
	if Sculpt.shared == null:
		task = WorkerThreadPool.add_task(sculpt.carve, true, "Murmuration feathers")
	flight_texture = ImageTexture.create_from_image(flight.records)
	flock_material.shader = FLOCK_SHADER
	bird_material.shader = BIRD_SHADER
	flock_instances = make_layer("DistantFlock", FLOCK_SIZE, flock_material, false)
	sky = FlockSky.new()
	sky.setup(flock_instances)
	add_child(sky)
	bird_instances = make_layer("BirdInstances", MAX_BIRDS, bird_material, true)
	add_child(bird_instances)
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
	sculpt.build()
	passage = Passage.new()
	add_child(passage)
	atlas = Atlas.new()
	atlas.setup(MAX_BIRDS, Sculpt.companion)
	bird_instances.add_child(atlas)
	bird_material.set_shader_parameter("birds", atlas.get_texture())
	bird_material.set_shader_parameter("grid", Vector2(atlas.grid))
	for surface: ShaderMaterial in [flock_material, sky.caster]:
		surface.set_shader_parameter("layer_size", FLOCK_SIZE / 2)
		surface.set_shader_parameter("flight", flight_texture)
		surface.set_shader_parameter("rest_map", Sculpt.rest_map)
		surface.set_shader_parameter("grid_map", Sculpt.grid_map)
	bird_multimesh = bird_instances.multimesh
	pulses.resize(MAX_HAWKS)
	wind.resize(WIND_SAMPLES)
	sync_palette()
	on_resized()
	pass


func make_layer(layer_name: String, count: int, shader_material: ShaderMaterial, individual: bool) -> MultiMeshInstance2D:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.use_colors = individual
	mesh.use_custom_data = individual
	mesh.mesh = QuadMesh.new()
	mesh.instance_count = count
	mesh.visible_instance_count = 0
	if not individual:
		# Positions come from the flight texture. Keep the instance transforms
		# at identity so the canvas still applies the parent control's transform.
		var transforms := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
		while transforms.size() < count * 8:
			transforms.append_array(transforms.slice(0, mini(transforms.size(), count * 8 - transforms.size())))
		mesh.buffer = transforms
	var layer := MultiMeshInstance2D.new()
	layer.name = layer_name
	layer.multimesh = mesh
	layer.material = shader_material
	return layer


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var base := ThemeColor.accent_theme_color()
	var dark := ThemeColor.is_dark_theme()
	if sky != null:
		sky.light.set_shader_parameter("ink", not dark)
	var shade := VisualColor.appearance_color(base, 0.157, 0.82, 0.88)
	var teal := VisualColor.appearance_color(base, 0.018, 0.79, 0.97)
	if passage != null:
		passage.palette(teal, shade, dark)
	var pearl := VisualColor.appearance_color(base, -0.027, 0.24, 0.68)
	var sun := VisualColor.appearance_color(Color("ffbd73"), -0.015, 0.95, 1.34)
	bird_material.set_shader_parameter("ink", not dark)
	var surfaces: Array[ShaderMaterial] = [flock_material]
	if sky != null:
		surfaces.append(sky.wake.threads)
		surfaces.append(sky.draft.threads)
		surfaces.append(atlas.paint)
	for mat: ShaderMaterial in surfaces:
		mat.set_shader_parameter("ink", not dark)
		mat.set_shader_parameter("shadow_color", shade.lightened(0.24) if dark else shade.darkened(0.39))
		mat.set_shader_parameter("plume_color", teal.lightened(0.165) if dark else teal.darkened(0.22))
		mat.set_shader_parameter("pearl_color", pearl.lightened(0.62) if dark else pearl.darkened(0.61))
		mat.set_shader_parameter("sun_color", sun.lightened(0.17) if dark else sun.darkened(0.10))
	pass


func view_size() -> Vector2:
	return size if size.x > 1.0 and size.y > 1.0 else Vector2(1280.0, 720.0)


## Preserve progress, lanes and roosts during a resize. Do not differentiate a
## window resize as if it were an enormous acceleration of the flock.
func on_resized() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	if extent != size and extent != Vector2.ZERO:
		var ratio := size / extent
		for i in positions.size():
			positions[i] *= ratio
			velocities[i] *= ratio
		flight.anchor *= ratio
		flight.split *= ratio
	pointer_primed = false
	breeze = Vector3.ZERO
	wind_path.reset()
	extent = size
	flight.layout(extent)
	if flock_instances != null and not suspended:
		flock_instances.multimesh.custom_aabb = AABB(Vector3.ZERO, Vector3(extent.x, extent.y, 1.0))
		sky.layout(extent, minf(flight.sky.x, flight.sky.y), flight.top)
		passage.layout(minf(flight.sky.x, flight.sky.y))
		atlas.layout(minf(flight.sky.x, flight.sky.y))
		flock_material.set_shader_parameter("pixel_ratio", sky.pixel_ratio)
	if running or leaving:
		flight.sample(0.0)
		update_bird_renderer()
	pass


func on_agent_start(session_id: int) -> void:
	positions.clear()
	velocities.clear()
	tags.clear()
	depths.clear()
	distances.clear()
	banks.clear()
	lanes.clear()
	roosts.clear()
	satellites.reset()
	hawks.clear()
	refresh_roosts()
	running = true
	leaving = false
	completed = false
	reasoning = false
	exit_time = 0.0
	stream_heat = 0.0
	hatch_charge = 0.0
	population = 0.0
	pointer_primed = false
	breeze = Vector3.ZERO
	wind_path.reset()
	extent = view_size()
	flight.reset(extent, session_id)
	if sky != null:
		sky.wake.reset()
		sky.draft.reset()
	for i in START_BIRDS:
		hatch(Vector2.ZERO, Vector2.ZERO, (i + rng.randf()) / START_BIRDS)
		var point := flight.location(flight.points, tags[i], lanes[i])
		var speed := flight.location(flight.speeds, tags[i], lanes[i])
		positions[i] = Vector2(point.x, point.y)
		distances[i] = point.z
		velocities[i] = Vector2(speed.x, speed.y).normalized() * CRUISE_SPEED * flight.scale
	update_bird_renderer()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	begin_departure(error_message)
	if not is_inside_tree():
		return
	var start := Time.get_ticks_msec()
	while leaving and exit_time < EXIT_SECONDS and Time.get_ticks_msec() - start < EXIT_SECONDS * 1000.0:
		await get_tree().process_frame
	pass


func begin_departure(error_message: String) -> void:
	running = false
	leaving = true
	completed = StringUtils.is_blank(error_message)
	exit_time = 0.0
	roosts.clear()
	refresh_roosts()
	if not completed and not is_user_stop(error_message):
		scare(view_size() * 0.5, true)
	pass


func on_turn_start(_session_id: int) -> void:
	reasoning = false
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or not running:
		return
	reasoning = stream_kind == OpenAiClient.STREAM_KIND_REASONING
	var energy := SimulationEffect.stream_energy_for_length(chunk.length())
	hatch_charge = minf(hatch_charge + energy, HATCH_COST * MAX_BIRDS)
	if not reasoning:
		stream_heat = minf(stream_heat + energy * 8.0, 1.0)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	roosts["%d/%s" % [session_id, tool_call_id]] = SimulationEffect.tool_anchor(tool_name)
	refresh_roosts()
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	if not roosts.erase("%d/%s" % [session_id, tool_call_id]):
		return
	refresh_roosts()
	scare(SimulationEffect.tool_anchor(tool_name) * view_size(), result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	var prefix := "%d/" % session_id
	for key: String in roosts.keys():
		if key.begins_with(prefix):
			roosts.erase(key)
	refresh_roosts()
	pass


## A smaller branch peels off toward the most distant concurrent tool.
func refresh_roosts() -> void:
	var sites := roosts.values()
	primary = Vector2.ZERO if sites.is_empty() else sites[0]
	secondary = primary
	for anchor: Vector2 in sites:
		if primary.distance_squared_to(anchor) > primary.distance_squared_to(secondary):
			secondary = anchor
	satellites.assign(sites, primary, secondary)
	pass


func scare(point: Vector2, failed: bool) -> void:
	if hawks.size() == MAX_HAWKS:
		hawks.remove_at(0)
	var uv := point / view_size()
	hawks.append(Vector4(uv.x, uv.y, 1.0 if failed else 0.45, 0.0))
	pass


func hatch(pos: Vector2, velocity: Vector2, tag: float) -> bool:
	if positions.size() >= MAX_BIRDS:
		return false
	positions.append(pos)
	velocities.append(velocity)
	tags.append(tag)
	depths.append(rng.randf())
	distances.append(0.0)
	banks.append(0.0)
	lanes.append(Vector3(rng.randf_range(-1.42, 1.42), rng.randf_range(-0.87, 0.87), 1.0 if rng.randf() < 0.25 else 0.0))
	return true


func hatch_from_edge() -> void:
	var y := flight.top + rng.randf_range(0.14, 0.88) * flight.sky.y
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	# Stagger arrivals even when an entire answer is delivered in one chunk.
	var margin := rng.randf_range(48.0, 112.0) * flight.scale
	var pos := Vector2(-margin if side > 0.0 else extent.x + margin, y)
	var heading := Vector2(side, rng.randf_range(-0.31, 0.31)).normalized()
	hatch(pos, heading * CRUISE_SPEED * flight.scale, rng.randf_range(0.05, 0.96))
	pass


func count_visible() -> int:
	var bounds := Rect2(Vector2.ZERO, view_size()).grow(25.0 * flight.scale)
	var count := 0
	for pos: Vector2 in positions:
		if bounds.has_point(pos):
			count += 1
	return count


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		return
	advance_animation(delta, get_local_mouse_position())
	pass


func advance_animation(delta: float, cursor: Vector2) -> void:
	var remaining := minf(delta, 0.1)
	update_pointer(cursor, remaining)
	while remaining > 0.000001:
		var step := minf(remaining, 1.0 / 30.0)
		step_flock(step)
		remaining -= step
	update_bird_renderer()
	pass


## A moving pointer parts the flock. Sampling the position keeps mouse input
## with the controls below us, and a stationary pointer leaves no permanent hole.
func update_pointer(cursor: Vector2, delta: float) -> void:
	var unit := minf(flight.sky.x, flight.sky.y)
	var inside := running and Rect2(Vector2.ZERO, extent).has_point(cursor)
	var distance := pointer.distance_to(cursor) / unit
	var speed := 0.0
	if inside and (not pointer_primed or distance >= 0.45):
		# A newly focused window or a warped pointer leaves no slash.
		breeze = Vector3(cursor.x, cursor.y, 0.0)
		wind_path.reset()
	elif inside:
		speed = distance / maxf(0.001, delta)
	var target := smoothstep(0.08, 0.85, speed)
	var strength := lerpf(breeze.z, target, 1.0 - exp(-delta * (13.0 if target > breeze.z else 4.6)))
	var center := Vector2(breeze.x, breeze.y)
	if inside:
		center = center.lerp(cursor, 1.0 - exp(-delta * 17.0)) if pointer_primed else cursor
	breeze = Vector3(center.x, center.y, strength)
	pointer = cursor
	pointer_primed = inside
	wind_path.record(flight.clock + delta, Vector4(center.x, center.y, 0.0, 0.0), strength)
	pass


func step_flock(delta: float) -> void:
	if delta <= 0.0:
		return
	stream_heat = move_toward(stream_heat, 0.0, delta * 0.62)
	while running and hatch_charge >= HATCH_COST and positions.size() < MAX_BIRDS:
		hatch_charge -= HATCH_COST
		hatch_from_edge()
	for i in range(hawks.size() - 1, -1, -1):
		hawks[i].w += delta
		if hawks[i].w >= RELEASE_SECONDS:
			hawks.remove_at(i)
	population = move_toward(population, float(positions.size() - START_BIRDS) / (MAX_BIRDS - START_BIRDS), delta * 0.65)
	satellites.advance(delta)
	flight.advance(delta, reasoning, stream_heat, primary * extent, secondary * extent)
	if leaving:
		exit_time += delta
	move_birds(delta)
	pass


func move_birds(delta: float) -> void:
	build_grid()
	next_velocities.resize(positions.size())
	var response := 1.0 - exp(-delta * 5.6)
	var banking := 1.0 - exp(-delta * 7.4)
	var max_turn := MAX_TURN_RATE * delta * (1.65 if leaving else 1.0)
	for i in positions.size():
		var pos := positions[i]
		var velocity := velocities[i]
		var target := flight.location(flight.points, tags[i], lanes[i])
		var drift := flight.location(flight.speeds, tags[i], lanes[i])
		if flight.duet.weight > 0.0:
			var destination := flight.duet.escort(tags[i], lanes[i], false)
			var recent := flight.duet.escort(tags[i], lanes[i], true)
			drift = drift.lerp((destination - recent) / Flight.Duet.STEP, flight.duet.weight)
			drift += (destination - target) * flight.duet_rate
			target = target.lerp(destination, flight.duet.weight)
		distances[i] = target.z
		var offset := Vector2(target.x, target.y) - pos
		var desired := Vector2(drift.x, drift.y) + offset * 2.35
		if satellites.active:
			desired = satellites.steer(i, pos, extent, minf(flight.sky.x, flight.sky.y), desired)
		var steering := flock_force(i, COHESION_WEIGHT) + roost_force(i) + hawk_force(i)
		if breeze.z > 0.001:
			var away := pos - Vector2(breeze.x, breeze.y)
			var pressure := 1.0 - smoothstep(0.0, 146.0 * flight.scale, away.length())
			steering += away.normalized() * pressure * breeze.z * 3100.0 * flight.scale
		var max_speed := STREAM_SPEED * 1.6 * flight.scale
		if leaving:
			var depart := smoothstep(0.0, 0.63, exit_time - (1.0 - tags[i]) * 0.28)
			var escape := Vector2(extent.x * 0.85, -extent.y * (1.28 + 0.31 * depths[i]))
			desired = desired.lerp(escape, depart)
			max_speed = lerpf(max_speed, escape.length(), depart)
			steering *= 1.0 - depart
		var next := velocity.lerp(desired.limit_length(max_speed), response) + steering * delta
		# Even a head-on gust must lead to a banked turn, never a one-frame flip.
		var turn := clampf(velocity.angle_to(next), -max_turn, max_turn)
		var heading := Vector2.from_angle(velocity.angle() + turn)
		banks[i] = lerpf(banks[i], clampf(turn * 0.38 / delta, -1.0, 1.0), banking)
		next_velocities[i] = heading * clampf(next.length(), MIN_SPEED * flight.scale, max_speed)
	var previous := velocities
	velocities = next_velocities
	next_velocities = previous
	for i in positions.size():
		positions[i] += velocities[i] * delta
	pass


## Bucket the near birds only. When two folds cross, neighbours in different
## parts of the flight should pass through each other instead of locking together.
func build_grid() -> void:
	var viewport := view_size()
	cell_size = maxf(NEIGHBOR_RADIUS * flight.scale, 24.0)
	grid_columns = maxi(1, ceili(viewport.x / cell_size))
	grid_rows = maxi(1, ceili(viewport.y / cell_size))
	grid_heads.resize(grid_columns * grid_rows)
	grid_heads.fill(-1)
	grid_next.resize(positions.size())
	for i in positions.size():
		var cell := grid_cell(positions[i])
		var slot := cell.x + cell.y * grid_columns
		grid_next[i] = grid_heads[slot]
		grid_heads[slot] = i
	pass


func grid_cell(pos: Vector2) -> Vector2i:
	return Vector2i(clampi(floori(pos.x / cell_size), 0, grid_columns - 1), clampi(floori(pos.y / cell_size), 0, grid_rows - 1))


func flock_force(index: int, cohesion_weight: float) -> Vector2:
	var pos := positions[index]
	var separation := Vector2.ZERO
	var alignment := Vector2.ZERO
	var cohesion := Vector2.ZERO
	var neighbors := 0
	var cell := grid_cell(pos)
	var radius := SEPARATION_RADIUS * flight.scale
	for y in range(maxi(cell.y - 1, 0), mini(cell.y + 2, grid_rows)):
		for x in range(maxi(cell.x - 1, 0), mini(cell.x + 2, grid_columns)):
			var other := grid_heads[x + y * grid_columns]
			while other >= 0:
				if other != index:
					var offset := positions[other] - pos
					var d2 := offset.length_squared()
					if d2 < cell_size * cell_size:
						if d2 < radius * radius:
							separation -= offset * radius / maxf(d2, 1.0)
						if absf(tags[other] - tags[index]) < 0.16:
							neighbors += 1
							alignment += velocities[other]
							cohesion += offset
				other = grid_next[other]
	var force := separation.limit_length(3.0) * 290.0 * flight.scale
	if neighbors > 0:
		force += alignment / neighbors - velocities[index] + cohesion * cohesion_weight / neighbors
	return force


func roost_force(index: int) -> Vector2:
	if roosts.is_empty():
		return Vector2.ZERO
	var anchor := primary.lerp(secondary, lanes[index].z) * view_size()
	anchor = satellites.nearest(positions[index], view_size(), anchor)
	var offset := anchor - positions[index]
	var inward := offset.normalized()
	var pull := clampf(offset.length() / (175.0 * flight.scale) - 0.75, -0.45, 1.0)
	return (inward * pull + inward.orthogonal() * 0.83) * CRUISE_SPEED * flight.scale


func hawk_force(index: int) -> Vector2:
	var force := Vector2.ZERO
	for hawk in hawks:
		var offset := positions[index] - Vector2(hawk.x, hawk.y) * view_size()
		var distance := offset.length() / (460.0 * flight.scale)
		var fade := 1.0 - smoothstep(0.04, 0.67, hawk.w)
		force += offset.normalized() * maxf(1.0 - distance, 0.0) * hawk.z * hawk.z * fade
	return force * 6400.0 * flight.scale


func update_bird_renderer() -> void:
	if suspended or bird_instances == null or sky.size.x < 2.0 or sky.size.y < 2.0:
		return
	passage.fly(flight, exit_time, breeze)
	if leaving and exit_time >= EXIT_SECONDS:
		sky.wake.visible = false
		sky.draft.visible = false
		flock_instances.multimesh.visible_instance_count = 0
		bird_multimesh.visible_instance_count = 0
		atlas.batch.visible_instance_count = 0
		return
	sky.wake.follow(flight.clock, extent, passage.swifts[0])
	sky.draft.follow_pointer(flight.clock, extent, breeze, wind_path.active)
	flight.write_records()
	flight_texture.update(flight.records)
	var unit := minf(flight.sky.x, flight.sky.y)
	var state := Vector4(flight.clock, flight.heat, flight.gathering, exit_time)
	var canvas := Vector4(extent.x, extent.y, unit, flight.top)
	for i in hawks.size():
		pulses[i] = hawks[i]
	var glide := flight.glide * (1.0 - flight.gathering)
	if wind_path.active:
		wind[0] = Vector4(breeze.x, breeze.y, breeze.z, 0.0)
		for i in range(1, WIND_SAMPLES):
			var sample := wind_path.sample(i)
			wind[i] = Vector4(sample.x, sample.y, wind_path.pressure(i), float(i) / (WIND_SAMPLES - 1))
	if completed:
		flight.duet.ascend(exit_time, flight.sky, flight.top, flight.opening)
	sky.expose(flight, glide, exit_time if completed else 0.0)
	flock_material.set_shader_parameter("orbit_form", flight.orbit_form)
	for mat: ShaderMaterial in [flock_material, sky.caster, atlas.paint]:
		mat.set_shader_parameter("motion", state)
		mat.set_shader_parameter("canvas", canvas)
		mat.set_shader_parameter("duet", flight.duet.weight)
		if mat == atlas.paint:
			continue
		mat.set_shader_parameter("completed", completed)
		mat.set_shader_parameter("has_sites", satellites.active)
		if satellites.active:
			mat.set_shader_parameter("sites", satellites.circles)
		mat.set_shader_parameter("glide", glide)
		mat.set_shader_parameter("population", population)
		mat.set_shader_parameter("has_wind", wind_path.active)
		if wind_path.active:
			mat.set_shader_parameter("wind_path", wind)
		mat.set_shader_parameter("pulse_count", hawks.size())
		if not hawks.is_empty():
			mat.set_shader_parameter("pulses", pulses)
		if flight.duet.weight > 0.0 or completed:
			mat.set_shader_parameter("poses", flight.duet.poses)
		if flight.duet.weight > 0.0:
			mat.set_shader_parameter("duet_rate", flight.duet_rate)
			mat.set_shader_parameter("trails", flight.duet.trails)
		mat.set_shader_parameter("has_wake", sky.wake.visible)
		if sky.wake.visible:
			mat.set_shader_parameter("wake", sky.wake.gusts)
	flock_instances.multimesh.visible_instance_count = FLOCK_SIZE
	bird_multimesh.visible_instance_count = positions.size()
	var visibility := 1.0 - smoothstep(EXIT_SECONDS - 0.34, EXIT_SECONDS, exit_time)
	for i in positions.size():
		var pass_phase := depths[i] * TAU + flight.clock * (0.44 + 0.21 * tags[i])
		var depth := clampf(0.49 + 0.40 * sin(pass_phase) + distances[i] / unit * 0.32, 0.0, 1.0)
		depth *= 1.0 - glide * lanes[i].z * 0.63
		var scale_factor := (6.3 + 8.6 * depth + 15.6 * pow(depth, 9.0)) * flight.scale
		var speed := velocities[i].length() / (STREAM_SPEED * flight.scale)
		var heading := velocities[i].angle()
		atlas.place(i, flight.clock, tags[i], depth, heading, banks[i], speed)
		var pose := Transform2D(heading, Vector2.ONE * scale_factor, 0.0, positions[i])
		bird_multimesh.set_instance_transform_2d(i, pose)
		var gap := positions[i].y - flight.top - 1.13 * scale_factor
		var edge := smoothstep(0.0, 0.037 * unit, gap)
		bird_multimesh.set_instance_color(i, Color(1.0, 1.0, 1.0, edge * visibility * (0.42 + 0.55 * depth)))
		bird_multimesh.set_instance_custom_data(i, Color(tags[i], depth, speed, banks[i]))
	atlas.upload(positions.size())
	pass
