class_name LiquidSculpture
extends MeshInstance3D

## The raymarched chrome body. The mesh is only the bounding sphere the fragment shader traces
## inside; every frame this node forwards the engine's uniforms, sizes the bound and fades out when
## SHATTERED REALITY owns the sculpture instead.

const MESH_RADIAL_SEGMENTS := 48
const MESH_RINGS := 32
## The reference's bounding radius; the body never reaches past it.
const BOUND_RADIUS := 2.5
const FADE_EPSILON := 0.015

var material: ShaderMaterial
var satellites := PackedVector4Array()
var drops := PackedVector4Array()
var drop_directions := PackedVector3Array()


func build(settings: LiquidFrequencyQuality.Settings) -> void:
	satellites.resize(5)
	drops.resize(6)
	drop_directions.resize(drops.size())
	for i in drops.size():
		drop_directions[i] = Vector3(sin(i * 2.4 + 0.3), cos(i * 1.7) * 0.8 + 0.2, sin(i * 3.1 + 1.0)).normalized()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = MESH_RADIAL_SEGMENTS
	sphere.rings = MESH_RINGS
	mesh = sphere

	material = ShaderMaterial.new()
	material.shader = preload("res://agent/views/visuals/liquid_frequency/LiquidSculpture.gdshader")
	material.render_priority = 0
	material.set_shader_parameter("u_steps", settings.steps)
	material.set_shader_parameter("u_mode_bounce", 1.0 if settings.bounce else 0.0)
	material_override = material

	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -BOUND_RADIUS * 3.0, Vector3.ONE * BOUND_RADIUS * 6.0)
	extra_cull_margin = BOUND_RADIUS * 2.0
	pass


func advance(engine: LiquidFrequencyEngine, camera: Camera3D, view_height: float) -> void:
	if material == null:
		return
	var liquid_scale := engine.liquid_scale()
	visible = liquid_scale > FADE_EPSILON and engine.mode_w[LiquidFrequencyEngine.MODE_SHATTERED_REALITY] < 0.995
	if not visible:
		return
	engine.apply_uniforms(material)
	if engine.mode_weight.x > 0.002:
		update_ribbons(engine)
	if engine.mode_weight.y > 0.002:
		update_drops(engine)
	material.set_shader_parameter("u_current", engine.current)
	material.set_shader_parameter("u_wake", engine.rot_inv * engine.mouse.wake / liquid_scale)
	material.set_shader_parameter("u_waves", engine.wave_vectors)
	material.set_shader_parameter("u_sources", engine.wave_sources)
	var bound := BOUND_RADIUS * liquid_scale * (1.0 + engine.kick * 0.12)
	material.set_shader_parameter("u_bound", bound)
	material.set_shader_parameter("u_pixel", pixel_size(camera, view_height))
	transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * bound), Vector3.ZERO)
	pass


## The gimbals and satellite centers are constant across every ray, normal
## and reflection sample in a frame. The same bases also apply during morphs.
func update_ribbons(engine: LiquidFrequencyEngine) -> void:
	var t := engine.flow
	var phase := engine.seed_value * 1.618
	var a := Basis(Vector3.BACK, t * 0.21 + phase * 0.7) * Basis(Vector3.RIGHT, 0.9 + 0.35 * sin(t * 0.37) + phase)
	var b := Basis(Vector3.RIGHT, t * 0.17 + 2.0 + phase) * Basis(Vector3.BACK, -0.85 + 0.3 * sin(t * 0.29 + 1.0) - phase * 0.5)
	var c := Basis(Vector3.RIGHT, 1.57 + 0.45 * sin(t * 0.23)) * Basis(Vector3.DOWN, t * 0.13 + phase * 1.3)
	material.set_shader_parameter("u_ribbon_a", a)
	material.set_shader_parameter("u_ribbon_b", b)
	material.set_shader_parameter("u_ribbon_c", c)
	for i in satellites.size():
		var direction := Vector3(sin(t * 0.52 + i * 1.7 + phase), cos(t * 0.43 + i * 2.3), sin(t * 0.37 + i * 0.9 + phase * 0.5))
		var center := (direction + Vector3.ONE * 0.0001).normalized() * (1.15 + 0.43 * sin(t * 0.61 + i * 1.3) + engine.pressure * 0.16)
		satellites[i] = Vector4(center.x, center.y, center.z, 0.13 + 0.05 * sin(i * 3.1) + 0.04 * engine.swell)
	material.set_shader_parameter("u_satellites", satellites)
	pass


func update_drops(engine: LiquidFrequencyEngine) -> void:
	for i in drops.size():
		var extension := pow(maxf(sin(engine.flow * 0.33 + i * 1.37 + engine.seed_value), 0.0), 3.0)
		var center := drop_directions[i] * (1.0 + extension * (0.5 + engine.swell * 0.6))
		drops[i] = Vector4(center.x, center.y, center.z, 0.1 + 0.05 * fmod(i * 0.618, 1.0) + 0.03 * extension)
	material.set_shader_parameter("u_drops", drops)
	pass


## Angular size of one screen pixel, which is what the silhouette anti-aliasing needs.
static func pixel_size(camera: Camera3D, view_height: float) -> float:
	if camera == null or view_height <= 1.0:
		return 0.001
	return (2.0 * tan(deg_to_rad(camera.fov) * 0.5)) / view_height
