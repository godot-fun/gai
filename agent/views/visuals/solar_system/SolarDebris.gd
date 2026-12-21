extends Node3D

## Real three-dimensional fragments at two scales. The far belt retains its
## subpixel impostors, while near bodies have volume, spin and write depth.
const Director := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const DUST_SHADER := preload("res://agent/views/visuals/solar_system/shaders/dust.gdshader")
const Flight := preload("res://agent/views/visuals/solar_system/SolarFlight.gd")
const ROCK_SHADER := preload("res://agent/views/visuals/solar_system/shaders/rock.gdshader")

var dust: MultiMeshInstance3D
var dust_material: ShaderMaterial
var shutter := Vector3.ZERO
var last_eye := Vector3.ZERO
var last_anchor := Vector3.ZERO
var last_take := Director.Shot.WIDE
var last_time := -1.0
var belt: Node3D
var rings: Node3D
var stone: ShaderMaterial
var ice: ShaderMaterial
var layer: int
var noise: Texture2D


func build(mask: int, detail: Texture2D) -> void:
	layer = mask
	noise = detail
	belt = Node3D.new()
	belt.name = "MainBeltPass"
	add_child(belt)
	rings = Node3D.new()
	rings.name = "CassiniPass"
	add_child(rings)
	stone = make_material(false)
	ice = make_material(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x3c486a
	populate(belt, stone, rng, 58, 36, 0.09, 0.305)
	populate(belt, stone, rng, 465, 15, 0.024, 0.088)
	populate(belt, stone, rng, 2400, 6, 0.004, 0.030)
	populate(rings, ice, rng, 160, 21, 0.012, 0.040)
	populate(rings, ice, rng, 1650, 10, 0.003, 0.014)
	populate(rings, ice, rng, 6900, 5, 0.0007, 0.0041)
	build_dust(rng)
	pass


func build_dust(rng: RandomNumberGenerator) -> void:
	dust_material = ShaderMaterial.new()
	dust_material.shader = DUST_SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = dust_material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = quad
	instances.instance_count = 3300
	for i in instances.instance_count:
		instances.set_instance_transform(i, Transform3D.IDENTITY)
		instances.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	dust = MultiMeshInstance3D.new()
	dust.name = "InterplanetaryDust"
	dust.layers = layer
	dust.multimesh = instances
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.custom_aabb = AABB(Vector3.ONE * -64.0, Vector3.ONE * 128.0)
	add_child(dust)
	pass


func make_material(frozen: bool) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = ROCK_SHADER
	result.set_shader_parameter("field", noise)
	result.set_shader_parameter("ice", frozen)
	return result


func populate(parent: Node3D, material: ShaderMaterial, rng: RandomNumberGenerator, count: int, segments: int, small: float, large: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(3, segments >> 1)
	mesh.material = material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = count
	for index in count:
		var size := lerpf(small, large, pow(rng.randf(), 2.4))
		var position := ice_position(rng, size) if parent == rings else rock_position(rng, size)
		var axes := Vector3(1.0, rng.randf_range(0.48, 0.95), rng.randf_range(0.63, 1.13))
		var basis := Basis.from_euler(Vector3(rng.randf() * PI, rng.randf() * TAU, rng.randf() * PI))
		instances.set_instance_transform(index, Transform3D(basis * Basis.from_scale(axes * size), position))
		instances.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), rng.randf(), size))
	var field := MultiMeshInstance3D.new()
	field.multimesh = instances
	field.layers = layer
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(field)
	pass


## Leave a narrow corridor along the actual curved flight path. Large chunks
## sit outside it, staggered in depth so they overtake one another in projection.
static func rock_position(rng: RandomNumberGenerator, size: float) -> Vector3:
	var z := rng.randf_range(-6.6, 6.6)
	var s := clampf(-z / 2.75, -1.0, 1.0)
	var line := Flight.belt_position(s)
	var x := rng.randfn(0.0, 0.93) - 0.036 * z * z
	var y := rng.randfn(0.0, 0.30 + 0.74 * size)
	var offset := Vector2(x - line.x, y - line.y)
	var gap := 0.095 + 2.35 * size
	if offset.length() < gap:
		offset = offset.normalized() * gap
		x = line.x + offset.x
		y = line.y + offset.y
	return Vector3(x, y, z)


## Two streams bracket the gap in the annulus. Diameters and heights vary
## independently so the thin bands resolve into a shallow volume at eye level.
static func ice_position(rng: RandomNumberGenerator, size: float) -> Vector3:
	var azimuth := rng.randf_range(-PI, PI) if rng.randf() < 0.26 else rng.randfn(0.0, 0.56)
	var r := rng.randf_range(1.38, 2.36)
	if rng.randf() < 0.58:
		var lane := 1.88 if rng.randf() < 0.5 else 2.05
		r = rng.randfn(lane, 0.044)
	var boundary := 0.031 + 1.24 * size
	if absf(r - Flight.GAP) < boundary:
		r = Flight.GAP + signf(r - Flight.GAP) * boundary
	return Vector3(r * sin(azimuth), rng.randfn(0.0, 0.021 + 0.49 * size), r * cos(azimuth))


func update_flight(flight: Flight, director: Director, eye: Vector3, clock: float) -> void:
	shutter = Vector3.ZERO
	visible = director.isolation > 0.01
	if not visible:
		last_time = -1.0
		return
	# The near belt overlaps the compressed Martian orbit. Resolve those
	# fragments only as the camera leaves Mars and enters their corridor.
	belt.visible = director.subject == Director.MARS and director.take in [Director.Shot.BELT, Director.Shot.TRANSFER]
	if belt.visible:
		var approach := smoothstep(0.04, 0.44, director.phase) if director.take == Director.Shot.TRANSFER and director.entering_belt() else 1.0
		stone.set_shader_parameter("approach", approach)
		belt.transform = flight.belt_frame
		stone.set_shader_parameter("seconds", clock)
	rings.visible = eye.distance_squared_to(flight.centers[Director.SATURN]) < 16.0
	if rings.visible:
		rings.transform = flight.ring_frame()
		ice.set_shader_parameter("seconds", clock)
		ice.set_shader_parameter("host", rings.position)
		ice.set_shader_parameter("host_radius", rings.basis.x.length())
	var velocity := Vector3.ZERO
	var anchor := flight.belt_frame.origin if director.take == Director.Shot.BELT else flight.centers[Director.SATURN]
	var boost := 0.0
	if director.take == Director.Shot.ASSIST or (director.take == Director.Shot.TRANSFER and director.launch == Director.Shot.ASSIST):
		var time := director.elapsed - Flight.Encounter.PERIAPSIS_TIME
		if director.take == Director.Shot.TRANSFER:
			time += Director.ASSIST_SECONDS
		boost = smoothstep(-1.90, 0.17, time) * (1.0 - smoothstep(0.53, 3.81, time))
		anchor = flight.centers[director.subject]
	if last_time >= 0.0 and last_time < clock:
		velocity = (eye - last_eye) / (clock - last_time)
		# Subtract orbital motion before integrating the short exposure of the near fragments.
		if last_take == director.take and director.shot != Director.Shot.RETURN:
			var relative := velocity - (anchor - last_anchor) / (clock - last_time)
			if boost > 0.0:
				# A longer exposure on the nearby dust reveals the bend even
				# when the planet's orbital velocity opposes the camera.
				var local := relative / flight.radii[director.subject]
				velocity = velocity.lerp(local * 1.84, boost * 0.83)
			if director.take == Director.Shot.RINGS:
				var plane := absf((eye - anchor).dot(flight.poles[Director.SATURN]))
				shutter = relative * (0.019 * (1.0 - smoothstep(0.012, 0.17, plane)))
			elif director.take == Director.Shot.BELT:
				shutter = relative * 0.0023
	last_take = director.take
	last_anchor = anchor
	last_time = clock
	last_eye = eye
	var speed := maxf(boost, smoothstep(0.38, 4.6, velocity.length()))
	var exposure := director.isolation - director.portrait()
	dust.visible = exposure > 0.001 and speed > 0.0
	if dust.visible:
		dust_material.set_shader_parameter("shutter", velocity / 170.0)
		dust_material.set_shader_parameter("intensity", exposure * speed)
	pass
