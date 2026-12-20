extends RefCounted

## One clock drives the last pass, the iris, both shock fronts and the readout.
## Sample it in seconds so skipped frames cannot queue or repeat an explosion.
const SWEEP_SECONDS := 0.86
const BURST_TIME := 1.16
# Arrival is measured from ignition. The receiver locks when the two
# counter-propagating highlights have reached its far electrode.
const READOUT_TIME := 0.60
const FLIGHT_SECONDS := 0.38
const LOCK_DELAY := 0.16
const SCAN_SECONDS := 0.32
const TICK_RISE := 0.045
const LOCK_TIME := BURST_TIME + READOUT_TIME + LOCK_DELAY
# Preserve the probability field and ruler timing as the echo continues.
const FIELD_SECONDS := BURST_TIME + READOUT_TIME + 0.82
# Receiving electrode to iris, two half-circles around the label, then the bus.
const RETURN_TO_IRIS := 0.22
const IRIS_SECONDS := 0.16
const BUS_START := RETURN_TO_IRIS + IRIS_SECONDS
const BUS_SECONDS := 0.58
const BUS_END := BUS_START + BUS_SECONDS
const ECHO_END := BUS_END + 0.22
const ARRIVAL := LOCK_TIME + BUS_END
const FOCUS_DELAY := 0.34
# The parent fade starts only after the ring has resolved into a point.
const DURATION := ARRIVAL + FOCUS_DELAY + 0.12
const FADE_SECONDS := 0.78
const END_TIME := DURATION + FADE_SECONDS

var seconds := 0.0
var field_progress := 0.0
var age := -BURST_TIME
var charge := 0.0
var pinch := 0.0
var flash := 0.0
var settle := 0.0
var release := 0.0
var fronts := Vector4.ZERO
var contact_age := -BURST_TIME - READOUT_TIME
var lock_age := contact_age - LOCK_DELAY
var capture := 0.0
var reveal := 0.0
var afterglow := 0.0
var reflection := 0.0
var reflection_gain := 0.0
var iris_pass := 0.0
var bus_phase := 0.0
var quiet := 0.0
var motion_time := 0.0
var arrival_age := -ARRIVAL
var contraction := 0.0
var glimmer := 0.0
var instrument_alpha := 1.0
var glass_alpha := 1.0
var caption_alpha := 1.0


func sample(time: float) -> void:
	seconds = clampf(time, 0.0, END_TIME)
	field_progress = minf(seconds / FIELD_SECONDS, 1.0)
	age = seconds - BURST_TIME
	charge = smoothstep(0.42, 1.03, seconds) * (1.0 - smoothstep(-0.035, 0.14, age))
	pinch = smoothstep(-0.31, -0.04, age) * (1.0 - smoothstep(0.0, 0.085, age))
	# Quick ignition, then a much longer exposure falloff.
	flash = smoothstep(0.0, 0.036, age) * exp(-maxf(0.0, age - 0.036) * 9.0) * (1.0 - smoothstep(0.34, 0.62, age))
	contact_age = age - READOUT_TIME
	lock_age = contact_age - LOCK_DELAY
	# Start gently, but keep a nonzero velocity at the receiving electrode.
	var flight := clampf(1.0 + contact_age / FLIGHT_SECONDS, 0.0, 1.0)
	release = flight * flight * (2.0 - flight)
	capture = smoothstep(0.0, LOCK_DELAY, contact_age)
	reveal = smoothstep(0.0, 0.10, lock_age)
	settle = smoothstep(-0.095, 0.36, contact_age)
	afterglow = smoothstep(0.0, 0.042, contact_age) * exp(-maxf(0.0, contact_age - 0.042) * 2.9)
	afterglow *= 1.0 - smoothstep(0.55, 0.78, contact_age)
	# The last glint decelerates on the glass, splits at the iris and
	# regains speed as the two rays recombine on its left edge.
	reflection = smoothstep(0.0, RETURN_TO_IRIS, lock_age)
	iris_pass = clampf((lock_age - RETURN_TO_IRIS) / IRIS_SECONDS, 0.0, 1.0)
	bus_phase = maxf(0.0, (lock_age - BUS_START) / BUS_SECONDS)
	reflection_gain = smoothstep(0.0, 0.04, lock_age) * (1.0 - smoothstep(BUS_START + 0.06, BUS_END + 0.04, lock_age))
	# Integrate the braking curve analytically. The dial, belt and interior
	# currents come to rest together without a jump, even after a frame skip.
	var brake := minf(bus_phase, 1.0)
	quiet = smoothstep(0.0, 1.0, brake)
	motion_time = minf(seconds, LOCK_TIME + BUS_END) - BUS_SECONDS * brake * brake * brake * (1.0 - brake * 0.5)
	sample_afterglow()
	# Each pair holds a radius in dial units and a brightness. The echo
	# leaves the shell later and loses energy before reaching the first rim.
	var lead := clampf((age - 0.012) / 0.81, 0.0, 1.0)
	var echo := clampf((age - 0.158) / 0.76, 0.0, 1.0)
	fronts.x = 0.20 + 2.57 * lead * (2.0 - lead)
	fronts.y = smoothstep(0.0, 0.068, lead) * (1.0 - smoothstep(0.15, 1.0, lead))
	fronts.z = 0.46 + 1.86 * echo * (2.0 - echo)
	fronts.w = smoothstep(0.0, 0.12, echo) * (1.0 - smoothstep(0.12, 1.0, echo))
	pass


## The incoming pin hands its light to the rim. Let the rim accelerate
## inward before the point takes over, then extinguish the layers in order.
func sample_afterglow() -> void:
	arrival_age = seconds - ARRIVAL
	var t := clampf(arrival_age / FOCUS_DELAY, 0.0, 1.0)
	contraction = t * t * (1.0 + 0.38 * (1.0 - t))
	var since_focus := arrival_age - FOCUS_DELAY
	glimmer = smoothstep(-0.067, 0.018, since_focus) * exp(-maxf(0.0, since_focus - 0.018) * 0.94)
	glimmer *= 1.0 - smoothstep(0.62, 0.89, since_focus)
	instrument_alpha = 1.0 - smoothstep(0.015, 0.51, arrival_age)
	glass_alpha = 1.0 - smoothstep(0.085, 0.79, arrival_age)
	caption_alpha = 1.0 - smoothstep(0.275, 0.87, arrival_age)
	pass


## Invert return_x on the bus. A longer register covers the last radius faster.
static func rim_lead(radius: float, run: float) -> float:
	return BUS_SECONDS * acos(1.0 - 2.0 * clampf(radius / maxf(1.0, run), 0.0, 1.0)) / PI


## The same screen-space position drives the receiver, lens and input.
## A half cosine projects the path around the aperture onto the horizontal.
func return_x(source: float, hub: float, aperture: float, left: float) -> float:
	if lock_age < RETURN_TO_IRIS:
		return lerpf(source, hub + aperture, reflection)
	if lock_age < BUS_START:
		return hub + aperture * cos(PI * iris_pass)
	var distance := 0.5 + 0.5 * cos(PI * minf(bus_phase, 1.0))
	return lerpf(left, hub - aperture, distance)


## The probability ruler answers the lock with a pair of outward sweeps.
## A narrow leading edge leaves a longer trail on the illuminated ticks.
func tick_response(distance: float) -> float:
	var local_age := lock_age - SCAN_SECONDS * distance
	return smoothstep(0.0, TICK_RISE, local_age) * (1.0 - smoothstep(TICK_RISE, 0.24, local_age))
