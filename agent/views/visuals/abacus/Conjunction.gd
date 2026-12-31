extends ColorRect

## Project the eclipse behind the dial and the weld and sparks over its rim.
const Instrument := preload("res://agent/views/visuals/abacus/Instrument.gd")
const CORONA := preload("res://agent/views/visuals/abacus/Corona.gdshader")
const COLLISION := preload("res://agent/views/visuals/abacus/Collision.gdshader")
const INFALL := preload("res://agent/views/visuals/abacus/Infall.gdshader")
const STRANDS := 304
const SHOWER := preload("res://agent/views/visuals/abacus/Shower.gdshader")
# Debris, forward cone, suspended foil, and a pair of spark jets at
# each lock. The last 64 in each group leave from the drive instead.
# The final nine groups follow the stones on the flying cap.
const COUNT := 4608 + 1280 + 384 + 9 * 192 + 9 * 48
const START := -1.27
const FINISH := 2.47

var front := ColorRect.new()
var particles := MultiMeshInstance2D.new()
var threads := MultiMeshInstance2D.new()
var intake := ShaderMaterial.new()
var corona := ShaderMaterial.new()
var collision := ShaderMaterial.new()
var spray := ShaderMaterial.new()
var origin := Vector2.ZERO
var shock := Vector4.ZERO
var tips := Vector4.ZERO
var joints := PackedVector4Array()
var wakes := PackedVector4Array()


func setup(grain: ImageTexture) -> void:
	name = "Eclipse"
	joints.resize(9)
	wakes.resize(9)
	front.name = "Convergence"
	for layer: ColorRect in [self, front]:
		layer.show_behind_parent = true
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	corona.shader = CORONA
	corona.set_shader_parameter("grain", grain)
	material = corona
	collision.shader = COLLISION
	collision.set_shader_parameter("grain", grain)
	front.material = collision
	var ribbon := PlaneMesh.new()
	ribbon.orientation = PlaneMesh.FACE_Z
	ribbon.subdivide_width = 55
	intake.shader = INFALL
	intake.set_shader_parameter("strands", STRANDS)
	threads.name = "Infall"
	threads.material = intake
	threads.multimesh = batch(ribbon, 9 * STRANDS)
	front.add_child(threads)
	spray.shader = SHOWER
	particles.name = "Fragments"
	particles.material = spray
	particles.multimesh = batch(QuadMesh.new(), COUNT)
	front.add_child(particles)
	visible = false
	front.visible = false
	pass


static func batch(mesh: Mesh, count: int) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_2D
	instances.mesh = mesh
	instances.instance_count = count
	instances.custom_aabb = AABB(Vector3(-8, -8, -1), Vector3(32768, 32768, 2))
	for i in range(count):
		instances.set_instance_transform_2d(i, Transform2D.IDENTITY)
	return instances


func prime(unit: float) -> void:
	visible = true
	front.visible = true
	threads.visible = true
	for shader: ShaderMaterial in [corona, collision, spray, intake]:
		shader.set_shader_parameter("field", size / unit)
	spray.set_shader_parameter("unit", unit)
	intake.set_shader_parameter("unit", unit)
	pass


func locate(rig: Instrument, unit: float) -> Vector2:
	var motion := rig.motion
	var center := motion.center
	center.y = clampf(center.y, 0.0, 1.7) * smoothstep(0.51, 0.83, motion.fold)
	origin = (rig.project(center) - 0.5 * size) / unit
	return origin


func frame(rig: Instrument, unit: float, light: bool) -> void:
	var motion := rig.motion
	var t := motion.light_time
	var wave := Vector4.ZERO
	if t > motion.STILL_END and t < 0.84 and motion.force > 0.0:
		wave = Vector4(origin.x, origin.y, t, motion.polarity * motion.force)
	if shock != wave:
		shock = wave
		rig.finish.set_shader_parameter("shock", shock)
	visible = motion.force > 0.0 and t > START and t < FINISH
	front.visible = visible
	threads.visible = visible and motion.collapse > 0.0 and motion.collapse < 1.0
	if not visible:
		return
	var a := (rig.clasp(-1.0) - 0.5 * size) / unit
	var b := (rig.clasp(1.0) - 0.5 * size) / unit
	tips = Vector4(a.x, a.y, b.x, b.y)
	var bearing := (rig.on_frame(Vector3(0.0, -Instrument.Carving.RAIL, 0.0)) - 0.5 * size) / unit - origin
	var strength := motion.force * smoothstep(START, -1.01, t) * (1.0 - smoothstep(1.92, FINISH, t))
	modulate.a = strength
	front.modulate.a = strength
	# Project the real moving centres. Neither the jets nor the weld
	# need a parallel estimate of camera roll, zoom or parallax.
	var machine := rig.machine
	var stone := Vector3(machine.Parts.CAM, 0.0, 0.177)
	var at := (machine.cams[0] * stone + machine.cams[1] * stone) * 0.5
	var axis := (rig.project(at) - 0.5 * size) / unit - origin
	var cues := Vector3(axis.x, axis.y, motion.shot_age - motion.SEAL)
	for i in range(9):
		var drive := (rig.project(machine.drive_points[i]) - 0.5 * size) / unit - origin
		var bolt := (rig.project(machine.bolt_points[i]) - 0.5 * size) / unit - origin
		joints[i] = Vector4(drive.x, drive.y, bolt.x, bolt.y)
	if machine.caps_airborne:
		project_wakes(rig, unit)
	var impact := motion.impact()
	for layer: ShaderMaterial in [corona, collision, spray, intake]:
		if layer == intake and not threads.visible:
			continue
		layer.set_shader_parameter("field", size / unit)
		layer.set_shader_parameter("core", origin)
		layer.set_shader_parameter("polarity", motion.polarity)
		if layer != corona:
			layer.set_shader_parameter("arrest_cue", impact)
			layer.set_shader_parameter("joints", joints)
		if layer != intake:
			layer.set_shader_parameter("time", t)
			layer.set_shader_parameter("daylight", light)
			layer.set_shader_parameter("bearing", bearing.angle())
	for layer: ShaderMaterial in [collision, spray]:
		layer.set_shader_parameter("engage", cues)
		layer.set_shader_parameter("tips", tips)
	collision.set_shader_parameter("stop", machine.detent)
	spray.set_shader_parameter("unit", unit)
	intake.set_shader_parameter("unit", unit)
	pass


## The flash must leave with the stone. Cull before dividing by depth
## so a cap passing the camera cannot flash back on the opposite edge.
func project_wakes(rig: Instrument, unit: float) -> void:
	for i in range(9):
		var jewel := rig.machine.cap_light[i]
		var earlier := rig.machine.cap_tail[i]
		var depth := maxf(rig.axes.z.dot(jewel), rig.axes.z.dot(earlier))
		if rig.distance - depth <= rig.camera.near:
			wakes[i] = Vector4.ZERO
			continue
		var head := (rig.project(jewel) - 0.5 * size) / unit - origin
		var tail := (rig.project(earlier) - 0.5 * size) / unit - origin
		wakes[i] = Vector4(tail.x, tail.y, head.x, head.y)
	spray.set_shader_parameter("wakes", wakes)
	pass
