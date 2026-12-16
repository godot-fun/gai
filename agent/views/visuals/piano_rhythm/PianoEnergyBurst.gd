class_name PianoEnergyBurst
extends MultiMeshInstance2D

## The flare, ribbons and flying flecks form a single instanced drawing. Each
## instance has a fixed trajectory, evaluated directly at the current release time.
const ENERGY_SHADER := preload("piano_energy_burst.gdshader")
const LIFETIME := 1.05

class HarmonicRibbon:
	var angle: float
	var length: float
	var bend: float
	var phase: float

static var strip: QuadMesh
var particles := PackedVector4Array()
var ribbons: Array[HarmonicRibbon] = []
var paint := ShaderMaterial.new()


func setup(origin: Vector2, impact_color: Color, random_seed: float, impact_weight: float) -> void:
	position = origin
	if strip == null:
		strip = QuadMesh.new()
		strip.subdivide_width = 30
	var rng := RandomNumberGenerator.new()
	rng.seed = roundi(random_seed * 100000.0) + 347
	var weight := clampf(impact_weight, 0.0, 1.0)
	var pairs := 1 + roundi(weight * 2.0)
	for i in pairs:
		for side in [-1.0, 1.0]:
			var ribbon := HarmonicRibbon.new()
			ribbon.angle = side * lerpf(0.30, 1.22, (i + rng.randf_range(0.0, 0.62)) / pairs)
			ribbon.length = (76.0 + 128.0 * weight) * rng.randf_range(0.78, 1.18)
			ribbon.bend = side * rng.randf_range(0.14, 0.31)
			ribbon.phase = rng.randf() * TAU
			ribbons.append(ribbon)
	for i in 17 + roundi(weight * 27.0):
		particles.append(Vector4(rng.randf_range(-1.53, 1.53), rng.randf_range(0.36, 1.0), rng.randf_range(0.35, 1.0), rng.randf()))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_custom_data = true
	multimesh.mesh = strip
	multimesh.instance_count = 1 + ribbons.size() + particles.size()
	multimesh.custom_aabb = AABB(Vector3(-256.0, -96.0, -1.0), Vector3(512.0, 402.0, 2.0))
	for i in multimesh.instance_count:
		multimesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
	for i in ribbons.size():
		var ribbon := ribbons[i]
		multimesh.set_instance_custom_data(i + 1, Color(ribbon.angle, ribbon.length, ribbon.bend, ribbon.phase))
	for i in particles.size():
		var p := particles[i]
		multimesh.set_instance_custom_data(1 + ribbons.size() + i, Color(p.x, p.y, p.z, p.w))
	material = paint
	paint.shader = ENERGY_SHADER
	paint.set_shader_parameter(&"ribbon_count", ribbons.size())
	paint.set_shader_parameter(&"weight", weight)
	set_color(impact_color)
	pass


func set_color(impact_color: Color) -> void:
	paint.set_shader_parameter(&"tint", Vector3(impact_color.r, impact_color.g, impact_color.b))
	paint.set_shader_parameter(&"daylight", ThemeColor.is_light_theme())
	pass


func advance(release: float) -> void:
	paint.set_shader_parameter(&"age", release)
	pass
