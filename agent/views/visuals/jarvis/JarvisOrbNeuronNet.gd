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
var mercury: MultiMeshInstance3D
var branch_instances: MultiMesh
var packet_instances: MultiMesh
var grains: MultiMesh
var growth := 0.0
var target_growth := 0.0
var primary_budget := OrbGrowth.ANCHORS
var budget := OrbGrowth.NEURON_MAX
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


func surface(palette: OrbColorController, shader: Shader, priority: int = 0) -> ShaderMaterial:
	var material := palette.make_material(shader, priority)
	material.set_shader_parameter(&"lattice", atlas)
	return material


func build_anchors(palette: OrbColorController) -> void:
	var body := surface(palette, preload("jarvis_neuron.gdshader"))
	node_instances = JarvisGeometry.batch(self, "Neurons", JarvisGeometry.sphere(20, 11), body, OrbGrowth.NEURON_MAX)
	for i in OrbGrowth.ANCHORS:
		node_instances.set_instance_custom_data(i, Color(i, i, rng.randf(), 0.0))
	# Three nested plates and two independent gimbals on each major hub.
	var port := surface(palette, preload("jarvis_port.gdshader"))
	port_instances = JarvisGeometry.batch(self, "Satellites", JarvisGeometry.grid(56, 12), port, HUBS * 5)
	for i in HUBS:
		var seed_value := rng.randf()
		for part in 5:
			port_instances.set_instance_custom_data(i + part * HUBS, Color(i, part, seed_value, 0.0))
	var packet := surface(palette, preload("jarvis_packet.gdshader"))
	packet_instances = JarvisGeometry.batch(self, "Packets", JarvisGeometry.sphere(20, 10), packet, 2 * HUBS)
	var radiance := surface(palette, preload("jarvis_corona.gdshader"), -4)
	JarvisGeometry.batch(self, "ScatteredLight", QuadMesh.new(), radiance, 3 * HUBS)
	var dust := surface(palette, preload("jarvis_flux.gdshader"))
	grains = JarvisGeometry.batch(self, "Flux", JarvisGeometry.sphere(6, 2), dust, 120 * HUBS)
	var scatter := RandomNumberGenerator.new()
	scatter.seed = 7721
	for i in grains.instance_count:
		grains.set_instance_custom_data(i, Color(scatter.randf(), scatter.randf(), scatter.randf(), scatter.randf()))
	pass


func build_cables(palette: OrbColorController) -> void:
	var trunk := surface(palette, preload("jarvis_conduit.gdshader"))
	var branch := surface(palette, preload("jarvis_conduit.gdshader"))
	var fluid := surface(palette, preload("jarvis_mercury.gdshader"))
	JarvisGeometry.batch(self, "Mantle", JarvisGeometry.grid(56, 11), fluid, HUBS)
	mercury = get_node("Mantle") as MultiMeshInstance3D
	branch.set_shader_parameter(&"secondary", true)
	conduit_instances = JarvisGeometry.batch(self, "MainNerves", JarvisGeometry.grid(54, 9), trunk, STRANDS * HUBS)
	branch_instances = JarvisGeometry.batch(self, "Forks", JarvisGeometry.grid(17, 6), branch, (BRANCHES + 1) * HUBS)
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
	var fine := surface(palette, preload("jarvis_filament.gdshader"), -5)
	var count := OrbGrowth.NEURON_MAX - OrbGrowth.ANCHORS
	link_instances = JarvisGeometry.batch(self, "Synapses", JarvisGeometry.grid(9, 1), fine, CHILD_LINKS * count)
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
	mercury.visible = side >= 420.0
	grains.visible_instance_count = roundi(grains.instance_count * smoothstep(304.0, 1210.0, side))
	var forks := clampi(floori((side - 110.0) / 57.0), 1, BRANCHES)
	primary_budget = HUBS * (1 + forks)
	branch_instances.visible_instance_count = HUBS * forks + (HUBS if forks == BRANCHES else 0)
	budget = OrbGrowth.ANCHORS + roundi((OrbGrowth.NEURON_MIN - OrbGrowth.ANCHORS) * smoothstep(509.0, 740.0, side))
	budget += roundi(OrbGrowth.BUD_COUNT * smoothstep(533.0, 965.0, side))
	conduit_instances.visible_instance_count = HUBS * (STRANDS if side >= 470.0 else 3)
	display_growth()
	pass


func display_growth() -> void:
	var visible_sites := mini(budget, OrbGrowth.NEURON_MIN + floori(growth * OrbGrowth.BUD_COUNT))
	var buds := visible_sites - OrbGrowth.ANCHORS
	node_instances.visible_instance_count = primary_budget + buds
	link_instances.visible_instance_count = buds * CHILD_LINKS
	pass


func reset_growth() -> void:
	growth = 0.0
	target_growth = 0.0
	rewire_elapsed = 0.0
	candidate = 0
	for i in data.size():
		record_bud(i, Color(data[i].g, data[i].g, 0.0, 0.0))
	field.reset()
	traffic.reset()
	display_growth()
	pass


func advance(delta: float, orb: JarvisOrb) -> void:
	field.advance(orb, traffic, delta, image)
	rewire(orb, delta)
	if growth < target_growth:
		var old := floori(growth * OrbGrowth.BUD_COUNT)
		growth = move_toward(growth, target_growth, delta * 0.28)
		var count := floori(growth * OrbGrowth.BUD_COUNT)
		for i in range(old, count):
			var index := i + OrbGrowth.NEURON_MIN - OrbGrowth.ANCHORS
			record_bud(index, Color(data[index].g, data[index].g, 0.0, maxf(0.001, orb.elapsed)))
		if old != count:
			display_growth()
	atlas.update(image)
	pass
