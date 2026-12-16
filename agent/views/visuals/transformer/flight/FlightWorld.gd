extends Control

## An isolated perspective scene. Chat remains in its own canvas and is
## sampled only by Threshold during the lift-off and final approach.
const FlightPath := preload("FlightPath.gd")
const ChatAnchors := preload("ChatAnchors.gd")
const Flow := preload("../TransformerFlow.gd")
const Imprint := preload("../TransformerImprint.gd")
const POINTS_PER_BATCH := 128
const SKY := preload("Atmosphere.gdshader")
const FOLIO := preload("Folio.gdshader")
const COLUMNS := preload("Columns.gdshader")
const SYNAPSE := preload("Synapse.gdshader")
const EXCHANGE := preload("Exchange.gdshader")
const NEURONS := preload("Neurons.gdshader")
const TIDES := preload("Tides.gdshader")
const FOAM := preload("Foam.gdshader")
const IRIS := preload("Iris.gdshader")
const ORBITS := preload("Orbit.gdshader")
const SUN := preload("Readout.gdshader")
const CORONA := preload("Corona.gdshader")
const WIND := preload("Dust.gdshader")
const CANDIDATES := preload("Candidates.gdshader")
const REENTRY := preload("Reentry.gdshader")
const WAKE := preload("Wake.gdshader")
const SHADE := preload("Shade.gdshader")
const MOTES := preload("Motes.gdshader")
const PASSENGER := preload("Passenger.gdshader")
const LENS := preload("Lens.gdshader")
const THRESHOLD := preload("Threshold.gdshader")

var path := FlightPath.new()
var skip_hint: Label
var anchors := ChatAnchors.new()
var stage := SubViewport.new()
var screen := TextureRect.new()
var camera := Camera3D.new()
var imprint := Imprint.new()
var lens := ShaderMaterial.new()
var threshold := ShaderMaterial.new()
var exchange: ShaderMaterial
var trails: ShaderMaterial
var passenger: ShaderMaterial
var shade: ShaderMaterial
var materials: Array[ShaderMaterial] = []
var grains := ArrayMesh.new()
var groups: Array[MultiMeshInstance3D] = []
var windows: Array[Vector2] = []
var wake := PackedVector3Array()
var origin := Vector3(0.42, 0.34, 0.036)
var destination := Vector3(0.34, 0.59, 0.036)
var hero := Vector2(0.5, 0.5)
var last_frame := -1.0
var warm_start := -1
var activity := 0.0
var active := true
var returning := false
var anchored := false
var target_size := Vector2(1600, 900)


func setup(flow: Flow, view: Vector2, film: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The user bubble has an animated border at z = 10. The transition
	# samples the finished page, including that border, before it moves.
	z_index = 20
	path.film = film
	path.source = FlightPath.subject(flow.sequence.pieces, true)
	flow.sequence.focus(flow.sequence.pieces.rfind(path.source))
	wake.resize(13)
	stage.own_world_3d = true
	stage.gui_disable_input = true
	stage.handle_input_locally = false
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	imprint.setup(stage)
	imprint.refresh(flow)
	imprint.stamp_word(path.source)
	imprint.update_plate()
	build_camera()
	build_regions(flow.sequence)
	build_screen()
	frame(view)
	sync_palette()
	pass


func build_camera() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = env
	camera.near = 0.055
	camera.far = 155.0
	camera.current = true
	stage.add_child(camera)
	pass


## Regions share a coordinate system. Each distance interval overlaps its
## neighbours, so nearer geometry can occlude the world we are entering.
func build_regions(sequence: Flow.Sequence) -> void:
	build_grains()
	var quad := QuadMesh.new()
	add_batch(SKY, quad, 1).render_priority = -127
	add_grains(MOTES, 26800)
	var type_field := add_grains(FOLIO, 36160, -10.0, 38.0)
	type_field.set_shader_parameter("plate", imprint.plate.get_texture())
	type_field.set_shader_parameter("letters", imprint.bounds)
	add_batch(COLUMNS, BoxMesh.new(), 56 * 52, -10.0, 82.0)
	var wire := strip(64)
	var nerves := add_batch(SYNAPSE, wire, 42 * 84 + 41 * 5 * 16, 4.0, 137.0)
	nerves.set_shader_parameter("links", sequence.links)
	add_grains(NEURONS, 42 * 1810, 4.0, 137.0)
	exchange = add_batch(EXCHANGE, wire, 42 * 13, 41.0, 133.0)
	exchange.set_shader_parameter("plate", imprint.plate.get_texture())
	exchange.set_shader_parameter("word", imprint.word_rect)
	exchange.render_priority = 82
	add_batch(TIDES, strip(144), 13 * 216, 51.0, 191.0)
	add_grains(FOAM, 216 * 365 * 2, 51.0, 191.0)
	var plate := PlaneMesh.new()
	plate.subdivide_width = 5
	plate.subdivide_depth = 31
	add_batch(IRIS, plate, FlightPath.GATES * 48, 24.0, 218.0)
	add_batch(ORBITS, wire, FlightPath.GATES * 216, 98.0, 211.0)
	add_batch(SUN, quad, 1, 153.0, 231.5).render_priority = -81
	add_batch(CORONA, wire, 18 * 136, 155.0, 242.0)
	add_grains(WIND, 120000, 155.0, 242.0)
	add_batch(CANDIDATES, wire, 48 * 12, 180.0, 219.0)
	add_batch(REENTRY, strip(14), 13824, 205.0, 298.0)
	trails = add_batch(WAKE, wire, 112)
	trails.render_priority = 80
	shade = add_batch(SHADE, quad, 1)
	shade.render_priority = 81
	passenger = add_grains(PASSENGER, 30208)
	passenger.render_priority = 84
	passenger.set_shader_parameter("plate", imprint.plate.get_texture())
	passenger.set_shader_parameter("word", imprint.word_rect)
	expose_context(sequence)
	pass


## Lens works on the 3D viewport. Threshold is the only pass on the main
## canvas and reads the real chat page underneath the camera.
func build_screen() -> void:
	lens.shader = LENS
	var glass := ColorRect.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.material = lens
	stage.add_child(glass)
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	threshold.shader = THRESHOLD
	screen.material = threshold
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture = stage.get_texture()
	add_child(screen)
	pass


func sync_palette() -> void:
	threshold.set_shader_parameter("night", ThemeColor.is_dark_theme())
	var tint := VisualColor.neon_color(ThemeColor.accent_theme_color())
	for paint in materials:
		paint.set_shader_parameter("tint", tint)
	pass


func frame(view: Vector2) -> void:
	target_size = view.max(Vector2(2, 2))
	size = target_size
	screen.size = target_size
	var scale_factor := minf(1.0, minf(2880.0 / size.x, 1620.0 / size.y))
	stage.size = Vector2i((size * scale_factor).round())
	pass


## The vertex shader positions the grains in world space. An identity
## transform per grain would cost about 22 MiB. Reuse one mesh with 128
## quads instead. Its local Z is the index inside the current batch.
func build_grains() -> void:
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in POINTS_PER_BATCH:
		var start := points.size()
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			uv.append(corner)
			points.append(Vector3(corner.x, corner.y, i))
		for j in [0, 1, 2, 0, 2, 3]:
			indices.append(start + j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	grains.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	pass


func add_grains(shader: Shader, amount: int, start: float = -100.0, finish: float = 400.0) -> ShaderMaterial:
	var batches := ceili(float(amount) / POINTS_PER_BATCH)
	var paint := add_batch(shader, grains, batches, start, finish)
	paint.set_shader_parameter("packet", Vector2i(POINTS_PER_BATCH, amount))
	return paint


static func strip(segments: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var lanes := PackedVector2Array()
	for i in segments + 1:
		var u := float(i) / segments
		for j in 2:
			points.append(Vector3(u, j, 0.0))
			lanes.append(Vector2(u, j))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = lanes
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func add_batch(shader: Shader, mesh: Mesh, amount: int, start: float = -100.0, finish: float = 400.0) -> ShaderMaterial:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = amount
	var matrices := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	while matrices.size() < amount * 12:
		matrices.append_array(matrices)
	matrices.resize(amount * 12)
	mm.buffer = matrices
	mm.custom_aabb = AABB(Vector3(-96, -96, -380), Vector3(192, 192, 428))
	var group := MultiMeshInstance3D.new()
	group.multimesh = mm
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := ShaderMaterial.new()
	paint.shader = shader
	group.material_override = paint
	stage.add_child(group)
	materials.append(paint)
	groups.append(group)
	windows.append(Vector2(start, finish))
	return paint


func expose_context(seq: Flow.Sequence) -> void:
	for paint in materials:
		paint.set_shader_parameter("signature", seq.context)
		paint.set_shader_parameter("encoding", seq.embeddings)
		paint.set_shader_parameter("residual", seq.layers)
		paint.set_shader_parameter("attention", seq.attention)
		paint.set_shader_parameter("bins", seq.spectrum)
		paint.set_shader_parameter("count", seq.pieces.size())
	pass


func project(point: Vector3, focal: float) -> Vector2:
	var local := path.pose.affine_inverse() * point
	return Vector2(0.5, 0.5) + Vector2(local.x, -local.y) * focal / maxf(0.001, -local.z) / Vector2(stage.size)


## Reconstruct the letter in world space from its desired position on the
## film. Its depth and angular size can then change independently. At each
## end of the rail its projection coincides with the shaped text.
func update_hero(focal: float, axis: Vector2, gate: float) -> void:
	var t := path.time
	var m := path.motion
	var gold := smoothstep(17.2, 18.62, t)
	var returning_word := t > FlightPath.WAIT
	var lock := destination if returning_word else origin
	var pin := Vector2(lock.x, lock.y)
	var arrival := smoothstep(18.31, 19.53, t)
	var diffusion := smoothstep(15.83, 17.74, t)
	var dive := smoothstep(2.7, 4.64, t)
	var departure := smoothstep(20.08, 21.62, t)
	var roaming := dive * (1.0 - smoothstep(15.0, 17.88, t)) + departure
	var look := Vector2(0.5, 0.5).lerp(axis, 0.47)
	var wobble := Vector2(0.118 * sin(m * 1.35 + 0.51), 0.078 * cos(1.72 * m - 1.2))
	var aim := look + (wobble + Vector2(-0.035, 0.087)) * roaming
	if t > 15.45 and t < 20.77:
		var solar := project(Vector3(0, 0, -231), focal)
		aim = aim.lerp(solar, smoothstep(15.45, 16.99, t) * (1.0 - smoothstep(20.13, 20.77, t)))
	var pursuit := smoothstep(0.08, 0.99, gate)
	hero = pin.lerp(aim, pursuit)
	hero += gate * (1.0 - gate) * Vector2(0.18, -0.41 if returning_word else 0.33)
	var depth := lerpf(3.9, 6.8 + 1.75 * sin(t * 1.5), roaming)
	var view_height := stage.size.y * depth / focal
	var size_at_focus := 0.38 + 0.08 * sin(t * 2.04)
	size_at_focus = lerpf(size_at_focus, 0.161 + 0.038 * sin(t * 2.15) + 0.031 * cos(t * 3.3), roaming)
	if returning_word:
		size_at_focus = lerpf(0.344 + 0.029 * sin(t * 2.26), 0.205, departure)
		size_at_focus += 0.16 * exp(-pow((t - 20.88) * 3.42, 2))
	else:
		size_at_focus *= 1.0 - 0.68 * diffusion
	var rect := imprint.word_rect
	var span := minf(2.05, 1.44 * target_size.x / target_size.y)
	var scale_limit := minf(1.0, span * rect.w / maxf(rect.z, 1.0))
	var em := lerpf(lock.z * 1.29, size_at_focus * scale_limit, smoothstep(0.0, 0.88, gate))
	var local := Vector3((hero.x - 0.5) * float(stage.size.x) / stage.size.y, 0.5 - hero.y, 0.0) * view_height
	local.z = -depth
	var lead := path.pose * local
	var dissolve := diffusion * (1.0 - arrival)
	var alpha := 1.0 - smoothstep(0.51, 1.0, dissolve)
	if returning_word and path.result.is_empty():
		alpha = 0.0
	advance_wake(lead)
	for paint in [passenger, shade, trails, exchange]:
		paint.set_shader_parameter("lead", Vector4(lead.x, lead.y, lead.z, em * view_height))
		paint.set_shader_parameter("ride", Vector4(alpha, gold, dissolve, gate))
	shade.set_shader_parameter("wide", maxf(1.0, rect.z / maxf(1.0, rect.w)))
	passenger.set_shader_parameter("wake", wake)
	trails.set_shader_parameter("wake", wake)
	threshold.set_shader_parameter("em", lock.z)
	threshold.set_shader_parameter("focus", Vector4(pin.x, pin.y, hero.x, hero.y))
	var glow := smoothstep(0.04, 0.38, t) * (1.0 - smoothstep(FlightPath.HOME, FlightPath.END, t))
	# A tool-only turn lands as light. Keep its spark lit until the live
	# canvas takes over, even when there is no public glyph to anchor it.
	if not anchored and (not returning_word or path.winding_down):
		glow *= smoothstep(0.07, 0.28, gate)
	threshold.set_shader_parameter("gate", Vector4(gate, float(returning_word), glow, target_size.x / target_size.y))
	threshold.set_shader_parameter("time", m)
	lens.set_shader_parameter("subject", hero)
	pass


func advance_wake(lead: Vector3) -> void:
	var m := path.motion
	var jump := last_frame < 0.0 or m - last_frame > 0.26 or m < last_frame
	if not jump and m > last_frame:
		var delta := m - last_frame
		# Each tap trails its predecessor by 1/43 story seconds. Integrating
		# small steps keeps that length when a reply speeds past the lens.
		var steps := ceili(delta * 100.0)
		var before := wake[0]
		for j in steps:
			wake[0] = before.lerp(lead, float(j) / steps)
			for i in range(wake.size() - 1, 0, -1):
				wake[i] = wake[i].lerp(wake[i - 1], delta * 43.0 / steps)
	if jump:
		wake.fill(lead)
	wake[0] = lead
	last_frame = m
	pass


## The GL driver builds a material on its first real draw. Spread those
## draws over the quiet start, behind the unmodified page. Draw only one
## instance of each batch until the lens begins to move.
func prepare_batches() -> void:
	var warm := path.time < FlightPath.TAKEOFF
	if warm and path.time > 0.04 and warm_start < 0:
		warm_start = Engine.get_frames_drawn()
	var phase := Engine.get_frames_drawn() - warm_start
	for i in groups.size():
		var group := groups[i]
		var bounds := windows[i]
		if warm:
			group.visible = warm_start >= 0 and i == phase
			if group.visible:
				group.multimesh.visible_instance_count = 1
		else:
			group.visible = path.distance >= bounds.x and path.distance <= bounds.y
			if group.visible and group.multimesh.visible_instance_count == 1:
				group.multimesh.visible_instance_count = -1
	pass


func can_warm_canvas() -> bool:
	return path.time < FlightPath.TAKEOFF and warm_start >= 0 and Engine.get_frames_drawn() - warm_start >= groups.size()


## A long wait should always have a discoverable way out, without a
## persistent toolbar in the camera's field of view.
func show_skip_hint() -> void:
	if path.film or path.wait_time < 2.4:
		return
	if skip_hint == null:
		skip_hint = Label.new()
		skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		skip_hint.add_theme_font_override("font", Fonts.medium())
		skip_hint.add_theme_font_size_override("font_size", Typography.body_medium)
		skip_hint.add_theme_color_override("font_color", Color.WHITE)
		skip_hint.add_theme_color_override("font_outline_color", Color.BLACK)
		skip_hint.add_theme_constant_override("outline_size", ControlSize.border_md)
		add_child(skip_hint)
		skip_hint.text = I18n.t("agent.transformer.return_to_chat")
		skip_hint.size.x = size.x
		skip_hint.position.y = size.y - skip_hint.size.y - Margin.ma_6
	skip_hint.modulate.a = 0.68 * smoothstep(2.4, 3.2, path.wait_time) * (1.0 - smoothstep(FlightPath.WAIT, 18.85, path.time))
	pass


func track_words(flow: Flow) -> void:
	var t := path.time
	if t <= 0.78:
		var point := anchors.locate(self, path.source, false)
		anchored = point.z > 0.0
		if anchored:
			origin = point
	if not returning and t > FlightPath.WAIT:
		returning = true
		anchored = false
		path.result = anchors.choose_result(self, path.result, flow.answer)
		if not path.result.is_empty():
			imprint.stamp_word(path.result)
			imprint.update_plate()
			passenger.set_shader_parameter("word", imprint.word_rect)
	if t >= 20.1:
		var point := anchors.locate(self, path.result, true)
		anchored = point.z > 0.0
		if anchored:
			destination = point
	pass


func render(flow: Flow) -> void:
	if not active:
		return
	show_skip_hint()
	track_words(flow)
	path.steer(flow.pointer)
	var t := path.time
	camera.transform = path.pose
	camera.fov = path.fov
	var focal := 0.5 * stage.size.y / tan(deg_to_rad(path.fov * 0.5))
	var axis := project(FlightPath.rail(path.distance + 10.0), focal)
	var aspect := float(stage.size.x) / stage.size.y
	var clock := Vector4(t, path.motion, path.distance, path.velocity)
	var optics := Vector4(focal, stage.size.y, aspect, stage.size.y / 1080.0)
	var vanishing := Vector3((axis.x * 2.0 - 1.0) * aspect, 1.0 - axis.y * 2.0, 0.0)
	var gate := smoothstep(FlightPath.TAKEOFF, 3.16, t) * (1.0 - smoothstep(21.6, FlightPath.HOME, t))
	# Use only the intensity and timing of live events to breathe with
	# the run. Their private text and tool arguments do not enter the scene.
	var pulse := flow.reasoning
	for tool in flow.tool_motion:
		pulse = maxf(pulse, tool.x * (0.64 + 0.32 * sin(tool.y * 4.0)))
	activity = lerpf(activity, pulse, 1.0 - exp(-maxf(path.motion - last_frame, 0.0) * 6.0))
	update_hero(focal, axis, gate)
	prepare_batches()
	for i in materials.size():
		if groups[i].visible:
			var paint := materials[i]
			paint.set_shader_parameter("clock", clock)
			paint.set_shader_parameter("optics", optics)
			paint.set_shader_parameter("axis", vanishing)
			paint.set_shader_parameter("activity", activity)
	lens.set_shader_parameter("frame", Vector4(axis.x, axis.y, path.velocity, smoothstep(20.1, 21.78, t)))
	lens.set_shader_parameter("motion", path.motion)
	lens.set_shader_parameter("dissolve", 0.66 * exp(-pow((t - 21.15) * 4.28, 2)))
	pass


func stop() -> void:
	active = false
	path.source = ""
	path.result = ""
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	imprint.reset()
	anchors.bind(null)
	visible = false
	pass
