class_name JarvisOrbRings3D
extends Node3D

## A half-twist track, a steerable open sensor and a segmented action rail.
## Their metal surfaces, ion trails and matter all evaluate the same curves.
const SAMPLE_COUNT := 64
const SAMPLE_INTERVAL := 0.055
const PARTICLES := 2900
const WAKES := 29

var focus := 0.0
var alignment := 0.0
var dial: ShaderMaterial
var rail_materials: Array[ShaderMaterial] = []
var axes := PackedVector3Array()
var ports := PackedVector4Array()
var tracks: MultiMesh
var motes: MultiMesh
var wisps: MultiMesh
var fold := Node3D.new()
var show_fold := true
var activity_history := PackedFloat32Array()
var sample_index := 0
var sample_elapsed := 0.0
var pending_chars := 0
var silent_samples := 0


func build(palette: OrbColorController) -> void:
	name = "Orbits"
	axes.resize(3)
	ports.resize(3)
	activity_history.resize(SAMPLE_COUNT)
	var band := palette.stage(self, "Tracks", JarvisGeometry.grid(480, 12), preload("jarvis_ring.gdshader"), 3, 0.38)
	var wake := palette.stage(self, "Wakes", JarvisGeometry.grid(384, 1), preload("jarvis_current.gdshader"), WAKES, 0.471, -3)
	var dust := palette.stage(self, "Stardust", JarvisGeometry.sphere(6, 2), preload("jarvis_spark.gdshader"), PARTICLES, 0.125)
	tracks = band.multimesh
	wisps = wake.multimesh
	motes = dust.multimesh
	dial = band.material_override as ShaderMaterial
	rail_materials.assign([dial, wake.material_override, dust.material_override])
	var rng := RandomNumberGenerator.new()
	rng.seed = 334745
	for i in WAKES:
		wisps.set_instance_custom_data(i, Color(i % 3, rng.randf(), rng.randf(), rng.randf()))
	for i in PARTICLES:
		motes.set_instance_custom_data(i, Color(i % 4, rng.randf(), rng.randf(), rng.randf()))
	build_fold(palette)
	pass


## A projected tesseract inside the orbit. Each of the four bit flips
## gives one neighbor of a vertex. Emit each undirected edge only once.
func build_fold(palette: OrbColorController) -> void:
	fold.name = "Tesseract"
	add_child(fold)
	var projection := preload("jarvis_fold.gdshader")
	var joints := palette.stage(fold, "Corners", JarvisGeometry.sphere(12, 6), projection, 16, 0.543)
	(joints.material_override as ShaderMaterial).set_shader_parameter(&"joints", true)
	var corners := joints.multimesh
	var edges := palette.stage(fold, "Edges", JarvisGeometry.grid(16, 6), projection, 32, 0.543).multimesh
	var index := 0
	for i in 16:
		corners.set_instance_custom_data(i, Color(i, i, 0, 0))
		for bit in 4:
			var other := i ^ (1 << bit)
			if other > i:
				edges.set_instance_custom_data(index, Color(i, other, 0, 0))
				index += 1
	pass


func set_detail(side: float) -> void:
	var compact := side < OrbVisualScale.COMPACT_SIDE
	tracks.mesh = JarvisGeometry.grid(224, 8) if compact else JarvisGeometry.grid(480, 12)
	wisps.mesh = JarvisGeometry.grid(180, 1) if compact else JarvisGeometry.grid(384, 1)
	show_fold = side >= 420.0
	var level := smoothstep(160.0, 1200.0, side)
	motes.visible_instance_count = roundi(lerpf(144.0, PARTICLES, level))
	wisps.visible_instance_count = roundi(lerpf(4.0, WAKES, smoothstep(210.0, 770.0, side)))
	pass


func reset() -> void:
	alignment = 0.0
	sample_index = 0
	sample_elapsed = 0.0
	pending_chars = 0
	silent_samples = SAMPLE_COUNT
	activity_history.fill(0.0)
	dial.set_shader_parameter(&"history", activity_history)
	dial.set_shader_parameter(&"history_head", 0.0)
	pass


## The last 3.52 seconds of text flow control the width and light of the arc.
func sample_activity(delta: float) -> void:
	if pending_chars == 0 and silent_samples >= SAMPLE_COUNT:
		return
	sample_elapsed += delta
	var steps := floori(sample_elapsed / SAMPLE_INTERVAL)
	if steps > 0:
		sample_elapsed -= steps * SAMPLE_INTERVAL
		var samples := mini(steps, SAMPLE_COUNT)
		for i in samples:
			sample_index = (sample_index + 1) % SAMPLE_COUNT
			if i == samples - 1 and pending_chars > 0:
				activity_history[sample_index] = 1.0 - exp(-pending_chars / 21.0)
				silent_samples = 0
			else:
				activity_history[sample_index] = 0.0
				silent_samples += 1
		pending_chars = 0
		dial.set_shader_parameter(&"history", activity_history)
	dial.set_shader_parameter(&"history_head", sample_index + sample_elapsed / SAMPLE_INTERVAL)
	pass


func advance(delta: float, orb: JarvisOrb) -> void:
	sample_activity(delta)
	fold.visible = show_fold and orb.depth > 0.002 and orb.deployment > 0.61
	focus = orb.form.z
	var terminal := OrbPhase.is_terminal(orb.phase)
	var duration := 0.39 if orb.phase == OrbPhase.Phase.STOPPED else 0.79
	alignment = move_toward(alignment, 1.0 if terminal else 0.0, delta / duration)
	var tilt := 1.0 - smoothstep(0.0, 1.0, alignment)
	var t := orb.elapsed
	var gaze := orb.attention
	var high := Vector3(0.93 + 0.16 * sin(t * 0.37), 0.13, 0.73 + 0.17 * sin(t * 0.32) - 0.31 * orb.form.x)
	var low := Vector3(-0.99 + 0.08 * cos(t * 0.47), -0.1, -0.46 + 0.14 * cos(t * 0.31))
	# The two outer paths follow the sockets with a delayed opening.
	# A working tool disk keeps its own plane throughout a long call.
	var lift := orb.rest_lift(1.0) * (1.0 - focus)
	high = high.lerp(Vector3(0.46, -0.11, 0.36), lift)
	low = low.lerp(Vector3(-0.52, 0.16, -0.37), lift)
	high = high.lerp(OrbVisualScale.TOOL_ROTATION, focus * 0.81)
	low = low.lerp(OrbVisualScale.TOOL_ROTATION, focus)
	var sensor := Vector3(0.27 + 0.16 * orb.form.x - 0.19 * gaze.y, 0.19 * gaze.x, 0.25 * sin(0.41 * t))
	axes[0] = high * tilt
	axes[1] = sensor.lerp(OrbVisualScale.TOOL_ROTATION, 0.77 * focus) * tilt
	axes[2] = low * tilt
	var lights := orb.neuron_net.traffic.extension
	for i in ports.size():
		ports[i] = Vector4(lights[i * 4], lights[i * 4 + 1], lights[i * 4 + 2], lights[i * 4 + 3])
	for material in rail_materials:
		material.set_shader_parameter(&"axes", axes)
		material.set_shader_parameter(&"ports", ports)
		material.set_shader_parameter(&"spin", orb.spin)
	pass
