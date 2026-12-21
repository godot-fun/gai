extends Node3D

## An inclined Kepler ellipse with the star at the focus. Local +Y points away from the Sun
## and local +X opposes the tangential velocity, so both tails follow the same orbital frame.
const TAIL_SHADER := preload("res://agent/views/visuals/solar_system/shaders/comet.gdshader")
const PERIOD := 41.0
const PERIHELION_TIME := 3.9
const SEMIMAJOR := 8.7
const ECCENTRICITY := 0.55
const INCLINATION := 1.17
const ARGUMENT := 0.41

var ion: ShaderMaterial
var dust: ShaderMaterial
var coma: Sprite3D
var core: Sprite3D
var activity := 0.0
var light_theme := false


func build(halo: Sprite3D, nucleus: Sprite3D, noise: Texture2D) -> void:
	visible = false
	coma = halo
	core = nucleus
	add_child(coma)
	add_child(core)
	var strip := PlaneMesh.new()
	strip.subdivide_depth = 51
	dust = build_tail(strip, noise, false)
	ion = build_tail(strip, noise, true)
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


func apply_palette(dark: bool) -> void:
	light_theme = not dark
	ion.set_shader_parameter("light_theme", light_theme)
	dust.set_shader_parameter("light_theme", light_theme)
	pass


func advance(seconds: float, energy: float) -> void:
	position = orbital_position(seconds)
	var distance := position.length()
	activity = 1.0 - smoothstep(4.9, 10.0, distance)
	visible = activity > 0.002
	if not visible:
		return
	var away := position / distance
	var normal := Vector3(0.0, -cos(INCLINATION), sin(INCLINATION))
	basis = Basis(away.cross(normal), away, normal)
	var heating := SEMIMAJOR * (1.0 - ECCENTRICITY) / distance
	var state := Vector4(seconds, activity, heating, energy)
	ion.set_shader_parameter("state", state)
	dust.set_shader_parameter("state", state)
	coma.modulate = Color(0.05, 0.39, 0.74, activity * 0.8) if light_theme else Color(0.25, 0.90, 1.0, activity * 0.98)
	coma.scale = Vector3.ONE * (0.75 + 0.43 * heating + energy * 0.12)
	core.modulate = Color(0.90, 1.0, 1.0, activity)
	pass
