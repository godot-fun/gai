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


func build(settings: LiquidFrequencyQuality.Settings) -> void:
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
	var bound := BOUND_RADIUS * liquid_scale * (1.0 + engine.kick * 0.12)
	material.set_shader_parameter("u_bound", bound)
	material.set_shader_parameter("u_pixel", pixel_size(camera, view_height))
	transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * bound), Vector3.ZERO)
	pass


## Angular size of one screen pixel, which is what the silhouette anti-aliasing needs.
static func pixel_size(camera: Camera3D, view_height: float) -> float:
	if camera == null or view_height <= 1.0:
		return 0.001
	return (2.0 * tan(deg_to_rad(camera.fov) * 0.5)) / view_height
	pass
