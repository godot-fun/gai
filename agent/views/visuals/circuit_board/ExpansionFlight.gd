extends RefCounted

## Coordinates in the expansion area. Rotate the entire run, including the
## lighting and the lens, to approach the long edge in a portrait window.
# Local Y points out through the fan faces. Local +Z is the PCIe edge.
const CARD := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(414, 103, 48))
const FAN_PITCH := 144.0
const SLOT_PITCH := 64.0
const SLOT_Z := -72.0
const GATE_RADIUS := 46.0
const CRUISE_SPEED := TAU * 480.0 / 60.0
const GATE_SPEED := TAU * 126.0 / 60.0
const RAMP := 0.76
const PASS := 1.36
const LAG := 0.085
const AXIAL_SPEED := 520.0
const LOCK_IN := PASS - 0.055
const LOCK_OUT := PASS + 0.14
const LEVEL_OUT := 1.72
# The shot clock stays in seconds. Stretch the moving gap across one
# full orbit, then accelerate through the vent before reaching the DIMMs.
const BRAKE := 1.27
const SLOW := 1.37
const KICK := 3.57
const PEAK := 3.67
const COAST := 3.80
const CRUISE := 4.12
const SLOW_RATE := 0.058
const EXIT_RATE := 1.60
const ORBIT_START := PASS - 0.037
const ORBIT_END := PASS + LAG + 0.005
const FAN_DELAY := ((1.0 - SLOW_RATE) * (KICK + PEAK - BRAKE - SLOW) - (EXIT_RATE - 1.0) * (COAST + CRUISE - KICK - PEAK)) * 0.5

# Brake after each bank, while the pulse is between the heat spreaders.
# The middle pass has a longer dwell for a side view of the charging strip.
const LANE_START := Vector3(2.83, 3.49, 4.07)
const LANE_HOLD := Vector3(0.58, 0.90, 0.54)
const LANE_RATE := 0.16
const LANE_EXIT := 1.40
const EASE := 0.09
const SURGE := 0.17
const RAMP_DELAY := (1.0 - LANE_RATE) * EASE - (LANE_EXIT - 1.0) * SURGE
const EXTRA_TIME := FAN_DELAY + (LANE_HOLD.x + LANE_HOLD.y + LANE_HOLD.z) * (1.0 - LANE_RATE) + 3 * RAMP_DELAY
const DURATION := 5.34
const ARRIVALS := Vector4(2.60, 3.27, 3.88, 4.38)
const STRIP_LENGTH := 302.0
const START := Vector3(160, 24, 29)

var axes := Basis.IDENTITY
var pad := Vector3.ZERO
var time := 0.0
var bullet := 0.0
var boost := 0.0
var channel := -1
var rate := 1.0
var active := true
var lead := Vector3.ZERO
var eye := Vector3.ZERO
var aim := Vector3.ZERO
var roll := 0.0
var fov := 60.0
var times := PackedFloat32Array()
var points := PackedVector3Array()
var tangents := PackedVector3Array()


func configure(outward: Vector3, across: Vector3, terminal: Vector3) -> void:
	axes = Basis(-outward, Vector3.UP, across)
	pad = axes.transposed() * terminal
	times.clear()
	points.clear()
	tangents.clear()
	# Position and velocity are continuous at both ends of the rotating gap.
	key(LOCK_OUT, gate(LOCK_OUT), gate_velocity(LOCK_OUT))
	# Bank left out of the rear vent, skimming above the resistor row.
	key(LEVEL_OUT, Vector3(151, 41, -111), Vector3(-385, -74, -298))
	key(1.98, Vector3(58, 52, -164), Vector3(-688, 82, -128))
	key(2.24, Vector3(-170, 96, -211), Vector3(-875, 151, -205))
	# Three passes in alternate directions. The two crossovers crest the
	# diffusers, leaving room for a bank before diving into the next slot.
	key(2.62, Vector3(pad.x + 135, 106, -232), Vector3(-189, -186, 366))
	key(2.83, Vector3(pad.x + 128, 46, -131), Vector3(0, -113, 610))
	key(3.07, Vector3(pad.x + 128, 46, 12), Vector3(0, 210, 570))
	key(3.27, Vector3(pad.x + 96, 114, 91), Vector3(-323, 0, 0))
	key(3.48, Vector3(pad.x + 64, 49, 9), Vector3(0, -177, -581))
	key(3.70, Vector3(pad.x + 64, 56, -128), Vector3(0, 228, -586))
	key(3.88, Vector3(pad.x + 32, 118, -202), Vector3(-330, 0, 0))
	key(4.08, Vector3(pad.x, 49, -122), Vector3(0, -185, 596))
	key(4.32, Vector3(pad.x - 7, 59, 14), Vector3(-87, 197, 530))
	key(4.58, Vector3(pad.x - 30, 112, 117), Vector3(-109, 37, 200))
	key(4.92, Vector3(pad.x - 65, 67, pad.z - 40), Vector3(0, -192, 142))
	key(DURATION, pad, Vector3(70, 0, 0))
	pass


func key(t: float, p: Vector3, velocity: Vector3) -> void:
	times.append(t)
	points.append(p)
	tangents.append(velocity)
	pass


## The bright front moves along the physical length of the stick. Each
## crossover latches the previous strip on. The last one fires back down
## the bank as the camera clears the sockets.
func light_front(slot: int) -> float:
	var start := ARRIVALS[slot]
	if time < start - 0.12:
		return -0.2
	if slot == 3:
		return clampf((time - start) / 0.43, -0.2, 1.4)
	var next := ARRIVALS[slot + 1]
	if time >= next:
		return 1.4
	var offset := (lead.z - SLOT_Z) / STRIP_LENGTH
	var head := 0.61 + (offset if slot % 2 == 0 else -offset)
	var start_up := lerpf(-0.2, head, smoothstep(start - 0.12, start + 0.02, time))
	return lerpf(start_up, 1.4, smoothstep(next - 0.09, next, time))


func light_tip(slot: int) -> Vector3:
	var direction := 1 if slot % 2 == 0 else -1
	return slot_origin(slot) + Vector3(0, 86, (light_front(slot) - 0.5) * direction * STRIP_LENGTH)


func slot_origin(i: int) -> Vector3:
	return Vector3(pad.x + (2.5 - i) * SLOT_PITCH, 0, SLOT_Z)


## Integrate the smooth speed ramp analytically. Even after a dropped frame
## the same gap meets the camera, with no pause or reset of the rotor phase.
static func rotor_angle(t: float, index: int) -> float:
	var dt := t - clampf(t, 1.22, 1.74)
	var u := minf(1.0, absf(dt) / RAMP)
	var extra := signf(dt) * (RAMP * u * u * u * (1.0 - 0.5 * u) + maxf(0.0, absf(dt) - RAMP))
	var angle := 0.68 + (t - PASS - LAG * 0.5) * GATE_SPEED + (CRUISE_SPEED - GATE_SPEED) * extra
	return angle * (1.0 if index == 1 else -1.0) + index * 0.79


func gate(t: float, delay: float = 0.0) -> Vector3:
	var a := -rotor_angle(t, 0)
	var local := Vector3(cos(a) * GATE_RADIUS - FAN_PITCH, (PASS + delay - t) * AXIAL_SPEED, sin(a) * GATE_RADIUS)
	return CARD * local


func gate_velocity(t: float) -> Vector3:
	var a := -rotor_angle(t, 0)
	return CARD.basis * Vector3(-sin(a) * GATE_RADIUS * GATE_SPEED, -AXIAL_SPEED, cos(a) * GATE_RADIUS * GATE_SPEED)


static func segment(t: float, a: float, b: float, p: Vector3, v: Vector3, q: Vector3, w: Vector3) -> Vector3:
	var span := b - a
	return p.bezier_interpolate(p + v * (span / 3), q - w * (span / 3), q, clampf((t - a) / span, 0, 1))


func sample(t: float) -> Vector3:
	if t < 0:
		return CARD * (START - Vector3.RIGHT * 80 * t)
	if t < 0.88:
		return CARD * segment(t, 0, 0.88, START, Vector3(-80, 0, 0), Vector3(-31, 26, -8), Vector3(-242, 25, 128))
	if t < LOCK_IN:
		return segment(t, 0.88, LOCK_IN, CARD * Vector3(-31, 26, -8), CARD.basis * Vector3(-242, 25, 128), gate(LOCK_IN), gate_velocity(LOCK_IN))
	if t <= LOCK_OUT:
		return gate(t)
	var k := clampi(times.bsearch(t), 1, times.size() - 1)
	return segment(t, times[k - 1], times[k], points[k - 1], tangents[k - 1], points[k], tangents[k])


## Keep the luminous tail threaded through the moving gap as the pulse clears
## the blades. Samples in the duct share the rotor's current azimuth.
func trail(gap: float) -> Vector3:
	# Once the head is on the trace, drain the remaining tail from the pad.
	var t := minf(time, DURATION)
	var speed := lerpf(240, 556, smoothstep(0.85, 1.25, t)) - 305 * smoothstep(4.38, DURATION, t)
	var delay := gap / speed
	var p := sample(t - delay)
	var lock := smoothstep(1.24, LOCK_IN, t) * (1.0 - smoothstep(LOCK_OUT, 1.65, t))
	if lock > 0:
		# During the handoff the head is already turning toward memory.
		var stem := lead + CARD.basis * Vector3(-gap * 0.04, delay * AXIAL_SPEED, gap * 0.012)
		p = p.lerp(stem, lock)
	return axes * p


## Integral of smoothstep. Computing the shot from absolute time keeps
## the blades, camera and spark phase-locked when frames are skipped.
static func ramp_time(t: float, start: float, end: float) -> float:
	var span := end - start
	var u := clampf((t - start) / span, 0, 1)
	return span * u * u * u * (1.0 - 0.5 * u) + maxf(0.0, t - end)


## Start of a memory shot on the playback clock, after the accumulated
## slowdown of the fan and each preceding lane.
static func lane_clock(slot: int) -> float:
	var clock := FAN_DELAY + LANE_START[slot]
	for i in slot:
		clock += (1.0 - LANE_RATE) * LANE_HOLD[i] + RAMP_DELAY
	return clock


static func motion_time(clock: float) -> float:
	if clock <= BRAKE:
		return clock
	if clock < CRUISE:
		var release := ramp_time(clock, KICK, PEAK)
		var delay := (1.0 - SLOW_RATE) * (ramp_time(clock, BRAKE, SLOW) - release)
		var gain := (EXIT_RATE - 1.0) * (release - ramp_time(clock, COAST, CRUISE))
		return clock - delay + gain
	if clock >= lane_clock(2) + LANE_HOLD.z + 2 * EASE + SURGE:
		return clock - EXTRA_TIME
	var t := clock - FAN_DELAY
	for i in 3:
		var local := clock - lane_clock(i)
		if local <= 0:
			break
		var kick := local - EASE - LANE_HOLD[i]
		var release := ramp_time(kick, 0, EASE)
		t -= (1.0 - LANE_RATE) * (ramp_time(local, 0, EASE) - release)
		t += (LANE_EXIT - 1.0) * (release - ramp_time(kick, SURGE, SURGE + EASE))
	return t


## The lens circles the moving charge in board space. The near side
## squeezes through the rotor, the far side looks back through it. Match
## both position and velocity to the downstream chase on the way out.
func orbit_charge(t: float) -> void:
	var u := clampf((t - ORBIT_START) / (ORBIT_END - ORBIT_START), 0.0, 1.0)
	var phase := TAU * u
	var angle := phase - 0.72 * sin(phase) - 0.14 * sin(2 * phase)
	var enter := smoothstep(LOCK_IN, ORBIT_START, t)
	var close := smoothstep(ORBIT_END, LOCK_OUT, t)
	var tuck := smoothstep(0.12, 0.28, u) * (1.0 - smoothstep(0.36, 0.52, u))
	var radius := lerpf(LAG * AXIAL_SPEED, 26.0, smoothstep(0.0, 0.26, u) - close)
	radius = lerpf(radius, 14.0, tuck)
	var height := 6.5 - 6.4 * exp(-pow((u - 0.31) / 0.14, 2.0)) + 3.8 * sin(phase - 2.0) * smoothstep(0.36, 0.56, u)
	eye = lead + Vector3(radius * sin(angle), height * enter * (1.0 - close), radius * cos(angle))
	roll = -0.15 * sin(angle) - 0.11 * (1.0 - cos(phase))
	fov += 11.0 * sin(PI * u) ** 2
	pass


func update(clock: float) -> void:
	time = motion_time(clock)
	channel = -1
	var release := smoothstep(KICK, PEAK, clock)
	bullet = smoothstep(BRAKE, SLOW, clock) - release
	boost = release - smoothstep(COAST, CRUISE, clock)
	rate = 1.0 - (1.0 - SLOW_RATE) * bullet + (EXIT_RATE - 1.0) * boost
	active = time < DURATION
	if not active:
		return
	lead = sample(time)
	aim = lead
	roll = 0
	fov = 76
	if time < 0.86:
		eye = CARD * segment(time, 0, 0.86, Vector3(356, 466, -94), Vector3(-86, -105, -120), Vector3(65, 146, -22), Vector3(-394, -154, 100))
		aim = lead.lerp(CARD * Vector3(30, 3, 0), 0.93 * (1.0 - smoothstep(0.25, 0.86, time)))
		roll = -0.10 * sin(PI * time / 0.86)
		fov = lerpf(42, 76, smoothstep(0.08, 0.86, time))
	elif time < LOCK_IN:
		eye = segment(time, 0.86, LOCK_IN, CARD * Vector3(65, 146, -22), CARD.basis * Vector3(-394, -154, 100), gate(LOCK_IN, LAG), gate_velocity(LOCK_IN))
		roll = 0.08 * (1.0 - cos(TAU * (time - 0.86) / (LOCK_IN - 0.86)))
	elif time <= LOCK_OUT:
		orbit_charge(time)
	elif time < LEVEL_OUT:
		# Match the position and tangent of the chase when we leave the duct.
		var follow := LEVEL_OUT - LAG
		var velocity := (sample(follow + 0.001) - sample(follow - 0.001)) / 0.002
		eye = segment(time, LOCK_OUT, LEVEL_OUT, gate(LOCK_OUT, LAG), gate_velocity(LOCK_OUT), sample(follow) + Vector3.UP * 10, velocity)
	else:
		var rise := smoothstep(1.78, 2.30, time)
		var preview := rise * (1.0 - smoothstep(2.44, 2.89, time))
		var delay := LAG + 0.107 * preview
		var height := 10 + 212 * preview
		eye = sample(time - delay) + Vector3.UP * height + Vector3.FORWARD * (133 * preview * rise)
		aim += Vector3.UP * 3.5 * smoothstep(LEVEL_OUT, 1.86, time)
		var forward := (lead - sample(time - 0.16)).normalized()
		var next := (sample(time + 0.14) - lead).normalized()
		roll = forward.cross(next).y * 0.36 * smoothstep(LEVEL_OUT, 1.89, time)
		fov -= 12.0 * preview
		if time >= 2.87 and time < 4.21:
			turn_over_memory()
		if time >= 4.21:
			leave_memory()
		if time >= LANE_START.x and time < 4.72:
			follow_memory(clock)
	fov += 15 * boost - 14 * smoothstep(1.22, 1.345, time) * (1.0 - smoothstep(PASS + LAG - 0.016, LOCK_OUT, time))
	pass


## Slide across each channel during the slow pass. The camera can move
## independently of the slowed light, which keeps each diffuser in sync.
func follow_memory(clock: float) -> void:
	for i in 3:
		var local := clock - lane_clock(i)
		var kick := EASE + LANE_HOLD[i]
		if local < 0 or local >= kick + SURGE + EASE:
			continue
		channel = i
		var release := smoothstep(kick, kick + EASE, local)
		bullet = smoothstep(0, EASE, local) - release
		boost = release - smoothstep(kick + SURGE, kick + SURGE + EASE, local)
		rate = 1.0 - (1.0 - LANE_RATE) * bullet + (LANE_EXIT - 1.0) * boost
		var u := clampf(local / (kick + EASE), 0, 1)
		var dolly := sin(PI * u) ** 2
		var arm := Vector3(-16, -7, -38)
		if i == 1:
			arm = Vector3(-17, -3, 1)
		elif i == 2:
			arm = Vector3(-14, 19, -24)
		eye = eye.lerp(lead + arm, dolly)
		aim = aim.lerp(lead + Vector3(0, 5, -2 if i == 1 else 2), dolly)
		roll = lerpf(roll, 0.18 * cos(PI * u) - 0.11, dolly)
		fov = lerpf(fov, 74.0 if i == 1 else 64.0, dolly)
		return
	pass


## Lift the camera on the outside of each hairpin before looking back down
## the next lane. At the crest there is a clear view of the lit diffusers.
func turn_over_memory() -> void:
	var first := time < 3.57
	var center := 3.27 if first else 3.88
	var t := clampf((time - center + 0.29) / 0.58, 0, 1)
	var turn := sin(PI * t)
	var angle := (smoothstep(0, 1, t) - 0.5) * PI * (1.0 if first else -1.0)
	var radius := 51 + 46 * turn * turn
	var arm := Vector3(cos(angle) * radius, 10 + 123 * turn * turn, sin(angle) * radius)
	var blend := smoothstep(2.87, 3.01, time) * (1.0 - smoothstep(4.11, 4.21, time))
	eye = eye.lerp(lead + arm, blend)
	roll = lerpf(roll, turn * (0.32 if first else -0.32), blend)
	fov += turn * 4.0
	pass


func leave_memory() -> void:
	var climb := smoothstep(4.21, 4.62, time)
	var land := smoothstep(4.76, DURATION, time)
	var angle := lerpf(-PI * 0.5, -3.42, smoothstep(4.30, 4.88, time))
	var radius := lerpf(53, 178, climb) - 124 * land
	var arm := Vector3(cos(angle) * radius, 10 + 186 * climb - 157.6 * land, sin(angle) * radius)
	eye = eye.lerp(lead + arm.lerp(Vector3(-54, 38.4, 15), land), climb)
	aim += Vector3(54, 1, -80) * climb * climb * (1.0 - land)
	aim.x += 9.9 * land
	roll = lerpf(roll, -0.13 * (1.0 - land), climb)
	fov = lerpf(76, 66, land)
	pass


func apply(camera: Camera3D, aspect: float) -> void:
	var focus := aim
	var origin := eye
	var portrait := 1.0 - smoothstep(0.52, 1.18, aspect)
	var opening := portrait * (1.0 - smoothstep(0.33, 0.90, time))
	var narrow := clampf(0.52 / aspect, 1.0, 1.8)
	if opening > 0.0:
		focus = focus.lerp(CARD * Vector3(42, 4, 0), opening * 0.84)
		origin += (eye - focus) * (opening * (1.98 * narrow - 1.0))
	# In a tall window, back out over the corner of the bank to frame the
	# entire length of all four DIMMs before the drop onto the copper pad.
	var reveal := portrait * smoothstep(4.24, 4.66, time) * (1.0 - smoothstep(4.94, DURATION, time))
	if reveal > 0.0:
		var frame := smoothstep(4.40, 4.69, time) * (1.0 - smoothstep(4.83, 5.13, time))
		var center := Vector3(pad.x + 49, 70, SLOT_Z + 38)
		origin += (eye - aim) * (reveal * (1.96 * narrow - 1.0))
		focus = focus.lerp(lead + Vector3.UP * 3.5, reveal * 0.50)
		focus = focus.lerp(center, frame * reveal)
	camera.position = axes * origin
	camera.basis = Basis.looking_at(axes * focus - camera.position, Vector3.UP) * Basis(Vector3.BACK, roll * axes.determinant())
	camera.fov = fov + opening * 10
	pass
