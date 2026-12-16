extends TextureRect

## All solid bodies share this perspective camera and depth buffer. Orbit coordinates
## use Y down for the overlay. The world is Y up and one unit is the outer belt.
const Y_UP := Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.BACK)
const MAX_PIXELS := 4200000.0
const NEAR := 0.08

var world := SubViewport.new()
var camera := Camera3D.new()
var star := MeshInstance3D.new()
var light := ShaderMaterial.new()
var composite := ShaderMaterial.new()
var planets: Array[MeshInstance3D] = []
var foreground := MultiMeshInstance3D.new()
var grains := ShaderMaterial.new()
var globe := SphereMesh.new()
var unit := 1.0
var lens := Vector2.ONE
var distance := 3.2


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	world.own_world_3d = true
	world.transparent_bg = true
	world.gui_disable_input = true
	world.msaa_3d = Viewport.MSAA_2X
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(world)
	world.add_child(camera)
	texture = world.get_texture()
	composite.shader = preload("WhaleAura.gdshader")
	material = composite
	var disk := QuadMesh.new()
	disk.size = Vector2.ONE * 6.0
	star.mesh = disk
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.shader = preload("StellarCore.gdshader")
	star.material_override = light
	world.add_child(star)
	globe.radius = 1.0
	globe.height = 2.0
	globe.radial_segments = 56
	globe.rings = 32
	setup_foreground()
	pass


func setup_foreground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 82903
	var particles := MultiMesh.new()
	particles.transform_format = MultiMesh.TRANSFORM_3D
	particles.use_custom_data = true
	particles.mesh = QuadMesh.new()
	particles.instance_count = 460
	for i in particles.instance_count:
		particles.set_instance_transform(i, Transform3D.IDENTITY)
		particles.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	grains.shader = preload("ForegroundDust.gdshader")
	grains.render_priority = 1
	foreground.custom_aabb = AABB(-Vector3.ONE * 3.0, Vector3.ONE * 6.0)
	foreground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	foreground.material_override = grains
	foreground.multimesh = particles
	world.add_child(foreground)
	pass


func update_foreground(clock: float, kick: float, fade: float, cool: Color, gold: Color) -> void:
	grains.set_shader_parameter("clock", clock)
	grains.set_shader_parameter("kick", kick)
	grains.set_shader_parameter("visibility", fade)
	grains.set_shader_parameter("cool", cool)
	grains.set_shader_parameter("gold", gold)
	pass


func set_rendering(active: bool) -> void:
	visible = active
	world.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	pass


## The frustum shift positions the horizon without skewing the orbit plane.
## Changing the camera distance creates real parallax during a dolly.
func frame_camera(bounds: Vector2, horizon: Vector2, pan: Vector2, axes: Vector2, orientation: Basis, eye: float) -> void:
	size = bounds
	var resolution := Vector2i((bounds * minf(1.0, sqrt(MAX_PIXELS / (bounds.x * bounds.y)))).round())
	if world.size != resolution:
		world.size = resolution
	unit = sqrt(axes.x * axes.y)
	lens = axes
	distance = eye
	var camera_basis := Y_UP * orientation.transposed() * Y_UP
	camera.transform = Transform3D(camera_basis, camera_basis * Vector3(-pan.x / unit, pan.y / unit, distance))
	var plane_scale := NEAR / (distance * unit)
	var shift := horizon - bounds * 0.5
	camera.set_frustum(bounds.y * plane_scale, Vector2(-shift.x, shift.y) * plane_scale, NEAR, 12.0)
	for planet in planets:
		planet.visible = false
	pass


## View-space units are adapted to the rectangle once at the world boundary.
## This keeps all spheres round, even on a tall, narrow chat window.
func world_position(point: Vector3) -> Vector3:
	return camera.basis * Vector3(point.x * lens.x / unit, -point.y * lens.y / unit, point.z)


func world_span(pixels: float, depth: float) -> float:
	return pixels * (1.0 - depth / distance) / unit


func place_star(radius: float, alpha: float) -> void:
	star.visible = radius > 0.2 and alpha > 0.001
	if not star.visible:
		return
	star.basis = camera.basis.scaled(Vector3.ONE * (radius / unit))
	light.set_shader_parameter("opacity", alpha)
	pass


func planet_at(index: int) -> MeshInstance3D:
	while index >= planets.size():
		var planet := MeshInstance3D.new()
		planet.mesh = globe
		planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var surface := ShaderMaterial.new()
		surface.shader = preload("ToolPlanet.gdshader")
		planet.material_override = surface
		planet.visible = false
		world.add_child(planet)
		planets.append(planet)
	return planets[index]


func place_planet(index: int, point: Vector3, radius: float, kind: int, seed_value: int, clock: float, tint: Color, energy: float, opacity: float, failed: bool) -> void:
	var planet := planet_at(index)
	var tilt := 0.26 * sin(seed_value * 1.73 + 0.45)
	var spin := clock * (0.24 + 0.041 * (kind % 6)) + seed_value * 2.39996
	var spin_axis := Basis(Vector3.BACK, tilt) * Basis(Vector3.UP, spin)
	planet.transform = Transform3D(spin_axis.scaled(Vector3.ONE * world_span(radius, point.z)), world_position(point))
	planet.visible = true
	var surface := planet.material_override as ShaderMaterial
	surface.set_shader_parameter("family", kind)
	surface.set_shader_parameter("clock", clock)
	surface.set_shader_parameter("ink", tint)
	surface.set_shader_parameter("power", energy)
	surface.set_shader_parameter("opacity", opacity)
	surface.set_shader_parameter("failed", failed)
	surface.set_shader_parameter("daylight", not ThemeColor.is_dark_theme())
	pass
