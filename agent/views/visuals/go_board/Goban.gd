extends TextureRect

## Isolated miniature stage. The board is one world unit wide. Its upper face
## is the XZ plane, with positive Z towards the near side of the table.
const JADE := preload("res://agent/views/visuals/go_board/Jade.gdshader")
const STONES := preload("res://agent/views/visuals/go_board/Stones.gdshader")
const MICA := preload("res://agent/views/visuals/go_board/Mica.gdshader")
const BURSTS := 24
const SPARKS := 96
enum Burst { LAND, CAPTURE, LOSS, WIN, COUNT }
const FINISH := preload("res://agent/views/visuals/go_board/Finish.gdshader")
const FIELD := 1.5
const DISTANCE := 2.26
const REST_ANGLE := 49.0
const RADIUS := 0.475
const HEIGHT := 0.203
const THICKNESS := 0.076
const CORNER_STEPS := 12

var stage := SubViewport.new()
var camera := Camera3D.new()
var jade := ShaderMaterial.new()
var lacquer := ShaderMaterial.new()
var finish := ShaderMaterial.new()
var pieces := MultiMesh.new()
var motes := MultiMesh.new()
var dust := ShaderMaterial.new()
var slot := 0
var occupancy: Image
var positions: ImageTexture
var pitch: float
var count := 0
var cursor := Vector2.ZERO
var axes := Basis.IDENTITY
var pivot := Vector2.ZERO
var span := 1.0


func setup(board_size: int, spacing: float) -> void:
	pitch = spacing
	name = "Goban"
	show_behind_parent = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.name = "Table"
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	stage.gui_disable_input = true
	add_child(stage)
	camera.fov = rad_to_deg(2.0 * atan(FIELD * 0.5 / DISTANCE))
	camera.near = 0.5
	camera.far = 4.0
	stage.add_child(camera)
	texture = stage.get_texture()
	finish.shader = FINISH
	material = finish

	occupancy = Image.create_empty(board_size, board_size, false, Image.FORMAT_RGBAF)
	positions = ImageTexture.create_from_image(occupancy)
	jade.shader = JADE
	jade.set_shader_parameter("pitch", pitch)
	jade.set_shader_parameter("layout_map", positions)
	lacquer.shader = STONES
	lacquer.set_shader_parameter("pitch", pitch)
	lacquer.set_shader_parameter("layout_map", positions)
	var table := MeshInstance3D.new()
	table.mesh = carved_table()
	table.material_override = jade
	stage.add_child(table)

	var lens := SphereMesh.new()
	lens.radius = pitch * RADIUS
	lens.height = pitch * HEIGHT * 2.0
	lens.radial_segments = 48
	lens.rings = 22
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.use_custom_data = true
	pieces.mesh = lens
	pieces.instance_count = board_size * board_size * 2
	pieces.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = pieces
	batch.material_override = lacquer
	stage.add_child(batch)

	dust.shader = MICA
	dust.set_shader_parameter("pitch", pitch)
	motes.mesh = QuadMesh.new()
	motes.transform_format = MultiMesh.TRANSFORM_3D
	motes.use_custom_data = true
	motes.instance_count = SPARKS * BURSTS
	motes.visible_instance_count = 0
	motes.custom_aabb = AABB(Vector3(-1.0, -0.1, -1.0), Vector3(2.0, 1.0, 2.0))
	var particles := MultiMeshInstance3D.new()
	particles.multimesh = motes
	particles.material_override = dust
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(particles)
	visibility_changed.connect(sync_resolution)
	pass


func clear_stage() -> void:
	slot = 0
	motes.visible_instance_count = 0
	pieces.visible_instance_count = 0
	cursor = Vector2.ZERO
	pass


func burst(point: Vector2, phase: float, kind: Burst) -> void:
	var pose := Transform3D(Basis.IDENTITY, Vector3(point.x, 0.0, point.y))
	var groups := 6 if kind == Burst.COUNT else 1
	# Preserve sub-second timing on renderers that pack instance data into
	# half floats. The two integral fields also cover runs lasting many hours.
	var data := Color(fmod(phase, 1.0), floorf(fmod(phase, 1024.0)), float(kind), floorf(phase / 1024.0))
	for index in range(groups):
		for particle in range(slot * SPARKS, (slot + 1) * SPARKS):
			motes.set_instance_transform(particle, pose)
			motes.set_instance_custom_data(particle, data)
		motes.visible_instance_count = maxi(motes.visible_instance_count, (slot + 1) * SPARKS)
		slot = (slot + 1) % BURSTS
	pass


## Loft a rounded rectangle through the moulding profile. UV.x is distance
## along the edge, so the engraved band is continuous around all four corners.
static func carved_table() -> ArrayMesh:
	var profile := PackedVector2Array([
		Vector2(0.488, 0.0), Vector2(0.494, -0.0006), Vector2(0.498, -0.003),
		Vector2(0.500, -0.007), Vector2(0.500, -0.011), Vector2(0.499, -0.014),
		Vector2(0.494, -0.018), Vector2(0.493, -0.021), Vector2(0.493, -0.056),
		Vector2(0.495, -0.059), Vector2(0.499, -0.062), Vector2(0.499, -0.066),
		Vector2(0.497, -0.069), Vector2(0.490, -THICKNESS)
	])
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_normal(Vector3.UP)
	mesh.set_uv(Vector2.ZERO)
	mesh.add_vertex(Vector3.ZERO)
	var stride := (CORNER_STEPS + 1) * 4
	for layer in range(profile.size()):
		var section := profile[layer]
		var tangent := profile[mini(layer + 1, profile.size() - 1)] - profile[maxi(0, layer - 1)]
		for index in range(stride):
			@warning_ignore("integer_division")
			var corner := index / (CORNER_STEPS + 1)
			var fraction := float(index % (CORNER_STEPS + 1)) / float(CORNER_STEPS)
			var normal := Vector2.from_angle((float(corner) + fraction) * PI * 0.5)
			var center := Vector2.from_angle((float(corner) + 0.5) * PI * 0.5).sign() * 0.479
			var point := center + normal * (section.x - 0.479)
			var bevel := Vector3(-normal.x * tangent.y, tangent.x, -normal.y * tangent.y).normalized()
			mesh.set_normal(Vector3.UP if layer == 0 else bevel)
			mesh.set_uv(Vector2(corner + fraction * 0.033, -section.y))
			mesh.add_vertex(Vector3(point.x, section.y, point.y))
			var a := layer * stride + index + 1
			var b := layer * stride + (index + 1) % stride + 1
			if layer == 0:
				for vertex: int in [0, a, b]:
					mesh.add_index(vertex)
			else:
				for vertex: int in [a - stride, a, b, a - stride, b, b - stride]:
					mesh.add_index(vertex)
	return mesh.commit()


func resize_stage(width: float) -> void:
	size = Vector2.ONE * ceilf(width * FIELD)
	sync_resolution()
	pass


## Reuse render targets during live resizing. Drop the large MSAA buffers
## when the chat has finished and VisualControl keeps its last effect hidden.
func sync_resolution() -> void:
	var resolution := clampi(ceili(size.x * 1.60 / 128.0) * 128, 256, 4096)
	stage.size = Vector2i.ONE * (resolution if is_visible_in_tree() else 2)
	pass


func set_light(daylight: bool, accent: Color) -> void:
	jade.set_shader_parameter("daylight", daylight)
	jade.set_shader_parameter("tint", accent)
	finish.set_shader_parameter("daylight", daylight)
	dust.set_shader_parameter("daylight", daylight)
	pass


func frame(rect: Rect2, phase: float, aim: Vector2, delta: float, impact: Vector3, echo: Vector3, reveal: float) -> void:
	cursor = cursor.lerp(aim, 1.0 - exp(-delta * 2.7))
	var approach := pow(1.0 - clampf(phase / 2.4, 0.0, 1.0), 2.65)
	var ending := smoothstep(0.0, 0.94, reveal)
	var yaw := -0.28 * approach + (0.058 * sin(phase * 0.24) + cursor.x * 0.066) * (1.0 - ending)
	var elevation := deg_to_rad(REST_ANGLE - 22.0 * approach + 8.0 * ending + 1.6 * cursor.y + 0.68 * sin(phase * 0.34))
	axes = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -elevation)
	span = rect.size.x * (1.0 - 0.08 * ending - 0.12 * approach)
	pivot = rect.get_center() - Vector2.DOWN * span * sin(elevation) * cos(elevation) * 0.25 / DISTANCE
	position = pivot - size * 0.5
	camera.transform = Transform3D(axes, axes.z * DISTANCE)
	camera.fov = rad_to_deg(2.0 * atan(size.y * 0.5 / (DISTANCE * span)))
	finish.set_shader_parameter("far_edge", project_edge(-0.487))
	finish.set_shader_parameter("near_edge", project_edge(0.487))
	jade.set_shader_parameter("phase", phase)
	jade.set_shader_parameter("impact", impact)
	jade.set_shader_parameter("echo", echo)
	jade.set_shader_parameter("reveal", reveal)
	lacquer.set_shader_parameter("impact", impact)
	lacquer.set_shader_parameter("phase", phase)
	dust.set_shader_parameter("phase", phase)
	pass


## Mirror the camera transform for the overlay without a GPU readback.
func project(point: Vector3) -> Vector2:
	var view := point * axes
	return pivot + Vector2(view.x, -view.y) * (span * DISTANCE / (DISTANCE - view.z))


func project_edge(z: float) -> Vector4:
	var left := (project(Vector3(-0.487, -THICKNESS, z)) - position) / size
	var right := (project(Vector3(0.487, -THICKNESS, z)) - position) / size
	return Vector4(left.x, left.y, right.x, right.y)


func begin_batch() -> void:
	count = 0
	occupancy.fill(Color(0.0, 0.0, 0.0, 0.0))
	pass


func show_candidate(cell: Vector2i, opacity: float) -> void:
	occupancy.set_pixelv(cell, Color(0.0, 0.0, 0.0, -opacity))
	pass


func add_lens(cell: Vector2i, point: Vector2, side: int, lift: float, amount: float, dissolving: bool) -> void:
	if amount <= 0.001 or count >= pieces.instance_count:
		return
	var variation := float((cell.x * 19 + cell.y * 67) % 101) / 101.0
	var scale_factor := 1.0 if dissolving else 0.24 + 0.76 * amount
	var axis := Vector3(0.6, 0.0, 0.8)
	var pose := Basis(axis, (variation - 0.5) * lift * 0.55).scaled(Vector3.ONE * scale_factor)
	var center := Vector3(point.x, (HEIGHT + lift) * pitch, point.y)
	pieces.set_instance_transform(count, Transform3D(pose, center))
	pieces.set_instance_custom_data(count, Color(float(side), amount, variation, float(dissolving)))
	count += 1
	if not dissolving or occupancy.get_pixelv(cell).a == 0.0:
		occupancy.set_pixelv(cell, Color(float(side), lift, 0.0, amount))
	pass


## The layout stores side, height, contest status and opacity. Negative
## opacity is a preview on the surface, negative status is an open liberty.
func set_contest(cell: Vector2i, occupied: bool) -> void:
	var data := occupancy.get_pixelv(cell)
	data.b = 1.0 if occupied else -1.0
	occupancy.set_pixelv(cell, data)
	pass


func end_batch() -> void:
	pieces.visible_instance_count = count
	positions.update(occupancy)
	pass
