extends SubViewport

## A second camera lives on the other side of the eclipse. Its image is
## sampled only inside the opening, then across the whole view at depth.
const SKY := preload("Waterlight.gdshader")
const SKIN := preload("Whale.gdshader")
const MarineLife := preload("MarineLife.gd")
const Arcade := preload("Arcade.gd")
const JELLY := preload("Jellyfish.gdshader")
const FISH := preload("Shoal.gdshader")
const REEF := preload("Reef.gdshader")
const PLANKTON := preload("Plankton.gdshader")
const CORAL := preload("SeaFan.gdshader")
## World position at the middle of the dive and bell radius.
const BELLS := [
	Vector4(6.4, -2.72, -8.1, 0.82), Vector4(-7.6, 1.66, -9.5, 0.87),
	Vector4(-3.15, -5.92, -8.6, 0.42), Vector4(4.4, 0.93, -23.1, 0.68),
	Vector4(-12.5, -2.8, -16.3, 0.86), Vector4(15.2, 4.8, -19.5, 0.94),
	Vector4(9.2, -6.3, -15.1, 0.73), Vector4(3.4, -8.9, -18.4, 0.63),
	Vector4(-19.1, 6.8, -27.4, 1.29), Vector4(13.8, -1.8, -16.3, 0.67),
	Vector4(-16.1, 3.1, -25.1, 0.56), Vector4(-6.6, -9.1, -19.8, 1.07),
	Vector4(20.3, -3.9, -28.1, 0.85), Vector4(17.6, 6.3, -20.5, 0.46),
	Vector4(-10.8, -5.7, -14.3, 0.51), Vector4(-5.2, -2.82, -18.7, 0.32),
]
const ARRIVAL := 3.25
const DRIFT := 10.3
const RETURN := 2.35
const QUICK_RETURN := 0.78
const PIXELS := 1920.0 * 1080.0

static var bell_mesh: ArrayMesh
static var fish_mesh: ArrayMesh
static var coral_mesh: ArrayMesh
var camera := Camera3D.new()
var pod := MultiMesh.new()
var skin: ShaderMaterial
var materials: Array[ShaderMaterial] = []
var age := -1.0
var rise := 0.0
var returning := false
var aperture := 1.0
var westward := false
var visitor := Vector3(0.0, 0.0, 1.0)


func _init(body: ArrayMesh, masonry: ArrayMesh) -> void:
	name = "DeepSea"
	own_world_3d = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(2, 2)
	camera.far = 150.0
	add_child(camera)
	var ocean := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(1400.0, 820.0)
	ocean.mesh = sheet
	ocean.position = Vector3(0.0, 0.0, -108.0)
	paint(ocean, SKY)
	build_reef(masonry)
	var whales := MultiMeshInstance3D.new()
	pod.transform_format = MultiMesh.TRANSFORM_3D
	pod.mesh = body
	pod.instance_count = 2
	whales.multimesh = pod
	skin = paint(whales, SKIN)
	skin.set_shader_parameter("marine", true)
	if bell_mesh == null:
		bell_mesh = MarineLife.new().jellyfish()
		fish_mesh = MarineLife.new().herring()
	create_batch(fish_mesh, FISH, 520)
	create_batch(QuadMesh.new(), PLANKTON, 1840)
	var bells := create_batch(bell_mesh, JELLY, BELLS.size())
	for index in BELLS.size():
		var item: Vector4 = BELLS[index]
		var body_scale := Basis.IDENTITY.scaled(Vector3.ONE * item.w)
		bells.set_instance_transform(index, Transform3D(body_scale, Vector3(item.x, item.y, item.z)))
	pass


func build_reef(masonry: ArrayMesh) -> void:
	var sand := MeshInstance3D.new()
	var bed := PlaneMesh.new()
	bed.size = Vector2(156.0, 96.0)
	bed.subdivide_width = 184
	bed.subdivide_depth = 108
	sand.mesh = bed
	sand.extra_cull_margin = 36.0
	sand.position.z = -54.0
	paint(sand, REEF).set_shader_parameter("sand", true)
	var ruins := create_batch(masonry, REEF, 7)
	for index in ruins.instance_count:
		var left := index < 3
		var origin := Vector3(-24.1, -23.1, -34.1) if left else Vector3(25.4, -23.7, -41.3)
		var yaw := 0.57 if left else -0.43
		var tilt := -0.27 if left else 0.14
		var scale := 2.84 if left else 2.45
		var row := index if left else index - 3
		var pose := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt - 0.03 * row)
		var offset := Vector3(0.0, -1.08, -Arcade.SPAN) * row * scale
		ruins.set_instance_transform(index, Transform3D(pose.scaled(Vector3.ONE * scale), origin + pose * offset))
	if coral_mesh == null:
		coral_mesh = MarineLife.new().sea_fan()
	var fans := create_batch(coral_mesh, CORAL, 44)
	var random := RandomNumberGenerator.new()
	random.seed = 9245
	for i in fans.instance_count:
		var centre := random.randf_range(-34.0, 34.0)
		var depth := random.randf_range(29.0, 51.0)
		var range_scale := smoothstep(4.0, 29.0, absf(centre))
		var height := random.randf_range(1.05, 2.6) + 2.48 * range_scale
		var root := Vector3(centre, 0.0, -depth)
		var fan := Basis(Vector3.UP, random.randf_range(-0.94, 0.94)) * Basis(Vector3.BACK, random.randf_range(-0.36, 0.36))
		fans.set_instance_transform(i, Transform3D(fan.scaled(Vector3.ONE * height), root))
	pass


func create_batch(mesh: Mesh, shader: Shader, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	for i in count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
	batch.custom_aabb = AABB(Vector3(-60.0, -40.0, -90.0), Vector3(120.0, 80.0, 96.0))
	var instances := MultiMeshInstance3D.new()
	instances.multimesh = batch
	paint(instances, shader)
	return batch


func paint(node: GeometryInstance3D, shader: Shader) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = shader
	node.material_override = ink
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	materials.append(ink)
	return ink


func enter(reverse: bool) -> void:
	age = 0.0
	aperture = 1.0
	rise = 0.0
	returning = false
	westward = reverse
	visitor.z = 1.0
	pass


func reset() -> void:
	age = -1.0
	rise = 0.0
	returning = false
	visitor.z = 1.0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(2, 2)
	pass


func surface_early() -> float:
	if age < 0.0:
		return 0.0
	if age < 0.05:
		reset()
		return 0.0
	if not returning:
		aperture = smoothstep(0.0, ARRIVAL, age)
	returning = true
	return QUICK_RETURN * (1.0 - rise)


## A tap sends out a pressure wave on the lens. The bubbles are born
## in the world and drift away from that ray as the camera moves on.
func disturb(point: Vector2) -> void:
	visitor = Vector3(point.x, point.y, 0.0)
	var source := camera.project_position(point * Vector2(size), 5.0)
	for material: ShaderMaterial in materials:
		if material.shader == PLANKTON:
			material.set_shader_parameter("source", source)
	pass


## Return only the part of this frame spent above water. The crane can
## begin exactly at the waterline even at a very low refresh rate.
func advance(delta: float) -> float:
	if age < 0.0:
		return delta
	age += delta
	visitor.z = minf(1.0, visitor.z + delta / 2.0)
	if returning:
		rise += delta / QUICK_RETURN
	elif age > DRIFT:
		rise = (age - DRIFT) / RETURN
	if rise >= 1.0 - 0.000001:
		var remainder := maxf(0.0, (rise - 1.0) * (QUICK_RETURN if returning else RETURN))
		reset()
		return remainder
	return 0.0


func update_view(extent: Vector2i, pointer: Vector2, mode: SubViewport.UpdateMode) -> Vector3:
	if age < 0.0:
		return Vector3(-1.0, 0.0, 0.0)
	var ratio := minf(1.0, sqrt(PIXELS / float(extent.x * extent.y)))
	var resolution := Vector2i(Vector2(extent) * ratio).maxi(2)
	if size != resolution:
		size = resolution
	render_target_update_mode = mode
	var aspect := float(size.x) / size.y
	var focal := clampf(aspect * 0.57, 0.43, 0.86)
	camera.fov = rad_to_deg(2.0 * atan(0.5 / focal))
	var heading := -1.0 if westward else 1.0
	var drift := age - 6.3
	camera.position = Vector3(pointer.x * 1.5 + sin(drift * 0.55), -0.9 - pointer.y + 0.36 * cos(age), -drift * 0.82)
	camera.rotation = Vector3(0.052 - pointer.y * 0.046, -0.02 * drift * heading - 0.061 * pointer.x, 0.052 * sin(drift * 0.63) * heading)
	swim(aspect / focal)
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("dive_time", age)
		if material.shader == FISH or material.shader == PLANKTON:
			material.set_shader_parameter("visitor", visitor)
	var surfaced := smoothstep(0.0, 1.0, rise)
	# If the letter arrives before we crossed the rim, close the same
	# aperture. A waterline here would cut straight to a full ocean.
	if aperture < 1.0:
		return Vector3(age, aperture * (1.0 - surfaced), 0.0)
	return Vector3(age, smoothstep(0.0, ARRIVAL, age), surfaced)


func swim(field: float) -> void:
	skin.set_shader_parameter("swim_time", age * 0.82 + 0.64)
	pod.set_instance_transform(0, whale_pose(field, false))
	pod.set_instance_transform(1, whale_pose(field, true))
	pass


## A parabolic path brings the pod nose-first towards the lens. Orient each
## animal along its own tangent, then bank into the broadside pass.
func whale_pose(field: float, calf: bool) -> Transform3D:
	var direction := Basis.FLIP_X if westward else Basis.IDENTITY
	var t := age - (1.89 if calf else 0.0)
	var a := t - 3.2
	var b := t - 6.6
	var x := -5.5 + 0.55 * a * a
	var y := 0.72 + 0.86 * sin(b * 0.91) - (5.85 if calf else 0.0)
	var z := -14.0 - 0.96 * b * b - (3.6 if calf else 0.0)
	var yaw := atan2(1.92 * b, 1.1 * a)
	var pitch := 0.142 * cos(b * 0.91)
	var bank := -0.23 + 0.23 * sin(t * 1.36)
	var attitude := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, bank)
	var length := clampf(field * 11.55, 15.0, 25.2) * (0.41 if calf else 1.0)
	var origin := direction * Vector3(x, y, z)
	return Transform3D(direction * attitude.scaled(Vector3.ONE * length), origin)
