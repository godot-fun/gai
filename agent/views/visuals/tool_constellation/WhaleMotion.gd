extends RefCounted

## Independent swimming and stroke clocks make gliding possible while the orbit
## continues. All times are advanced by the preview/game clock, including pauses.
const SPEED := 0.328
const ECLIPSE_PERIOD := TAU * 2.0 / SPEED
const ECLIPSE_TIME := 13.08

var clock := 0.0
var stroke := 0.0
var idle := 0.0
var seed_angle := 0.0
var interest := Vector3.ZERO
var surge := 0.0
var bank := 0.0
var eclipse := 0.0
var release := 0.0
var heading := Vector3.ZERO
var last_roll := 0.0
var lift := 0.0


func reset(session_id: int) -> void:
	clock = 0.0
	stroke = 0.0
	idle = 0.0
	seed_angle = fposmod(float(session_id % 997) * 2.39996, TAU)
	interest = Vector3.ZERO
	surge = 0.0
	bank = 0.0
	eclipse = 0.0
	release = 0.0
	heading = Vector3.ZERO
	last_roll = 0.0
	lift = 0.0
	pass


func advance(delta: float, cue: Vector3, kick: float, returning: float, completion: float) -> void:
	idle = 0.0 if kick > 0.15 or returning > 0.25 else idle + delta
	var rest := smoothstep(4.0, 11.0, idle)
	var response := 1.0 - exp(-delta * 3.6)
	surge = lerpf(surge, maxf(kick, returning * 0.62), response)
	interest = interest.lerp(cue * kick, response)
	var current := sin(clock * 0.77 + seed_angle)
	clock += delta * (0.978 + current * 0.104 + surge * 0.18 - 0.34 * rest)
	stroke += delta * (0.91 + 0.14 * current + surge * 0.55 - 0.52 * rest)
	var phase := crossing_phase(clock)
	var passage := 1.0 - smoothstep(0.82, 1.84, absf(phase))
	bank = 0.14 + 0.32 * sin(stroke * 0.89) + 0.19 * sin(clock * 0.51 + seed_angle) + interest.x * 0.47
	bank = lerpf(bank, -0.27 + 0.18 * phase, passage)
	# A successful return occasionally lifts the swimmer into a slow roll.
	if returning >= 0.98 and clock - last_roll > 17.8 and absf(phase) > 4.9 and completion <= 0.0:
		last_roll = clock
	if last_roll > 0.0:
		var arc := smoothstep(0.0, 3.22, clock - last_roll)
		bank += TAU * arc
		lift = 0.105 * sin(PI * arc)
	eclipse = passage * (1.0 - smoothstep(0.06, 0.42, completion))
	release = smoothstep(0.79, 1.01, phase) * (1.0 - smoothstep(1.01, 1.55, phase)) * (1.0 - completion)
	pass


## Turn toward the path tangent with finite angular speed even when the whale
## changes direction during the return. Evaluate only once per animation step.
func steer(delta: float, end_phase: float, end_speed: float, view: Basis) -> void:
	var dt := 0.15
	var tangent := sample(clock + dt, end_phase + dt * end_speed, view) - sample(clock - dt, end_phase - dt * end_speed, view)
	if tangent.length_squared() < 0.0000001:
		return
	var target := tangent.normalized()
	if heading.is_zero_approx() or clock < 0.56:
		heading = target
		return
	var angle := heading.angle_to(target)
	var weight := minf(1.0 - exp(-delta * 9.0), delta * 2.34 / maxf(0.001, angle))
	heading = heading.slerp(target, weight).normalized()
	pass


static func crossing_phase(t: float) -> float:
	return wrapf(t - ECLIPSE_TIME, -0.5 * ECLIPSE_PERIOD, 0.5 * ECLIPSE_PERIOD)


static func orbit(t: float, end_phase: float) -> Vector3:
	var birth := smoothstep(0.12, 2.05, t)
	var dive := smoothstep(0.04, 0.72, end_phase)
	var a := 2.74 - t * SPEED + 0.92 * (1.0 - birth) - 1.18 * dive
	var point := Vector3(0.655 * cos(a), 0.363 * sin(a) - 0.035 * cos(a), 0.77 * sin(a))
	return point * birth * (1.0 - dive)


## The swimmer turns into the light on alternate laps. Bank into the camera's
## foreground for the transit, then rejoin the world orbit with zero blend speed.
func sample(t: float, end_phase: float, view: Basis) -> Vector3:
	var phase := crossing_phase(t)
	var blend := 1.0 - smoothstep(1.27, 4.75, absf(phase))
	var point := view * orbit(t, end_phase)
	var drift := Vector3(0.032 * sin(0.74*t), 0.043 * sin(1.08*t+seed_angle) - lift, 0.055 * sin(0.42*t))
	var strength := smoothstep(0.5, 2.4, t) * (1.0 - smoothstep(0.04, 0.72, end_phase))
	point += (drift + interest * 0.13) * strength
	var transit := Vector3(-0.57 * sin(0.42 * phase), 0.026 * sin(phase * 0.8), 0.91 + 0.08 * cos(1.4 * phase))
	return point.lerp(transit * strength, blend)
