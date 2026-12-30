extends TextureRect

## A transparent 3D stage. The camera also projects the engraved numbers and
## travelling sparks, so the two layers remain registered as the view tilts.
const Carving := preload("res://agent/views/visuals/abacus/Carving.gd")
const JADE := preload("res://agent/views/visuals/abacus/Jade.gdshader")
const FRAME := preload("res://agent/views/visuals/abacus/Frame.gdshader")
const FINISH := preload("res://agent/views/visuals/abacus/Finish.gdshader")
const DISTANCE := 22.0
const FIELD := Vector2(12.0, 9.0)
const ROWS := 7

var stage := SubViewport.new()
var camera := Camera3D.new()
var beads := MultiMesh.new()
var jade := ShaderMaterial.new()
var metal := ShaderMaterial.new()
var finish := ShaderMaterial.new()
var pivot := Vector2.ZERO
var axes := Basis.IDENTITY
var scale_unit := 1.0
var aim := Vector2.ZERO
var tails := PackedVector2Array()
var heads := PackedVector2Array()
var flights := PackedFloat32Array()
var assembly := 0.0
var previous := PackedColorArray()


func setup(count: int) -> void:
	name = "Instrument"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.gui_disable_input = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	camera.near = 5.0
	camera.far = 32.0
	stage.add_child(camera)
	texture = stage.get_texture()
	finish.shader = FINISH
	material = finish
	var carving := Carving.new()
	metal.shader = FRAME
	var frame := MeshInstance3D.new()
	frame.mesh = carving.frame_mesh()
	frame.material_override = metal
	stage.add_child(frame)
	jade.shader = JADE
	beads.transform_format = MultiMesh.TRANSFORM_3D
	beads.use_custom_data = true
	beads.mesh = carving.bead_mesh()
	beads.instance_count = count * ROWS
	heads.resize(beads.instance_count)
	tails.resize(beads.instance_count)
	flights.resize(beads.instance_count)
	previous.resize(beads.instance_count)
	previous.fill(Color(-1.0, -1.0, -1.0, -1.0))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = beads
	batch.material_override = jade
	stage.add_child(batch)
	visibility_changed.connect(sync_resolution)
	sync_resolution()
	pass


func fit(unit: float) -> void:
	size = FIELD * unit
	sync_resolution()
	pass


## Quantize allocations during a live resize and release MSAA buffers when hidden.
func sync_resolution() -> void:
	var tiles := clampi(ceili(size.x * 1.25 / 128.0), 3, 16)
	stage.size = Vector2i(128, 96) * tiles if is_visible_in_tree() else Vector2i(2, 2)
	pass


func palette(light: bool, accent: Color) -> void:
	jade.set_shader_parameter("tint", accent)
	finish.set_shader_parameter("daylight", light)
	pass


func pose(center: Vector2, unit: float, phase: float, cursor: Vector2, delta: float, ending: float, pulse: Vector3) -> void:
	aim = aim.lerp(cursor, 1.0 - exp(-delta * 3.4))
	var arrival := pow(1.0 - smoothstep(0.0, 1.68, phase), 2.0)
	var pitch := 0.305 + 0.038 * sin(phase * 0.43) + aim.y * 0.11 + arrival * 0.65 + ending * 0.32
	var yaw := 0.135 + 0.084 * sin(phase * 0.33) + aim.x * 0.15 + arrival * 0.81 - ending * 0.27
	var roll := -0.142 + 0.023 * sin(phase * 0.35) + arrival * 0.16
	axes = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, roll)
	camera.transform = Transform3D(axes, axes.z * DISTANCE)
	scale_unit = unit * (1.0 - 0.35 * arrival - 0.23 * ending)
	pivot = center + unit * Vector2(-1.05 * yaw, -0.18 + 0.057 * sin(phase * 1.04) + 0.6 * arrival)
	position = pivot - size * 0.5
	camera.fov = rad_to_deg(2.0 * atan(0.5 * size.y / (scale_unit * DISTANCE)))
	assembly = smoothstep(0.18, 0.88, phase) * (1.0 - smoothstep(0.18, 0.87, ending))
	metal.set_shader_parameter("assembly", assembly)
	metal.set_shader_parameter("phase", phase)
	metal.set_shader_parameter("pulse", pulse)
	metal.set_shader_parameter("wave", fposmod(phase * 2.34, 18.0) - 9.0)
	jade.set_shader_parameter("phase", phase)
	pass


func project(point: Vector3) -> Vector2:
	var view := point * axes
	return pivot + Vector2(view.x, -view.y) * (scale_unit * DISTANCE / (DISTANCE - view.z))


## Both decks are indexed from the beam outwards. Each bead travels the
## same distance on its deck, so a stack can slide without self-intersection.
static func bead_y(row: int, slide: float) -> float:
	var upper := row < 2
	var index := row if upper else row - 2
	var count := 2 if upper else 5
	var side := 1.0 if upper else -1.0
	var home := side * (Carving.INNER - (float(count - index) - 0.5) * Carving.PITCH)
	var stop := Carving.BEAM + side * (Carving.BEAM_HALF + (float(index) + 0.5) * Carving.PITCH)
	return lerpf(home, stop, slide)


## Two concentric orbits, one for each deck. Their screen radii are fixed
## while their depth varies. Lift each point off the dial into camera space,
## then move the actual mesh along a curved path onto its spindle.
func flight_point(column: int, row: int, target: Vector3, flight: float, time: float) -> Vector3:
	var upper := row < 2
	var order := row if upper else row - 2
	var length := 2.0 if upper else 5.0
	var slot := (column + (order + 0.5) / length) / 9.0
	var spread := smoothstep(0.22, 1.0, flight)
	var fan := 0.5 * PI + (column - 4.0) * 0.34
	var orbit := 0.5 * PI + TAU * (slot - 0.5) + 1.14 * time
	var angle := lerpf(fan, orbit, spread) * (1.0 if upper else -1.0)
	var row_radius := 1.96 + 0.51 * order
	var radius := lerpf(row_radius, 2.94 if upper else 3.97, spread) * size.x / FIELD.x
	var depth := 1.1 + 1.6 * sin(angle * 2.0)
	var xy := Vector2.from_angle(angle) * radius * (DISTANCE - depth) / (DISTANCE * scale_unit)
	var arc := axes * Vector3(xy.x, xy.y, depth)
	var center := target.lerp(arc, smoothstep(0.0, 0.67, flight))
	center += axes.z * (sin(PI * flight) * 1.48)
	return center


func place(column: int, row: int, slide: float, flash: float, shake: float, phase: float, end_age: float) -> void:
	var index := column * ROWS + row
	var upper := row < 2
	var state := Color(slide, flash, float(upper), shake)
	# A settled instrument moves with the camera alone. Do not dirty the
	# instance buffer just because the background is still moving.
	if phase >= 1.4 and end_age == 0.0 and flights[index] == 0.0 and state == previous[index]:
		return
	var target := Vector3(4 - column, bead_y(row, slide), 0.0)
	var pose_on_rod := Transform3D(Basis.IDENTITY, target)
	var stagger := 0.015 * absf(column - 4.0) + 0.018 * row
	var entering := 1.0 - smoothstep(0.2 + stagger, 1.18 + stagger, phase)
	var leaving := smoothstep(0.42 + stagger, 1.40 + stagger, end_age)
	var flight := maxf(entering, leaving)
	flights[index] = flight
	if flight > 0.0:
		# A short run can end mid-entry. Keep a single angular origin when the
		# two transitions overlap, or the beads jump when their paths reverse.
		var time := phase - 0.69 if phase - end_age < 1.4 else end_age - 0.87
		var center := flight_point(column, row, target, flight, time)
		var tail := clampf(flight + 0.08 * signf(entering - leaving), 0.0, 1.0)
		heads[index] = project(center)
		tails[index] = project(flight_point(column, row, target, tail, time - 0.052))
		var spin := Basis(Vector3.BACK, (0.54 * column + time * 1.8) * flight) * Basis(Vector3.RIGHT, 1.5 * flight)
		var radius := (1.0 - 0.74 * smoothstep(0.0, 0.79, flight)) * (1.0 - smoothstep(1.48, 1.78, end_age))
		pose_on_rod = Transform3D(spin.scaled(Vector3.ONE * maxf(0.001, radius)), center)
		state.g = maxf(flash, flight)
	previous[index] = state
	beads.set_instance_transform(index, pose_on_rod)
	beads.set_instance_custom_data(index, state)
	pass
