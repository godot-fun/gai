extends RefCounted

## A reaching foreleg is pinned at the shoulder, with the near palm
## oriented to the optical axis. All distances here use the shorter
## image dimension, so the grip has the same reach on a tall screen.
const Dragon := preload("res://agent/views/visuals/abacus/Dragon.gd")
const DragonFlight := preload("res://agent/views/visuals/abacus/DragonFlight.gd")
const LEAD := -0.77
const REPLY := -0.455
const SOCKET_AT := Dragon.FORELEG - Dragon.OFFSET
const RAKE_OUT := 0.151
const REPLY_OUT := 0.077

var amount := 0.0
var phase := 0.0
var contact := 0.0
var palm := Transform3D.IDENTITY
var elbow := Vector3.ZERO
var socket := Vector3.ZERO
var hooks := PackedVector3Array()
var hand := 1.0
var answering := false
var turn := 0.0
var aspect := Vector2.ONE
var scratches := PackedVector4Array()
var scratch := 0.0
var shift := Vector3.ZERO
var framed := false


func _init() -> void:
	for i in range(Dragon.FINGERS):
		hooks.append(Dragon.blade(i, -1.0)[-1])
	scratches.resize(Dragon.FINGERS * 3)
	pass


## Match the linear sampler on the sculpture's spine texture exactly.
static func joint(frames: Image, d: float) -> Transform3D:
	var u := (frames.get_width() - 1) * clampf(d / Dragon.LENGTH, 0.0, 1.0)
	var i := mini(floori(u), frames.get_width() - 2)
	var pos := frames.get_pixel(i, 0).lerp(frames.get_pixel(i + 1, 0), u - i)
	var axis := frames.get_pixel(i, 1).lerp(frames.get_pixel(i + 1, 1), u - i)
	var up := frames.get_pixel(i, 2).lerp(frames.get_pixel(i + 1, 2), u - i)
	var x := Vector3(axis.r, axis.g, axis.b).normalized()
	var z := x.cross(Vector3(up.r, up.g, up.b)).normalized()
	return Transform3D(Basis(x, z.cross(x), z).scaled(Vector3.ONE * pos.a), Vector3(pos.r, pos.g, pos.b))


## Bring the fan up, pull it across the glass and close the hooks.
## Local X runs along the knuckles and -Y runs out towards the nails.
func reach_pose(t: float) -> Transform3D:
	var reach := smoothstep(-0.169, 0.01, t)
	var pull := smoothstep(-0.049, 0.152, t)
	var twist := smoothstep(-0.069, 0.111, t)
	var tall := smoothstep(0.0, PI * 0.5, -turn)
	var reach_axis := Vector2(-hand, 0.0).rotated(-turn)
	var outer := minf(0.568, 0.36 * reach_axis.abs().dot(aspect)) - 0.066 * tall
	var side := 0.134 + 0.118 * pull
	var offset := reach_axis * (outer + 0.116 - 0.158 * pull - 0.061 * reach)
	offset += Vector2(-hand * 0.236 * tall, side * (1.0 - tall))
	if answering:
		offset = reach_axis * (outer + 0.042 + 0.056 * pull - tall * 0.079)
		offset += Vector2(0.0, 0.205 + 0.087 * pull).rotated(-turn)
	var radius := (0.292 + 0.504 * reach - 0.145 * pull) * (0.632 if answering else 1.0) * (1.0 - 0.104 * tall)
	var depth := 5.36 + 2.95 * reach - 0.94 * pull
	var roll := hand * (-0.515 + 0.462 * twist + 0.16 * tall)
	var rotation := Basis(Vector3.BACK, roll) * Basis(Vector3.UP, 0.14 * hand)
	rotation *= Basis(Vector3.RIGHT, -PI + 0.81 + 0.586 * twist)
	var metric := rotation.scaled(Vector3.ONE * radius)
	return Transform3D(metric, Vector3(offset.x, -offset.y, depth))


## Fit the entire arc, including the thumb. The correction is constant
## across the stroke so the nails never slide or stick to a screen edge.
func frame_stroke() -> Vector3:
	var lo := Vector2.ZERO
	var hi := Vector2.ZERO
	var end := REPLY_OUT if answering else RAKE_OUT
	for j in range(7):
		var t := lerpf(-0.045, end, j / 6.0)
		var pose := reach_pose(t)
		for i in range(Dragon.FINGERS):
			var p := pose * finger(hooks[i], i, curl(t))
			var xy := Vector2(p.x, p.y)
			lo = lo.min(xy)
			hi = hi.max(xy)
	var edge := aspect * 0.5 - Vector2(0.048, 0.033)
	var delta := Vector2.ZERO.clamp(-edge - lo, edge - hi)
	return Vector3(delta.x, delta.y, 0.0)


func grip(t: float) -> Transform3D:
	return reach_pose(t).translated(shift)


## The GPU bends each finger in this same order. Evaluating historical
## tips from pose time also works when seeking or jumping frames.
static func finger(point: Vector3, i: int, flex: float) -> Vector3:
	var spread := float(i) - 1.5
	point = point.rotated(Vector3.BACK, spread * (0.142 - 0.309 * flex))
	return point.rotated(Vector3.RIGHT, 0.356 * flex - 0.078)


static func curl(t: float) -> float:
	return smoothstep(0.011, 0.196, t)


func imprint(pose: Transform3D, i: int, flex: float) -> Vector2:
	var p := pose * finger(hooks[i], i, flex)
	return Vector2(p.x, -p.y)


static func touch(i: int) -> float:
	return -0.042 + absf(i - 1.36) * 0.009


## The pane is cut off-thread, before either paw has appeared. Use the
## same wrist adjustment and the same hook tips as the live sculpture.
func place_on_glass(side: float, reply: bool, field: Vector2, angle: float) -> void:
	if hand != side or answering != reply or turn != angle or aspect != field or not framed:
		hand = side
		answering = reply
		turn = angle
		aspect = field
		shift = frame_stroke()
		framed = true
	pass


func puncture(i: int) -> Vector3:
	var t := touch(i)
	var point := imprint(grip(t), i, curl(t))
	return Vector3(point.x, point.y, t + (REPLY if answering else LEAD))


## Six samples per claw form four curved hairline cuts on the film.
## They stay behind for a few frames after the paw lifts off the glass.
func trace() -> void:
	var step := REPLY_OUT if answering else RAKE_OUT
	for i in range(Dragon.FINGERS):
		var start := minf(phase, touch(i))
		var end := clampf(phase, start, step)
		for j in range(3):
			var u := lerpf(start, end, j * 0.4)
			var v := lerpf(start, end, j * 0.4 + 0.2)
			var a := imprint(grip(u), i, curl(u))
			var b := imprint(grip(v), i, curl(v))
			scratches[i * 3 + j] = Vector4(a.x, a.y, b.x, b.y)
	pass


func pose(flight: DragonFlight, frames: Image, skin: ShaderMaterial, bounds: Vector2, view: Transform2D, unit: float, angle: float) -> void:
	var span := minf(bounds.x, bounds.y)
	place_on_glass(flight.hand, flight.lead > 0.0, bounds / span, angle)
	phase = flight.cue - (REPLY if answering else LEAD)
	var t := phase
	var open := smoothstep(-0.344, -0.082, t) * (1.0 - smoothstep(RAKE_OUT, 0.357, t))
	if answering:
		open = smoothstep(-0.273, -0.077, t) * (1.0 - smoothstep(REPLY_OUT, 0.276, t))
	amount = flight.strength * flight.shot_weight * open
	contact = amount * smoothstep(-0.083, -0.035, t) * (1.0 - smoothstep(0.097, 0.223, t))
	scratch = flight.strength * flight.shot_weight * smoothstep(-0.045, -0.004, t)
	scratch *= 1.0 - smoothstep(0.146, 0.309, t) if not answering else 0.63 * (1.0 - smoothstep(0.078, 0.233, t))
	var flex := curl(t)
	skin.set_shader_parameter("rake", Vector3(amount, flex, contact))
	if amount <= 0.0:
		return
	if scratch > 0.0:
		trace()
	var metric := grip(t)
	var goal := metric.origin
	var inv := view.affine_inverse()
	var center := bounds * 0.5
	var p := (inv * (center + Vector2(goal.x, -goal.y) * span) - center) / unit
	var scale_factor := span / (unit * view.get_scale().x)
	# Keep the foreshortened tips just in front of the near plane.
	# XY stays in screen units even on a tall or square composition.
	var depth := minf(scale_factor, (11.66 - goal.z) / (metric.basis.x.length() * 0.72))
	var basis := Basis(Vector3.BACK, view.get_rotation()) * metric.basis.scaled(Vector3(scale_factor, scale_factor, depth))
	palm = Transform3D(basis, Vector3(p.x, -p.y, goal.z))
	socket = joint(frames, SOCKET_AT) * Dragon.SOCKET
	var edge := Vector2(-0.86 * hand, -0.593).rotated(turn)
	var span_to_palm := palm.origin - socket
	var pole := Vector3(edge.x, edge.y, 0.0).slide(span_to_palm.normalized()).normalized()
	elbow = socket + 0.43 * span_to_palm + pole * (1.12 - 0.49 * flex)
	skin.set_shader_parameter("palm", palm)
	skin.set_shader_parameter("crook", elbow)
	pass
