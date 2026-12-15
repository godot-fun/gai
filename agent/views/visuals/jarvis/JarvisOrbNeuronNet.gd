class_name JarvisOrbNeuronNet
extends Node3D

## All batches share a small floating-point atlas. Row zero contains physical
## anchors, followed by route state, two packet lanes and dynamic synapses.
const HUBS := OrbGrowth.HUBS
const BRANCHES := OrbGrowth.BRANCHES
const STRANDS := 5
const CHILD_LINKS := 2
const ROUTE_ROWS := 4
const BUD_ROWS := 5
const REWIRE_INTERVAL := 0.094

var traffic := JarvisTraffic.new()
var field := JarvisField.new()
var image := Image.create_empty(OrbGrowth.ANCHORS, ROUTE_ROWS + BUD_ROWS, false, Image.FORMAT_RGBAF)
var atlas: ImageTexture
var node_instances: MultiMesh
var port_instances: MultiMesh
var link_instances: MultiMesh
var conduit_instances: MultiMesh
var fins: MultiMesh
var mercury: MultiMesh
var branch_instances: MultiMesh
var packet_instances: MultiMesh
var grains: MultiMesh
var growth := 0.0
var target_growth := 0.0
var seed_count := OrbGrowth.NEURON_MIN
var capacity := OrbGrowth.NEURON_MAX
var data := PackedColorArray()
var rewire_elapsed := 0.0
var candidate := 0
var rng := RandomNumberGenerator.new()


func build(palette: OrbColorController) -> void:
	name = "NervousSystem"
	rng.seed = 3907
	atlas = ImageTexture.create_from_image(image)
	build_anchors(palette)
	build_cables(palette)
	build_buds(palette)
	reset_growth()
	pass


func layer(palette: OrbColorController, label: String, mesh: Mesh, shader: Shader, count: int, at: float, priority: int = 0) -> MultiMeshInstance3D:
	var batch := palette.stage(self, label, mesh, shader, count, at, priority)
	(batch.material_override as ShaderMaterial).set_shader_parameter(&"lattice", atlas)
	return batch


func build_anchors(palette: OrbColorController) -> void:
	node_instances = layer(palette, "Neurons", JarvisGeometry.sphere(20, 11), preload("jarvis_neuron.gdshader"), OrbGrowth.NEURON_MAX, 0.157).multimesh
	for i in OrbGrowth.ANCHORS:
		node_instances.set_instance_custom_data(i, Color(i, i, rng.randf(), 0.0))
	# Three nested plates and two independent gimbals on each major hub.
	port_instances = layer(palette, "Satellites", JarvisGeometry.grid(56, 12), preload("jarvis_port.gdshader"), HUBS * 5, 0.197).multimesh
	for i in HUBS:
		var seed_value := rng.randf()
		for part in 5:
			port_instances.set_instance_custom_data(i + part * HUBS, Color(i, part, seed_value, 0.0))
	packet_instances = layer(palette, "Packets", JarvisGeometry.sphere(20, 10), preload("jarvis_packet.gdshader"), 2 * HUBS, 0.316).multimesh
	layer(palette, "ScatteredLight", QuadMesh.new(), preload("jarvis_corona.gdshader"), 3 * HUBS, 0.408, -4)
	grains = layer(palette, "Flux", JarvisGeometry.sphere(6, 2), preload("jarvis_flux.gdshader"), 120 * HUBS, 0.443).multimesh
	var scatter := RandomNumberGenerator.new()
	scatter.seed = 7721
	for i in grains.instance_count:
		grains.set_instance_custom_data(i, Color(scatter.randf(), scatter.randf(), scatter.randf(), scatter.randf()))
	pass


func build_cables(palette: OrbColorController) -> void:
	var cable := preload("jarvis_conduit.gdshader")
	conduit_instances = layer(palette, "MainNerves", JarvisGeometry.grid(54, 9), cable, STRANDS * HUBS, 0.085).multimesh
	var forks := layer(palette, "Forks", JarvisGeometry.grid(17, 6), cable, (BRANCHES + 1) * HUBS, 0.335)
	(forks.material_override as ShaderMaterial).set_shader_parameter(&"secondary", true)
	branch_instances = forks.multimesh
	fins = layer(palette, "Fins", JarvisGeometry.grid(64, 20), preload("jarvis_fin.gdshader"), HUBS, 0.291).multimesh
	mercury = layer(palette, "Mantle", JarvisGeometry.grid(56, 11), preload("jarvis_mercury.gdshader"), HUBS, 0.233).multimesh
	for i in HUBS:
		for j in STRANDS:
			conduit_instances.set_instance_custom_data(i + j * HUBS, Color(i, i, j, rng.randf()))
		for j in BRANCHES:
			var parent := i if j < 3 else OrbGrowth.branch(i, j - 3)
			var tip := OrbGrowth.branch(i, j)
			branch_instances.set_instance_custom_data(j * HUBS + i, Color(parent, tip, 0.0, rng.randf()))
		var next := (i + 1) % HUBS
		branch_instances.set_instance_custom_data(BRANCHES * HUBS + i, Color(OrbGrowth.branch(i, 4), OrbGrowth.branch(next, 2), 0.0, rng.randf()))
	pass


func build_buds(palette: OrbColorController) -> void:
	var count := OrbGrowth.BUD_COUNT
	link_instances = layer(palette, "Synapses", JarvisGeometry.grid(9, 1), preload("jarvis_filament.gdshader"), CHILD_LINKS * count, 0.352, -5).multimesh
	for i in count:
		var hub := i % HUBS
		var a := rng.randi_range(0, BRANCHES - 1)
		var b := (a + rng.randi_range(1, BRANCHES - 1)) % BRANCHES
		var next := (hub + 1) % HUBS if i % 5 < 2 else hub
		var path := Color(OrbGrowth.branch(hub, a), OrbGrowth.branch(next, b), rng.randf(), i)
		data.append(path)
		node_instances.set_instance_custom_data(i + OrbGrowth.ANCHORS, path)
		for j in CHILD_LINKS:
			link_instances.set_instance_custom_data(i * CHILD_LINKS + j, path)
	pass


## Extra rows store the previous partner, new partner, switch time and birth
## time. Full precision avoids quantizing timestamps on long desktop sessions.
func record_bud(index: int, path: Color) -> void:
	@warning_ignore("integer_division")
	image.set_pixel(index % OrbGrowth.ANCHORS, ROUTE_ROWS + index / OrbGrowth.ANCHORS, path)
	pass


func read_bud(index: int) -> Color:
	@warning_ignore("integer_division")
	return image.get_pixel(index % OrbGrowth.ANCHORS, ROUTE_ROWS + index / OrbGrowth.ANCHORS)


## Keep the parent edge. Only the free end of a stretched synapse can move.
## A margin prevents near-equal candidates from flickering between neighbors.
func rewire(orb: JarvisOrb, delta: float) -> void:
	var count := node_instances.visible_instance_count - OrbGrowth.ANCHORS
	if count <= 0 or OrbPhase.is_terminal(orb.phase):
		return
	rewire_elapsed += delta * (0.35 + orb.energy)
	if rewire_elapsed < REWIRE_INTERVAL:
		return
	rewire_elapsed = fmod(rewire_elapsed, REWIRE_INTERVAL)
	candidate = (candidate + 1) % count
	var bond := read_bud(candidate)
	if orb.elapsed - maxf(bond.b, bond.a) < 0.81:
		return
	var parent := int(data[candidate].r)
	var old := int(bond.g)
	var origin := field.sites[parent]
	var score := origin.distance_squared_to(field.sites[old]) * 0.66
	var winner := old
	for offset in range(-1, 2):
		var hub := posmod(parent + offset, HUBS)
		for j in BRANCHES:
			var other := OrbGrowth.branch(hub, j)
			if other == parent or other == old:
				continue
			var distance := origin.distance_squared_to(field.sites[other])
			if distance > 0.013 and distance < score:
				winner = other
				score = distance
	if winner != old:
		record_bud(candidate, Color(old, winner, orb.elapsed, bond.a))
		field.charge[winner] = maxf(field.charge[winner], 0.62)
	pass


func apply_growth(char_count: int) -> void:
	target_growth = maxf(target_growth, OrbGrowth.level(char_count))
	pass


func set_detail(side: float) -> void:
	var compact := side < OrbVisualScale.COMPACT_SIDE
	node_instances.mesh = JarvisGeometry.sphere(12, 6) if compact else JarvisGeometry.sphere(20, 11)
	port_instances.mesh = JarvisGeometry.grid(28, 8) if compact else JarvisGeometry.grid(56, 12)
	conduit_instances.mesh = JarvisGeometry.grid(34, 6) if compact else JarvisGeometry.grid(54, 9)
	packet_instances.mesh = JarvisGeometry.sphere(12, 6) if compact else JarvisGeometry.sphere(20, 10)
	fins.mesh = JarvisGeometry.grid(32, 10) if compact else JarvisGeometry.grid(64, 20)
	mercury.visible_instance_count = HUBS if side >= 420.0 else 0
	grains.visible_instance_count = roundi(grains.instance_count * smoothstep(304.0, 1210.0, side))
	# Reserve room for growth at every size. On a small dial the moving
	# tips themselves sprout first. Add synapses only after all tips exist.
	seed_count = roundi(lerpf(HUBS * 2, OrbGrowth.ANCHORS, smoothstep(203.0, 500.0, side)))
	seed_count += roundi((OrbGrowth.NEURON_MIN - OrbGrowth.ANCHORS) * smoothstep(500.0, 640.0, side))
	capacity = roundi(lerpf(HUBS * 2, OrbGrowth.ANCHORS, smoothstep(124.0, 420.0, side)))
	capacity += roundi(OrbGrowth.BUD_COUNT * smoothstep(420.0, 940.0, side))
	conduit_instances.visible_instance_count = HUBS * (STRANDS if side >= 470.0 else 3)
	display_growth()
	pass


func display_growth(elapsed: float = 0.0) -> void:
	var old := node_instances.visible_instance_count
	var count := seed_count + floori(growth * (capacity - seed_count))
	if count == old:
		return
	# Resizing changes the level of detail immediately. Only actual stream
	# growth timestamps a birth, using the unused cells beside the routes.
	if elapsed > 0.0:
		for i in range(old, count):
			if i < OrbGrowth.ANCHORS:
				image.set_pixel(i, 1, Color(0.0, 0.0, 0.0, elapsed))
			else:
				var index := i - OrbGrowth.ANCHORS
				var bond := read_bud(index)
				bond.a = elapsed
				record_bud(index, bond)
	node_instances.visible_instance_count = count
	branch_instances.visible_instance_count = count - HUBS if count < OrbGrowth.ANCHORS else branch_instances.instance_count
	link_instances.visible_instance_count = maxi(0, count - OrbGrowth.ANCHORS) * CHILD_LINKS
	pass


func reset_growth() -> void:
	growth = 0.0
	target_growth = 0.0
	rewire_elapsed = 0.0
	candidate = 0
	image.fill(Color.TRANSPARENT)
	for i in data.size():
		record_bud(i, Color(data[i].g, data[i].g, 0.0, 0.0))
	field.reset()
	traffic.reset()
	display_growth()
	pass


func advance(delta: float, orb: JarvisOrb) -> void:
	# The last two port shells and the entire return lane are only needed
	# for tools. Keep the shared meshes but skip their idle vertices.
	port_instances.visible_instance_count = HUBS * (3 if traffic.extension.count(0.0) == HUBS else 5)
	var lanes := 2
	if traffic.response.count(Vector4.ZERO) == HUBS:
		lanes = 0 if traffic.request.count(Vector4.ZERO) == HUBS else 1
	packet_instances.visible_instance_count = lanes * HUBS
	field.advance(orb, traffic, delta, image)
	rewire(orb, delta)
	if growth < target_growth:
		growth = move_toward(growth, target_growth, delta * 0.28)
		display_growth(orb.elapsed)
	atlas.update(image)
	pass
