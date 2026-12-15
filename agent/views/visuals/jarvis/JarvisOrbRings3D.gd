class_name JarvisOrbRings3D
extends Node3D

## The dial faces the viewer. Inclined orbital paths pass in front of and behind
## the sphere, and two small gyroscopes follow the core at different speeds.
enum Band { DIAL, ORBIT, GYRO }
const SEGMENTS := 256
const SAMPLE_COUNT := 64
const SAMPLE_INTERVAL := 0.055

var bands: Array[MeshInstance3D] = []
var focus := 0.0
var alignment := 0.0
var dial: ShaderMaterial
var activity_history := PackedFloat32Array()
var sample_index := 0
var sample_elapsed := 0.0
var pending_chars := 0
var silent_samples := 0


func build(palette: OrbColorController) -> void:
	var ribbon := make_ribbon()
	add_band(palette, ribbon, Band.DIAL, OrbVisualScale.DIAL_RADIUS, 0.016)
	dial = bands[0].material_override as ShaderMaterial
	activity_history.resize(SAMPLE_COUNT)
	add_band(palette, ribbon, Band.ORBIT, 1.31, 0.096)
	add_band(palette, ribbon, Band.ORBIT, 1.145, -0.072)
	add_band(palette, ribbon, Band.GYRO, 0.284, -0.155)
	add_band(palette, ribbon, Band.GYRO, 0.348, 0.12)
	add_current(palette, ribbon, bands[1], 1.0, 24, 1400)
	add_current(palette, ribbon, bands[2], -1.0, 12, 660)
	pass


func add_band(palette: OrbColorController, ribbon: ArrayMesh, style: Band, radius: float, speed: float) -> void:
	var band := MeshInstance3D.new()
	var material := palette.make_material(preload("jarvis_ring.gdshader"), -2)
	material.set_shader_parameter(&"style", style)
	material.set_shader_parameter(&"speed", speed)
	band.mesh = ribbon
	band.material_override = material
	band.rotation_order = EULER_ORDER_ZXY
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.scale = Vector3.ONE * radius
	bands.append(band)
	add_child(band)
	pass


## The two circulating streams inherit the actual tilt and scale of their
## respective rails. Each shares a path between luminous threads and solid motes.
func add_current(palette: OrbColorController, ribbon: ArrayMesh, band: MeshInstance3D, direction: float, fibers: int, motes: int) -> void:
	var material := palette.make_material(preload("jarvis_current.gdshader"), -1)
	material.set_shader_parameter(&"direction", direction)
	add_swarm(band, ribbon, material, fibers)
	var dust := palette.make_material(preload("jarvis_spark.gdshader"))
	dust.set_shader_parameter(&"direction", direction)
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 6
	bead.rings = 2
	add_swarm(band, bead, dust, motes)
	pass


func add_swarm(band: MeshInstance3D, mesh: Mesh, material: ShaderMaterial, count: int) -> void:
	var spawn := RandomNumberGenerator.new()
	spawn.seed = count * 703
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.custom_aabb = AABB(Vector3.ONE * -1.35, Vector3.ONE * 2.7)
	for i in count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
		batch.set_instance_custom_data(i, Color(float(i) / count, spawn.randf(), spawn.randf(), spawn.randf()))
	var swarm := MultiMeshInstance3D.new()
	swarm.multimesh = batch
	swarm.material_override = material
	swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	band.add_child(swarm)
	pass


func reset() -> void:
	focus = 0.0
	alignment = 0.0
	sample_index = 0
	sample_elapsed = 0.0
	pending_chars = 0
	silent_samples = SAMPLE_COUNT
	activity_history.fill(0.0)
	dial.set_shader_parameter(&"history", activity_history)
	dial.set_shader_parameter(&"history_head", 0.0)
	pass


## The two opposing traces on the dial show the last 3.52 seconds of actual
## stream traffic. Keep the circular buffer in place and scroll between samples.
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


## When the run finishes the tilted rings settle into concentric tracks before
## folding away. Both movements can reverse if a new run arrives in that beat.
func advance(delta: float, elapsed: float, signal_time: float, phase: OrbPhase.Phase, form: Vector3, deployment: float) -> void:
	sample_activity(delta)
	focus = form.z
	alignment = move_toward(alignment, 1.0 if OrbPhase.is_terminal(phase) else 0.0, delta / 0.62)
	var tilt := (1.0 - smoothstep(0.0, 1.0, alignment)) * smoothstep(0.16, 0.92, deployment)
	var high := Vector3(1.16 + form.y * 0.065, 0.0, -0.36 + 0.13 * cos(elapsed * 0.24) - form.x * 0.67)
	var low := Vector3(0.86 + 0.20 * sin(elapsed * 0.32) + form.x * 0.16, 0.0, 0.62 + 0.21 * sin(elapsed * 0.22))
	high = high.lerp(OrbVisualScale.TOOL_ROTATION, focus)
	low = low.lerp(OrbVisualScale.TOOL_ROTATION, focus)
	bands[0].rotation = Vector3(0.1 * sin(elapsed * 0.14) * tilt, 0.09 * tilt, -0.3)
	bands[1].rotation = Vector3(high.x * tilt, 0.0, high.z)
	bands[2].rotation = Vector3(low.x * tilt, 0.0, low.z)
	bands[3].rotation = Vector3(0.48 * tilt, 0.48 * cos(signal_time * 0.7) * tilt, -signal_time * 0.48)
	bands[4].rotation = Vector3(-1.02 * tilt, 0.25 * tilt, signal_time * 0.42)
	pass


## Each vertex pair shares a centerline. The vertex shader extrudes both edges
## along the projected normal, so even steeply tilted paths have a crisp width.
static func make_ribbon(segments: int = SEGMENTS) -> ArrayMesh:
	var points := PackedVector3Array()
	var coords := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in segments + 1:
		var u := float(i) / segments
		var point := Vector3(cos(TAU * u), sin(TAU * u), 0.0)
		points.append(point)
		points.append(point)
		coords.append(Vector2(u, -1.0))
		coords.append(Vector2(u, 1.0))
		if i < segments:
			var start := i * 2
			indices.append_array([start, start + 1, start + 2, start + 2, start + 1, start + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
