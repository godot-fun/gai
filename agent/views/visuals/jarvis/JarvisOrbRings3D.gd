class_name JarvisOrbRings3D
extends Node3D

## The dial faces the viewer. Inclined orbital paths pass in front of and behind
## the sphere, and two small gyroscopes follow the core at different speeds.
enum Band { DIAL, ORBIT, GYRO }
const SEGMENTS := 256

var bands: Array[MeshInstance3D] = []
var focus := 0.0
var alignment := 0.0


func build(palette: OrbColorController) -> void:
	var ribbon := make_ribbon()
	add_band(palette, ribbon, Band.DIAL, OrbVisualScale.DIAL_RADIUS, 0.016)
	add_band(palette, ribbon, Band.ORBIT, 1.31, 0.096)
	add_band(palette, ribbon, Band.ORBIT, 1.145, -0.072)
	add_band(palette, ribbon, Band.GYRO, 0.255, -0.155)
	add_band(palette, ribbon, Band.GYRO, 0.305, 0.12)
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


## When the run finishes the tilted rings settle into concentric tracks before
## folding away. Both movements can reverse if a new run arrives in that beat.
func advance(delta: float, elapsed: float, signal_time: float, phase: OrbPhase.Phase) -> void:
	var tool_active := phase == OrbPhase.Phase.TOOL_EXEC
	focus = lerpf(focus, 1.0 if tool_active else 0.0, 1.0 - exp(-4.0 * delta))
	alignment = move_toward(alignment, 1.0 if OrbPhase.is_terminal(phase) else 0.0, delta / 0.62)
	var tilt := 1.0 - smoothstep(0.0, 1.0, alignment)
	var orbit := 0.86 + 0.24 * sin(elapsed * 0.32) - focus * 0.46
	bands[0].rotation = Vector3(0.1 * sin(elapsed * 0.14) * tilt, 0.09 * tilt, -0.3)
	bands[1].rotation = Vector3((1.16 - focus * 0.65) * tilt, 0.0, -0.36 + 0.13 * cos(elapsed * 0.24))
	bands[2].rotation = Vector3(orbit * tilt, 0.0, 0.62 + 0.21 * sin(elapsed * 0.22))
	bands[3].rotation = Vector3(0.48 * tilt, 0.48 * cos(signal_time * 0.7) * tilt, -signal_time * 0.48)
	bands[4].rotation = Vector3(-1.02 * tilt, 0.25 * tilt, signal_time * 0.42)
	pass


## Each vertex pair shares a centerline. The vertex shader extrudes both edges
## along the projected normal, so even steeply tilted paths have a crisp width.
func make_ribbon() -> ArrayMesh:
	var points := PackedVector3Array()
	var coords := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var point := Vector3(cos(TAU * u), sin(TAU * u), 0.0)
		points.append(point)
		points.append(point)
		coords.append(Vector2(u, -1.0))
		coords.append(Vector2(u, 1.0))
		if i < SEGMENTS:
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
