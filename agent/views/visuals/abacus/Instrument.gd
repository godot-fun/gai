extends TextureRect

## A transparent 3D stage. The camera also projects the engraved numbers and
## travelling sparks, so the two layers remain registered as the view tilts.
const Clockwork := preload("res://agent/views/visuals/abacus/Clockwork.gd")
const Pond := preload("res://agent/views/visuals/abacus/Pond.gd")
const DialMotion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const Carving := preload("res://agent/views/visuals/abacus/Carving.gd")
const JADE := preload("res://agent/views/visuals/abacus/Jade.gdshader")
const AFTERIMAGE := preload("res://agent/views/visuals/abacus/Afterimage.gdshader")
const FRAME := preload("res://agent/views/visuals/abacus/Frame.gdshader")
const CROWN := preload("res://agent/views/visuals/abacus/Crown.gdshader")
const PETALS := preload("res://agent/views/visuals/abacus/Petals.gdshader")
const STARDUST := preload("res://agent/views/visuals/abacus/Stardust.gdshader")
const TRAIL_STEPS := 14
const FINISH := preload("res://agent/views/visuals/abacus/Finish.gdshader")
const EXIT_DURATION := 1.78
const DISTANCE := 22.0
const FIELD := Vector2(12.0, 12.0)
const MAX_TILES := 29
const ROWS := 7

static var brass_frame: ArrayMesh
static var stone: ArrayMesh

var motion: DialMotion
var machine := Clockwork.new()
var pond := Pond.new()
var spindles: Array[Transform3D] = []
var last_bend := -1.0
var moving := false
var stage := SubViewport.new()
var camera := Camera3D.new()
var beads := MultiMesh.new()
var jade := ShaderMaterial.new()
var ghosts := MultiMesh.new()
var mist := ShaderMaterial.new()
var metal := ShaderMaterial.new()
var petals := MultiMeshInstance3D.new()
var enamel := ShaderMaterial.new()
var crown := MultiMeshInstance3D.new()
var feathers := ShaderMaterial.new()
var finish := ShaderMaterial.new()
var pivot := Vector2.ZERO
var orbit_offset := Vector2.ZERO
var axes := Basis.IDENTITY
var scale_unit := 1.0
var distance := DISTANCE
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


func setup(count: int, movement: DialMotion) -> void:
	motion = movement
	name = "Instrument"
	spindles.resize(count)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.size = Vector2i(2, 2)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.gui_disable_input = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	camera.near = 1.35
	camera.far = 32.0
	stage.add_child(camera)
	stage.add_child(pond)
	pond.setup()
	stage.add_child(machine)
	machine.setup(motion, Vector2(camera.near, camera.far))
	texture = stage.get_texture()
	finish.shader = FINISH
	finish.set_shader_parameter("field", FIELD)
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
	setup_petals(count)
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
	brass_frame.custom_aabb = AABB(Vector3(-12, -9, -1), Vector3(24, 18, 2))
	var arrays: Array = await ExecutorHelper.async_execute_pooled(func() -> Array: return Carving.new().frame_arrays())
	brass_frame.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	pass


func setup_petals(count: int) -> void:
	var leaf := PlaneMesh.new()
	leaf.orientation = PlaneMesh.FACE_Z
	leaf.subdivide_width = 31
	leaf.subdivide_depth = 27
	var wreath := MultiMesh.new()
	wreath.mesh = leaf
	wreath.transform_format = MultiMesh.TRANSFORM_3D
	wreath.instance_count = count
	wreath.custom_aabb = brass_frame.custom_aabb
	for i in range(count):
		wreath.set_instance_transform(i, Transform3D.IDENTITY)
	petals.multimesh = wreath
	enamel.shader = PETALS
	petals.material_override = enamel
	stage.add_child(petals)

	var quill := PlaneMesh.new()
	quill.orientation = PlaneMesh.FACE_Z
	quill.subdivide_width = 39
	quill.subdivide_depth = 55
	var fan := MultiMesh.new()
	fan.transform_format = MultiMesh.TRANSFORM_3D
	fan.mesh = quill
	fan.instance_count = count * 3
	fan.custom_aabb = AABB(Vector3(-11, -11, -4), Vector3(22, 22, 6))
	for i in range(fan.instance_count):
		fan.set_instance_transform(i, Transform3D.IDENTITY)
	feathers.shader = CROWN
	feathers.set_shader_parameter("rim", DialMotion.RADIUS + Carving.RAIL)
	crown.material_override = feathers
	crown.multimesh = fan
	crown.visible = false
	stage.add_child(crown)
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


## Leave a clear border for the swinging seal and the deployed crown.
static func pitch_for(bounds: Vector2) -> float:
	return minf(bounds.x / 13.5, bounds.y / 10.9)


func fit(unit: float) -> void:
	size = FIELD * unit
	sync_resolution()
	pass


## Quantize allocations during a live resize and release MSAA buffers when hidden.
func sync_resolution() -> void:
	var tiles := clampi(ceili(size.x * 2.13 / 128.0), 4, MAX_TILES)
	stage.size = Vector2i(128, 128) * tiles if is_visible_in_tree() else Vector2i(2, 2)
	pass


func palette(light: bool, accent: Color) -> void:
	pond.glaze.set_shader_parameter("daylight", light)
	jade.set_shader_parameter("tint", accent)
	mist.set_shader_parameter("tint", accent)
	mist.set_shader_parameter("daylight", light)
	dust.set_shader_parameter("daylight", light)
	finish.set_shader_parameter("daylight", light)
	pass


func pose(center: Vector2, unit: float, phase: float, gaze: Vector2, ending: float, pulse: Vector3) -> void:
	var arrival := pow(1.0 - smoothstep(0.0, 1.68, phase), 2.0)
	var pitch := 0.305 + 0.038 * sin(phase * 0.43) + gaze.y * 0.11 + arrival * 0.65 + ending * 0.32
	var yaw := 0.135 + 0.084 * sin(phase * 0.33) + gaze.x * 0.15 + arrival * 0.81 - ending * 0.27
	var roll := -0.142 + 0.023 * sin(phase * 0.35) + arrival * 0.16
	moving = last_bend != motion.fold
	if moving:
		last_bend = motion.fold
		for i in range(spindles.size()):
			spindles[i] = motion.spindle(4.0 - i)
		metal.set_shader_parameter("curvature", motion.bend)
		enamel.set_shader_parameter("curvature", motion.bend)
	var arc := smoothstep(0.0, 0.49, motion.fold)
	pitch = lerpf(pitch, 0.147 + 0.11 * gaze.y + 0.14 * sin(0.84 * phase) + 0.53 * arrival, arc)
	yaw = lerpf(yaw, -0.136 + 0.156 * gaze.x + 0.14 * cos(phase * 0.76) - 0.36 * arrival, arc)
	roll = lerpf(roll, motion.rotation, arc)
	pitch += 0.29 * motion.draw - 0.054 * motion.recoil + 0.096 * motion.compression - 0.057 * motion.surge
	yaw += motion.polarity * (0.21 * motion.draw + 0.071 * motion.release - 0.087 * motion.compression)
	roll += motion.polarity * (0.128 * motion.draw + 0.18 * motion.recoil + 0.052 * motion.release - 0.056 * motion.compression)
	# Drop beneath the front rail while the trains emerge, then come
	# up and over the dial to see the separation between the races.
	var t := motion.cue
	var rake := motion.shot_weight * smoothstep(-1.19, -0.71, t) * (1.0 - smoothstep(-0.684, -0.214, t))
	pitch -= 1.197 * rake
	yaw -= motion.polarity * 0.37 * rake
	# Let the rim face the audience at the latch. A real dolly changes
	# the perspective of the spindles and the projected depth of the hub.
	var frontal := motion.force * smoothstep(-0.07, -0.014, motion.light_time) * (1.0 - smoothstep(0.096, 0.287, motion.light_time))
	pitch = lerpf(pitch, 0.036 - 0.17 * motion.dolly, frontal)
	yaw = lerpf(yaw, motion.polarity * (-0.037 + 0.218 * motion.dolly), frontal)
	pitch *= 1.0 - motion.axial
	yaw *= 1.0 - motion.axial
	roll *= 1.0 - motion.axial
	roll += motion.polarity * (0.192 * motion.dolly - 0.032 * motion.jolt)
	axes = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, roll)
	var approach := 1.0 + 0.664 * motion.dolly
	distance = DISTANCE / (approach + 0.264 * rake)
	camera.transform = Transform3D(axes, axes.z * distance)
	# The transparent border travels with the wheel. The MSAA allocation
	# is unchanged even when the blades move outside the original field.
	var field := FIELD * approach
	var zoom := 1.0 - 0.35 * arrival - 0.23 * ending
	zoom *= 1.0 - 0.118 * motion.charge - 0.058 * motion.draw + 0.038 * motion.recoil + 0.061 * motion.release + 0.047 * motion.surge
	zoom *= (1.0 + 0.142 * motion.compression) * approach
	scale_unit = unit * zoom * lens_scale(motion.fold)
	var offset := Vector2(-(1.05 + 0.50 * arc) * sin(yaw), 1.51 * arc * sin(pitch))
	offset.y += arc * 0.61 * exp(-pow(motion.fold - 0.66, 2.0) / 0.029)
	offset = offset.rotated(roll) * zoom
	offset.y += (-0.18 + 0.057 * sin(phase * 1.04) + 0.6 * arrival) * (1.0 - arc)
	offset += Vector2(0.098, -0.12) * motion.release
	pivot = center + unit * offset
	# Keep the render target centred on the window. Shift the optical axis
	# inside it instead of moving the target's edges across the near rail.
	orbit_offset = (center - pivot) * Vector2(1.0, -1.0)
	expose(center, field.x, unit)
	assembly = clampf((phase - 0.28) / 0.62, 0.0, 1.0) * (1.0 - smoothstep(0.18, 0.87, ending))
	machine.pose(assembly, axes.z)
	var strike := motion.light()
	metal.set_shader_parameter("strike_light", strike)
	enamel.set_shader_parameter("strike_light", strike)
	enamel.set_shader_parameter("arrest_cue", motion.impact())
	jade.set_shader_parameter("strike_light", strike)
	metal.set_shader_parameter("assembly", assembly)
	petals.visible = motion.fold > 0.065 and assembly > 0.17
	if petals.visible:
		enamel.set_shader_parameter("assembly", assembly)
		enamel.set_shader_parameter("phase", phase)
		enamel.set_shader_parameter("pulse", pulse)
	# The hinges stay on the circular rail. Stow the last blade before
	# the abacus starts to unfold, including an interrupted turn.
	var contact := motion.light_time
	var deployment := motion.force * (1.0 - smoothstep(2.37, 2.89, contact))
	crown.visible = contact > 0.05 and deployment > 0.001
	if crown.visible:
		feathers.set_shader_parameter("contact", contact)
		feathers.set_shader_parameter("deployment", deployment)
		feathers.set_shader_parameter("polarity", motion.polarity)
	metal.set_shader_parameter("phase", phase)
	metal.set_shader_parameter("pulse", pulse)
	metal.set_shader_parameter("wave", fposmod(phase * 2.34, 18.0) - 9.0)
	jade.set_shader_parameter("phase", phase)
	mist.set_shader_parameter("phase", phase)
	dust.set_shader_parameter("phase", phase)
	pass


func expose(center: Vector2, field: float, unit: float) -> void:
	size = Vector2.ONE * field * unit
	position = center - size * 0.5
	finish.set_shader_parameter("field", Vector2.ONE * field)
	var film := camera.near / (scale_unit * distance)
	var shift := (center - pivot) * Vector2(1.0, -1.0)
	camera.set_frustum(size.y * film, shift * film, camera.near, camera.far)
	pass


## Change the optical gate, never the MSAA allocation. At macro scale a
## tooth that used to occupy six samples now gets the full sensor density.
## The extra border is for the shutter taps, contact shadows and bloom.
func detail(bounds: Vector2, inverse: Transform2D, unit: float) -> void:
	var extent := inverse.x.abs() * bounds.x + inverse.y.abs() * bounds.y
	var span := maxf(extent.x, extent.y) * 1.091
	if span < size.x:
		expose(inverse * (bounds * 0.5), span / unit, unit)
	pass


## Continuous lens travel through three silhouettes. The long rail
## broadens first. The small extra pullback at three quarters of a turn
## clears the upper clasp as it rolls across the far side of the lens.
## A moving min of the horizontal and vertical bounds would jerk here.
static func lens_scale(fold: float) -> float:
	var fan := 0.49 + 0.51 / (1.0 + pow(fold / 0.102, 1.82))
	var clasp := 0.038 * exp(-pow(fold - 0.741, 2.0) / 0.02)
	return fan - clasp


func seat_pond(phase: float, end_age: float, unit: float, flare: float) -> void:
	var lift := maxf(1.0 - smoothstep(0.59, 1.18, phase), smoothstep(0.83, 1.43, end_age))
	var dock := smoothstep(0.43, 0.94, motion.fold)
	enamel.set_shader_parameter("flare", flare)
	var depth := 4.26 * lift
	var factor := 1.0 - depth / distance
	var radius := lerpf(1.72 * dock, 2.76 * unit / scale_unit, lift) * factor
	pond.visible = radius > 0.001
	if not pond.visible:
		return
	var basin := motion.center
	basin.y = minf(basin.y, 3.26)
	var front := Vector3(factor * orbit_offset.x / scale_unit, factor * orbit_offset.y / scale_unit, 4.26)
	var normal := Basis.IDENTITY.slerp(axes, lift)
	pond.transform = Transform3D(normal.scaled(Vector3.ONE * radius), basin.lerp(axes * front, lift))
	pond.ripple(phase, flare)
	pass


## The outer strips contract by the same amount as in Frame.gdshader.
## Each bright tip stays riveted to the rail through the entire roll.
func clasp(side: float) -> Vector2:
	var x := lerpf(4.91, 4.5, smoothstep(0.24, 0.99, motion.fold))
	return on_frame(Vector3(side * x, -Carving.RAIL, 0.27))


func on_frame(flat: Vector3) -> Vector2:
	return project(motion.point(flat))


func project(point: Vector3) -> Vector2:
	var view := point * axes
	return pivot + Vector2(view.x, -view.y) * (scale_unit * distance / (distance - view.z))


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
	var xy := (Vector2.from_angle(angle) * radius + orbit_offset * spread) * (distance - depth) / (distance * scale_unit)
	var arc := axes * Vector3(xy.x, xy.y, depth)
	var center := target.lerp(arc, smoothstep(0.0, 0.67, flight))
	# Lift the centre of the arc toward the camera without pushing the
	# uppermost or lowermost bead over the edge of the film.
	var lift := sin(PI * flight) * 1.48
	var view := center * axes
	var y := absf(view.y * scale_unit / size.y) * distance / (distance - view.z)
	center += axes.z * (lift * (1.0 - 0.94 * smoothstep(0.36, 0.457, y)))
	return center


static func flight_at(phase: float, end_age: float, stagger: float) -> float:
	var entering := 1.0 - smoothstep(0.43 + stagger, 1.23 + stagger, phase)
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
	if not moving and phase >= 1.4 and end_age == 0.0 and flights[index] == 0.0 and state == previous[index]:
		return
	var height := bead_y(row, slide)
	var pose_on_rod := spindles[column].translated_local(Vector3(0, height, 0.0))
	var target := pose_on_rod.origin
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
		var swivel := motion.bend.x * (4.0 - column)
		var spin := Basis(Vector3.BACK, lerpf(swivel, 0.54 * column + time * 1.8, flight)) * Basis(Vector3.RIGHT, 1.5 * flight)
		var radius := (1.0 - 0.74 * smoothstep(0.0, 0.79, flight)) * (1.0 - smoothstep(1.48, EXIT_DURATION, end_age))
		pose_on_rod = Transform3D(spin.scaled(Vector3.ONE * maxf(0.001, radius)), center)
		state.g = maxf(flash, flight)
	# Measure contacts along the rod, even while it rotates away from vertical.
	layout.set_pixel(row, column, Color(height, slide, flash, 1.0 - smoothstep(0.0, 0.18, flight)))
	layout_changed = true
	previous[index] = state
	beads.set_instance_transform(index, pose_on_rod)
	beads.set_instance_custom_data(index, state)
	pass


func place_ghost(slot: int, column: int, row: int, engaged: bool) -> void:
	var stop := Vector3(0.0, bead_y(row, float(engaged)), 0.021)
	ghosts.set_instance_transform(slot, spindles[column].translated_local(stop))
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
