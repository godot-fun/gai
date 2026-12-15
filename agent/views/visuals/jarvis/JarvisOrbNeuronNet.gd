class_name JarvisOrbNeuronNet
extends Node3D

## A connected triangular shell, a smaller interior network and twelve radial links.
## Each triangle can sprout a smaller node. The ordering lets us reveal them with a
## MultiMesh draw count and leaves all existing connections intact.
const SHELL_SITES := OrbGrowth.SHELL_SITES
const INNER_SITES := OrbGrowth.INNER_SITES
const HUBS := 12
const CHILD_LINKS := 3
const STRANDS := 7

var rng := RandomNumberGenerator.new()
var sites := PackedVector3Array()
var pairs: Array[Vector2i] = []
var node_instances: MultiMesh
var corona_instances: MultiMesh
var link_instances: MultiMesh
var conduit_instances: MultiMesh
var hub_seeds := PackedFloat32Array()
var route_materials: Array[ShaderMaterial] = []
var route_load := PackedInt32Array()
var route_light := PackedFloat32Array()
var routes_changing := false
var growth := 0.0
var target_growth := 0.0
var base_link_count := 0


func build(palette: OrbColorController) -> void:
	rng.seed = 3812
	route_load.resize(HUBS)
	route_light.resize(HUBS)
	var faces := icosahedron()
	faces = subdivide(faces)
	add_edges(faces, SHELL_SITES)
	faces = subdivide(faces)
	add_edges(faces, 0)
	for i in INNER_SITES:
		sites.append(sites[i] * OrbVisualScale.INNER_RADIUS)
	for i in HUBS:
		pairs.append(Vector2i(i, SHELL_SITES + i))
	base_link_count = pairs.size()

	# Break the repeated tiling without moving a site across its neighbours.
	for i in sites.size():
		var point := sites[i]
		var jitter := 0.068 if i < SHELL_SITES else 0.039
		var tangent := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).slide(point.normalized()).normalized()
		sites[i] = (point + tangent * rng.randf_range(0.0, jitter)).normalized() * point.length() * rng.randf_range(0.96, 1.04)
	add_buds(faces)
	build_nodes(palette)
	build_links(palette)
	build_conduits(palette)
	reset_growth()
	pass


## The north and south caps meet at two staggered pentagons.
func icosahedron() -> Array[Vector3i]:
	sites.append(Vector3.UP)
	var height := 1.0 / sqrt(5.0)
	for i in 10:
		var angle := (float(i) + (0.5 if i >= 5 else 0.0)) * TAU / 5.0
		sites.append(Vector3(2.0 * cos(angle), 1.0 if i < 5 else -1.0, 2.0 * sin(angle)) * height)
	sites.append(Vector3.DOWN)
	var faces: Array[Vector3i] = []
	for i in 5:
		var a := 1 + i
		var b := 1 + (i + 1) % 5
		faces.append(Vector3i(0, a, b))
		faces.append(Vector3i(a, b, a + 5))
		faces.append(Vector3i(b, a + 5, b + 5))
		faces.append(Vector3i(11, a + 5, b + 5))
	return faces


func subdivide(faces: Array[Vector3i]) -> Array[Vector3i]:
	var halves: Dictionary[Vector2i, int] = {}
	var children: Array[Vector3i] = []
	for face in faces:
		var a := midpoint(face.x, face.y, halves)
		var b := midpoint(face.y, face.z, halves)
		var c := midpoint(face.z, face.x, halves)
		children.append(Vector3i(face.x, a, c))
		children.append(Vector3i(face.y, b, a))
		children.append(Vector3i(face.z, c, b))
		children.append(Vector3i(a, b, c))
	return children


func midpoint(a: int, b: int, halves: Dictionary[Vector2i, int]) -> int:
	var edge := Vector2i(mini(a, b), maxi(a, b))
	if not halves.has(edge):
		halves[edge] = sites.size()
		sites.append((sites[a] + sites[b]).normalized() * OrbVisualScale.SHELL_RADIUS)
	return halves[edge]


func add_edges(faces: Array[Vector3i], offset: int) -> void:
	var seen: Dictionary[Vector2i, bool] = {}
	for face in faces:
		for i in 3:
			var a := face[i] + offset
			var b := face[(i + 1) % 3] + offset
			var edge := Vector2i(mini(a, b), maxi(a, b))
			if not seen.has(edge):
				seen[edge] = true
				pairs.append(edge)
	pass


func add_buds(faces: Array[Vector3i]) -> void:
	for i in OrbGrowth.BUD_COUNT:
		var chosen := rng.randi_range(i, faces.size() - 1)
		var face := faces[chosen]
		faces[chosen] = faces[i]
		var center := (sites[face.x] + sites[face.y] + sites[face.z]).normalized()
		var index := sites.size()
		sites.append(center * rng.randf_range(0.84, 1.035))
		for j in CHILD_LINKS:
			pairs.append(Vector2i(face[j], index))
	pass


func build_nodes(palette: OrbColorController) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 20
	sphere.rings = 12
	var solid := palette.make_material(preload("jarvis_neuron.gdshader"))
	route_materials.append(solid)
	node_instances = make_instances("Neurons", sphere, solid, sites.size())
	# Only the solid bodies need tessellation. A pair of triangles behind each
	# sphere carries the surrounding light, sharing the same placement and seed.
	var corona := palette.make_material(preload("jarvis_corona.gdshader"), -4)
	route_materials.append(corona)
	corona_instances = make_instances("Coronas", QuadMesh.new(), corona, sites.size())
	for i in sites.size():
		var inner := i >= SHELL_SITES and i < OrbGrowth.NEURON_MIN
		var hub := i < HUBS or (inner and i < SHELL_SITES + HUBS)
		var rank := 1.0 if hub else (0.66 if i < INNER_SITES or inner else 0.35)
		var radius := lerpf(0.008, 0.034, rank) * rng.randf_range(0.78, 1.14)
		if inner:
			radius *= 0.72
		if i >= OrbGrowth.NEURON_MIN:
			radius = rng.randf_range(0.006, 0.012)
		var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius), sites[i])
		node_instances.set_instance_transform(i, pose)
		corona_instances.set_instance_transform(i, pose)
		if i < OrbGrowth.NEURON_MIN:
			var seed_value := rng.randf()
			if i < HUBS:
				hub_seeds.append(seed_value)
			elif inner and hub:
				seed_value = hub_seeds[i - SHELL_SITES]
			set_site_data(i, Color(rank, seed_value, 0.0, float(inner)))
	pass


func set_site_data(index: int, data: Color) -> void:
	node_instances.set_instance_custom_data(index, data)
	corona_instances.set_instance_custom_data(index, data)
	pass


## Each quad's local X axis spans one complete link. The shader projects its two
## endpoints separately before widening the ribbon in screen pixels.
func build_links(palette: OrbColorController) -> void:
	link_instances = make_instances("Synapses", QuadMesh.new(), palette.make_material(preload("jarvis_filament.gdshader"), -6), pairs.size())
	for i in pairs.size():
		var pair := pairs[i]
		link_instances.set_instance_transform(i, span_transform(sites[pair.x], sites[pair.y]))
		if i < base_link_count:
			var radial := pair.x < SHELL_SITES and pair.y >= SHELL_SITES
			link_instances.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0.0, float(radial)))
	pass


func span_transform(a: Vector3, b: Vector3) -> Transform3D:
	var span := b - a
	var orientation := Basis(Quaternion(Vector3.RIGHT, span.normalized())).scaled(Vector3.ONE * span.length())
	return Transform3D(orientation, a)


## Each signal and its six satellite strands share two moving endpoints.
func build_conduits(palette: OrbColorController) -> void:
	var ribbon := JarvisOrbRings3D.make_ribbon(64)
	var material := palette.make_material(preload("jarvis_conduit.gdshader"), -3)
	route_materials.append(material)
	conduit_instances = make_instances("Conduits", ribbon, material, HUBS * STRANDS)
	for i in HUBS:
		var span := span_transform(sites[SHELL_SITES + i], sites[i])
		for j in STRANDS:
			var index := i * STRANDS + j
			var lane := float(j) / (STRANDS - 1)
			conduit_instances.set_instance_transform(index, span)
			conduit_instances.set_instance_custom_data(index, Color(lane, hub_seeds[i], rng.randf(), float(i)))
	pass


func make_instances(label: String, mesh: Mesh, material: Material, count: int) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	multi.custom_aabb = AABB(Vector3.ONE * -1.5, Vector3.ONE * 3.0)
	var batch := MultiMeshInstance3D.new()
	batch.name = label
	batch.multimesh = multi
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return multi


func apply_growth(char_count: int) -> void:
	target_growth = maxf(target_growth, OrbGrowth.level(char_count))
	pass


## Choose a lightly loaded hub, then maximize angular separation in the tool
## disk. A route stays on that physical hub until its call returns.
func open_route(tool_name: String) -> int:
	var preferred := tool_name.hash() % HUBS
	var route := preferred
	var axis := OrbVisualScale.tool_axis()
	var widest := -1.0
	for i in HUBS:
		var candidate := (preferred + i) % HUBS
		if route_load[candidate] > route_load[route]:
			continue
		var position_on_shell := basis * sites[candidate]
		var planar := position_on_shell.slide(axis)
		var direction := planar.normalized()
		# Penalize sites close to the axis, where the core would hide the light.
		var spacing := minf(2.0, planar.length_squared() * 3.4)
		for j in HUBS:
			if route_load[j] > route_load[candidate]:
				var other := (basis * sites[j]).slide(axis).normalized()
				spacing = minf(spacing, 1.0 - direction.dot(other))
		# Favor the near side when two sectors leave a similar gap.
		spacing *= 0.55 + 0.45 * smoothstep(-0.8, 0.24, position_on_shell.z)
		if route_load[candidate] < route_load[route] or spacing > widest:
			route = candidate
			widest = spacing
	route_load[route] += 1
	route_light[route] = maxf(route_light[route], 0.7)
	routes_changing = true
	return route


func close_route(route: int) -> void:
	route_load[route] -= 1
	routes_changing = true
	pass


## Leave a short afterglow even for a call that ends within a single frame.
func update_routes(delta: float) -> void:
	routes_changing = false
	for i in HUBS:
		var target := 1.0 if route_load[i] > 0 else 0.0
		route_light[i] = move_toward(route_light[i], target, delta * 2.8)
		routes_changing = routes_changing or route_light[i] != target
	for material in route_materials:
		material.set_shader_parameter(&"routes", route_light)
	pass


func reset_growth() -> void:
	target_growth = 0.0
	growth = 0.0
	rng.seed = 3813
	route_load.fill(0)
	route_light.fill(0.0)
	update_routes(0.0)
	set_visible_buds(0)
	pass


func advance(delta: float, elapsed: float, signal_time: float) -> void:
	if routes_changing:
		update_routes(delta)
	rotation = Vector3(0.24 + sin(elapsed * 0.23) * 0.14, 0.37 + elapsed * 0.12, -0.32 + sin(signal_time * 0.14) * 0.09)
	if growth < target_growth:
		growth = move_toward(growth, target_growth, delta * 0.28)
		var count := floori(growth * OrbGrowth.BUD_COUNT)
		var previous := node_instances.visible_instance_count - OrbGrowth.NEURON_MIN
		if count > previous:
			open_buds(previous, count, elapsed)
	pass


## Write a shared start time once per new site and its three links. Their growth
## finishes on the GPU even when the stream pauses after a single token.
func open_buds(first: int, count: int, elapsed: float) -> void:
	var start := maxf(0.001, elapsed)
	for i in range(first, count):
		set_site_data(OrbGrowth.NEURON_MIN + i, Color(0.0, rng.randf(), start, 0.0))
		for j in CHILD_LINKS:
			var index := base_link_count + i * CHILD_LINKS + j
			link_instances.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), start, 0.0))
	set_visible_buds(count)
	pass


func set_visible_buds(count: int) -> void:
	node_instances.visible_instance_count = OrbGrowth.NEURON_MIN + count
	corona_instances.visible_instance_count = node_instances.visible_instance_count
	link_instances.visible_instance_count = base_link_count + count * CHILD_LINKS
	pass
