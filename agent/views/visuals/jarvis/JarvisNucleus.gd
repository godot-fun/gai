class_name JarvisNucleus
extends Node3D

## The aperture steers independently of the counter-rotating gimbals.
## A continuous, displaced metal mantle sits behind the movable armor.
enum Part { IRIS, ARMOR, BEZEL, MANTLE, GIMBAL }
const BLADES := 24

var lens: MeshInstance3D
var aperture := Node3D.new()
var gimbals: Array[Node3D] = []
var aim := Vector2.ZERO


func build(palette: OrbColorController) -> void:
	name = "Reactor"
	aperture.name = "Optics"
	add_child(aperture)
	lens = JarvisGeometry.surface(aperture, "Singularity", JarvisGeometry.sphere(72, 40), palette.make_material(preload("jarvis_core.gdshader")))
	add_parts(aperture, palette, Part.IRIS, BLADES, 30, 12)
	add_parts(aperture, palette, Part.ARMOR, 12, 32, 18)
	add_parts(aperture, palette, Part.BEZEL, 3, 224, 14)
	add_parts(aperture, palette, Part.MANTLE, 1, 192, 42)
	var ring_mesh := JarvisGeometry.grid(56, 10)
	for i in 2:
		var ring := Node3D.new()
		ring.name = "Gimbal%d" % i
		add_child(ring)
		gimbals.append(ring)
		var material := part_material(palette, Part.GIMBAL, 8)
		material.set_shader_parameter(&"outer", i == 1)
		JarvisGeometry.batch(ring, "Sectors", ring_mesh, material, 8)
	pass


func part_material(palette: OrbColorController, part: Part, count: int) -> ShaderMaterial:
	var material := palette.make_material(preload("jarvis_vane.gdshader"))
	material.set_shader_parameter(&"piece", part)
	material.set_shader_parameter(&"count", float(count))
	return material


func add_parts(parent: Node3D, palette: OrbColorController, part: Part, count: int, u: int, v: int) -> void:
	var material := part_material(palette, part, count)
	JarvisGeometry.batch(parent, Part.keys()[part], JarvisGeometry.grid(u, v), material, count)
	pass


func advance(delta: float, orb: JarvisOrb) -> void:
	var time := orb.elapsed
	var drive := orb.signal_time
	var gaze := orb.attention
	var free := 1.0 - orb.rings.alignment
	var target := Vector2(gaze.x, gaze.y) * 0.39
	target += Vector2(sin(time * 0.48), cos(time * 0.39)) * (0.096 * (1.0 - gaze.z))
	# A return packet catches the eye at its actual bearing. The pointer
	# has priority when the user is already directing the aperture.
	var feedback := Vector2(orb.wave.x, orb.wave.y) * absf(orb.last_flash)
	target += feedback * (0.33 * (1.0 - gaze.z))
	aim = aim.lerp(target * free, 1.0 - exp(-15.0 * delta))
	aperture.rotation = Vector3(-aim.y, aim.x, -0.11 + 0.064 * sin(drive * 0.4))
	var turn := free * smoothstep(0.23, 0.82, orb.deployment)
	gimbals[0].rotation = Vector3(0.64 * turn, 0.23 * sin(drive * 0.56) * turn, drive * 0.21)
	gimbals[1].rotation = Vector3(-0.89 * turn, 0.09 * turn, -0.23 * drive + 1.15)
	pass
