class_name JarvisNucleus
extends Node3D

## The aperture steers independently of the counter-rotating gimbals.
## A continuous, displaced metal mantle sits behind the movable armor.
enum Part { IRIS, ARMOR, BEZEL, MANTLE, GIMBAL }
const BLADES := 24
const FULL := [Vector2i(30, 12), Vector2i(32, 18), Vector2i(224, 14), Vector2i(192, 42), Vector2i(56, 10)]
const COMPACT := [Vector2i(18, 8), Vector2i(20, 12), Vector2i(128, 8), Vector2i(96, 26), Vector2i(32, 8)]

var lens: MeshInstance3D
var pieces: Dictionary[MultiMesh, Part] = {}
var aperture := Node3D.new()
var gimbals: Array[Node3D] = []
var aim := Vector2.ZERO


func build(palette: OrbColorController) -> void:
	name = "Reactor"
	aperture.name = "Optics"
	add_child(aperture)
	# The shutter is still closed while the first wave of light spreads.
	lens = JarvisGeometry.surface(aperture, "Singularity", JarvisGeometry.sphere(72, 40), palette.make_material(null))
	palette.stage_shader(lens, preload("jarvis_core.gdshader"), 0.062)
	add_parts(aperture, palette, Part.IRIS, BLADES)
	add_parts(aperture, palette, Part.ARMOR, 12)
	add_parts(aperture, palette, Part.BEZEL, 3)
	add_parts(aperture, palette, Part.MANTLE, 1)
	for i in 2:
		var ring := Node3D.new()
		ring.name = "Gimbal%d" % i
		add_child(ring)
		gimbals.append(ring)
		add_parts(ring, palette, Part.GIMBAL, 8, i == 1)
	pass


func add_parts(parent: Node3D, palette: OrbColorController, part: Part, count: int, outer: bool = false) -> void:
	var steps: Vector2i = FULL[part]
	var mesh := JarvisGeometry.grid(steps.x, steps.y)
	var label := "Sectors" if part == Part.GIMBAL else Part.keys()[part] as String
	var batch := palette.stage(parent, label, mesh, preload("jarvis_vane.gdshader"), count, 0.035)
	var material := batch.material_override as ShaderMaterial
	material.set_shader_parameter(&"piece", part)
	material.set_shader_parameter(&"count", float(count))
	material.set_shader_parameter(&"outer", outer)
	pieces[batch.multimesh] = part
	pass


func set_detail(short_side: float) -> void:
	var compact := short_side < OrbVisualScale.COMPACT_SIDE
	lens.mesh = JarvisGeometry.sphere(40, 24) if compact else JarvisGeometry.sphere(72, 40)
	var layout := COMPACT if compact else FULL
	for batch in pieces:
		var steps: Vector2i = layout[pieces[batch]]
		batch.mesh = JarvisGeometry.grid(steps.x, steps.y)
	pass


## Hold the newest opening or returning port in focus. A standing call
## nudges the eye only while one of its probes is actually moving.
func follow_signal(orb: JarvisOrb, rest: Vector2) -> Vector2:
	var traffic := orb.neuron_net.traffic
	var strength := 0.0
	var selected := -1
	for i in traffic.HUBS:
		var request := traffic.request[i]
		var response := traffic.response[i]
		var arriving := response.w * smoothstep(0.04, 0.81, response.x)
		var opening := 0.0
		if traffic.load_count[i] > 0:
			opening = 1.0 - smoothstep(0.29, 1.09, traffic.age[i])
			if request.z == JarvisTraffic.KIND_TOOL:
				opening = maxf(opening, 0.73 * request.w * sin(PI * request.x))
		var weight := maxf(arriving, opening)
		if weight > strength:
			strength = weight
			selected = i
	if selected < 0:
		return rest
	var site := orb.neuron_net.field.sites[selected]
	var bearing := Vector2(site.x, site.y).normalized()
	return rest.lerp(bearing * 0.316, strength)


func advance(delta: float, orb: JarvisOrb) -> void:
	var time := orb.elapsed
	var drive := orb.signal_time
	var gaze := orb.attention
	var free := 1.0 - orb.rings.alignment
	var drift := Vector2(sin(time * 0.48), cos(time * 0.39)) * 0.096
	var target := follow_signal(orb, drift)
	# A tool result catches the eye on impact. The pointer always wins.
	var feedback := Vector2(orb.wave.x, orb.wave.y) * absf(orb.last_flash)
	target = (target + feedback * 0.33) * (1.0 - gaze.z) + Vector2(gaze.x, gaze.y) * 0.39
	aim = aim.lerp(target.limit_length(0.4) * free, 1.0 - exp(-15.0 * delta))
	aperture.rotation = Vector3(-aim.y, aim.x, (-0.11 + 0.064 * sin(drive * 0.4)) * free)
	var turn := free * smoothstep(0.23, 0.82, orb.deployment)
	gimbals[0].rotation = Vector3(0.64 * turn, 0.23 * sin(drive * 0.56) * turn, drive * 0.21)
	gimbals[1].rotation = Vector3(-0.89 * turn, 0.09 * turn, -0.23 * drive + 1.15)
	pass
