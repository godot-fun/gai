class_name BlackRubiksCube
extends VisualEffect

## Godot translation of statico/cool-web-fx's Three.js "Black Rubik's Cube".
## Twenty-seven rounded cubies share one mesh and draw from five deterministic near-black
## finishes. A small studio-light rig replaces Three.js' RoomEnvironment reflections.

const CUBIE_SIZE := 0.96
const CUBIE_GAP := 1.0
const CORNER_RADIUS := 0.045
const CORNER_SEGMENTS := 3
const BASE_ROTATION := Vector3(-0.32, 0.6, 0.0)
const POINTER_YAW_RANGE := 1.15
const POINTER_PITCH_RANGE := 0.5
const POINTER_DAMPING := 4.5
const TURN_DURATION := 1.25
const TURN_PAUSE := 0.45
const CAMERA_POSITION := Vector3(7.4, 6.0, 9.88)

var container: SubViewportContainer
var viewport: SubViewport
var environment: Environment
var cube: Node3D
var turn_pivot: Node3D
var cubie_mesh: ArrayMesh
var finishes: Array[StandardMaterial3D] = []
var finish_textures: Dictionary[int, ImageTexture] = {}
var cubies: Array[MeshInstance3D] = []
var cubie_coordinates: Dictionary[int, Vector3i] = {}
var turning_cubies: Array[MeshInstance3D] = []
var turn_axis := Vector3i.UP
var turn_layer: int = 0
var turn_direction: int = 1
var turn_elapsed: float = 0.0
var turn_index: int = 0
var turn_active: bool = false
var turn_cooldown: float = 0.7
var pointer_yaw: float = BASE_ROTATION.y
var pointer_pitch: float = BASE_ROTATION.x
var drift_time: float = 0.0


func _ready() -> void:
	super._ready()
	build_effect()
	pass


func _process(delta: float) -> void:
	if viewport == null:
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if is_visible_in_tree() and cube != null:
		var step := minf(delta, 0.1)
		update_pointer_rotation(step)
		step_layer_turn(step)
	pass


## The cube leans toward the pointer and eases back with exponential damping; a slow sine drift
## keeps the metal finishes reading even while the pointer rests over the chat.
func update_pointer_rotation(delta: float) -> void:
	drift_time += delta
	var view := size.max(Vector2.ONE)
	var look := ((get_local_mouse_position() - view * 0.5) / view).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	var target := pointer_target_rotation(look, drift_time)
	var blend := 1.0 - exp(-POINTER_DAMPING * delta)
	pointer_yaw = lerpf(pointer_yaw, target.y, blend)
	pointer_pitch = lerpf(pointer_pitch, target.x, blend)
	cube.rotation = Vector3(pointer_pitch, pointer_yaw, target.z)
	pass


## [param look] is the pointer offset from the overlay centre on a -0.5..0.5 scale.
static func pointer_target_rotation(look: Vector2, drift: float) -> Vector3:
	var yaw := BASE_ROTATION.y - look.x * 2.0 * POINTER_YAW_RANGE + sin(drift * 0.11) * 0.05
	var pitch := BASE_ROTATION.x - look.y * 2.0 * POINTER_PITCH_RANGE + sin(drift * 0.07 + 1.1) * 0.035
	return Vector3(pitch, yaw, BASE_ROTATION.z)


func build_effect() -> void:
	container = SubViewportContainer.new()
	container.name = "BlackRubiksCubeViewport"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post_material := ShaderMaterial.new()
	post_material.shader = load("res://agent/views/visuals/black_rubiks_cube/BlackRubiksPost.gdshader") as Shader
	container.material = post_material
	add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	viewport = SubViewport.new()
	viewport.name = "StudioScene"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)

	build_environment()
	build_camera()
	build_lights()
	build_cube()
	pass


func build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.18
	environment.ssao_enabled = true
	environment.ssao_radius = 1.25
	environment.ssao_intensity = 1.35
	environment.ssao_power = 1.55
	# Three.js' RoomEnvironment is not a visible backdrop: PMREM only exposes its bright
	# studio panels to metallic reflections. A procedural equirectangular Sky provides the
	# same input while BG_CLEAR_COLOR keeps the SubViewport alpha transparent.
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = make_studio_panorama()
	var studio_sky := Sky.new()
	studio_sky.radiance_size = Sky.RADIANCE_SIZE_256
	studio_sky.sky_material = sky_material
	environment.sky = studio_sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	pass


func build_camera() -> void:
	var camera := Camera3D.new()
	camera.fov = 32.0
	camera.near = 0.1
	camera.far = 100.0
	camera.transform = Transform3D(Basis.looking_at(-CAMERA_POSITION, Vector3.UP), CAMERA_POSITION)
	viewport.add_child(camera)
	pass


func build_lights() -> void:
	# Match the reference's product-lighting rig: a strong neutral key across the top,
	# a softer front fill, and a cool rear rim that separates the black silhouette.
	add_directional_light(Color.WHITE, 2.0, Vector3(5.0, 8.0, 6.0))
	add_directional_light(Color.WHITE, 0.7, Vector3(-6.0, 1.0, 4.0))
	add_directional_light(Color("bcd2ff"), 1.6, Vector3(-4.0, 3.0, -6.0))
	pass


func add_directional_light(color: Color, energy: float, pos: Vector3) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = false
	light.transform = Transform3D(Basis.looking_at(-pos.normalized(), Vector3.UP), pos)
	viewport.add_child(light)
	pass


## Neutral studio dome with three broad softboxes. Large smooth sources keep highlights stable
## while the cube rotates, avoiding the liquid/oil-film motion caused by narrow HDR strips.
func make_studio_panorama() -> ImageTexture:
	const WIDTH := 512
	const HEIGHT := 256
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBAF)
	var panels: Array[Vector4] = [
		Vector4(0.14, 0.30, 0.18, 0.24),
		Vector4(0.52, 0.18, 0.22, 0.13),
		Vector4(0.84, 0.42, 0.13, 0.28),
	]
	for y: int in HEIGHT:
		var v := (float(y) + 0.5) / float(HEIGHT)
		for x: int in WIDTH:
			var u := (float(x) + 0.5) / float(WIDTH)
			var horizon := exp(-pow((v - 0.48) / 0.38, 2.0)) * 0.018
			var light := 0.014 + horizon
			for panel: Vector4 in panels:
				var du := absf(u - panel.x)
				du = minf(du, 1.0 - du)
				var dv := absf(v - panel.y)
				var distance_squared := pow(du / panel.z, 4.0) + pow(dv / panel.w, 4.0)
				light += exp(-distance_squared * 2.1) * 0.34
			image.set_pixel(x, y, Color(light * 1.005, light, light * 0.995, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func build_cube() -> void:
	cubie_mesh = make_rounded_box_mesh(CUBIE_SIZE, CORNER_RADIUS, CORNER_SEGMENTS)
	finish_textures = make_finish_textures()
	var finish_layout := make_finish_layout()
	cube = Node3D.new()
	cube.name = "Cube"
	cube.rotation = BASE_ROTATION
	viewport.add_child(cube)
	turn_pivot = Node3D.new()
	turn_pivot.name = "TurnPivot"
	cube.add_child(turn_pivot)

	var cubie_index := 0
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for z: int in range(-1, 2):
				var coordinate := Vector3i(x, y, z)
				var cubie := MeshInstance3D.new()
				cubie.name = "Cubie_%d_%d_%d" % [x, y, z]
				cubie.mesh = cubie_mesh
				cubie.position = Vector3(x, y, z) * CUBIE_GAP
				var base_material := make_unique_material(coordinate, finish_layout[cubie_index])
				finishes.append(base_material)
				cubie.material_override = base_material
				cube.add_child(cubie)
				cubies.append(cubie)
				cubie_coordinates[cubie.get_instance_id()] = coordinate
				cubie_index += 1
	pass


## Fixed family counts keep the cube visually balanced: glossy 6, satin 5, soft 5,
## rubber 3, brushed 3, grain 3 and perforated 2. The seeded shuffle is stable.
static func make_finish_layout() -> Array[int]:
	var layout: Array[int] = []
	var counts: Array[int] = [6, 5, 5, 3, 3, 3, 2]
	for family: int in counts.size():
		for count: int in counts[family]:
			layout.append(family)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for index: int in range(layout.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var value := layout[index]
		layout[index] = layout[swap_index]
		layout[swap_index] = value
	return layout


## Every cubie receives its own material resource. Family values establish the finish,
## while coordinate-seeded variation prevents repeated blocks from reflecting identically.
func make_unique_material(coordinate: Vector3i, family: int) -> StandardMaterial3D:
	var roughness_values: Array[float] = [0.19, 0.36, 0.56, 0.84, 0.42, 0.68, 0.90]
	var metallic_values: Array[float] = [0.58, 0.44, 0.30, 0.08, 0.65, 0.20, 0.12]
	var rng := RandomNumberGenerator.new()
	rng.seed = absi((coordinate.x + 2) * 73_856_093 ^ (coordinate.y + 2) * 19_349_663 ^ (coordinate.z + 2) * 83_492_791)
	var base_material := StandardMaterial3D.new()
	var black_level := clampf(0.090 + rng.randf_range(-0.014, 0.014), 0.070, 0.110)
	base_material.albedo_color = Color(black_level, black_level, black_level * rng.randf_range(1.0, 1.025), 1.0)
	base_material.roughness = clampf(roughness_values[family] + rng.randf_range(-0.035, 0.035), 0.12, 0.96)
	base_material.metallic = clampf(metallic_values[family] + rng.randf_range(-0.045, 0.045), 0.0, 0.80)
	if finish_textures.has(family):
		base_material.roughness_texture = finish_textures[family]
		base_material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		base_material.uv1_scale = Vector3.ONE * rng.randf_range(0.88, 1.18)
		base_material.uv1_offset = Vector3(rng.randf(), rng.randf(), 0.0)
	return base_material


func make_finish_textures() -> Dictionary[int, ImageTexture]:
	return {
		4: make_finish_texture(0), # directional brushed metal
		5: make_finish_texture(1), # powder-coated grain
		6: make_finish_texture(2), # regular perforation field
	}


func make_finish_texture(kind: int) -> ImageTexture:
	var image := Image.create(128, 128, false, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8100 + kind
	for y: int in 128:
		for x: int in 128:
			var grey := 0.7
			match kind:
				0:
					grey = 0.44 + 0.14 * sin(float(x) * 1.35) + rng.randf_range(-0.035, 0.035)
				1:
					grey = 0.48 + rng.randf() * 0.28
					if rng.randf() < 0.028:
						grey = 0.92
				2:
					var row := y / 12
					var center_x := posmod(x - (6 if int(row) % 2 else 0), 12) - 6
					var center_y := posmod(y, 12) - 6
					grey = 0.10 if Vector2(center_x, center_y).length_squared() < 10.5 else 0.96
			grey = clampf(grey, 0.04, 1.0)
			image.set_pixel(x, y, Color(grey, grey, grey))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func step_layer_turn(delta: float) -> void:
	if not turn_active:
		turn_cooldown -= delta
		if turn_cooldown <= 0.0:
			begin_layer_turn()
		return
	turn_elapsed = minf(turn_elapsed + delta, TURN_DURATION)
	var progress := turn_elapsed / TURN_DURATION
	var eased := progress * progress * (3.0 - 2.0 * progress)
	turn_pivot.rotation = Vector3(turn_axis) * (float(turn_direction) * PI * 0.5 * eased)
	if progress >= 1.0:
		finish_layer_turn()
	pass


func begin_layer_turn() -> void:
	var axes: Array[Vector3i] = [Vector3i.UP, Vector3i.RIGHT, Vector3i(0, 0, 1)]
	turn_axis = axes[(turn_index / 3) as int % axes.size()]
	turn_layer = turn_index % 3 - 1
	turn_direction = 1 if turn_index % 2 == 0 else -1
	turn_index += 1
	turn_elapsed = 0.0
	turn_active = true
	turning_cubies.clear()
	turn_pivot.rotation = Vector3.ZERO
	for cubie: MeshInstance3D in cubies:
		var coordinate: Vector3i = cubie_coordinates[cubie.get_instance_id()]
		var layer_coordinate := coordinate.x * turn_axis.x + coordinate.y * turn_axis.y + coordinate.z * turn_axis.z
		if layer_coordinate == turn_layer:
			cubie.reparent(turn_pivot, true)
			turning_cubies.append(cubie)
	pass


func finish_layer_turn() -> void:
	for cubie: MeshInstance3D in turning_cubies:
		var coordinate: Vector3i = cubie_coordinates[cubie.get_instance_id()]
		var rotated := rotate_coordinate(coordinate, turn_axis, turn_direction)
		cubie.reparent(cube, true)
		cubie.position = Vector3(rotated) * CUBIE_GAP
		cubie_coordinates[cubie.get_instance_id()] = rotated
	turning_cubies.clear()
	turn_pivot.rotation = Vector3.ZERO
	turn_active = false
	turn_cooldown = TURN_PAUSE
	pass


static func rotate_coordinate(coordinate: Vector3i, axis: Vector3i, direction: int) -> Vector3i:
	var result := coordinate
	if axis == Vector3i.RIGHT:
		result = Vector3i(coordinate.x, -coordinate.z, coordinate.y)
	elif axis == Vector3i.UP:
		result = Vector3i(coordinate.z, coordinate.y, -coordinate.x)
	else:
		result = Vector3i(-coordinate.y, coordinate.x, coordinate.z)
	if direction < 0:
		return rotate_coordinate(rotate_coordinate(rotate_coordinate(coordinate, axis, 1), axis, 1), axis, 1)
	return result


## Builds a shared bevelled cube by projecting subdivided box faces onto a rounded-box surface.
static func make_rounded_box_mesh(cube_size: float, radius: float, segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	append_rounded_face(vertices, normals, uvs, indices, Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.BACK, Vector3.LEFT, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.RIGHT, Vector3.BACK, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.LEFT, Vector3.FORWARD, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.UP, Vector3.RIGHT, Vector3.BACK, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD, cube_size, radius, segments)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func append_rounded_face(vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array,
		direction: Vector3, axis_u: Vector3, axis_v: Vector3, cube_size: float, radius: float, segments: int) -> void:
	var start := vertices.size()
	var half := cube_size * 0.5
	var inner := half - radius
	var samples := rounded_axis_samples(half, inner, segments)
	var side_vertices := samples.size()
	for row: int in side_vertices:
		var v := samples[row]
		for column: int in side_vertices:
			var u := samples[column]
			var box_point := direction * half + axis_u * u + axis_v * v
			var core := Vector3(clampf(box_point.x, -inner, inner), clampf(box_point.y, -inner, inner), clampf(box_point.z, -inner, inner))
			var offset := box_point - core
			vertices.append(core + offset.normalized() * radius)
			normals.append(offset.normalized())
			uvs.append(Vector2(u / cube_size + 0.5, 0.5 - v / cube_size))
	for row: int in range(side_vertices - 1):
		for column: int in range(side_vertices - 1):
			var a := start + row * side_vertices + column
			var b := a + 1
			var c := a + side_vertices
			var d := c + 1
			# axis_u × axis_v points inward for every face because Godot treats clockwise
			# triangles as front-facing. The rounded shell is visible and its interior is culled.
			indices.append_array(PackedInt32Array([a, b, d, a, d, c]))
	pass


## Samples the bevel itself and explicitly includes both flat-face boundaries. Uniform samples
## across the whole face made the nominal 0.10 bevel almost twice as wide.
static func rounded_axis_samples(half: float, inner: float, segments: int) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	for index: int in range(segments + 1):
		samples.append(lerpf(-half, -inner, float(index) / float(segments)))
	samples.append(inner)
	for index: int in range(1, segments + 1):
		samples.append(lerpf(inner, half, float(index) / float(segments)))
	return samples
