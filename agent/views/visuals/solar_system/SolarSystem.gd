class_name SolarSystem
extends VisualEffect

## Solar system (太阳系), adapted from the Godot 3D Planet Generator noise presets.
## A [SubViewport] renders a real 3D scene above the chat: the star, eight planets,
## five moons, Saturn's rings, an asteroid belt and a comet against a parallax starfield.
## The camera periodically follows Earth, Jupiter and Saturn, returning for parallel tools.
## Streaming energises the star. Tools send probes, then close or break the target lock.
## Message completion lights the orbits in sequence from Mercury to Neptune.

# --- Upstream planet generator assets (MIT, Rémi / remijean) --------------------------------
const BODY_SHADER := preload("res://agent/views/visuals/solar_system/shaders/body.gdshader")
const CLOUDS_SHADER := preload("res://agent/views/visuals/solar_system/shaders/clouds.gdshader")
const ATMOSPHERE_SHADER := preload("res://agent/views/visuals/solar_system/shaders/atmosphere.gdshader")
const NOISE_NO_ATMOSPHERE := preload("res://agent/views/visuals/solar_system/noises/planet_no_atmosphere.tres")
## Share the existing Blue Marble and Black Marble resources with Earth Dispatch.
const EARTH_SURFACE := preload("res://agent/views/visuals/earth_dispatch/albedo.jpg")
const EARTH_COAST := preload("res://agent/views/visuals/earth_dispatch/land_distance.png")
const EARTH_LIGHTS := preload("res://agent/views/visuals/earth_dispatch/night_lights.png")
const EARTH_CLOUDS := preload("res://agent/views/visuals/earth_dispatch/cloud_density.png")
const NOISE_STAR := preload("res://agent/views/visuals/solar_system/noises/star.tres")
const NOISE_TERRESTRIAL := preload("res://agent/views/visuals/solar_system/noises/planet_terrestrial.tres")
const NOISE_ICE := preload("res://agent/views/visuals/solar_system/noises/planet_ice.tres")
const NOISE_SAND := preload("res://agent/views/visuals/solar_system/noises/planet_sand.tres")
const NOISE_GASEOUS := preload("res://agent/views/visuals/solar_system/noises/planet_gaseous.tres")
const SolarComet := preload("res://agent/views/visuals/solar_system/SolarComet.gd")
const SolarDirector := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const BELT_SHADER := preload("res://agent/views/visuals/solar_system/shaders/belt.gdshader")
const TRAIL_SHADER := preload("res://agent/views/visuals/solar_system/shaders/probe_trail.gdshader")
const RING_SHADER := preload("res://agent/views/visuals/solar_system/SolarRing.gdshader")
const ORBITS_SHADER := preload("res://agent/views/visuals/solar_system/SolarOrbits.gdshader")
const COMPOSITE_SHADER := preload("res://agent/views/visuals/solar_system/shaders/composite.gdshader")

# --- Scene --------------------------------------------------------------------------------
const CAMERA_POSITION := Vector3(0.0, 6.85, 16.9)
## On a tall panel, look farther down onto the ecliptic and turn its long axis toward
## the panel's diagonal. Interpolate continuously during a resize.
const PORTRAIT_POSITION := Vector3(0.0, 9.65, 15.2)
const PORTRAIT_ROLL := -1.17
const CAMERA_SWEEP := 0.27
const CAMERA_LIFT := 0.52
const CAMERA_ROLL := -0.105
const CAMERA_TARGET := Vector3(0.0, 0.0, 4.66)
const CAMERA_FOV := 46.0
## Keep small bodies sharp at desktop sizes and cap the offscreen buffer on large displays.
const RENDER_PIXEL_BUDGET := 2560 * 1440
const SUN_RADIUS := 1.32
const MOON_ORBIT_RADIUS := 0.73
const MAX_SATELLITES := 4
## The orbital distances are compressed so all four Galilean moons read at desktop scale.
const GALILEAN_MOONS := [
	{"name": "Io", "radius": 0.073, "orbit": 1.04, "phase": -2.08, "tint": Color("ffd887")},
	{"name": "Europa", "radius": 0.066, "orbit": 1.34, "phase": 0.90, "tint": Color("fcf4d8")},
	{"name": "Ganymede", "radius": 0.096, "orbit": 1.73, "phase": 2.37, "tint": Color("cec0af")},
	{"name": "Callisto", "radius": 0.087, "orbit": 1.96, "phase": 5.27, "tint": Color("adbdce")},
]
const MIN_HALF_WIDTH_TANGENT := 0.79
const PORTRAIT_HALF_WIDTH_TANGENT := 0.56
const PORTRAIT_FOV := 74.0
const BELT_INNER := 5.15
const BELT_OUTER := 5.95
const BELT_COUNT := 2200
## Sample density for projection checks. The live shader computes analytic screen-space strokes.
const ORBIT_SAMPLES := 512
## Leave room for antialiasing and the soft trail just outside each projected orbit.
const ORBIT_BOUNDS_MARGIN_PX := 6.0
## Stroke width in screen pixels. Below one pixel the stroke keeps its center but dims, so it can
## go finer than a rasterized line without turning dotted.
const ORBIT_LINE_WIDTH := 0.8
## Orbit strokes follow the accent hue and stay translucent; they cross the chat for most of the
## window, so they must read as a tint rather than as a drawn line.
const ORBIT_ALPHA := 0.35
## Accent saturation scale for the rings. A fully saturated accent would fight the warm star and
## ringed planets, and an amber accent would merge with them; muting keeps the theme hue while the
## rings still read as an instrument layer.
const ORBIT_SATURATION := 0.42
## The shader supports eight simultaneous orbit planes and tool locks.
## Running tools lock a planet with a screen-space reticle drawn by [constant ORBITS_SHADER]: four
## bracket arcs plus radial ticks. A blurred ring sprite around the planet read as a smudge, so the
## lock-on borrows the same subpixel hairline as the orbits.
const ORBIT_MAX := 8
const RETICLE_MAX := ORBIT_MAX
const RESULT_SECONDS := 0.48
const WAVE_SECONDS := 1.32
## Reticle radius as a multiple of the planet's projected radius.
const RETICLE_RADIUS_SCALE := 2.3
const RETICLE_ALPHA := 0.84
## Bracket spin in radians per second; slow enough to read as breathing, not spinning.
const RETICLE_SPIN := 0.5
## Our unit sphere has twice the upstream mesh radius, so triplanar noise would repeat twice as
## often. Halving the preset scale keeps the upstream continent sizes.
const UPSTREAM_NOISE_SCALE := 0.5

# --- Event energy -------------------------------------------------------------------------
## Keep surface contrast as activity increases. The canvas shader draws the corona separately.
const SUN_EMIT_BASE := 1.15
const SUN_EMIT_STREAM := 0.95
const STREAM_ENERGY_GAIN := 6.0
const REASONING_ENERGY_SCALE := 0.3
const ENERGY_DECAY_PER_SECOND := 0.55
const ENERGY_FOLLOW_RATE := 6.0
const FLARE_DECAY_PER_SECOND := 1.6
const ORBIT_SPEED_GAIN := 1.1
const ENDING_SPEED_GAIN := 2.6
const SPARK_COST := 0.32
const FLASH_DECAY_PER_SECOND := 1.7
const HALO_FOLLOW_RATE := 3.5
const MAX_BURSTS := 26

# --- Probes and bursts --------------------------------------------------------------------
const PROBE_TRAVEL_SECONDS := 0.85
const PROBE_ORBIT_SPEED := 2.2
## One live head plus fixed-rate history. Keep in sync with probe_trail.gdshader.
const TRAIL_POINTS := 25
const TRAIL_INTERVAL := 1.0 / 60.0
const END_SECONDS := 1.35
const OVERLAY_ALPHA_DARK := 0.94
const OVERLAY_ALPHA_LIGHT := 0.78

## Each planet blends five surface colours across four noise thresholds.
const BODY_PRESETS := {
	"no_atmosphere": {
		"colors": [Color(0.192, 0.188, 0.180), Color(0.580, 0.565, 0.553), Color(0.855, 0.851, 0.843), Color(0.941, 0.941, 0.941), Color(0.765, 0.761, 0.745)],
		"thresholds": [0.257, 0.332, 0.440, 0.638],
		"glint": 0.0,
		"noise": NOISE_NO_ATMOSPHERE,
		"noise_scale": 1.0,
		"gaseous": false,
		"gaseous_speed": 0.0025,
	},
	"terrestrial": {
		"colors": [Color("1468b7"), Color("4dc2bb"), Color("aab979"), Color("4e885d"), Color("d5c296")],
		"thresholds": [0.515, 0.535, 0.56, 0.67],
		"glint": 0.1,
		"noise": NOISE_TERRESTRIAL,
		"noise_scale": 1.0,
		"gaseous": false,
		"gaseous_speed": 0.0025,
	},
	"sand": {
		"colors": [Color("ffe5ab"), Color("ffba71"), Color("d78a47"), Color("b46527"), Color("995338")],
		"thresholds": [0.47, 0.57, 0.65, 0.73],
		"glint": 0.0,
		"noise": NOISE_SAND,
		"noise_scale": 1.283,
		"gaseous": false,
		"gaseous_speed": 0.0025,
	},
	"mars": {
		"colors": [Color(0.360, 0.130, 0.060), Color(0.660, 0.290, 0.140), Color(0.820, 0.450, 0.250), Color(0.920, 0.650, 0.440), Color(0.520, 0.240, 0.160)],
		"thresholds": [0.30, 0.42, 0.55, 0.67],
		"glint": 0.0,
		"noise": NOISE_SAND,
		"noise_scale": 1.620,
		"gaseous": false,
		"gaseous_speed": 0.0025,
	},
	"ice": {
		"colors": [Color(0.310, 0.612, 0.784), Color(0.471, 0.678, 0.808), Color(0.616, 0.745, 0.831), Color("82cfda"), Color("ace9eb")],
		"thresholds": [0.287, 0.374, 0.472, 0.573],
		"glint": 0.0,
		"noise": NOISE_ICE,
		"noise_scale": 1.0,
		"gaseous": false,
		"gaseous_speed": 0.0025,
	},
	"neptune": {
		"colors": [Color("173e93"), Color("225cca"), Color("377de1"), Color("679fee"), Color("a1d5ff")],
		"thresholds": [0.35, 0.47, 0.57, 0.70],
		"glint": 0.0,
		"noise": NOISE_ICE,
		"noise_scale": 1.2,
		"gaseous": true,
		"gaseous_speed": 0.003,
	},
	"gaseous": {
		"colors": [Color("8f5442"), Color("c48960"), Color("e9c699"), Color("f6dfc4"), Color("ffedd8")],
		"thresholds": [0.374, 0.46, 0.54, 0.64],
		"glint": 0.0,
		"noise": NOISE_GASEOUS,
		"noise_scale": 1.425,
		"gaseous": true,
		"gaseous_speed": 0.0025,
	},
}

## [code]scale[/code] is the upstream Atmosphere shell size relative to its planet. Only planets
## keep this shell; the star's copy tinted the disc with a grey ring, so it is not built.
const ATMOSPHERE_PRESETS := {
	"terrestrial": {"color_1": Color(0.0, 0.12, 0.27), "color_2": Color(0.34, 0.72, 1.0), "alpha": 0.67, "amount": 3.8, "intensity": 4.0, "scale": 1.105},
	"ice": {"color_1": Color(0.114, 0.290, 0.388), "color_2": Color(0.631, 0.824, 0.941), "alpha": 0.60, "amount": 4.5, "intensity": 4.0, "scale": 1.075},
	"sand": {"color_1": Color(0.573, 0.380, 0.224), "color_2": Color(0.882, 0.671, 0.506), "alpha": 0.51, "amount": 4.5, "intensity": 4.0, "scale": 1.065},
	"gaseous": {"color_1": Color(0.400, 0.259, 0.200), "color_2": Color(0.765, 0.561, 0.471), "alpha": 0.80, "amount": 4.5, "intensity": 4.0, "scale": 1.065},
}

const CLOUD_PRESETS := {
	"terrestrial": {"noise": EARTH_CLOUDS, "brightness": 0.57, "threshold": 0.43, "fluffiness": 0.34},
	"ice": {"noise": NOISE_ICE, "brightness": 0.728, "threshold": 1.102, "fluffiness": 0.376},
}

## Starting phases spread the silhouettes across the opening view.
## Orbit radii, sizes and looks of the eight planets. Speeds are relative, not astronomical.
const PLANET_SPECS: Array[Dictionary] = [
	{"phase": 2.55, "body": "no_atmosphere", "radius": 0.17, "orbit": 2.30, "orbit_speed": 0.50, "spin": 0.55, "tilt": 0.01, "inclination": 0.06},
	{"phase": 5.12, "body": "sand", "atmosphere": "sand", "radius": 0.26, "orbit": 3.05, "orbit_speed": 0.37, "spin": -0.22, "tilt": 0.05, "inclination": 0.03},
	{"phase": 3.52, "body": "terrestrial", "moon": true, "atmosphere": "terrestrial", "clouds": "terrestrial", "radius": 0.39, "orbit": 3.90, "orbit_speed": 0.30, "spin": 1.10, "tilt": 0.41, "inclination": 0.0},
	{"phase": 0.43, "body": "mars", "radius": 0.22, "orbit": 4.70, "orbit_speed": 0.25, "spin": 1.0, "tilt": 0.44, "inclination": 0.03},
	{"phase": 3.86, "storm": true, "body": "gaseous", "atmosphere": "gaseous", "radius": 0.73, "orbit": 6.45, "orbit_speed": 0.16, "spin": 1.8, "tilt": 0.05, "inclination": 0.02},
	{"phase": 5.35, "body": "gaseous", "atmosphere": "gaseous", "ring": true, "radius": 0.56, "orbit": 7.95, "orbit_speed": 0.12, "spin": 1.6, "tilt": 0.47, "inclination": 0.04},
	{"phase": 2.42, "body": "ice", "atmosphere": "ice", "clouds": "ice", "radius": 0.37, "orbit": 9.30, "orbit_speed": 0.09, "spin": 1.4, "tilt": 1.71, "inclination": 0.03},
	{"phase": 4.41, "body": "neptune", "atmosphere": "ice", "radius": 0.36, "orbit": 10.35, "orbit_speed": 0.067, "spin": 1.25, "tilt": 0.5, "inclination": 0.015},
]


class Satellite extends RefCounted:
	var mesh: MeshInstance3D
	var material: ShaderMaterial
	var orbit: float
	var radius: float
	var phase: float
	var rate: float


class Planet extends RefCounted:
	var satellites: Array[Satellite] = []
	var host_shadow := PackedVector4Array()
	var satellite_shadows := PackedVector4Array()
	var inclination: Node3D
	var pivot: Node3D
	var anchor: Node3D
	var body: MeshInstance3D
	var body_material: ShaderMaterial
	var atmosphere_material: ShaderMaterial
	var cloud_material: ShaderMaterial
	var ring_material: ShaderMaterial
	var halo: Sprite3D
	var radius: float = 0.2
	var orbit_angle: float = 0.0
	var orbit_speed: float = 0.2
	var tilt: float = 0.0
	var axis_spin: float = 0.5
	var flash: float = 0.0
	var flash_color: Color = Color.WHITE
	var halo_target: float = 0.0
	var halo_energy: float = 0.0
	var result_pulse: float = 0.0


## A tool's spacecraft: travels from the star to its planet, then circles it until the tool ends.
class Probe extends RefCounted:
	var sprite: Sprite3D
	var planet: int = 0
	var color: Color = Color.WHITE
	var progress: float = 0.0
	var orbit_angle: float = 0.0
	var trail_clock: float = 0.0
	var history := PackedVector3Array()
	var trail_material: ShaderMaterial


class Burst extends RefCounted:
	var sprite: Sprite3D
	var life: float = 0.0
	var duration: float = 0.6
	var start_scale: float = 0.6
	var end_scale: float = 2.0
	var color: Color = Color.WHITE


var overlay: Control
var container: SubViewportContainer
var viewport: SubViewport
var camera: Camera3D
var director := SolarDirector.new()
var focus_viewport: SubViewport
var focus_camera: Camera3D
var composite: ShaderMaterial
var wide_fov := CAMERA_FOV
var camera_aspect := 16.0 / 9.0
var system_root: Node3D
var effects_root: Node3D
var belt_root: MultiMeshInstance3D
var starfield_background: SolarStarfield

var comet: SolarComet
var moon: MeshInstance3D
var sun_body: MeshInstance3D
var sun_body_material: ShaderMaterial
var belt_material: ShaderMaterial
var trail_mesh: PlaneMesh
var satellite_sphere: SphereMesh
var unit_sphere: SphereMesh
var glow_texture: ImageTexture

var planets: Array[Planet] = []
## Orbit paths are sampled on demand for diagnostics. Rendering uses the exact planes and radii.
var orbit_normals := PackedVector3Array()
var orbit_radii := PackedFloat32Array()
var orbit_phases := PackedFloat32Array()


var orbit_paths: Array[PackedVector3Array]:
	get:
		var paths: Array[PackedVector3Array] = []
		for index in range(planets.size()):
			paths.append(make_orbit_path(planets[index].inclination.transform, orbit_radii[index]))
		return paths


var orbit_layer: ColorRect
var orbit_material: ShaderMaterial
var orbit_camera_synced: bool = false
var projection_scale := Vector2.ONE
var camera_phase := 0.0
var portrait_blend := 0.0
var reticles_active: bool = false
var wave_progress: float = 1.0
var probes: Dictionary[String, Probe] = {}
var bursts: Array[Burst] = []
var tool_planets: Dictionary[String, int] = {}
var rng := RandomNumberGenerator.new()

var ending: bool = false
var run_generation := 0
var clock: float = 0.0
var energy: float = 0.0
var target_energy: float = 0.0
var sun_flare: float = 0.0
var orbit_gain: float = 1.0
var spark_charge: float = 0.0
var focus_index: int = 0
var next_tool_planet: int = 0
var cloud_drift: float = 0.0
var belt_angle: float = 0.0


func _ready() -> void:
	super._ready()
	ensure_system()
	pass


func on_theme_changed() -> void:
	if starfield_background == null:
		return
	starfield_background.sync_palette()
	apply_palette()
	pass


func on_theme_color_changed() -> void:
	on_theme_changed()
	pass


func update_render_resolution() -> void:
	if container != null:
		container.stretch_shrink = maxi(1, ceili(sqrt(size.x * size.y / RENDER_PIXEL_BUDGET)))
	pass


func on_resized() -> void:
	update_render_resolution()
	orbit_camera_synced = false
	if starfield_background != null:
		starfield_background.update_resolution.call_deferred()
	pass


func fade_in_seconds() -> float:
	return 0.6


func fade_out_seconds() -> float:
	return 0.55


func _process(delta: float) -> void:
	if viewport == null:
		return
	if not is_visible_in_tree():
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	step_system(minf(delta, 0.1))
	pass


## The orbit layer is the first child of the overlay, so the ray-cast rings paint beneath the 3D
## viewport: the star and planets still occlude them while the stroke stays a hairline.
func build_orbit_layer() -> void:
	orbit_layer = ColorRect.new()
	orbit_layer.name = "Orbits"
	orbit_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	orbit_material = ShaderMaterial.new()
	orbit_material.shader = ORBITS_SHADER
	orbit_material.set_shader_parameter("sun_radius", SUN_RADIUS)
	orbit_material.set_shader_parameter("turbulence", NOISE_TERRESTRIAL)
	orbit_material.set_shader_parameter("line_width", ORBIT_LINE_WIDTH)
	orbit_layer.material = orbit_material
	overlay.add_child(orbit_layer)
	orbit_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


## The wide lens is calibrated on resize. The live projection also changes during a dolly.
func apply_orbit_uniforms() -> void:
	if orbit_material == null or camera == null or viewport == null:
		return
	if not camera.is_inside_tree() or viewport.size.x < 1 or viewport.size.y < 1:
		return
	if not orbit_camera_synced:
		sync_orbit_camera()
	apply_focus()
	if not orbit_layer.visible:
		return
	var projection := camera.get_camera_projection()
	projection_scale = Vector2(projection[0][0], projection[1][1])
	orbit_material.set_shader_parameter("ndc_scale", Vector2.ONE / projection_scale)
	orbit_material.set_shader_parameter("camera_position", camera.position)
	orbit_material.set_shader_parameter("camera_basis", camera.basis)
	orbit_material.set_shader_parameter("orbit_bounds", orbit_screen_bounds())
	for index in range(planets.size()):
		orbit_phases[index] = planets[index].orbit_angle
	orbit_material.set_shader_parameter("phases", orbit_phases)
	orbit_material.set_shader_parameter("solar_state", Vector4(clock, energy, sun_flare, wave_progress))
	update_reticles()
	pass


func sync_orbit_camera() -> void:
	# Widen the vertical field of view when the chat panel becomes narrow.
	camera_aspect = float(viewport.size.x) / float(viewport.size.y)
	portrait_blend = 1.0 - smoothstep(0.76, 1.62, camera_aspect)
	var half_width := lerpf(MIN_HALF_WIDTH_TANGENT, PORTRAIT_HALF_WIDTH_TANGENT, portrait_blend)
	var min_fov := lerpf(CAMERA_FOV, PORTRAIT_FOV, portrait_blend)
	var fit_width := rad_to_deg(2.0 * atan(half_width / camera_aspect))
	wide_fov = clampf(fit_width, min_fov, 150.0)
	update_camera_pose()
	orbit_material.set_shader_parameter("orbit_count", orbit_normals.size())
	orbit_material.set_shader_parameter("orbit_normals", pad_orbit_normals())
	orbit_material.set_shader_parameter("orbit_radii", pad_orbit_radii())
	orbit_camera_synced = true
	pass


## Shader uniform arrays keep their declared size, so unused ring slots are padded out.
func pad_orbit_normals() -> PackedVector3Array:
	var normals := orbit_normals.duplicate()
	normals.resize(ORBIT_MAX)
	return normals


func pad_orbit_radii() -> PackedFloat32Array:
	var radii := orbit_radii.duplicate()
	radii.resize(ORBIT_MAX)
	return radii


## Tangent planes through the eye bound a 3D circle without projecting a sampled polyline.
## For slope u the plane normal is (1, 0, u). Its distance to the centre equals the circle
## radius times the length of that normal projected into the orbit plane.
static func projected_limits(center: float, depth: float, axis: float, normal_z: float, radius: float) -> Vector2:
	var r2 := radius * radius
	var a := depth * depth - r2 * (1.0 - normal_z * normal_z)
	var b := center * depth - r2 * axis * normal_z
	var c := center * center - r2 * (1.0 - axis * axis)
	var spread := sqrt(maxf(0.0, b * b - a * c))
	return Vector2(b - spread, b + spread) / a


func orbit_screen_bounds() -> PackedVector4Array:
	var bounds := PackedVector4Array()
	var margin := Vector2.ONE * ORBIT_BOUNDS_MARGIN_PX / Vector2(viewport.size)
	var view := camera.transform.inverse()
	var center := view.origin
	for index in range(orbit_radii.size()):
		var normal := view.basis * orbit_normals[index]
		var radius := orbit_radii[index]
		# A ring crossing the eye plane is no longer a bounded projected ellipse.
		if -center.z <= radius * sqrt(maxf(0.0, 1.0 - normal.z * normal.z)) + camera.near:
			bounds.append(Vector4(0.0, 0.0, 1.0, 1.0))
			continue
		var x := projected_limits(center.x, -center.z, normal.x, normal.z, radius) * projection_scale.x
		var y := projected_limits(center.y, -center.z, normal.y, normal.z, radius) * projection_scale.y
		bounds.append(Vector4(0.5 + x.x * 0.5 - margin.x, 0.5 - y.y * 0.5 - margin.y, 0.5 + x.y * 0.5 + margin.x, 0.5 - y.x * 0.5 + margin.y))
	bounds.resize(ORBIT_MAX)
	return bounds


## Orbit strokes take a muted version of the accent hue from the active theme instead of an
## authored blue: the rings belong to the interface palette, but stay an instrument layer.
func orbit_line_color() -> Color:
	var overlay_alpha := OVERLAY_ALPHA_DARK if ThemeColor.is_dark_theme() else OVERLAY_ALPHA_LIGHT
	var accent := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.0, ORBIT_SATURATION, ORBIT_SATURATION)
	return VisualColor.stroke(accent, ORBIT_ALPHA * overlay_alpha)


## Screen-space lock-on for every planet whose tool is still running. Centres and radii come from
## the camera each frame; the stroke, brackets and ticks live in [constant ORBITS_SHADER].
func update_reticles() -> void:
	if not reticles_active and tool_planets.is_empty():
		return
	if orbit_material == null or camera == null or viewport == null or orbit_layer == null:
		return
	if not camera.is_inside_tree() or viewport.size.x < 1 or viewport.size.y < 1:
		return
	var screen := Vector2(viewport.size)
	var canvas_scale := orbit_layer.size.y / screen.y
	var centers := PackedVector4Array()
	var colors := PackedVector4Array()
	for planet: Planet in planets:
		if planet.halo_energy <= 0.02 and is_zero_approx(planet.result_pulse):
			continue
		var world := planet_position(planet)
		if camera.is_position_behind(world):
			continue
		var projected := camera.unproject_position(world)
		var edge := camera.unproject_position(world + camera.global_transform.basis.x * planet.radius)
		var radius := maxf(15.0, projected.distance_to(edge) * canvas_scale * RETICLE_RADIUS_SCALE)
		var center := projected / screen
		var tint := VisualColor.appearance_color(planet.flash_color)
		var alpha := clampf(planet.halo_energy * RETICLE_ALPHA * VisualColor.ink_alpha(), 0.0, 1.0)
		centers.append(Vector4(center.x, center.y, radius, alpha))
		colors.append(Vector4(tint.r, tint.g, tint.b, planet.result_pulse))
	var count := centers.size()
	if count == 0 and not reticles_active:
		return
	reticles_active = count > 0
	while centers.size() < RETICLE_MAX:
		centers.append(Vector4.ZERO)
		colors.append(Vector4.ZERO)
	orbit_material.set_shader_parameter("reticle_count", count)
	orbit_material.set_shader_parameter("reticles", centers)
	orbit_material.set_shader_parameter("reticle_colors", colors)
	orbit_material.set_shader_parameter("reticle_rotation", clock * RETICLE_SPIN)
	pass


# ---------------------------------------------------------------------------------------------
# Lifecycle hooks
# ---------------------------------------------------------------------------------------------

func on_agent_start(_session_id: int) -> void:
	ensure_system()
	run_generation += 1
	director.start()
	starfield_background.start_run()
	ending = false
	energy = 0.0
	target_energy = 0.0
	sun_flare = 1.0
	wave_progress = 1.0
	spark_charge = 0.0
	focus_index = 0
	next_tool_planet = 0
	tool_planets.clear()
	clear_probes()
	clear_bursts()
	for planet: Planet in planets:
		planet.flash = 0.0
		planet.result_pulse = 0.0
		planet.halo_target = 0.0
		planet.halo_energy = 0.0
	spawn_burst(Vector3.ZERO, Color(1.0, 0.78, 0.42, 0.85), SUN_RADIUS * 6.0, 1.1)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	starfield_background.stop_run(error_message)
	ending = true
	director.request_wide(SolarDirector.END_RETURN)
	sun_flare = 1.0
	for probe: Probe in probes.values():
		spawn_burst(probe.sprite.position, probe.color, planets[probe.planet].radius * 7.0, 0.7)
	clear_probes()
	tool_planets.clear()
	for planet: Planet in planets:
		planet.halo_target = 0.0
	if StringUtils.is_not_blank(error_message):
		spawn_burst(Vector3.ZERO, VisualColor.neon_color(Colors.error), SUN_RADIUS * 8.0, 1.0)
	if not is_inside_tree():
		ending = false
		return
	var started_msec := Time.get_ticks_msec()
	var generation := run_generation
	while Time.get_ticks_msec() - started_msec < int(END_SECONDS * 1000.0):
		await get_tree().process_frame
		if generation != run_generation:
			return
	ending = false
	pass


func on_turn_start(_session_id: int) -> void:
	ensure_system()
	starfield_background.turn_started()
	if planets.is_empty():
		return
	focus_index = (focus_index + 1) % planets.size()
	planets[focus_index].flash = 0.55
	planets[focus_index].flash_color = VisualColor.neon_color(ThemeColor.accent_theme_color())
	pass


func on_turn_end(_session_id: int) -> void:
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	ensure_system()
	if chunk.is_empty():
		return
	starfield_background.push_message(chunk, stream_kind)
	var gain := SimulationEffect.stream_energy_for_length(chunk.length())
	var reasoning := stream_kind == OpenAiClient.STREAM_KIND_REASONING
	if reasoning:
		gain *= REASONING_ENERGY_SCALE
	target_energy = clampf(target_energy + gain * STREAM_ENERGY_GAIN, 0.0, 1.0)
	spark_charge += gain
	if spark_charge >= SPARK_COST:
		spark_charge = 0.0
		spawn_solar_spark(reasoning)
	if not planets.is_empty():
		var planet := planets[focus_index % planets.size()]
		if planet.halo_target > 0.0 or not is_zero_approx(planet.result_pulse):
			return
		planet.flash = maxf(planet.flash, 0.18 if reasoning else 0.34)
		planet.flash_color = VisualColor.neon_color(ThemeColor.accent_theme_color())
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	ensure_system()
	starfield_background.complete_message()
	wave_progress = 0.0
	sun_flare = maxf(sun_flare, 0.6)
	spawn_burst(Vector3.ZERO, Color(1.0, 0.86, 0.55, 0.8), SUN_RADIUS * 4.2, 0.65)
	pass


## The overlay is shared. A session stopped mid-tool must release its locks or the
## remaining session can stay in the wide shot indefinitely.
func on_session_detached(session_id: int) -> void:
	var prefix := tool_key(session_id, "")
	for key: String in tool_planets.keys():
		if not key.begins_with(prefix):
			continue
		var index := tool_planets[key]
		tool_planets.erase(key)
		release_probe(key, probes[key].color)
		if not has_running_tool(index):
			planets[index].halo_target = 0.0
	if starfield_background != null:
		starfield_background.running_tools = probes.size()
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	ensure_system()
	var key := tool_key(session_id, tool_call_id)
	if probes.has(key) or planets.is_empty():
		return
	starfield_background.tool_started()
	var index := claim_planet()
	tool_planets[key] = index
	if tool_planets.size() > 1:
		director.request_wide(SolarDirector.CONCURRENT_RETURN)
	var planet := planets[index]
	var color := tool_color(tool_name)
	planet.halo_target = 1.0
	planet.result_pulse = 0.0
	planet.flash_color = color
	spawn_probe(key, index, color)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, agent_tool_result: AgentToolResult) -> void:
	ensure_system()
	var key := tool_key(session_id, tool_call_id)
	var index: int = tool_planets.get(key, -1)
	if index < 0 or index >= planets.size():
		return
	tool_planets.erase(key)
	var planet := planets[index]
	planet.halo_target = 1.0 if has_running_tool(index) else 0.0
	var failed := agent_tool_result != null and agent_tool_result.is_error
	starfield_background.tool_ended(failed)
	reticles_active = true
	planet.result_pulse = -1.0 if failed else 1.0
	planet.flash = 1.0
	planet.flash_color = VisualColor.neon_color(Colors.error if failed else Colors.success)
	release_probe(key, planet.flash_color)
	spawn_burst(planet_position(planet), planet.flash_color, planet.radius * (9.0 if failed else 6.5), 0.75)
	pass


# ---------------------------------------------------------------------------------------------
# Event helpers
# ---------------------------------------------------------------------------------------------

static func tool_key(session_id: int, tool_call_id: String) -> String:
	return str(session_id) + "/" + tool_call_id


## Prefer an unoccupied orbit before sharing one when all eight are already busy.
func claim_planet() -> int:
	for offset in range(planets.size()):
		var candidate := (next_tool_planet + offset) % planets.size()
		if not has_running_tool(candidate):
			next_tool_planet = (candidate + 1) % planets.size()
			return candidate
	var shared := next_tool_planet
	next_tool_planet = (shared + 1) % planets.size()
	return shared


func has_running_tool(index: int) -> bool:
	for assigned: int in tool_planets.values():
		if assigned == index:
			return true
	return false


func tool_color(tool_name: String) -> Color:
	var accent := ThemeColor.accent_theme_color()
	var hue_offset := float(absi(tool_name.hash()) % 360) / 360.0 * 0.25
	return VisualColor.neon_color(accent, hue_offset, 0.85)


func spawn_probe(tool_call_id: String, index: int, color: Color) -> void:
	var probe := Probe.new()
	probe.planet = index
	probe.color = color
	probe.sprite = make_glow_sprite(color, maxf(0.54, planets[index].radius * 1.6))
	var beacon := make_glow_sprite(Color.WHITE, maxf(0.17, planets[index].radius * 0.55))
	beacon.render_priority = 5
	probe.sprite.add_child(beacon)
	probe.history.resize(TRAIL_POINTS)
	probe.trail_material = ShaderMaterial.new()
	probe.trail_material.shader = TRAIL_SHADER
	probe.trail_material.set_shader_parameter("tint", color)
	probe.trail_material.set_shader_parameter("points", probe.history)
	var ribbon := MeshInstance3D.new()
	ribbon.name = "IonTrail"
	ribbon.mesh = trail_mesh
	ribbon.material_override = probe.trail_material
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader projects world samples directly. Account for the flight arc during culling.
	ribbon.extra_cull_margin = orbit_radii[index] + 4.0
	probe.sprite.add_child(ribbon)
	probe.sprite.position = Vector3.ZERO
	effects_root.add_child(probe.sprite)
	probes[tool_call_id] = probe
	pass


func release_probe(tool_call_id: String, color: Color) -> void:
	var probe: Probe = probes.get(tool_call_id)
	if probe == null:
		return
	probes.erase(tool_call_id)
	spawn_burst(probe.sprite.position, color, planets[probe.planet].radius * 3.4, 0.5)
	probe.sprite.queue_free()
	pass


func clear_probes() -> void:
	for probe: Probe in probes.values():
		if is_instance_valid(probe.sprite):
			probe.sprite.queue_free()
	probes.clear()
	pass


func spawn_solar_spark(reasoning: bool) -> void:
	var direction := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.35, 0.35), rng.randf_range(-1.0, 1.0)).normalized()
	var distance := rng.randf_range(0.4, 1.0) * (1.4 if reasoning else 2.6)
	var tint := VisualColor.neon_color(ThemeColor.accent_theme_color()) if reasoning else Color(1.0, 0.72, 0.34)
	spawn_burst(direction * distance, tint, 0.5 + rng.randf() * 0.7, 0.55)
	pass


func spawn_burst(pos: Vector3, color: Color, world_size: float, duration: float) -> void:
	if bursts.size() >= MAX_BURSTS:
		var oldest: Burst = bursts.pop_front()
		if is_instance_valid(oldest.sprite):
			oldest.sprite.queue_free()
	var burst := Burst.new()
	burst.color = color
	burst.duration = duration
	burst.end_scale = 1.0 + world_size * 0.35
	burst.start_scale = 0.35
	burst.sprite = make_glow_sprite(color, world_size)
	burst.sprite.position = pos
	effects_root.add_child(burst.sprite)
	bursts.append(burst)
	pass


func clear_bursts() -> void:
	for burst: Burst in bursts:
		if is_instance_valid(burst.sprite):
			burst.sprite.queue_free()
	bursts.clear()
	pass


# ---------------------------------------------------------------------------------------------
# Simulation
# ---------------------------------------------------------------------------------------------

func step_system(delta: float) -> void:
	if viewport == null:
		return
	clock += delta
	director.advance(delta, tool_planets.size() > 1, ending)
	wave_progress = minf(1.0, wave_progress + delta / WAVE_SECONDS)
	camera_phase = fposmod(camera_phase + delta * 0.14, TAU)
	target_energy = maxf(0.0, target_energy - ENERGY_DECAY_PER_SECOND * delta)
	energy = lerpf(energy, target_energy, minf(1.0, delta * ENERGY_FOLLOW_RATE))
	sun_flare = maxf(0.0, sun_flare - delta * FLARE_DECAY_PER_SECOND)
	var speed := 0.64 + energy * ORBIT_SPEED_GAIN + (ENDING_SPEED_GAIN if ending else 0.0)
	speed = lerpf(speed, 0.15, director.isolation)
	orbit_gain = lerpf(orbit_gain, speed, minf(1.0, delta * 2.5))
	cloud_drift = fposmod(cloud_drift + delta * (0.005 + energy * 0.012), 1.0)
	belt_angle = fposmod(belt_angle + delta * 0.05 * orbit_gain, TAU)
	sun_body.rotation.y = fposmod(sun_body.rotation.y + delta * (0.05 + energy * 0.12), TAU)
	if belt_root != null:
		belt_root.rotation.y = belt_angle
		belt_material.set_shader_parameter("elapsed", clock)
	for planet: Planet in planets:
		planet.orbit_angle = fposmod(planet.orbit_angle + planet.orbit_speed * orbit_gain * delta, TAU)
		orient_planet(planet)
		var spin := planet.axis_spin * (0.28 + energy * 0.21) * (1.0 - 0.28 * director.weight)
		planet.body.rotation.y = fposmod(planet.body.rotation.y + spin * delta, TAU)
		planet.result_pulse = move_toward(planet.result_pulse, 0.0, delta / RESULT_SECONDS)
		planet.flash = maxf(0.0, planet.flash - delta * FLASH_DECAY_PER_SECOND)
		planet.halo_energy = lerpf(planet.halo_energy, planet.halo_target, minf(1.0, delta * HALO_FOLLOW_RATE))
		if not planet.satellites.is_empty():
			update_satellites(planet)
	comet.advance(clock, energy)
	step_probes(delta)
	step_bursts(delta)
	update_camera_pose()
	apply_visuals()
	pass


## Cancel the pivot rotation before applying axial tilt. The spin axis stays fixed relative
## to the orbit plane, allowing the ring opening and seasonal illumination to evolve independently.
func orient_planet(planet: Planet) -> void:
	planet.pivot.rotation.y = planet.orbit_angle
	planet.anchor.basis = Basis(Vector3.UP, -planet.orbit_angle) * Basis(Vector3.BACK, planet.tilt)
	pass


## Planet position in system space. Reads the complete local transform chain directly so effects
## stay centred on planets with inclined orbits, even before the scene enters the tree.
func planet_position(planet: Planet) -> Vector3:
	return planet.inclination.transform * planet.pivot.transform * planet.anchor.position


func step_probes(delta: float) -> void:
	for probe: Probe in probes.values():
		var planet := planets[probe.planet]
		var target := planet_position(planet)
		# Approach the moving orbit directly so arrival never jumps from the planet's centre.
		probe.orbit_angle = fposmod(probe.orbit_angle + delta * PROBE_ORBIT_SPEED, TAU)
		var orbit := Vector3(cos(probe.orbit_angle), 0.42 * sin(probe.orbit_angle), sin(probe.orbit_angle))
		var waypoint := target + orbit * planet.radius * 2.1
		probe.progress = minf(1.0, probe.progress + delta / PROBE_TRAVEL_SECONDS)
		var progress := smoothstep(0.0, 1.0, probe.progress)
		var arc := Vector3.UP * (0.55 + 0.12 * target.length())
		probe.sprite.position = waypoint * progress + arc * (4.0 * progress * (1.0 - progress))
		update_probe_trail(probe, delta)
	pass


## Sample the travelled segment at equal time intervals. Low frame rates insert interpolated
## positions and high frame rates only move the head until the next sample is due.
func update_probe_trail(probe: Probe, delta: float) -> void:
	var previous := probe.history[0]
	var current := probe.sprite.position
	var elapsed := probe.trail_clock + delta
	var samples := mini(TRAIL_POINTS - 1, floori(elapsed / TRAIL_INTERVAL))
	probe.trail_clock = fmod(elapsed, TRAIL_INTERVAL)
	if samples > 0:
		for index in range(TRAIL_POINTS - 1, samples, -1):
			probe.history[index] = probe.history[index - samples]
		for index in range(1, samples + 1):
			var age := probe.trail_clock + (index - 1) * TRAIL_INTERVAL
			probe.history[index] = current.lerp(previous, clampf(age / maxf(delta, 0.000001), 0.0, 1.0))
	probe.history[0] = current
	probe.trail_material.set_shader_parameter("points", probe.history)
	pass


func step_bursts(delta: float) -> void:
	for index in range(bursts.size() - 1, -1, -1):
		var burst := bursts[index]
		burst.life += delta
		var progress := burst.life / burst.duration
		if progress >= 1.0:
			if is_instance_valid(burst.sprite):
				burst.sprite.queue_free()
			bursts.remove_at(index)
			continue
		burst.sprite.scale = Vector3.ONE * lerpf(burst.start_scale, burst.end_scale, sqrt(progress))
		burst.sprite.modulate = Color(burst.color.r, burst.color.g, burst.color.b, lerpf(1.0, 0.0, progress) * burst.color.a)
	pass


## Pushes smooth state values into shader uniforms and sprite transforms.
func apply_visuals() -> void:
	if overlay == null or sun_body == null:
		return
	for planet: Planet in planets:
		apply_planet_visuals(planet)
	apply_orbit_uniforms()
	sun_body_material.set_shader_parameter("elapsed", clock)
	sun_body_material.set_shader_parameter("emit", SUN_EMIT_BASE + energy * SUN_EMIT_STREAM + sun_flare * 0.9)
	pass


func apply_palette() -> void:
	var dark := ThemeColor.is_dark_theme()
	overlay.modulate.a = OVERLAY_ALPHA_DARK if dark else OVERLAY_ALPHA_LIGHT
	belt_material.set_shader_parameter("light_theme", not dark)
	for planet in planets:
		if planet.ring_material != null:
			planet.ring_material.set_shader_parameter("brightness", 1.15 if dark else 0.80)
	comet.apply_palette(dark)
	orbit_material.set_shader_parameter("line_color", orbit_line_color())
	pass


func apply_planet_visuals(planet: Planet) -> void:
	var flash := clampf(planet.flash, 0.0, 1.0)
	var halo := clampf(planet.halo_energy, 0.0, 1.0)
	var close_up := director.isolation if director.subject >= 0 and planet == planets[director.subject] else 0.0
	if planet.body_material != null:
		planet.body_material.set_shader_parameter("elapsed", clock)
		planet.body_material.set_shader_parameter("close_up", close_up)
		# The horizon carries the result in a close-up. Keep the surface exposure steady.
		planet.body_material.set_shader_parameter("emit", lerpf(flash * 0.25, halo * 0.04, close_up))
	for satellite in planet.satellites:
		satellite.material.set_shader_parameter("close_up", close_up)
	if planet.atmosphere_material != null:
		planet.atmosphere_material.set_shader_parameter("intensity", 4.0 + flash * 5.0 * (1.0 - close_up) + halo * 2.0)
	if planet.cloud_material != null:
		planet.cloud_material.set_shader_parameter("drift", cloud_drift)
		planet.body_material.set_shader_parameter("cloud_drift", cloud_drift)
	if planet.halo != null:
		if halo < 0.001 and flash < 0.001:
			planet.halo.visible = false
			return
		var pulse := 0.7 + 0.3 * sin(clock * 4.0)
		var tint := VisualColor.appearance_color(planet.flash_color)
		planet.halo.modulate = Color(tint.r, tint.g, tint.b, clampf(halo * 0.3 * pulse + flash * 0.5, 0.0, 1.0))
		planet.halo.scale = Vector3.ONE * (1.0 + halo * 0.1 + flash * 0.25)
		planet.halo.visible = planet.halo.modulate.a > 0.01
	pass


# ---------------------------------------------------------------------------------------------
# Scene construction
# ---------------------------------------------------------------------------------------------

func ensure_system() -> void:
	if viewport != null:
		return
	build_system()
	pass


func build_system() -> void:
	starfield_background = SolarStarfield.new()
	starfield_background.name = "SolarStarfieldBackground"
	starfield_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	starfield_background.set_presentation_strength(0.55)
	add_child(starfield_background)
	starfield_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	starfield_background.update_resolution()

	overlay = Control.new()
	overlay.name = "SolarOverlay"
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build_orbit_layer()

	container = SubViewportContainer.new()
	container.name = "SolarViewport"
	composite = ShaderMaterial.new()
	composite.shader = COMPOSITE_SHADER
	container.material = composite
	container.stretch = true
	update_render_resolution()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	viewport = SubViewport.new()
	viewport.name = "SolarScene"
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	orbit_material.set_shader_parameter("scene_coverage", viewport.get_texture())

	glow_texture = make_radial_texture()
	unit_sphere = make_unit_sphere()
	satellite_sphere = make_unit_sphere()
	satellite_sphere.radial_segments = 48
	satellite_sphere.rings = 24
	trail_mesh = PlaneMesh.new()
	trail_mesh.subdivide_depth = TRAIL_POINTS - 2
	build_camera()
	build_root()
	build_sun()
	build_planets()
	build_belt()
	comet = SolarComet.new()
	comet.name = "Comet"
	system_root.add_child(comet)
	comet.build(make_glow_sprite(Color.WHITE, 1.22), make_glow_sprite(Color.WHITE, 0.40), NOISE_TERRESTRIAL)
	comet.advance(clock, energy)
	apply_palette()
	apply_visuals()
	pass


func build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = CAMERA_FOV
	camera.near = 0.05
	camera.far = 260.0
	camera.cull_mask = 1
	update_camera_pose()
	viewport.add_child(camera)
	# A nested viewport inherits this exact World3D. It draws only the selected system
	# while foreground and background separate, with no duplicate meshes or simulation.
	focus_viewport = SubViewport.new()
	focus_viewport.name = "Focus"
	focus_viewport.transparent_bg = true
	focus_viewport.msaa_3d = viewport.msaa_3d
	focus_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.add_child(focus_viewport)
	focus_camera = Camera3D.new()
	focus_camera.near = camera.near
	focus_camera.far = camera.far
	focus_viewport.add_child(focus_camera)
	composite.set_shader_parameter("portrait_map", focus_viewport.get_texture())
	pass


## Keep the original wide shot moving under the close-up so it is always a valid destination.
func update_camera_pose() -> void:
	var yaw := CAMERA_SWEEP * sin(camera_phase)
	var eye := CAMERA_POSITION.lerp(PORTRAIT_POSITION, portrait_blend).rotated(Vector3.UP, yaw)
	eye.y += CAMERA_LIFT * sin(camera_phase * 2.0)
	var target := CAMERA_TARGET.rotated(Vector3.UP, yaw)
	var basis := Basis.looking_at(target - eye, Vector3.UP) * Basis(Vector3.BACK, lerpf(CAMERA_ROLL, PORTRAIT_ROLL, portrait_blend))
	var wide := Transform3D(basis, eye)
	var drift := Vector2(yaw, (eye.y - CAMERA_POSITION.y) * 0.15)
	if director.subject < 0:
		camera.transform = wide
		camera.fov = wide_fov
	else:
		var planet := planets[director.subject]
		var axis := planet.inclination.basis * planet.pivot.basis * planet.anchor.basis.y
		director.frame(camera, wide, wide_fov, camera_aspect, portrait_blend, planet_position(planet), axis, planet.radius)
		drift += director.drift
	starfield_background.set_camera_drift(drift)
	pass


## Both views use identical optics throughout the blend. At either end a single camera
## suffices. Keep the orbital artwork out of the portrait and avoid projecting behind us.
func apply_focus() -> void:
	var focus := director.isolation
	var mask := 1 << (director.subject + 1)
	var blending := focus > 0.0 and focus < 1.0
	camera.cull_mask = mask if focus == 1.0 else 1
	orbit_layer.visible = focus < 1.0
	orbit_layer.self_modulate.a = 1.0 - smoothstep(0.0, 0.92, focus)
	starfield_background.set_presentation_strength(lerpf(0.55, 0.36, focus))
	if focus > 0.0:
		var planet := planets[director.subject]
		starfield_background.frame_planet(camera, planet_position(planet), planet.radius, focus, director.subject == SolarDirector.EARTH)
	else:
		starfield_background.clear_frame()
	composite.set_shader_parameter("separation", focus if blending else 0.0)
	if blending:
		if focus_viewport.size != viewport.size:
			focus_viewport.size = viewport.size
		focus_camera.cull_mask = mask
		focus_camera.transform = camera.transform
		focus_camera.fov = camera.fov
		focus_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func build_root() -> void:
	system_root = Node3D.new()
	system_root.name = "System"
	viewport.add_child(system_root)
	effects_root = Node3D.new()
	effects_root.name = "Effects"
	viewport.add_child(effects_root)
	pass


## The star is opaque. Its projected corona sits behind the 3D layer, including foreground planets.
func build_sun() -> void:
	sun_body_material = ShaderMaterial.new()
	sun_body_material.shader = BODY_SHADER
	sun_body_material.set_shader_parameter("noise", NOISE_STAR)
	sun_body_material.set_shader_parameter("noise_gaseous", true)
	sun_body_material.set_shader_parameter("is_sun", true)
	sun_body_material.set_shader_parameter("convection", NOISE_TERRESTRIAL)
	sun_body = MeshInstance3D.new()
	sun_body.name = "Sun"
	sun_body.mesh = unit_sphere
	sun_body.material_override = sun_body_material
	sun_body.scale = Vector3.ONE * SUN_RADIUS
	sun_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	system_root.add_child(sun_body)

	pass


func build_planets() -> void:
	orbit_phases.resize(ORBIT_MAX)
	for spec: Dictionary in PLANET_SPECS:
		var radius := float(spec["radius"])
		var planet := Planet.new()
		planet.radius = radius
		planet.orbit_speed = float(spec["orbit_speed"])
		planet.axis_spin = float(spec["spin"])
		planet.orbit_angle = float(spec["phase"])
		planet.flash_color = Color(1.0, 0.85, 0.6, 1.0)

		var inclination := Node3D.new()
		inclination.rotation.x = float(spec["inclination"])
		system_root.add_child(inclination)
		planet.inclination = inclination
		orbit_normals.append((inclination.transform.basis * Vector3.UP).normalized())
		orbit_radii.append(float(spec["orbit"]))

		planet.pivot = Node3D.new()
		inclination.add_child(planet.pivot)

		planet.anchor = Node3D.new()
		planet.anchor.position = Vector3(float(spec["orbit"]), 0.0, 0.0)
		planet.tilt = float(spec["tilt"])
		planet.pivot.add_child(planet.anchor)

		planet.body_material = make_body_material(BODY_PRESETS[str(spec["body"])])
		planet.body_material.set_shader_parameter("ringed", spec.has("ring"))
		planet.body_material.set_shader_parameter("storm", spec.has("storm"))
		if spec["body"] == "terrestrial":
			planet.body_material.set_shader_parameter("ocean", true)
			planet.body_material.set_shader_parameter("earth_surface", EARTH_SURFACE)
			planet.body_material.set_shader_parameter("earth_coast", EARTH_COAST)
			planet.body_material.set_shader_parameter("earth_lights", EARTH_LIGHTS)
			planet.body_material.set_shader_parameter("earth_clouds", EARTH_CLOUDS)
		planet.body_material.set_shader_parameter("haze", spec["body"] == "sand")
		planet.body_material.set_shader_parameter("ice_giant", spec["body"] == "neptune" or spec["body"] == "ice")
		if spec.has("clouds"):
			planet.cloud_material = make_cloud_material(CLOUD_PRESETS[str(spec["clouds"])])
			planet.cloud_material.set_shader_parameter("geographic", spec["body"] == "terrestrial")
			planet.body_material.next_pass = planet.cloud_material

		planet.body = MeshInstance3D.new()
		planet.body.name = "Planet"
		planet.body.mesh = unit_sphere
		planet.body.material_override = planet.body_material
		planet.body.scale = Vector3.ONE * radius
		planet.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		planet.anchor.add_child(planet.body)

		if spec.has("moon"):
			planet.body.rotation.y = -1.22
			moon = add_satellite(planet, "Moon", radius * 0.27, MOON_ORBIT_RADIUS, -0.8, 0.92, Color.WHITE)
		if spec.has("storm"):
			# Stage the Great Red Spot on the lit side during the first Jupiter flyby.
			planet.body.rotation.y = 2.2
			for satellite: Dictionary in GALILEAN_MOONS:
				var distance := float(satellite["orbit"])
				var rate := 1.05 * pow(1.04 / distance, 1.5)
				add_satellite(planet, satellite["name"], satellite["radius"], distance, satellite["phase"], rate, satellite["tint"])

		if spec.has("atmosphere"):
			var atmosphere_preset: Dictionary = ATMOSPHERE_PRESETS[str(spec["atmosphere"])]
			planet.atmosphere_material = make_atmosphere_material(atmosphere_preset)
			var atmosphere := MeshInstance3D.new()
			atmosphere.name = "Atmosphere"
			atmosphere.mesh = unit_sphere
			atmosphere.material_override = planet.atmosphere_material
			atmosphere.scale = Vector3.ONE * radius * float(atmosphere_preset["scale"])
			atmosphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			planet.anchor.add_child(atmosphere)

		if bool(spec.get("ring", false)):
			planet.ring_material = make_ring_material()
			planet.anchor.add_child(make_ring(radius, planet.ring_material))

		planet.halo = make_halo_sprite(radius)
		planet.anchor.add_child(planet.halo)

		# Layer one is the complete system. Each portrait has a separate visibility bit.
		if planets.size() in SolarDirector.SUBJECTS:
			for child in planet.anchor.get_children():
				if child is MeshInstance3D:
					child.layers |= 1 << (planets.size() + 1)
		orient_planet(planet)
		planets.append(planet)
		if not planet.satellites.is_empty():
			update_satellites(planet)
	pass


func add_satellite(planet: Planet, title: String, radius: float, orbit: float, phase: float, rate: float, tint: Color) -> MeshInstance3D:
	var satellite := Satellite.new()
	satellite.radius = radius
	satellite.orbit = orbit
	satellite.phase = phase
	satellite.rate = rate
	satellite.material = make_body_material(BODY_PRESETS["no_atmosphere"])
	satellite.material.set_shader_parameter("mineral_tint", tint)
	satellite.material.set_shader_parameter("noise_scale", 1.23 + 0.27 * planet.satellites.size())
	satellite.material.set_shader_parameter("occluder_count", 1)
	satellite.mesh = MeshInstance3D.new()
	satellite.mesh.name = title
	satellite.mesh.mesh = unit_sphere if radius > 0.2 * planet.radius else satellite_sphere
	satellite.mesh.material_override = satellite.material
	satellite.mesh.scale = Vector3.ONE * radius
	satellite.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.anchor.add_child(satellite.mesh)
	planet.satellites.append(satellite)
	if planet.satellites.size() == 1:
		planet.host_shadow.resize(MAX_SATELLITES)
		planet.satellite_shadows.resize(MAX_SATELLITES)
	planet.body_material.set_shader_parameter("occluder_count", planet.satellites.size())
	if planet.cloud_material != null:
		planet.cloud_material.set_shader_parameter("occluder_count", planet.satellites.size())
	return satellite.mesh


## Supply the same occluders to the ground and cloud passes. Satellite centres use the full
## world transform, including orbital inclination and the planet's fixed axial tilt.
func update_satellites(planet: Planet) -> void:
	var frame := planet.inclination.transform * planet.pivot.transform * planet.anchor.transform
	var host := frame.origin
	planet.host_shadow[0] = Vector4(host.x, host.y, host.z, planet.radius)
	for index in range(planet.satellites.size()):
		var satellite := planet.satellites[index]
		var angle := fposmod(clock * satellite.rate + satellite.phase, TAU)
		satellite.mesh.position = Vector3(cos(angle), 0.0, sin(angle)) * satellite.orbit
		satellite.mesh.rotation.y = -angle
		satellite.material.set_shader_parameter("occluders", planet.host_shadow)
		var center := frame * satellite.mesh.position
		planet.satellite_shadows[index] = Vector4(center.x, center.y, center.z, satellite.radius)
	planet.body_material.set_shader_parameter("occluders", planet.satellite_shadows)
	if planet.cloud_material != null:
		planet.cloud_material.set_shader_parameter("occluders", planet.satellite_shadows)
	pass


## Tiny rocks use one instanced quad each. The shader resolves their illuminated discs
## analytically, preserving subpixel coverage as the camera moves across the belt.
func build_belt() -> void:
	belt_material = ShaderMaterial.new()
	belt_material.shader = BELT_SHADER
	var rock := QuadMesh.new()
	rock.size = Vector2(2.0, 2.0)
	rock.material = belt_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = rock
	multimesh.instance_count = BELT_COUNT
	for index in range(BELT_COUNT):
		var angle := rng.randf_range(0.0, TAU)
		var lane := (rng.randf() + rng.randf()) * 0.5
		var distance := lerpf(BELT_INNER, BELT_OUTER, lane)
		var height := rng.randfn(0.0, 0.064 + 0.039 * sin(angle * 5.0))
		var radius := 0.009 + 0.032 * pow(rng.randf(), 3.0)
		var center := Vector3(cos(angle) * distance, height, sin(angle) * distance)
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, center))
		multimesh.set_instance_custom_data(index, Color(radius, rng.randf(), lane, rng.randf()))
	belt_root = MultiMeshInstance3D.new()
	belt_root.name = "AsteroidBelt"
	belt_root.multimesh = multimesh
	belt_root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	system_root.add_child(belt_root)
	pass


# ---------------------------------------------------------------------------------------------
# Materials, meshes, textures
# ---------------------------------------------------------------------------------------------

func make_unit_sphere() -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 96
	mesh.rings = 48
	return mesh


func make_body_material(preset: Dictionary) -> ShaderMaterial:
	var base_material := ShaderMaterial.new()
	base_material.shader = BODY_SHADER
	var colors: Array = preset["colors"]
	var thresholds: Array = preset["thresholds"]
	for index in range(colors.size()):
		base_material.set_shader_parameter("color_%d" % (index + 1), colors[index])
	for index in range(thresholds.size()):
		base_material.set_shader_parameter("color_%d_threshold" % (index + 1), float(thresholds[index]))
	base_material.set_shader_parameter("color_1_glint", float(preset["glint"]))
	base_material.set_shader_parameter("noise", preset["noise"])
	base_material.set_shader_parameter("rocky", preset["noise"] == NOISE_NO_ATMOSPHERE)
	base_material.set_shader_parameter("convection", NOISE_TERRESTRIAL)
	base_material.set_shader_parameter("noise_scale", float(preset["noise_scale"]) * UPSTREAM_NOISE_SCALE)
	base_material.set_shader_parameter("noise_gaseous", bool(preset["gaseous"]))
	base_material.set_shader_parameter("noise_gaseous_speed", float(preset["gaseous_speed"]))
	return base_material


func make_atmosphere_material(preset: Dictionary) -> ShaderMaterial:
	var base_material := ShaderMaterial.new()
	base_material.shader = ATMOSPHERE_SHADER
	base_material.set_shader_parameter("color_1", preset["color_1"])
	base_material.set_shader_parameter("color_2", preset["color_2"])
	base_material.set_shader_parameter("alpha", float(preset["alpha"]))
	base_material.set_shader_parameter("amount", float(preset["amount"]))
	base_material.set_shader_parameter("shell_ratio", float(preset["scale"]))
	base_material.set_shader_parameter("intensity", float(preset["intensity"]))
	base_material.render_priority = 1
	return base_material


func make_cloud_material(preset: Dictionary) -> ShaderMaterial:
	var base_material := ShaderMaterial.new()
	base_material.shader = CLOUDS_SHADER
	base_material.set_shader_parameter("noise_texture", preset["noise"])
	base_material.set_shader_parameter("brightness", float(preset["brightness"]))
	base_material.set_shader_parameter("threshold", float(preset["threshold"]))
	base_material.set_shader_parameter("fluffiness", float(preset["fluffiness"]))
	base_material.render_priority = 2
	return base_material


func make_ring_material() -> ShaderMaterial:
	var base_material := ShaderMaterial.new()
	base_material.shader = RING_SHADER
	base_material.set_shader_parameter("inner_color", Color(0.70, 0.57, 0.47))
	base_material.set_shader_parameter("outer_color", Color(0.99, 0.93, 0.83))
	base_material.set_shader_parameter("inner_radius", 0.56)
	base_material.set_shader_parameter("outer_radius", 0.99)
	base_material.set_shader_parameter("opacity", 0.94)
	base_material.set_shader_parameter("band_frequency", 112.0)
	base_material.set_shader_parameter("band_contrast", 0.29)
	return base_material


func make_ring(planet_radius: float, ring_material: ShaderMaterial) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var ring := MeshInstance3D.new()
	ring.name = "Ring"
	ring.mesh = quad
	ring.material_override = ring_material
	ring.rotation.x = -PI * 0.5
	ring.scale = Vector3.ONE * planet_radius * 2.4
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## Independent reference for checking the analytic camera projection.
func make_orbit_path(orbit_transform: Transform3D, radius: float) -> PackedVector3Array:
	var path := PackedVector3Array()
	for index in range(ORBIT_SAMPLES + 1):
		var direction := Vector2.from_angle(TAU * float(index) / float(ORBIT_SAMPLES))
		path.append(orbit_transform * (Vector3(direction.x, 0.0, direction.y) * radius))
	return path


## Soft accent bloom around a planet, used while a tool runs and for success / failure flashes.
## The lock-on ring itself is a hairline reticle in [constant ORBITS_SHADER], not a sprite.
func make_halo_sprite(planet_radius: float) -> Sprite3D:
	var sprite := make_glow_sprite(Color(1.0, 1.0, 1.0, 0.0), planet_radius * 3.6)
	sprite.render_priority = 3
	return sprite


func make_glow_sprite(color: Color, world_size: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = glow_texture
	sprite.pixel_size = world_size / float(glow_texture.get_height())
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.transparent = true
	sprite.no_depth_test = false
	sprite.render_priority = 4
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.modulate = color
	return sprite


## Soft white falloff used by the star glow, probes, trails and burst flashes.
func make_radial_texture() -> ImageTexture:
	var texture_size := 128
	var image := Image.create(texture_size, texture_size, false, Image.FORMAT_RGBA8)
	var center := float(texture_size) * 0.5
	for y in range(texture_size):
		for x in range(texture_size):
			var radius := Vector2(float(x) + 0.5 - center, float(y) + 0.5 - center).length() / center
			var alpha := clampf(1.0 - radius, 0.0, 1.0)
			alpha = alpha * alpha * (0.25 + 0.75 * alpha)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)
