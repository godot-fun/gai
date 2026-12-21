extends Node2D

## Matter falling into the idle observatory. All tracks share the same broken
## shell. Their seeds, inclinations and phases differ. Time is absolute so a
## dropped frame or a resize cannot scatter pieces from the same body.
const NUCLEUS := preload("res://agent/views/visuals/event_horizon/eh_nucleus.gdshader")
const CRUST := preload("res://agent/views/visuals/event_horizon/eh_crust.gdshader")
const GRAVEL := preload("res://agent/views/visuals/event_horizon/eh_gravel.gdshader")
const FLOW := preload("res://agent/views/visuals/event_horizon/eh_infall.gdshader")
const PASSAGE := preload("res://agent/views/visuals/event_horizon/eh_passage.gdshader")
const PERIOD := [11.6, 8.7, 7.1]
const OFFSET := [0.19, 0.82, 0.52]
const TRACKS := 3
const ORBIT_END := 1.48
## Period of the repeating angular and radial cells in eh_lensing.
const LIGHT_TRAVEL := 1024.0
const LIGHT_ALIGNMENT := 1.077
const STREAM_FAMILIES := 3
const SHELL_CELLS := 86
const STREAMS := 28 * TRACKS * STREAM_FAMILIES
const MOTES := 1800
const ROCKS := 210
const DUST := 3600
const FLECKS := 2304
const BOULDERS := 72

var crust_material := ShaderMaterial.new()
var flow_material := ShaderMaterial.new()
var gravel_material := ShaderMaterial.new()
var nucleus_material := ShaderMaterial.new()
var passage_material := ShaderMaterial.new()
var materials: Array[ShaderMaterial] = [crust_material, flow_material, gravel_material, nucleus_material]
var nucleus: MeshInstance2D
var rocks: MultiMeshInstance2D
var dust: MultiMeshInstance2D
var streams: MultiMeshInstance2D
var motes: MultiMeshInstance2D
var bodies: MultiMeshInstance2D
var flecks: MultiMeshInstance2D
var boulders: MultiMeshInstance2D
var tracks := PackedVector4Array()


func build(black_hole: Texture2D) -> void:
	visible = false
	tracks.resize(TRACKS)
	crust_material.shader = CRUST
	flow_material.shader = FLOW
	gravel_material.shader = GRAVEL
	nucleus_material.shader = NUCLEUS
	for material in materials:
		material.set_shader_parameter("bh_tex", black_hole)
	dust = batch(QuadMesh.new(), DUST, 1.0, gravel_material)
	rocks = batch(QuadMesh.new(), ROCKS, 0.0, gravel_material)
	var ribbon := QuadMesh.new()
	ribbon.subdivide_width = 95
	streams = batch(ribbon, STREAMS, 0.0, flow_material)
	nucleus = MeshInstance2D.new()
	nucleus.mesh = ribbon
	nucleus.material = nucleus_material
	add_child(nucleus)
	bodies = batch(fracture_shell(), TRACKS, 0.0, crust_material)
	motes = batch(QuadMesh.new(), MOTES, 1.0, flow_material)
	passage_material.shader = PASSAGE
	flecks = batch(QuadMesh.new(), FLECKS, 1.0, passage_material)
	boulders = batch(QuadMesh.new(), BOULDERS, 0.0, passage_material)
	pass


func set_noise(texture: Texture2D) -> void:
	passage_material.set_shader_parameter("noise_tex", texture)
	for material in materials:
		material.set_shader_parameter("noise_tex", texture)
	pass


func batch(mesh: Mesh, count: int, family: float, shader_material: ShaderMaterial) -> MultiMeshInstance2D:
	var mesh_data := MultiMesh.new()
	mesh_data.transform_format = MultiMesh.TRANSFORM_2D
	mesh_data.use_custom_data = true
	mesh_data.mesh = mesh
	mesh_data.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 19853 + count
	for i in count:
		mesh_data.set_instance_transform_2d(i, Transform2D.IDENTITY)
		var kind := family
		if shader_material == flow_material and family == 0.0:
			kind = floorf(float(i % (STREAM_FAMILIES * TRACKS)) / TRACKS) / STREAM_FAMILIES
		# The foreground uses the full index to group the nearest fragments.
		var index := i if shader_material == passage_material else i % TRACKS
		mesh_data.set_instance_custom_data(i, Color(float(index), rng.randf(), rng.randf(), kind))
	var layer := MultiMeshInstance2D.new()
	layer.multimesh = mesh_data
	layer.material = shader_material
	add_child(layer)
	return layer


func set_quality(fraction: float) -> void:
	flecks.multimesh.visible_instance_count = int(FLECKS * fraction)
	boulders.multimesh.visible_instance_count = int(BOULDERS * fraction)
	dust.multimesh.visible_instance_count = int(DUST * fraction)
	rocks.multimesh.visible_instance_count = int(ROCKS * fraction)
	var bundle := STREAM_FAMILIES * TRACKS
	streams.multimesh.visible_instance_count = int(STREAMS * fraction / bundle) * bundle
	motes.multimesh.visible_instance_count = int(MOTES * fraction / TRACKS) * TRACKS
	pass


## Project the nearby debris separately from the streams attached to
## the disk. As the observer catches up, these pieces pass the eye.
func update_passage(camera: EventHorizonCamera, pixels: Vector2, origin: Vector2, radius: float, gain: float) -> void:
	passage_material.set_shader_parameter("u_center", origin)
	passage_material.set_shader_parameter("u_size", pixels)
	passage_material.set_shader_parameter("u_shadow", radius)
	passage_material.set_shader_parameter("u_focus", pixels.y * 0.5 / camera.tan_y)
	passage_material.set_shader_parameter("u_distance", camera.distance())
	passage_material.set_shader_parameter("u_bank", camera.bank)
	passage_material.set_shader_parameter("u_flight", Vector4(camera.flight.x, camera.flight.y, camera.rush, camera.swing))
	passage_material.set_shader_parameter("u_gain", gain)
	pass


## Each orbit has a silent interval after the tail has crossed the shadow.
## Keep the large body on the long side of the viewport at first contact.
static func orbit(index: int, clock: float, aspect: float) -> Vector4:
	var cycle: float = (clock / PERIOD[index]) + OFFSET[index] / ORBIT_END
	var age := fposmod(cycle, 1.0) * ORBIT_END
	var epoch := floori(cycle)
	var key := fposmod(0.23 + epoch * 0.61803399 + index * 0.371, 1.0)
	var side := 1.0 if (epoch + index) % 2 == 0 else -1.0
	var angle := PI + side * (0.145 + 0.087 * key + (0.046 if side < 0.0 else 0.0))
	var scale_factor := 0.46 + 0.08 * key
	if index == 1:
		angle = -side * (0.44 + 0.24 * key)
		scale_factor = 0.14 + 0.09 * key
	elif index == 2:
		angle = PI + side * (0.36 + 0.16 * key)
		scale_factor = 0.096 + 0.064 * key
	var vertical := PI * 0.5 if index != 1 else -PI * 0.5
	var portrait := vertical + 0.18 * side
	angle = lerp_angle(portrait, angle, smoothstep(0.78, 1.38, aspect))
	return Vector4(age, angle, scale_factor, side * (0.15 + 0.85 * key))


## Shared with the disk compression and the delayed polar outflow.
func capture_age() -> float:
	return tracks[0].x if visible and not tracks.is_empty() else 0.0


## Speed up the surrounding rain with the primary infall. Subtracting the
## linear advance makes the offset periodic. Even at its slowest the clock
## runs forward, so a new orbit cannot fling dust back out of the disk.
static func gravel_motion(clock: float, age: float) -> Vector2:
	var t := clampf(inverse_lerp(0.73, 1.13, age), 0.0, 1.0)
	var drift: float = (age - OFFSET[0]) / ORBIT_END
	var shift := 2.4 * (smoothstep(0.0, 1.0, t) - drift)
	# The normalized slope of the pulse controls the length of streaks.
	return Vector2(clock + shift, 4.0 * t * (1.0 - t))


## The distant galaxy passes close to the optical axis once per primary orbit.
## The star field speeds up ahead of it. The offset is periodic and the
## total path length still increases throughout the quiet part of a cycle.
static func light_flow(clock: float, age: float, rate: float) -> Vector4:
	var t := clampf(inverse_lerp(0.61, 1.14, age), 0.0, 1.0)
	var drift: float = (age - OFFSET[0]) / ORBIT_END
	var travel := fposmod(clock + 5.8 * rate * (smoothstep(0.0, 1.0, t) - drift), LIGHT_TRAVEL)
	var phase: float = PI * (clock / PERIOD[0] + (OFFSET[0] - LIGHT_ALIGNMENT) / ORBIT_END)
	var swing := sin(phase)
	var surge := 4.0 * t * (1.0 - t) * rate
	return Vector4(travel, surge, swing * (0.224 - 0.102 * swing), 0.019 + 0.087 * swing * cos(phase))


func update_capture(clock: float, viewport: Vector2i, center: Vector2, shadow: float, gain: float, camera: EventHorizonCamera = null) -> void:
	visible = gain > 0.001
	flecks.visible = visible and camera != null and camera.flight.y > 0.0
	boulders.visible = flecks.visible
	if not visible:
		return
	var aspect := float(viewport.x) / viewport.y
	for i in TRACKS:
		tracks[i] = orbit(i, clock, aspect)
	var pixels := Vector2(viewport)
	var origin := center * pixels
	var radius := maxf(1.0, shadow * viewport.y)
	if flecks.visible:
		update_passage(camera, pixels, origin, radius, gain)
	for material in materials:
		material.set_shader_parameter("u_fall", tracks)
		material.set_shader_parameter("u_size", pixels)
		material.set_shader_parameter("u_center", origin)
		material.set_shader_parameter("u_shadow", radius)
		material.set_shader_parameter("u_gain", gain)
	gravel_material.set_shader_parameter("u_rain", gravel_motion(clock, tracks[0].x))
	nucleus.visible = tracks[0].x > 0.43 and tracks[0].x < 1.285
	pass


## A shared Voronoi partition keeps neighbouring plates exactly joined until
## the tidal shear opens the seam. Clip the disk to the seed's half-planes.
static func cut(cell: PackedVector2Array, seed: Vector2, neighbour: Vector2) -> PackedVector2Array:
	var axis := neighbour - seed
	var middle := (seed + neighbour) * 0.5
	var result := PackedVector2Array()
	var previous := cell[-1]
	var before := (previous - middle).dot(axis)
	for point in cell:
		var after := (point - middle).dot(axis)
		if (before > 0.0) != (after > 0.0):
			result.append(previous.lerp(point, before / (before - after)))
		if after <= 0.0:
			result.append(point)
		previous = point
		before = after
	return result


## Warp both sides of each shared edge by the same amount. Subdivision is
## fixed per edge, so reversing the winding reproduces the same fault.
static func fault_line(cell: PackedVector2Array) -> PackedVector2Array:
	var edge := PackedVector2Array()
	for i in cell.size():
		var a := cell[i]
		var b := cell[(i + 1) % cell.size()]
		for j in 4:
			var p := a.lerp(b, j * 0.25)
			var amount := 0.014 * (1.0 - smoothstep(0.87, 1.0, p.length()))
			var warp := Vector2(sin(51.0 * p.y - 18.0 * p.x), cos(47.0 * p.x + 14.0 * p.y))
			edge.append(p + amount * warp)
	return edge


static func fracture_shell() -> ArrayMesh:
	var disk := PackedVector2Array()
	for i in 64:
		disk.append(Vector2.from_angle(TAU * i / 64.0))
	var seeds := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 92861
	# A few large plates and clustered faults, with no regular grid.
	while seeds.size() < SHELL_CELLS:
		var point := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf() * 0.97)
		var clear := true
		for other in seeds:
			if other.distance_squared_to(point) < 0.004:
				clear = false
				break
		if clear:
			seeds.append(point)
	var vertices := PackedVector2Array()
	var pivots := PackedVector2Array()
	var properties := PackedColorArray()
	var interior := PackedInt32Array()
	var exterior := PackedInt32Array()
	for seed in seeds:
		var cell := disk
		for neighbour in seeds:
			if seed != neighbour:
				cell = cut(cell, seed, neighbour)
		var pivot := Vector2.ZERO
		for p in cell:
			pivot += p
		pivot /= float(cell.size())
		var spin := rng.randf()
		var extent := 0.0
		for p in cell:
			extent += p.distance_to(pivot)
		var depth := 0.78 * extent / cell.size()
		cell = fault_line(cell)
		# The UV is the pivot. Colour encodes distance to the seam, thickness,
		# the lit exterior and spin. All triangles in a plate share two hubs.
		var hub := vertices.size()
		vertices.append(pivot)
		vertices.append(pivot)
		pivots.append(pivot)
		pivots.append(pivot)
		properties.append(Color(depth, 1, 1, spin))
		properties.append(Color(0, 0, 0, spin))
		for p in cell:
			# One edge vertex for the crust and two for the tapered side.
			for j in 3:
				vertices.append(p)
				pivots.append(pivot)
			properties.append(Color(0, 1, 1, spin))
			properties.append(Color(0, 1, 0, spin))
			properties.append(Color(0, 0, 0, spin))
		for i in cell.size():
			var a := hub + 2 + i * 3
			var b := hub + 2 + ((i + 1) % cell.size()) * 3
			exterior.append(hub)
			exterior.append(a)
			exterior.append(b)
			for index: int in [a + 1, b + 1, a + 2, b + 1, b + 2, a + 2, a + 2, b + 2, hub + 1]:
				interior.append(index)
	interior.append_array(exterior)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = pivots
	arrays[Mesh.ARRAY_COLOR] = properties
	arrays[Mesh.ARRAY_INDEX] = interior
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
