extends RefCounted

## Coordinates within the top die. All positions, including the camera and the
## travelling filament, are mapped through the same moving chip transform.
const UNIT := 0.03
const ENTRY := Vector3(0, 330, 0)
const HUB := Vector3(0, 52, 0)
const THROAT := 114.0
const DIVE := 0.72
const TRAVERSE := 5.30
const ARRIVE := DIVE + TRAVERSE
const BREACH := ARRIVE + 0.94
const IGNITION := BREACH + 0.98
const SPREAD := 0.19
const DURATION := IGNITION + 2.45
const REVEAL_PITCH := 71.0

var route := Curve3D.new()
var length := 0.0
var distance := 0.0
var time := -1.0
var frame := Transform3D.IDENTITY
var leader := ENTRY
var scale := 1.0
var inside := false
var reveal := 0.0
var power := 0.0
var voltage := 1.0
var shock := 0.0
var rise := 0.0


func _init() -> void:
	# Drop through the via, skim the gates, climb to the upper buses, dive
	# under the crossbars and return to the hub along the transverse rail.
	route.bake_interval = 0.9
	route.add_point(ENTRY, Vector3.ZERO, Vector3.DOWN * 48)
	route.add_point(Vector3(0, 140, 0), Vector3.UP * 56, Vector3.DOWN * 72)
	route.add_point(Vector3(0, 16, -112), Vector3.BACK * 69, Vector3.FORWARD * 35)
	route.add_point(Vector3(0, 16, -210), Vector3.BACK * 35, Vector3.FORWARD * 57)
	waypoint(Vector3(85, 37, -329), Vector3(61, 17, -29))
	waypoint(Vector3(224, 84, -353), Vector3(52, 23, 8))
	waypoint(Vector3(322, 144, -250), Vector3(17, 8, 50))
	waypoint(Vector3(301, 141, -124), Vector3(-29, -13, 43))
	waypoint(Vector3(207, 83, -48), Vector3(-26, -21, 29))
	waypoint(Vector3(165, 19, 70), Vector3(-2, -3, 46))
	waypoint(Vector3(131, 20, 201), Vector3(-30, 5, 36))
	waypoint(Vector3(-8, 52, 252), Vector3(-62, 20, 0))
	waypoint(Vector3(-139, 107, 198), Vector3(-36, 9, -39))
	waypoint(Vector3(-164, 104, 101), Vector3(9, -11, -43))
	waypoint(Vector3(-83, 65, 13), Vector3(40, -12, -16))
	route.add_point(HUB, Vector3.LEFT * 29)
	length = route.get_baked_length()
	pass


func waypoint(p: Vector3, arm: Vector3) -> void:
	route.add_point(p, -arm, arm)
	pass


func sample(d: float) -> Vector3:
	if d < 0:
		return ENTRY - Vector3.UP * d
	return route.sample_baked(minf(d, length), true)


func world(p: Vector3) -> Vector3:
	return frame * p


func update(age: float, chip: Vector3, side: Vector3) -> void:
	time = age
	var axes := Basis.looking_at(-side, Vector3.UP).scaled(Vector3.ONE * UNIT)
	frame = Transform3D(axes, chip - axes * ENTRY)
	var plunge := clampf(time / DIVE, 0.0, 1.0)
	var run := clampf((time - DIVE) / TRAVERSE, 0.0, 1.0)
	var lift := clampf((time - ARRIVE) / (BREACH - ARRIVE), 0.0, 1.0)
	var exit_age := maxf(0.0, time - BREACH)
	reveal = smoothstep(0, IGNITION - BREACH - 0.04, exit_age)
	var elapsed := time - IGNITION
	voltage = 1.0 - smoothstep(0.2, 0.6, time) + smoothstep(-0.02, 0.12, elapsed)
	power = smoothstep(-0.015, 0.075, elapsed) * (1.0 - smoothstep(0.48, 1.6, elapsed))
	shock = smoothstep(-0.08, 0.03, elapsed) * (1.0 - smoothstep(0.03, 0.51, elapsed))
	distance = THROAT * plunge * plunge + (length - THROAT) * (run + 0.82 * pow(run, 4) * (1.0 - run))
	# Carry the charge into the open air above the package. During the first
	# part of the pullback the lens and the spark rise at comparable speed.
	var pullback := exp(6.35 * reveal)
	var lift_off := 43.0 * (1.0 - exp(-0.014 * (pullback - 1.0)))
	rise = (ENTRY.y - HUB.y) * lift * lift + lift_off / UNIT
	leader = sample(distance) + Vector3.UP * rise
	# The light scale follows magnification at the lens, not the frame rate.
	scale = exp(log(UNIT) * smoothstep(0.0, DIVE, time))
	scale = minf(1.0, scale * pullback)
	inside = time >= DIVE and time < BREACH - 0.27
	pass


func trail(gap: float) -> Vector3:
	var behind := gap * scale / UNIT
	if rise <= 0:
		return world(sample(distance - behind))
	var level := maxf(0.0, rise - behind)
	return world(sample(maxf(0.0, distance - maxf(0.0, behind - rise))) + Vector3.UP * level)


## The entrance and exit share one bore. The camera overtakes the pulse at the
## return bend and looks down the bore as both accelerate out of the die.
func apply(camera: Camera3D, aspect: float, orbit_aim: Vector3, half: Vector2, release: float) -> void:
	var base := frame.basis.orthonormalized()
	var chip := world(ENTRY)
	var eye: Vector3
	var aim: Vector3
	var up := Vector3.UP
	var bank := 0.0
	var fov := 78.0
	if time < DIVE:
		var t := smoothstep(0.0, DIVE, time)
		var pitch := lerpf(atan2(37.0, Vector2(39, 24).length()), PI * 0.5, t)
		var radius := exp(lerpf(log(Vector3(39, 37, 24).length() / UNIT), log(37.0), t))
		aim = leader
		eye = aim + Vector3(0, sin(pitch), cos(pitch)) * radius
		up = Vector3.FORWARD
		bank = 0.14 * sin(t * PI)
		fov = lerpf(63, 78, t)
	elif time < ARRIVE:
		var flat := smoothstep(162.0, 260.0, distance)
		var brake := smoothstep(length - 88.0, length, distance)
		var behind := sample(distance - 37)
		var tangent := (sample(distance + 12) - sample(distance - 12)).normalized()
		var left := (sample(distance) - sample(distance - 64)).normalized()
		var right := (sample(distance + 56) - sample(distance)).normalized()
		var steer := left.cross(right).y
		# Swing level with the high rails, then crest the gate rows before the
		# second low pass. The lens stays within the cleared cable corridor.
		var sweep := smoothstep(720, 908, distance) * (1.0 - smoothstep(910, 1152, distance))
		var crest := smoothstep(1104, 1250, distance) * (1.0 - smoothstep(1250, 1415, distance))
		var sway := (sin(distance * 0.022) * 3.1 - sweep * 10.0 + crest * 8.0) * flat * (1.0 - brake)
		var height := 8.5 + 2.5 * sin(distance * 0.032) - 11.0 * sweep + 7.8 * crest
		eye = behind + Vector3.UP * height * flat + tangent.cross(Vector3.UP) * sway
		eye = eye.lerp(leader + Vector3(-37, 10, 0), brake)
		aim = leader + (tangent * 4.5 + Vector3.UP * 3.8) * flat * (1.0 - brake)
		up = Vector3.FORWARD.lerp(Vector3.UP, flat)
		bank = (steer * 0.50 - 0.21 * sweep + 0.24 * crest) * (1.0 - brake)
		fov = 78 + 4.0 * absf(steer) - 13 * brake
	elif time < BREACH:
		var t := smoothstep(ARRIVE, BREACH - 0.07, time)
		var pitch := lerpf(atan2(10, 37), 1.52, t)
		var yaw := lerpf(-PI * 0.5, 0, t)
		var radius := lerpf(Vector2(37, 10).length(), 58, t)
		aim = leader
		eye = aim + Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw) * radius
		fov = lerpf(65, 83, t)
		bank = -0.18 * sin(PI * t)
	else:
		ascend(camera, aspect, chip, orbit_aim, half, release)
		return
	camera.position = world(eye)
	camera.basis = base * Basis.looking_at(aim - eye, up) * Basis(Vector3.BACK, bank)
	camera.fov = fov
	pass


func ascend(camera: Camera3D, aspect: float, chip: Vector3, orbit_aim: Vector3, half: Vector2, release: float) -> void:
	var t := reveal
	var dir := frame.basis.z.normalized()
	var drift := clampf(time - IGNITION, -0.4, 1.5)
	var yaw := lerpf(atan2(dir.x, dir.z), -0.075 + drift * 0.083, t)
	var pitch := lerpf(1.52, deg_to_rad(REVEAL_PITCH - drift * 2.4), t)
	var axis := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw)
	var fov := lerpf(83, 55, t)
	var wide := reveal_distance(aspect, half, yaw, pitch)
	var radius := exp(lerpf(log(58 * UNIT), log(wide), t))
	# Keep the eye above the aperture as the focal point travels down to the PCB.
	var aim := chip.lerp(Vector3.ZERO, smoothstep(100, wide * 0.78, radius))
	var orbit_arm := camera.position - orbit_aim
	radius = lerpf(radius, orbit_arm.length(), release)
	axis = axis.slerp(orbit_arm.normalized(), release)
	camera.position = aim.lerp(orbit_aim, release) + axis * radius
	camera.basis = Basis.looking_at(-axis, Vector3.UP)
	camera.fov = lerpf(fov, camera.fov, release)
	pass


## The closest corners of the tilted board set the safe frame at ignition.
func reveal_distance(aspect: float, half: Vector2, yaw: float, pitch: float) -> float:
	var axes := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
	var slope := tan(deg_to_rad(27.5)) * 0.92
	var radius := 0.0
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			var p := Vector3((half.x + 12) * x, 0, (half.y + 12) * z)
			var projected := maxf(absf(p.dot(axes.x)) / aspect, absf(p.dot(axes.y)))
			radius = maxf(radius, p.dot(axes.z) + projected / slope)
	return radius
