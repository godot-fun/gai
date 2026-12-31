extends TextureRect

## A transparent 3D stage. The camera also projects the engraved numbers and
## travelling sparks, so the two layers remain registered as the view tilts.
const Carving := preload("res://agent/views/visuals/abacus/Carving.gd")
const JADE := preload("res://agent/views/visuals/abacus/Jade.gdshader")
const AFTERIMAGE := preload("res://agent/views/visuals/abacus/Afterimage.gdshader")
const FRAME := preload("res://agent/views/visuals/abacus/Frame.gdshader")
const STARDUST := preload("res://agent/views/visuals/abacus/Stardust.gdshader")
const TRAIL_STEPS := 14
const FINISH := preload("res://agent/views/visuals/abacus/Finish.gdshader")
const EXIT_DURATION := 1.78
const DISTANCE := 22.0
const FIELD := Vector2(12.0, 9.0)
const ROWS := 7

static var brass_frame: ArrayMesh
static var stone: ArrayMesh

var stage := SubViewport.new()
var camera := Camera3D.new()
var beads := MultiMesh.new()
var jade := ShaderMaterial.new()
var ghosts := MultiMesh.new()
var mist := ShaderMaterial.new()
var metal := ShaderMaterial.new()
var finish := ShaderMaterial.new()
var pivot := Vector2.ZERO
var orbit_offset := Vector2.ZERO
var axes := Basis.IDENTITY
var scale_unit := 1.0
var aim := Vector2.ZERO
var ribbons := MultiMeshInstance3D.new()
var dust := ShaderMaterial.new()
var paths: Image
var arcs: ImageTexture
var tracing := false
var heads := PackedVector2Array()
var flights := PackedFloat32Array()
var assembly := 0.0
var previous := PackedColorArray()
var layout: Image
var layout_texture: ImageTexture
var layout_changed := false


func setup(count: int) -> void:
	name = "Instrument"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.size = Vector2i(2, 2)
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
	if brass_frame == null:
		prepare_frame()
	if stone == null:
		stone = Carving.new().bead_mesh()
	metal.shader = FRAME
	var frame := MeshInstance3D.new()
	frame.mesh = brass_frame
	frame.material_override = metal
	stage.add_child(frame)
	jade.shader = JADE
	layout = Image.create_empty(ROWS, count, false, Image.FORMAT_RGBAF)
	layout_texture = ImageTexture.create_from_image(layout)
	metal.set_shader_parameter("layout_map", layout_texture)
	jade.set_shader_parameter("layout_map", layout_texture)
	beads.transform_format = MultiMesh.TRANSFORM_3D
	beads.use_custom_data = true
	beads.mesh = stone
	beads.instance_count = count * ROWS
	heads.resize(beads.instance_count)
	setup_trails(beads.instance_count)
	flights.resize(beads.instance_count)
	previous.resize(beads.instance_count)
	previous.fill(Color(-1.0, -1.0, -1.0, -1.0))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = beads
	batch.material_override = jade
	stage.add_child(batch)
	mist.shader = AFTERIMAGE
	ghosts.transform_format = MultiMesh.TRANSFORM_3D
	ghosts.use_custom_data = true
	ghosts.mesh = beads.mesh
	ghosts.instance_count = beads.instance_count
	ghosts.visible_instance_count = 0
	var preview := MultiMeshInstance3D.new()
	preview.multimesh = ghosts
	preview.material_override = mist
	stage.add_child(preview)
	visibility_changed.connect(sync_resolution)
	sync_resolution()
	pass


## The beads are visible from the first frame. The brass enters later,
## leaving time to prepare the static mouldings off the main thread.
static func prepare_frame() -> void:
	brass_frame = ArrayMesh.new()
	var arrays: Array = await ExecutorHelper.async_execute_pooled(func() -> Array: return Carving.new().frame_arrays())
	brass_frame.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	pass


func setup_trails(count: int) -> void:
	var plane := PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_Z
	plane.subdivide_width = TRAIL_STEPS - 2
	paths = Image.create_empty(TRAIL_STEPS, count, false, Image.FORMAT_RGBAF)
	arcs = ImageTexture.create_from_image(paths)
	dust.shader = STARDUST
	dust.set_shader_parameter("arcs", arcs)
	var strips := MultiMesh.new()
	strips.transform_format = MultiMesh.TRANSFORM_3D
	strips.mesh = plane
	strips.instance_count = count
	strips.custom_aabb = AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))
	for i in range(count):
		strips.set_instance_transform(i, Transform3D.IDENTITY)
	ribbons.multimesh = strips
	ribbons.material_override = dust
	ribbons.visible = false
	stage.add_child(ribbons)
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
	mist.set_shader_parameter("tint", accent)
	mist.set_shader_parameter("daylight", light)
	dust.set_shader_parameter("daylight", light)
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
	orbit_offset = (center - pivot) * Vector2(1.0, -1.0)
	camera.fov = rad_to_deg(2.0 * atan(0.5 * size.y / (scale_unit * DISTANCE)))
	assembly = smoothstep(0.18, 0.88, phase) * (1.0 - smoothstep(0.18, 0.87, ending))
	metal.set_shader_parameter("assembly", assembly)
	metal.set_shader_parameter("phase", phase)
	metal.set_shader_parameter("pulse", pulse)
	metal.set_shader_parameter("wave", fposmod(phase * 2.34, 18.0) - 9.0)
	jade.set_shader_parameter("phase", phase)
	mist.set_shader_parameter("phase", phase)
	dust.set_shader_parameter("phase", phase)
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
	var xy := (Vector2.from_angle(angle) * radius + orbit_offset * spread) * (DISTANCE - depth) / (DISTANCE * scale_unit)
	var arc := axes * Vector3(xy.x, xy.y, depth)
	var center := target.lerp(arc, smoothstep(0.0, 0.67, flight))
	center += axes.z * (sin(PI * flight) * 1.48)
	return center


static func flight_at(phase: float, end_age: float, stagger: float) -> float:
	var entering := 1.0 - smoothstep(0.2 + stagger, 1.18 + stagger, phase)
	var leaving := smoothstep(0.42 + stagger, 1.40 + stagger, end_age)
	return maxf(entering, leaving)


## Re-evaluate a short interval of the orbit rather than caching screen
## positions. Camera changes and dropped frames cannot stretch the trails.
func trace(column: int, row: int, target: Vector3, time: float, phase: float, end_age: float, stagger: float, flight: float) -> void:
	var index := column * ROWS + row
	var energy := smoothstep(0.0, 0.31, flight) * (1.0 - smoothstep(1.45, EXIT_DURATION, end_age))
	var duration := lerpf(0.14, 0.38, smoothstep(0.72, 1.0, flight))
	for k in range(TRAIL_STEPS):
		var dt := duration * float(k) / (TRAIL_STEPS - 1)
		var earlier := flight_at(phase - dt, end_age - dt, stagger)
		var center := flight_point(column, row, target, earlier, time - dt)
		paths.set_pixel(k, index, Color(center.x, center.y, center.z, energy))
	tracing = true
	pass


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
	var flight := flight_at(phase, end_age, stagger)
	if flights[index] > 0.0 and flight == 0.0:
		paths.fill_rect(Rect2i(0, index, TRAIL_STEPS, 1), Color.TRANSPARENT)
	flights[index] = flight
	if flight > 0.0:
		# A short run can end mid-entry. Keep a single angular origin when the
		# two transitions overlap, or the beads jump when their paths reverse.
		var time := phase - 0.69 if phase - end_age < 1.4 else end_age - 0.87
		var center := flight_point(column, row, target, flight, time)
		heads[index] = project(center)
		if end_age < EXIT_DURATION:
			trace(column, row, target, time, phase, end_age, stagger, flight)
		var spin := Basis(Vector3.BACK, (0.54 * column + time * 1.8) * flight) * Basis(Vector3.RIGHT, 1.5 * flight)
		var radius := (1.0 - 0.74 * smoothstep(0.0, 0.79, flight)) * (1.0 - smoothstep(1.48, EXIT_DURATION, end_age))
		pose_on_rod = Transform3D(spin.scaled(Vector3.ONE * maxf(0.001, radius)), center)
		state.g = maxf(flash, flight)
	# World height, engagement, local light and proximity to the spindle.
	layout.set_pixel(row, column, Color(target.y, slide, flash, 1.0 - smoothstep(0.0, 0.18, flight)))
	layout_changed = true
	previous[index] = state
	beads.set_instance_transform(index, pose_on_rod)
	beads.set_instance_custom_data(index, state)
	pass


func place_ghost(slot: int, column: int, row: int, engaged: bool) -> void:
	var stop := Vector3(4 - column, bead_y(row, float(engaged)), 0.021)
	ghosts.set_instance_transform(slot, Transform3D(Basis.IDENTITY, stop))
	ghosts.set_instance_custom_data(slot, Color(float(engaged), column * ROWS + row, 0.0, 1.0))
	pass


func commit_layout() -> void:
	ribbons.visible = tracing
	if tracing:
		arcs.update(paths)
		tracing = false
	if layout_changed:
		layout_texture.update(layout)
		layout_changed = false
	pass
