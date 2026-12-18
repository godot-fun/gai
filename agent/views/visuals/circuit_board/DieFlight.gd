extends RefCounted

## Coordinates within the top die. All positions, including the camera and the
## travelling filament, are mapped through the same moving chip transform.
const UNIT := 0.03
const ENTRY := Vector3(0, 330, 0)
const HUB := Vector3(0, 52, 0)
const THROAT := 114.0
const DROP := 0.72
const RIM := 0.46
const EASE := 0.08
const DROP_RATE := 0.12
const RESUME := RIM + EASE + 0.36
const DIVE := DROP + (RESUME - RIM) * (1.0 - DROP_RATE)
const BRAKE := DIVE + 4.00
const SLOW := BRAKE + 0.34
const LAP := 2.72
const SLOW_RATE := 0.043
const ARRIVE := SLOW + LAP * 0.52
const KICK := SLOW + LAP
const PEAK := KICK + 0.13
const BREACH := KICK + 0.43
const IGNITION := BREACH + 0.86
const DISCHARGE := IGNITION - 0.32
# The curve ends at the hub, halfway through the orbit. Its last tangent
# and the accelerated climb both point straight up the same via.
const RUN_TIME := BRAKE - DIVE + (SLOW - BRAKE) * (1.0 + SLOW_RATE) * 0.5 + (ARRIVE - SLOW) * SLOW_RATE
# Stretch the original 190 ms discharge over one complete orbit.
const SPREAD := 4.2
const BOARD_RATE := 0.19 / SPREAD
const LANDING := IGNITION + SPREAD
const DURATION := LANDING + 1.85
const RESUME_BOARD := 0.085
const REVEAL_PITCH := 56.0
const ORBIT_STEPS := 120

var board_angle := 0.0
var corners := PackedVector3Array()
var framing := PackedFloat32Array()
var reach := 0.0
var board_sweep := 0.0
var wave_radius := -1.0
var board_bullet := 0.0
var route := Curve3D.new()
var length := 0.0
var distance := 0.0
var time := -1.0
var clock := -1.0
var rim := 0.0
var bullet := 0.0
var buildup := 0.0
var boost := 0.0
var sweep := 0.0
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
	route.add_point(HUB, Vector3.DOWN * 21)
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


## Integrate a smooth change of speed, including the constant-speed tail.
## All coordinates follow the shot clock, even after a seek or a missed frame.
static func ramp(t: float, duration: float) -> float:
	var u := clampf(t / duration, 0.0, 1.0)
	return duration * u * u * u * (1.0 - 0.5 * u) + maxf(t - duration, 0.0)


## Wall time drives the camera. The fan rotors, airborne sparks and board
## clock lose the same amount of time even when a frame spans either ramp.
static func board_delay(age: float) -> float:
	return (1.0 - BOARD_RATE) * (ramp(age - BREACH, 0.08) - ramp(age - LANDING, RESUME_BOARD))


func voltage_at(p: Vector2) -> float:
	if wave_radius < 0:
		return voltage
	return voltage * smoothstep(-8.0, 12.0, wave_radius - p.length())


func track_charge() -> void:
	var cruise := (length - THROAT) / RUN_TIME
	var launch := (ENTRY.y - HUB.y - cruise * SLOW_RATE * (BREACH - ARRIVE)) / (BREACH - (KICK + PEAK) * 0.5)
	var release := ramp(time - KICK, PEAK - KICK)
	var travel := time - DIVE - (1.0 - SLOW_RATE) * ramp(time - BRAKE, SLOW - BRAKE) + release * launch / cruise
	# Hold the first contact just inside the upper collar, before the dive.
	rim = smoothstep(RIM, RIM + EASE, time) - smoothstep(RESUME, RESUME + EASE, time)
	var delay := (1.0 - DROP_RATE) * (ramp(time - RIM, EASE) - ramp(time - RESUME, EASE))
	var entry := minf(time - delay, DROP)
	var depth := THROAT * pow(maxf(entry / DROP, 0.0), cruise * DROP / THROAT)
	var path := depth + cruise * maxf(travel, 0.0)
	distance = minf(length, path)
	rise = clampf(path - length, 0.0, ENTRY.y - HUB.y)
	bullet = smoothstep(BRAKE, SLOW, time) - smoothstep(KICK, PEAK, time)
	buildup = smoothstep(KICK - 0.44, KICK, time) - smoothstep(KICK, PEAK, time)
	boost = smoothstep(KICK, PEAK, time) - smoothstep(BREACH + 0.02, BREACH + 0.37, time)
	clock = entry + maxf(travel, 0.0)
	var u := clampf((time - SLOW) / LAP, 0.0, 1.0)
	sweep = clampf((ramp(u, 0.17) - ramp(u - 0.83, 0.17)) / 0.83, 0.0, 1.0)
	pass


func update(age: float, chip: Vector3, side: Vector3) -> void:
	time = age
	var axes := Basis.looking_at(-side, Vector3.UP).scaled(Vector3.ONE * UNIT)
	frame = Transform3D(axes, chip - axes * ENTRY)
	track_charge()
	var exit_age := maxf(0.0, time - BREACH)
	reveal = smoothstep(0, IGNITION - BREACH - 0.04, exit_age)
	var elapsed := time - IGNITION
	board_bullet = smoothstep(BREACH, BREACH + 0.08, time) - smoothstep(LANDING, LANDING + RESUME_BOARD, time)
	var u := clampf(elapsed / SPREAD, 0.0, 1.0)
	board_sweep = clampf((ramp(u, 0.15) - ramp(u - 0.85, 0.15)) / 0.85, 0.0, 1.0)
	# The first arcs hit the CPU pins as the camera clears the package.
	# A single expanding circle then crosses the whole board in world space.
	if time < DISCHARGE or time >= LANDING + 0.34:
		wave_radius = -1.0
	elif elapsed < 0:
		wave_radius = CircuitBoard.PIN * smoothstep(DISCHARGE, IGNITION, time)
	else:
		var escape := maxf(0.0, time - LANDING)
		wave_radius = lerpf(CircuitBoard.PIN, reach, elapsed / SPREAD) + 1750.0 * escape * escape
	voltage = 1.0 - smoothstep(0.2, 0.6, clock) + smoothstep(-0.02, 0.10, elapsed)
	power = smoothstep(-0.015, 0.075, elapsed) * (1.0 - smoothstep(LANDING + 0.10, LANDING + 0.83, time))
	shock = smoothstep(-0.08, 0.03, elapsed) * (1.0 - smoothstep(0.03, 0.45, elapsed))
	# Carry the charge into the open air above the package. During the first
	# part of the pullback the lens and the spark rise at comparable speed.
	var pullback := exp(6.35 * reveal)
	var lift_off := 43.0 * (1.0 - exp(-0.014 * (pullback - 1.0)))
	rise += lift_off / UNIT
	leader = sample(distance) + Vector3.UP * rise
	# The light scale follows magnification at the lens, not the frame rate.
	scale = exp(log(UNIT) * smoothstep(0.0, DROP, clock))
	scale = minf(1.0, scale * pullback)
	inside = time >= DIVE and (time < ARRIVE or leader.y < 196.0)
	pass


func trail(gap: float) -> Vector3:
	var behind := gap * scale / UNIT
	if rise <= 0:
		return world(sample(distance - behind))
	var level := maxf(0.0, rise - behind)
	return world(sample(maxf(0.0, distance - maxf(0.0, behind - rise))) + Vector3.UP * level)


## The entrance and exit share one bore. The camera overtakes the pulse at the
## return bend and looks down the bore as both accelerate out of the die.
func apply(camera: Camera3D, aspect: float, orbit_aim: Vector3, release: float) -> void:
	var base := frame.basis.orthonormalized()
	var chip := world(ENTRY)
	var eye: Vector3
	var aim: Vector3
	var up := Vector3.UP
	var bank := 0.0
	var fov := 78.0
	if time < DIVE:
		var t := smoothstep(0.0, DROP, clock)
		var lean := sin(PI * clampf((time - 0.34) / (DIVE - 0.34), 0, 1)) ** 2
		var pitch := lerpf(atan2(37.0, Vector2(39, 24).length()), PI * 0.5, t)
		var radius := exp(lerpf(log(Vector3(39, 37, 24).length() / UNIT), log(37.0), t))
		aim = leader
		eye = aim + Vector3(0.23 * lean, sin(pitch), cos(pitch)) * radius
		up = Vector3.FORWARD
		bank = 0.14 * sin(t * PI) - 0.33 * lean
		fov = lerpf(63, 78, t) - 11.0 * lean
	elif time < SLOW:
		var flat := smoothstep(162.0, 260.0, distance)
		var brake := smoothstep(BRAKE - 0.06, SLOW, time)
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
	elif time < KICK:
		# Pass under the charge, rise above the concentric banks, then tuck
		# back onto the incoming axis. The roll only banks the horizon.
		var angle := TAU * sweep
		var dip := sin(PI * clampf(sweep / 0.40, 0, 1)) ** 2
		var crest := sin(PI * clampf((sweep - 0.31) / 0.60, 0, 1)) ** 2
		var close := sin(PI * clampf((sweep - 0.57) / 0.43, 0, 1)) ** 2
		var radius := 37.0 - 10.0 * dip + 6.0 * crest - 13.0 * close
		var height := 10.0 - 22.0 * dip + 26.0 * crest - 11.0 * close
		eye = leader + Vector3(-cos(angle) * radius, height, sin(angle) * radius)
		aim = leader
		bank = 0.17 * sin(angle) - 0.09 * sin(2.0 * angle)
		fov = 65 + 11 * dip + 14 * crest - 5 * close
	elif time < BREACH:
		var t := smoothstep(KICK, BREACH - 0.035, time)
		var pitch := lerpf(atan2(10, 37), 1.52, t)
		var yaw := lerpf(-PI * 0.5, 0, t)
		var radius := lerpf(Vector2(37, 10).length(), 58, t)
		aim = leader
		eye = aim + Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw) * radius
		fov = 65 + 18 * t + 12 * sin(PI * t) ** 2
		bank = -0.18 * sin(PI * t)
	else:
		ascend(camera, aspect, chip, orbit_aim, release)
		return
	camera.position = world(eye)
	camera.basis = base * Basis.looking_at(aim - eye, up) * Basis(Vector3.BACK, bank)
	camera.fov = fov - 9.0 * buildup
	pass


## Blend back to the stage's live overview after the full board orbit.
## Interpolate the arm length and orientation around the moving focal point.
func ascend(camera: Camera3D, aspect: float, chip: Vector3, orbit_aim: Vector3, release: float) -> void:
	var t := reveal
	var angle := TAU * board_sweep
	var wide_view := orbit_axes(angle)
	var start := frame.basis.orthonormalized() * Basis(Vector3.RIGHT, -1.52)
	var orientation := start.slerp(wide_view, t).slerp(camera.basis, release)
	var fov := lerpf(83.0, orbit_lens(angle), t)
	var focus := orbit_focus(angle, aspect)
	var wide := orbit_radius(board_sweep)
	var radius := exp(lerpf(log(58 * UNIT), log(wide), t))
	# Keep the eye above the aperture as the focal point travels down to the PCB.
	var aim := chip.lerp(focus, smoothstep(100, wide * 0.78, radius))
	radius = lerpf(radius, camera.position.distance_to(orbit_aim), release)
	camera.position = aim.lerp(orbit_aim, release) + orientation.z * radius
	camera.basis = orientation
	camera.fov = lerpf(fov, camera.fov, release)
	pass


## Frame both faces of the PCB. Clear the last contacts before the handoff.
func frame_board(half: Vector2, hardware: Array[AABB]) -> void:
	board_angle = -PI * 0.5 if half.y > half.x else 0.0
	var outer := half + Vector2.ONE * 12
	reach = outer.length() + 18.0
	corners.clear()
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			corners.append(Vector3(outer.x * x, -18, outer.y * z))
			corners.append(Vector3(outer.x * x, 6, outer.y * z))
	for box in hardware:
		for i in 8:
			corners.append(box.get_endpoint(i))
	fit_orbit(half.aspect())
	pass


## Counter-roll in portrait so the long board edge follows the tall screen.
func board_view(yaw: float, pitch: float) -> Basis:
	return Basis(Vector3.UP, board_angle + yaw) * Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, -board_angle)


## Skim the DIMMs, crane over the back of the PCB, then clear the much
## taller cooler on the way home. Mirror the turn for the portrait rig.
func orbit_axes(angle: float) -> Basis:
	var yaw := -0.075 - angle
	if board_angle != 0.0:
		yaw = -yaw
	var across := sin(angle)
	var pitch := REVEAL_PITCH + 4.0 * (1.0 - cos(angle)) - across * across * (24.0 + 7.0 * across)
	var bank := 0.057 * sin(2.0 * angle)
	return board_view(yaw, deg_to_rad(pitch)) * Basis(Vector3.BACK, bank)


func orbit_lens(angle: float) -> float:
	return 53.0 - 11.0 * sin(angle) ** 2 - 3.0 * (1.0 - cos(angle))


func orbit_focus(angle: float, aspect: float) -> Vector3:
	return Vector3.DOWN * (88.0 + 52.0 * sin(angle) ** 2) * minf(aspect, 1.0)


## Project each corner onto the camera frustum once per layout. Smooth
## the closed path in advance so a change of limiting corner cannot jerk
## the lens. A shared margin keeps the softened curve outside every bound.
func fit_orbit(aspect: float) -> void:
	var required := PackedFloat32Array()
	required.resize(ORBIT_STEPS)
	for i in ORBIT_STEPS:
		var angle := TAU * i / ORBIT_STEPS
		var axes := orbit_axes(angle)
		var slope := tan(deg_to_rad(orbit_lens(angle) * 0.5))
		var focus := orbit_focus(angle, aspect)
		var distance := 0.0
		for p in corners:
			var offset := p - focus
			var projected := maxf(absf(offset.dot(axes.x)) / aspect, absf(offset.dot(axes.y)))
			distance = maxf(distance, offset.dot(axes.z) + projected / slope)
		required[i] = distance
	framing.resize(ORBIT_STEPS)
	var margin := 1.0
	for i in ORBIT_STEPS:
		var sum := 0.0
		for j in range(-9, 10):
			var weight := 0.5 + 0.5 * cos(PI * j / 10.0)
			sum += required[posmod(i + j, ORBIT_STEPS)] * weight
		framing[i] = sum / 10.0
		margin = maxf(margin, required[i] / framing[i])
	for i in ORBIT_STEPS:
		framing[i] *= margin * 1.078
	pass


func orbit_radius(u: float) -> float:
	var phase := ORBIT_STEPS * u
	var i := floori(phase) % ORBIT_STEPS
	return cubic_interpolate(framing[i], framing[(i + 1) % ORBIT_STEPS], framing[i - 1], framing[(i + 2) % ORBIT_STEPS], fposmod(phase, 1.0))
