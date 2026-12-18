extends SubViewport

## One isolated perspective scene per running visual. The app still uses its
## normal overlay and can composite the board without intercepting input.
const Flight := preload("CurrentFlight.gd")
const Geometry := preload("BoardMesh.gd")
const Interior := preload("DieInterior.gd")
# Room for two pairs per route, a full packet queue, the inductor lights
# and the breakout spray, even on a fully charged board.
const LIGHT_COUNT := 544
const SHEET_COUNT := 4

# Reuse only the most recent immutable geometry across short successive runs.
# All signal state and materials remain local to the live stage.
static var cached_half := Vector2.ZERO
static var cached_body: ArrayMesh
static var cached_routes: ArrayMesh

var camera := Camera3D.new()
var key := DirectionalLight3D.new()
var flight := Flight.new()
var exterior := Node3D.new()
var interior := Interior.new(flight.die)
var filament := ImmediateMesh.new()
var electricity := ShaderMaterial.new()
var body := MeshInstance3D.new()
var routes := MeshInstance3D.new()
var hardware := ShaderMaterial.new()
var copper := ShaderMaterial.new()
var flux := ShaderMaterial.new()
var sheets: Array[MeshInstance3D] = []
var lights := MultiMesh.new()
var light_index := 0
var status := Label3D.new()
var counters := Label3D.new()
var bus := PackedVector4Array()
var orbit_aim := Vector3.ZERO
var dolly := 0.0
var dolly_speed := 0.0
var finished_mix := 0.0
var last_tool := -10.0
var vias := MeshInstance3D.new()
var reply_mix := 0.0


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	gui_disable_input = true
	camera.near = 4.0
	camera.far = 5500.0
	camera.fov = 39
	add_child(camera)
	add_child(exterior)
	add_child(interior)
	var trail := MeshInstance3D.new()
	trail.mesh = filament
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	electricity.shader = preload("filament.gdshader")
	trail.material_override = electricity
	add_child(trail)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = environment
	key.rotation_degrees = Vector3(-46, -43, 0)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 1900
	key.shadow_normal_bias = 1.1
	key.shadow_blur = 1.5
	exterior.add_child(key)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	routes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hardware.shader = preload("silicon.gdshader")
	copper.shader = preload("copper.gdshader")
	body.material_override = hardware
	routes.material_override = copper
	exterior.add_child(body)
	exterior.add_child(routes)
	bus.resize(80)
	var wafer := Geometry.new()
	wafer.wafer(false)
	var shared := wafer.mesh()
	for i in SHEET_COUNT:
		var piece := MeshInstance3D.new()
		piece.material_override = hardware
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if i == SHEET_COUNT - 1:
			var top := Geometry.new()
			top.wafer(true)
			piece.mesh = top.mesh()
		else:
			piece.mesh = shared
		exterior.add_child(piece)
		sheets.append(piece)
	var columns := Geometry.new()
	columns.interconnects()
	vias.mesh = columns.mesh()
	vias.material_override = hardware
	vias.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	exterior.add_child(vias)
	var envelope := CylinderMesh.new()
	envelope.height = 1.0
	envelope.top_radius = 0.5
	envelope.bottom_radius = 0.5
	envelope.radial_segments = 32
	envelope.rings = 14
	envelope.cap_top = false
	envelope.cap_bottom = false
	flux.shader = preload("flux.gdshader")
	for side in 4:
		var plume := MeshInstance3D.new()
		plume.mesh = envelope
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.material_override = flux
		plume.position = Geometry.xyz(Vector2(287, 287).rotated(side * PI / 2), 24)
		plume.scale = Vector3(43, 86, 43)
		plume.extra_cull_margin = 80
		exterior.add_child(plume)
	var batch := MultiMeshInstance3D.new()
	var flare := ShaderMaterial.new()
	flare.shader = preload("signals.gdshader")
	lights.transform_format = MultiMesh.TRANSFORM_3D
	lights.use_colors = true
	lights.mesh = QuadMesh.new()
	lights.instance_count = LIGHT_COUNT
	lights.visible_instance_count = 0
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = lights
	batch.material_override = flare
	add_child(batch)
	for label: Label3D in [status, counters]:
		label.pixel_size = 0.25
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.rotation.x = -PI / 2
		exterior.add_child(label)
	status.font = Fonts.bold()
	status.position = Vector3(0, 35.5, 63)
	counters.font = Fonts.medium()
	counters.font_size = 27
	counters.rotation.x = 0
	counters.position = Vector3(0, 15.5, 100.6)
	pass


func reset() -> void:
	dolly = 0
	dolly_speed = 0
	finished_mix = 0
	last_tool = -10
	reply_mix = 0.0
	pass


func build(board: CircuitBoard) -> void:
	flight.configure(board)
	var half := board.built_size / (2 * board.unit)
	var render_scale := minf(1.0, 2560.0 / maxf(board.built_size.x, board.built_size.y))
	size = Vector2i((board.built_size * render_scale).round()).maxi(2)
	if cached_half.is_equal_approx(half) and cached_body != null and cached_routes != null:
		body.mesh = cached_body
		routes.mesh = cached_routes
		return
	var kit := Geometry.new()
	var ribbon := Geometry.new()
	var outer := half * 2 + Vector2(24, 24)
	kit.box(Vector2.ZERO, outer, -18, 5, Geometry.BLACK, Geometry.Finish.METAL, 0, 44, 1.5)
	kit.box(Vector2.ZERO, outer, -13, 2, Geometry.GOLD, Geometry.Finish.METAL, 0, 44)
	kit.box(Vector2.ZERO, outer, -11, 11, Geometry.NAVY, Geometry.Finish.MASK, 0, 44, 2)
	kit.backplane(half)
	kit.package()
	kit.peripherals(half)
	kit.passage(half)
	for i in board.traces.size():
		var route := board.traces[i]
		var lane := i % CircuitBoard.LANES
		var color := Color("4093bc")
		if lane == 2 or lane == 7:
			color = Geometry.GOLD
		elif lane % 3 == 0:
			color = Color("42629b")
		ribbon.track(route, i, 2.6 if lane % 3 == 1 else 1.8, 0.55, color)
		var end := route.points[-1]
		kit.cylinder(end, 3.9, 0, 1.6, Geometry.GOLD, Geometry.Finish.METAL, 12, 0.5)
		kit.cylinder(end, 2.3, 1.6, 0.4, Geometry.BLACK, Geometry.Finish.RESIN, 12)
	cached_half = half
	cached_body = kit.mesh()
	cached_routes = ribbon.mesh()
	body.mesh = cached_body
	routes.mesh = cached_routes
	pass


## Smooth camera path in spherical coordinates. A brief tool event leaves a
## lingering push-in, even if its result returns on the next application tick.
func frame_overview(board: CircuitBoard, delta: float) -> float:
	camera.fov = 39.0
	var time := board.elapsed
	var focus := 1.0 - smoothstep(1.3, 3.8, time - last_tool)
	var dt := minf(delta, 0.1)
	reply_mix = lerpf(reply_mix, 1.0 if board.chip_status == "RESPONDING" else 0.0, 1.0 - exp(-dt * 1.3))
	var spring := 3.6
	var offset := dolly - focus
	var rate := dolly_speed + offset * spring
	var damping := exp(-spring * dt)
	dolly = focus + (offset + rate * dt) * damping
	dolly_speed = (dolly_speed - spring * rate * dt) * damping
	finished_mix = lerpf(finished_mix, 1.0 if board.finished() else 0.0, 1.0 - exp(-dt * 3.8))
	var entry := 1.0 - smoothstep(0, 2.6, time)
	var intro := 1.0 - smoothstep(0.5, 4.3, time)
	var push := maxf(intro, dolly) * (1.0 - finished_mix)
	var orbit := time * 0.205
	var azimuth := 0.60 * sin(orbit - 0.52) - intro * 0.43 - dolly * 0.35 - entry * 0.26
	var elevation := deg_to_rad(52 + 13 * cos(orbit * 1.38) - 33 * push + 10 * finished_mix - 8 * entry + 12 * reply_mix)
	elevation = clampf(elevation, deg_to_rad(21), deg_to_rad(76))
	var distance := 890.0 + 164 * cos(orbit * 1.35) - 448 * push + 160 * finished_mix - 138 * entry + 160 * reply_mix
	var aspect := board.built_size.x / board.built_size.y
	distance = maxf(distance, 408.0) * clampf(1.1 / aspect, 1.0, 1.5)
	var aim := Vector3(48 * sin(orbit * 1.4) - 56 * dolly, 23 + 22 * push, 21 * cos(orbit * 1.3))
	aim += Vector3(-91, -14, 50) * entry
	aim.x *= smoothstep(0.45, 1.65, aspect)
	var direction := Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
	var right := Vector3(cos(azimuth), 0, -sin(azimuth))
	var up := direction.cross(right)
	distance = framed_distance(aim, direction, right, up, aspect, distance)
	orbit_aim = aim
	camera.position = aim + direction * distance
	camera.look_at(aim, Vector3.UP)
	return clampf(1.2 - sin(elevation) + push * 0.46, 0.15, 1.0)


## Keep the overview moving under the opening shot, so a tool event during
## the chase can pull the camera closer without interrupting the landing.
func move_camera(board: CircuitBoard, delta: float) -> void:
	var blur := frame_overview(board, delta)
	flight.update(board.elapsed, sheets[-1].position + Vector3.UP * 10.5)
	camera.near = 4.0 * flight.die.scale
	camera.far = 65.0 if flight.die.inside else maxf(5500, flight.half.length() * 5.0)
	if flight.release < 1.0:
		flight.apply(camera, board.built_size.aspect(), orbit_aim)
		blur = lerpf(0.44 + 0.30 * flight.speed, blur, flight.release)
	board.composite.set_shader_parameter("defocus", blur)
	pass


## Fit the projected package, including its raised die, not the entire board.
## Soft maximum avoids a hard camera stop as a corner reaches the safe frame.
func framed_distance(aim: Vector3, toward: Vector3, right: Vector3, up: Vector3, aspect: float, desired: float) -> float:
	var slope := tan(deg_to_rad(camera.fov * 0.5)) * 0.89
	var required := 0.0
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			for corner: Vector3 in [Vector3(sx * 103, 0, sz * 103), Vector3(sx * 90, 35, sz * 90), Vector3(sx * 50, 101, sz * 50 - 10)]:
				var rel := corner - aim
				var width := absf(rel.dot(right)) / aspect
				var height := absf(rel.dot(up))
				required = maxf(required, rel.dot(toward) + maxf(width, height) / slope)
	var blend := maxf(0.0, 1.0 - absf(required - desired) / 60.0)
	return maxf(required, desired) + 15.0 * blend * blend


func glow(p: Vector3, diameter: float, tint: Color, strength: float) -> void:
	if strength > 0.01 and light_index < LIGHT_COUNT:
		lights.set_instance_transform(light_index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * diameter), p))
		lights.set_instance_color(light_index, Color(tint, strength))
		light_index += 1
	pass


func chase_lights(board: CircuitBoard) -> void:
	var die := flight.die
	if flight.strength > 0:
		if die.time < 0:
			bus[flight.lane] = Vector4(flight.front, -1, 1, 4)
		var scale := die.scale * (1.0 + 4.8 * smoothstep(0.48, 0.99, die.reveal))
		glow(flight.current, 25 * scale, board.accent, flight.strength * 0.87)
		glow(flight.current, 9 * scale, Color.WHITE, flight.strength)
		for i in 18:
			var age := fmod(flight.time * 2.9 + i * 0.618, 1.0)
			var delta := Vector3(sin(i * 4.7), 0.6 + cos(i * 1.4), cos(i * 4.7)) * age * 8 * die.scale
			var p := flight.trail(age * 32) + delta
			glow(p, (4.0 + age * 2.0) * scale, board.accent, (1.0 - age) * flight.strength)
	if die.time < 0:
		# Out-of-focus pin lights sit beyond the far edge, with world-space parallax.
		var edge := maxf(board.built_size.x, board.built_size.y) / (2 * board.unit)
		for i in 36:
			var angle := sin(i * 8.39) * 1.32
			var radial := (-flight.outward).rotated(Vector3.UP, angle)
			var p := radial * (edge * 1.48) + Vector3.UP * (22 + 115 * pow(sin(i * 3.34), 4))
			glow(p, 35 + i % 6 * 16, CircuitBoard.GOLD if i % 4 == 0 else board.accent, 0.23 * flight.speed)
	elif die.time < die.BREACH:
		# Signals in the other buses cross our path at different heights.
		for i in 96:
			var level := i % Interior.LEVELS.size()
			var t := fposmod(die.time * (0.26 + (i % 3) * 0.045) + i * 0.618, 1.0)
			var u := (t - 0.5) * 820
			var v := (posmod(i * 7, 17) - 8) * Interior.CELL
			var p := Vector3(u, Interior.LEVELS[level] + 6, v)
			if level % 2 == 1:
				p = Vector3(v, p.y, u)
			if Vector2(p.x, p.z).length_squared() > 86 * 86 and p.distance_squared_to(die.leader) < 300 * 300:
				glow(die.world(p), 23 * die.UNIT, CircuitBoard.GOLD if i % 3 else board.accent, 0.65)
		for i in 32:
			var angle := i * 2.4 + die.time * 1.4
			var r := 54.0 + sin(float(i)) * 8.0
			var height := fposmod(i * 0.618 + die.time * 0.84, 1.0) * 270
			glow(die.world(Vector3(cos(angle) * r, height, sin(angle) * r)), 17 * die.UNIT, board.accent, 0.75)
	# A spray of charge follows the pulse out of the die.
	var age := die.time - die.BREACH
	if age >= 0 and age < 1.23:
		for i in 48:
			var radial := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
			var speed := 47.0 + 128.0 * fmod(i * 0.382, 1.0)
			var lift := (60 + 13 * (i % 5)) * age - 95.0 * age * age
			var p := flight.chip + radial * (1.0 + speed * age) + Vector3.UP * lift
			var color := CircuitBoard.GOLD if i % 5 == 0 else board.accent
			glow(p, (9 + i % 5) * smoothstep(0.04, 0.4, age), color, 1.0 - smoothstep(0.5, 1.23, age))
	pass


## Propagate a short front down all eighty routes. Each front arrives on its
## own terminal at the same instant, regardless of the layout's aspect ratio.
func ignite(board: CircuitBoard) -> void:
	var die := flight.die
	var age := die.time - die.IGNITION
	var front := clampf(age / die.SPREAD, 0, 1)
	var peak := 1.0 - smoothstep(die.SPREAD, die.SPREAD + 0.34, age)
	for i in board.traces.size():
		var trace := board.traces[i]
		var point := trace.sample(trace.length * front)
		var tint := board.accent if i % 5 else CircuitBoard.GOLD
		if peak > 0:
			bus[i] = Vector4(trace.length * front, 1, peak, 5)
		glow(Geometry.xyz(point, 4), 84.0 + 54.0 * peak, tint, die.power * (0.53 + 0.29 * peak))
		var run := fposmod(age * 1.1 + i * 0.618, 1.0) * front
		glow(Geometry.xyz(trace.sample(trace.length * run), 4), 92, tint, die.power * 0.66)
	for side in 4:
		var axis := Vector2(287, 287).rotated(side * PI / 2)
		glow(Geometry.xyz(axis, 28), 194, board.accent, die.power * 0.75)
		glow(Geometry.xyz(axis * front, 8), 132, CircuitBoard.GOLD, die.power * peak)
	glow(flight.chip, 302, board.accent, die.power * 0.39)
	pass


func update_signals(board: CircuitBoard) -> void:
	light_index = 0
	var die := flight.die
	if die.inside:
		chase_lights(board)
		lights.visible_instance_count = light_index
		return
	var supply := die.voltage
	for i in board.traces.size():
		var trace := board.traces[i]
		bus[i] = Vector4(-1000, 1, trace.heat, 0)
		var terminal := board.components[i]
		if terminal.charge > 0:
			glow(Geometry.xyz(terminal.position, 4), 55, terminal.tint, terminal.charge * supply)
		if trace.heat > 0:
			glow(Geometry.xyz(trace.points[0], 6), 29, trace.tint, trace.heat * 0.55 * supply)
	for packet in board.pulses:
		if packet.progress < 0 or (flight.strength > 0 and packet.lane == flight.lane):
			continue
		var route := board.traces[packet.lane]
		var front := (1.0 - packet.progress if packet.inward else packet.progress) * route.length
		var code := 0
		if packet.tint == CircuitBoard.MINT:
			code = 1
		elif packet.tint == CircuitBoard.GOLD:
			code = 2
		elif packet.tint == CircuitBoard.FAULT:
			code = 3
		bus[packet.lane] = Vector4(front, -1 if packet.inward else 1, route.heat, code)
		glow(Geometry.xyz(route.sample(front), 3.4), 67, packet.tint, supply)
	chase_lights(board)
	if die.power > 0:
		ignite(board)
	copper.set_shader_parameter("lanes", bus)
	for side in 4:
		var p := Vector2(287, 287).rotated(side * PI / 2)
		glow(Geometry.xyz(p, 28), 98, board.accent, supply * (0.62 + sin(board.elapsed * 3 + side) * 0.26))
		for j in 13:
			var age := fmod(board.elapsed * (0.27 + 0.04 * (j % 5)) + j * 0.618 + side * 0.24, 1.0)
			var angle := j * 2.4 + side + age * 4.0
			var orbit := p + Vector2.from_angle(angle) * (12 + age * (22 + j * 1.5))
			var lift := 26 + age * 98 * (0.65 + board.activity * 0.35)
			glow(Geometry.xyz(orbit, lift), 16 + j % 4, board.accent, sin(age * PI) * 0.9 * supply)
	var corona := 1.0 - smoothstep(-0.55, -0.10, die.time) + smoothstep(die.BREACH + 0.61, die.IGNITION, die.time)
	glow(sheets[-1].position + Vector3.UP * 11, 130, board.accent, corona * (0.42 + board.charge * 0.37))
	for i in 4:
		var corner := Vector3(33, 4, 29).rotated(Vector3.UP, i * PI / 2)
		var layer := sheets[i]
		glow(layer.position + layer.basis * corner, 50, board.accent, 0.6 * supply)
		var location := Vector2.ONE.rotated(i * PI / 2)
		var phase := fmod(board.elapsed * 0.54 + i * 0.25, 1.0)
		glow(Geometry.xyz(location * lerpf(110, 262, phase), 2.2), 34, board.accent, sin(PI * phase) * 0.8 * supply)
	lights.visible_instance_count = light_index
	pass


func render(board: CircuitBoard, delta: float) -> void:
	for i in sheets.size():
		var gap := 8.4 + 5.8 * board.separation + 0.9 * sin(board.elapsed * 2.7 + i * 0.42)
		sheets[i].position = Vector3(0, 42 + i * gap, -10)
		sheets[i].rotation.y = 0.26 + 0.26 * sin(board.spin) + i * 0.04 * board.separation
	var previous := camera.basis
	move_camera(board, delta)
	var die := flight.die
	interior.update(die, board.accent)
	exterior.visible = not die.inside
	# Concentrate the shadow map around nearby hardware during the low pass.
	key.directional_shadow_max_distance = lerpf(450.0, 1900.0, flight.release)
	flight.draw_filaments(filament, camera)
	electricity.set_shader_parameter("pulse", board.accent)
	electricity.set_shader_parameter("intensity", flight.strength)
	board.composite.set_shader_parameter("speed", flight.speed)
	if flight.strength > 0:
		var slope := tan(deg_to_rad(camera.fov * 0.5))
		var horizon := Vector3(camera.basis.x.y * slope * board.built_size.aspect(), -camera.basis.y.y * slope, -camera.basis.z.y)
		board.composite.set_shader_parameter("horizon", horizon)
		# Reproject distant details into the last view. A short shutter keeps
		# the blur stable when a frame takes longer, or the viewport changes.
		var turn := previous.transposed() * camera.basis
		var exposure := clampf(0.010 / maxf(delta, 0.001), 0, 1)
		if turn.z.z < 0.95:
			exposure = 0.0
		board.composite.set_shader_parameter("turn", turn)
		board.composite.set_shader_parameter("lens", Vector3(slope * board.built_size.aspect(), slope, exposure))
		board.composite.set_shader_parameter("spark_uv", camera.unproject_position(flight.current) / Vector2(size))
	board.composite.set_shader_parameter("impact", flight.impact * 0.32 + die.shock)
	board.composite.set_shader_parameter("ignition", die.power)
	board.composite.set_shader_parameter("accent", board.accent)
	vias.position = sheets[0].position
	vias.rotation.y = sheets[1].rotation.y
	vias.scale.y = sheets[-1].position.y - sheets[0].position.y
	if board.label_status != board.chip_status or board.text_scale != 4:
		board.text_scale = 4
		board.fit_title()
		status.text = board.title
		status.font_size = board.title_size
	status.modulate = Color(board.accent, die.voltage)
	counters.modulate = Color(board.accent.lerp(Color.WHITE, 0.45), die.voltage)
	counters.text = board.counter_text()
	var reach := board.built_size.length() / (2 * board.unit) + 160
	var wave := minf(1, (board.elapsed - board.wave_start) / (0.58 if board.finished() else 1.25))
	var radius := lerpf(-80, reach, 1 - wave if board.wave_inward else wave)
	var after_hit := die.time - die.IGNITION
	if after_hit >= 0 and after_hit < die.SPREAD:
		radius = after_hit * reach / die.SPREAD
	hardware.set_shader_parameter("after_hit", after_hit)
	hardware.set_shader_parameter("leader", flight.current)
	hardware.set_shader_parameter("tracking", flight.strength * die.scale)
	for shader: ShaderMaterial in [hardware, copper]:
		shader.set_shader_parameter("signal_color", board.accent)
		shader.set_shader_parameter("wave", radius)
		shader.set_shader_parameter("supply", die.voltage)
		shader.set_shader_parameter("ignition", die.power)
		shader.set_shader_parameter("light_board", not board.dark)
	flux.set_shader_parameter("clock", board.elapsed)
	flux.set_shader_parameter("activity", board.activity + die.power)
	flux.set_shader_parameter("supply", die.voltage)
	flux.set_shader_parameter("signal_color", board.accent)
	hardware.set_shader_parameter("clock", board.elapsed)
	hardware.set_shader_parameter("energy", board.charge)
	copper.set_shader_parameter("startup", maxf(board.elapsed * 960, flight.strength * reach))
	update_signals(board)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	pass
