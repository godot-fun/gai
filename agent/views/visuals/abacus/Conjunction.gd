extends ColorRect

## Project the eclipse behind the dial and the weld and sparks over its rim.
const Instrument := preload("res://agent/views/visuals/abacus/Instrument.gd")
const CORONA := preload("res://agent/views/visuals/abacus/Corona.gdshader")
const COLLISION := preload("res://agent/views/visuals/abacus/Collision.gdshader")
const SHOWER := preload("res://agent/views/visuals/abacus/Shower.gdshader")
# Debris, the forward burst and the suspended foil.
const COUNT := 4608 + 1280 + 384 + 9 * 96
const START := -1.27
const FINISH := 2.47

var front := ColorRect.new()
var particles := MultiMeshInstance2D.new()
var corona := ShaderMaterial.new()
var collision := ShaderMaterial.new()
var spray := ShaderMaterial.new()
var origin := Vector2.ZERO
var shock := Vector4.ZERO
var tips := Vector4.ZERO
var joints := PackedVector4Array()


func setup(grain: ImageTexture) -> void:
	name = "Eclipse"
	joints.resize(9)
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
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = QuadMesh.new()
	batch.instance_count = COUNT
	batch.custom_aabb = AABB(Vector3(-8, -8, -1), Vector3(32768, 32768, 2))
	for i in range(COUNT):
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
	spray.shader = SHOWER
	particles.name = "Fragments"
	particles.material = spray
	particles.multimesh = batch
	front.add_child(particles)
	visible = false
	front.visible = false
	pass


func prime(unit: float) -> void:
	visible = true
	front.visible = true
	for shader: ShaderMaterial in [corona, collision, spray]:
		shader.set_shader_parameter("field", size / unit)
	spray.set_shader_parameter("unit", unit)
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
	if not visible:
		return
	var a := (rig.clasp(-1.0) - 0.5 * size) / unit
	var b := (rig.clasp(1.0) - 0.5 * size) / unit
	tips = Vector4(a.x, a.y, b.x, b.y)
	var bearing := (rig.on_frame(Vector3(0.0, -Instrument.Carving.RAIL, 0.0)) - 0.5 * size) / unit - origin
	var strength := motion.force * smoothstep(START, -1.01, t) * (1.0 - smoothstep(1.92, FINISH, t))
	modulate.a = strength
	front.modulate.a = strength
	for shader: ShaderMaterial in [corona, collision, spray]:
		shader.set_shader_parameter("field", size / unit)
		shader.set_shader_parameter("core", origin)
		shader.set_shader_parameter("time", t)
		shader.set_shader_parameter("daylight", light)
		shader.set_shader_parameter("bearing", bearing.angle())
	corona.set_shader_parameter("polarity", motion.polarity)
	collision.set_shader_parameter("polarity", motion.polarity)
	spray.set_shader_parameter("polarity", motion.polarity)
	spray.set_shader_parameter("unit", unit)
	spray.set_shader_parameter("tips", tips)
	collision.set_shader_parameter("tips", tips)
	collision.set_shader_parameter("stop", rig.machine.detent)
	# Project the real moving centres. Neither the jets nor the weld
	# need a parallel estimate of camera roll, zoom or parallax.
	var machine := rig.machine
	var stone := Vector3(machine.Parts.CAM, 0.0, 0.177)
	var at := (machine.cams[0] * stone + machine.cams[1] * stone) * 0.5
	var axis := (rig.project(at) - 0.5 * size) / unit - origin
	var cues := Vector4(axis.x, axis.y, motion.shot_age - motion.SEAL, motion.shot_age - motion.WIND_UP)
	for i in range(9):
		var drive := (rig.project(machine.drive_points[i]) - 0.5 * size) / unit - origin
		var bolt := (rig.project(machine.bolt_points[i]) - 0.5 * size) / unit - origin
		joints[i] = Vector4(drive.x, drive.y, bolt.x, bolt.y)
	for layer: ShaderMaterial in [collision, spray]:
		layer.set_shader_parameter("engage", cues)
		layer.set_shader_parameter("joints", joints)
	pass
