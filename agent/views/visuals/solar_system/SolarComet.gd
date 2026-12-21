extends Node3D

## An inclined Kepler ellipse with the star at the focus. Local +Y points away from the Sun
## and local +X opposes the tangential velocity, so both tails follow the same orbital frame.
const TAIL_SHADER := preload("res://agent/views/visuals/solar_system/shaders/comet.gdshader")
const NUCLEUS_SHADER := preload("res://agent/views/visuals/solar_system/shaders/comet_nucleus.gdshader")
const OUTFLOW_SHADER := preload("res://agent/views/visuals/solar_system/shaders/outflow.gdshader")
const CORE_RADIUS := 0.139
const CHASE_RATE := 0.385
const PERIOD := 41.0
const PERIHELION_TIME := 3.9
const SEMIMAJOR := 8.7
const ECCENTRICITY := 0.55
const INCLINATION := 1.17
## At flight scale place the two nodes on either side of Mercury's
## orbit. The returning branch must clear the Venus cloud deck as well.
const ARGUMENT := 0.27

var nucleus: MeshInstance3D
var outflow: Array[MultiMeshInstance3D] = []
var ion: ShaderMaterial
var dust: ShaderMaterial
var coma: Sprite3D
var core: Sprite3D
var activity := 0.0
var light_theme := false


func build(halo: Sprite3D, point: Sprite3D, noise: Texture2D, flight_layer: int) -> void:
	visible = false
	coma = halo
	core = point
	add_child(coma)
	add_child(core)
	var strip := PlaneMesh.new()
	strip.subdivide_depth = 135
	strip.subdivide_width = 12
	dust = build_tail(strip, noise, false)
	ion = build_tail(strip, noise, true)
	build_nucleus(noise)
	for child in get_children():
		if child is VisualInstance3D:
			child.layers |= flight_layer
	pass


## Resolve the comet into a tumbling nucleus, a fan of gas and individual
## grains. Use the real eye distance so the handoff works along any route.
func build_nucleus(noise: Texture2D) -> void:
	var surface := ShaderMaterial.new()
	surface.shader = NUCLEUS_SHADER
	surface.set_shader_parameter("field", noise)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 192
	sphere.rings = 96
	sphere.material = surface
	nucleus = MeshInstance3D.new()
	nucleus.name = "Nucleus"
	nucleus.mesh = sphere
	nucleus.scale = Vector3.ONE * CORE_RADIUS
	nucleus.custom_aabb = AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
	nucleus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nucleus)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x55c82b
	for grains: bool in [false, true]:
		var material := ShaderMaterial.new()
		material.shader = OUTFLOW_SHADER
		material.set_shader_parameter("field", noise)
		material.set_shader_parameter("grains", grains)
		material.render_priority = 3
		var mesh: PrimitiveMesh
		if grains:
			var quad := QuadMesh.new()
			quad.size = Vector2(2.0, 2.0)
			mesh = quad
		else:
			var strip := PlaneMesh.new()
			strip.subdivide_depth = 53
			strip.subdivide_width = 5
			mesh = strip
		mesh.material = material
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = mesh
		instances.instance_count = 2850 if grains else 46
		for i in instances.instance_count:
			instances.set_instance_transform(i, Transform3D.IDENTITY)
			instances.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var plume := MultiMeshInstance3D.new()
		plume.name = "Grains" if grains else "Jets"
		plume.multimesh = instances
		plume.custom_aabb = AABB(Vector3(-1.4, -0.5, -1.4), Vector3(3.4, 3.6, 2.8))
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(plume)
		outflow.append(plume)
	pass


func present(eye: Vector3, seconds: float) -> void:
	if not visible:
		return
	var detail := 1.0 - smoothstep(1.8, 5.0, eye.distance_to(position))
	var active := activity * detail
	nucleus.visible = active > 0.001
	if nucleus.visible:
		nucleus.rotation = Vector3(0.46 * seconds, 0.55 * sin(0.86 * seconds), 0.42 * cos(0.94 * seconds))
		nucleus.scale = Vector3.ONE * CORE_RADIUS * maxf(0.045, smoothstep(0.0, 0.76, active))
	for plume in outflow:
		plume.visible = nucleus.visible
		if plume.visible:
			var material := plume.multimesh.mesh.surface_get_material(0) as ShaderMaterial
			material.set_shader_parameter("seconds", seconds)
			material.set_shader_parameter("exposure", active)
	ion.set_shader_parameter("pursuit", active)
	dust.set_shader_parameter("pursuit", active)
	core.modulate.a = activity * (1.0 - active)
	coma.modulate.a = activity * (0.8 if light_theme else 0.98) * (1.0 - 0.62 * active)
	pass


func build_tail(mesh: PlaneMesh, noise: Texture2D, plasma: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TAIL_SHADER
	material.set_shader_parameter("plasma", plasma)
	material.set_shader_parameter("noise_map", noise)
	material.render_priority = 2 if plasma else 1
	var tail := MeshInstance3D.new()
	tail.name = "Ion" if plasma else "Dust"
	tail.mesh = mesh
	tail.material_override = material
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.custom_aabb = AABB(Vector3(-1.0, -0.5, -1.0), Vector3(5.0, 6.0, 2.0))
	add_child(tail)
	return material


## Solve E - e sin(E) = M. This moderate eccentricity converges in five Newton steps.
static func orbital_position(seconds: float) -> Vector3:
	var mean := wrapf((seconds - PERIHELION_TIME) * TAU / PERIOD, -PI, PI)
	var anomaly := mean
	for iteration in range(5):
		anomaly -= (anomaly - ECCENTRICITY * sin(anomaly) - mean) / (1.0 - ECCENTRICITY * cos(anomaly))
	var a := SEMIMAJOR * (cos(anomaly) - ECCENTRICITY)
	var b := SEMIMAJOR * sqrt(1.0 - ECCENTRICITY * ECCENTRICITY) * sin(anomaly)
	var plane := Vector2(a, b).rotated(ARGUMENT)
	return Vector3(-plane.y, plane.x * sin(INCLINATION), plane.x * cos(INCLINATION))


static func orbital_frame(seconds: float) -> Transform3D:
	var point := orbital_position(seconds)
	var away := point.normalized()
	var normal := Vector3(0.0, -cos(INCLINATION), sin(INCLINATION))
	return Transform3D(Basis(away.cross(normal), away, normal), point)


func apply_palette(dark: bool) -> void:
	light_theme = not dark
	ion.set_shader_parameter("light_theme", light_theme)
	dust.set_shader_parameter("light_theme", light_theme)
	pass


func advance(seconds: float, energy: float) -> void:
	transform = orbital_frame(seconds)
	var distance := position.length()
	activity = 1.0 - smoothstep(4.9, 10.0, distance)
	visible = activity > 0.002
	if not visible:
		return
	var heating := SEMIMAJOR * (1.0 - ECCENTRICITY) / distance
	var state := Vector4(seconds, activity, heating, energy)
	ion.set_shader_parameter("state", state)
	dust.set_shader_parameter("state", state)
	coma.modulate = Color(0.05, 0.39, 0.74, activity * 0.8) if light_theme else Color(0.25, 0.90, 1.0, activity * 0.98)
	coma.scale = Vector3.ONE * (0.75 + 0.43 * heating + energy * 0.12)
	core.modulate = Color(0.90, 1.0, 1.0, activity)
	pass
