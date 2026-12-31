extends RefCounted

## The three rails bend around a common centre. One full turn places the
## nine rods 40 degrees apart. The extra radius keeps the *inner* deck
## clear even halfway through the turn, when the outer rail is widest.
const ANGLE := TAU / 9.0
const BASE := 3.38
const RADIUS := 1.0 / ANGLE + BASE
const UNROLL := 1.48
const INTRO := 2.88
const WIND_UP := 1.38
const LOCK := 4.35
const RELEASE := 5.77
const REST := 3.5

var age := 0.0
var opening := true
## Only an accepted turn exchanges the two dragons' roles.
var polarity := 1.0
var departure := 1.0
var fold := 1.0
var rotation := 0.0
var chase := 1.0
var azimuth := 0.0
## Signed time from first metal-to-metal contact. A wheel already present
## at the opening must never play the impact.
var contact := -WIND_UP
## On cancellation the mechanism coasts, but the lighting cannot run
## past a contact the user never saw.
var light_time := -WIND_UP
var force := 0.0
var muted := false
var charge := 0.0
var flash := 0.0
var recoil := 0.0
var draw := 0.0
var release := 0.0
var bend := Vector4.ZERO
var center := Vector3.ZERO


## A quiet interval keeps overlapping tool calls and streaming carries
## from continually rewinding the same transition.
func start() -> void:
	age = 0.0
	opening = true
	departure = 1.0
	polarity = 1.0
	muted = false
	force = 0.0
	arrange()
	pass


func summon() -> void:
	if age < (INTRO + 1.45 if opening else RELEASE + REST):
		return
	age = 0.0
	departure = polarity
	polarity = 1.0 if opening else -polarity
	opening = false
	muted = false
	force = 1.0
	arrange()
	pass


func advance(delta: float, elapsed: float = -1.0) -> void:
	age += delta
	if muted:
		force = maxf(0.0, force - (delta if elapsed < 0.0 else elapsed) * 4.6)
	arrange()
	pass


func arrange() -> void:
	if opening:
		contact = -WIND_UP
		fold = 1.0 - ease_arc((age - UNROLL) / (INTRO - UNROLL))
		rotation = -1.11 * (1.0 - ease_arc(age / 2.36)) + 0.16 * fold
		chase = 1.0 - smoothstep(1.33, 2.75, age)
		azimuth = -1.89 * (1.0 - smoothstep(0.0, 1.69, age))
	else:
		contact = age - WIND_UP
		# The long fan hesitates with a gap of 65 degrees. Close the last
		# two leaves in a quarter second, then let the bearings take the load.
		var fan := 0.82 * ease_arc((age - 0.065) / 1.12)
		var latch := 0.18 * ease_arc(1.0 + contact / 0.247)
		fold = (fan + latch) * (1.0 - ease_arc((age - LOCK) / (RELEASE - LOCK)))
		rotation = polarity * 0.83 * (2.0 * ease_arc((age - 0.81) / 4.27) - 1.0) * smoothstep(0.49, 1.0, fold)
		chase = smoothstep(0.12, 0.88, age) * (1.0 - smoothstep(4.68, RELEASE, age))
		azimuth = TAU * revolution((contact - 0.21) / 3.49)
	if not muted or light_time >= 0.0:
		light_time = contact
	charge = smoothstep(-1.19, -0.096, light_time) * (1.0 - smoothstep(-0.014, 0.11, light_time)) * force
	flash = smoothstep(-0.038, 0.018, light_time) * exp(-maxf(0.0, light_time - 0.032) * 7.5) * force
	recoil = smoothstep(0.012, 0.188, light_time) * (1.0 - smoothstep(0.188, 0.66, light_time)) * force
	# A small wind backwards gives the springs room to overshoot. The
	# impulse is evaluated in seconds even when a frame skips the latch.
	draw = smoothstep(-1.33, -0.75, light_time) * (1.0 - smoothstep(-0.75, -0.15, light_time)) * force
	var delay := maxf(0.0, light_time - 0.014)
	release = sin(delay * 23.0) * smoothstep(0.0, 0.067, delay) * exp(-delay * 6.6) * force
	bend = curvature(fold)
	center = Vector3(0.0, bend.y - bend.z, 0.0)
	pass


func light() -> Vector4:
	return Vector4(charge, flash, clampf(light_time, -WIND_UP, 2.0), force)


## The two swoops are separated by a glide on the far side of the dial.
## All three terms are monotone, so a skipped frame cannot reverse flight.
static func revolution(t: float) -> float:
	var coast := smoothstep(0.0, 1.0, t)
	return 0.42 * coast + 0.31 * smoothstep(0.0, 0.392, t) + 0.27 * smoothstep(0.48, 1.0, t)


static func ease_arc(t: float) -> float:
	var u := clampf(t, 0.0, 1.0)
	return clampf(u * u * u * (10.0 + u * (6.0 * u - 15.0)), 0.0, 1.0)


## Vector shared with the rail shader: radians per rod, radius, rise, fold.
## The rise centres the fan as its two free ends sweep upwards.
static func curvature(amount: float) -> Vector4:
	if amount < 0.00001:
		return Vector4.ZERO
	var angle := amount * ANGLE
	var radius := 1.0 / angle + BASE
	var edge := cos(PI * amount)
	var rise := 0.5 * (radius * (1.0 - edge) + 3.14 * (sqrt(edge * edge + 0.28) - sqrt(1.28)))
	return Vector4(angle, radius, rise, amount)


## The local Y axis is always parallel to the spindle. Use the half-angle
## identity to avoid subtracting two large radii near the flat state.
func spindle(x: float) -> Transform3D:
	if bend.x == 0.0:
		return Transform3D(Basis.IDENTITY, Vector3(x, 0.0, 0.0))
	var angle := x * bend.x
	var half_sine := sin(0.5 * angle)
	var socket := Vector3(bend.y * sin(angle), 2.0 * bend.y * half_sine * half_sine - bend.z, 0.0)
	return Transform3D(Basis(Vector3.BACK, angle), socket)


func point(flat: Vector3) -> Vector3:
	if bend.x == 0.0:
		return flat
	return spindle(flat.x) * Vector3(0.0, flat.y, flat.z)
