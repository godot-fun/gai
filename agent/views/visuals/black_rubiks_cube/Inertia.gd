extends RefCounted

## A damped mounting driven by the actual acceleration of a smoothstep
## speed ramp. Evaluate in units of one ramp, independent of frame rate.
## A single sample can also be used for the inspector, slow motion or a seek.
const DECAY := 3.92
const FREQUENCY := 5.10
const STIFFNESS := DECAY * DECAY + FREQUENCY * FREQUENCY


## Solve x'' + 2d x' + k x = k * 4t(1-t) during the ramp. Its particular
## solution is quadratic. Subtract the free response to start at rest,
## then carry the displacement and velocity at t=1 into free motion.
static func ramp(t: float) -> float:
	if t <= 0.0 or t >= 5.0:
		return 0.0
	const A := -4.0
	const B := 4.0 - 4.0 * DECAY * A / STIFFNESS
	const C := -(2.0 * A + 2.0 * DECAY * B) / STIFFNESS
	const S := (B + DECAY * C) / FREQUENCY
	var u := minf(t, 1.0)
	var cs := cos(FREQUENCY * u)
	var sn := sin(FREQUENCY * u)
	var decay := exp(-DECAY * u)
	var correction := C * cs + S * sn
	var displacement := (A * u + B) * u + C - decay * correction
	if t <= 1.0:
		return displacement
	var velocity := 2.0 * A + B + decay * (DECAY * correction - FREQUENCY * (S * cs - C * sn))
	var tail := t - 1.0
	var sine := (velocity + DECAY * displacement) / FREQUENCY
	return exp(-DECAY * tail) * (displacement * cos(FREQUENCY * tail) + sine * sin(FREQUENCY * tail))


## The brake applies the opposite torque to the same bearing.
static func drive(t: float, start: float, stop: float, ramp_time: float) -> float:
	return ramp((t - start) / ramp_time) - ramp(1.0 + (t - stop) / ramp_time)


## One short, damped impulse at a hard stop. The raised tail ensures
## a motionless seat even when sampling exactly at the next phase.
static func impact(t: float) -> float:
	if t <= 0.0 or t >= 1.0:
		return 0.0
	return 1.73 * exp(-4.84 * t) * sin(11.86 * t) * (1.0 - smoothstep(0.62, 1.0, t))


## Return from a preloaded detent at rest. Only the first, shallow
## undershoot survives before the locating fork takes up the play.
static func detent(t: float) -> float:
	if t <= 0.0:
		return 1.0
	if t >= 1.0:
		return 0.0
	const RATE := 5.35
	const OMEGA := 5.78
	var response := cos(OMEGA * t) + (RATE / OMEGA) * sin(OMEGA * t)
	return exp(-RATE * t) * response * (1.0 - smoothstep(0.72, 1.0, t))


## Dissipate the carriage's outward velocity before reversing it. The
## integral of the braking curve is half its duration, which bounds the
## overrun even when interrupted immediately before the clutch engages.
static func retract(time: float, duration: float, reach: float, speed: float, limit: float) -> float:
	if time >= duration:
		return 0.0
	const RAMP := 0.127
	var drift := 0.0
	if speed != 0.0:
		var outgoing := speed > 0.0
		var room := maxf(0.0, limit - reach) if outgoing else reach
		var coast := minf(0.103 if outgoing else RAMP * duration, 2.0 * room / absf(speed))
		reach = clampf(reach + 0.5 * speed * coast, 0.0, limit)
		if time < coast:
			var left := 1.0 - time / coast
			drift = -speed * coast * left * left * left * (1.0 - 0.5 * left)
			if outgoing:
				return reach + drift
		if outgoing:
			time -= coast
			duration -= coast
	# A closing carriage hands off its existing speed during the first
	# ramp. Both terms decrease monotonically, even near the end stop.
	var t := time / duration
	var u := minf(t, 1.0 - t) / RAMP
	var travel := RAMP * (u * u * u * (1.0 - 0.5 * u) if u < 1.0 else u - 0.5) / (1.0 - RAMP)
	return reach * (1.0 - travel if t < 0.5 else travel) + drift
