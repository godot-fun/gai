extends RefCounted

## The three rails bend around a common centre. One full turn places the
## nine rods 40 degrees apart. The extra radius keeps the *inner* deck
## clear even halfway through the turn, when the outer rail is widest.
const ANGLE := TAU / 9.0
const BASE := 3.38
const RADIUS := 1.0 / ANGLE + BASE
const UNROLL := 1.48
const INTRO := 2.88
## Wall time runs from the accepted event. Only the sculpture and light
## use the remapped time. Leave room for a second tool after the same
## quiet interval as before, even with a longer flight.
const WIND_UP := 2.40
const STILL_RATE := 0.006
const HOLD := 0.33
const IGNITION := WIND_UP + HOLD
const STILL_END := HOLD * STILL_RATE
const CREST := 2.95
const WAVE_START := 2.796
const TRANSIT := 3.25
const LOCK := 6.86
const RELEASE := 8.14
const CYCLE := 9.27
const REST := CYCLE - RELEASE
const READY := -1.38
const UNLATCH := 2.97
const FLAT := 4.39

## (elapsed seconds, seconds relative to the latch, playback rate).
## A cubic Hermite segment preserves both the pose and its velocity at
## every cut. The jaws rush in, time nearly stops on the first pressure
## front, then the two banks slow again as each dragon overtakes us.
const TIMING: Array[Vector3] = [
	Vector3(0.0, READY, 1.0), Vector3(0.53, -0.849, 0.74),
	Vector3(0.732, -0.77, 0.237), Vector3(1.12, -0.56, 0.553),
	Vector3(1.485, -0.394, 0.65),
	Vector3(1.815, -0.116, 0.48), Vector3(2.14, -0.017, 0.143),
	Vector3(WIND_UP - 0.09, -0.09 * STILL_RATE, STILL_RATE),
	Vector3(WIND_UP, 0.0, STILL_RATE), Vector3(IGNITION, STILL_END, STILL_RATE),
	Vector3(2.825, 0.0096, 0.159), Vector3(CREST, 0.036, 0.261),
	Vector3(3.12, 0.088, 0.331), Vector3(3.37, 0.21, 0.68),
	Vector3(4.21, 0.73, 0.84), Vector3(5.035, 1.19, 0.53),
	Vector3(5.47, 1.67, 1.71), Vector3(5.854, 2.18, 1.14), Vector3(6.314, 2.52, 0.54),
	Vector3(LOCK, UNLATCH, 1.37), Vector3(RELEASE, FLAT, 1.0)
]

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
var contact := READY
## On cancellation the mechanism coasts, but the lighting cannot run
## past a contact the user never saw.
var light_time := READY
## Hold the director's cue on interruption. Let the mechanism coast, but
## never ask the camera or either skull to start the next close pass.
var cue := READY
var shot_age := 0.0
var shot_weight := 1.0
var retreat := 0.0
var force := 0.0
var muted := false
var charge := 0.0
var compression := 0.0
var surge := 0.0
var dolly := 0.0
var front := 0.0
var jolt := 0.0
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
	retreat = 0.0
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
	retreat = 0.0
	force = 1.0
	arrange()
	pass


## Sample absolute time, including when a slow frame spans a timing key.
## Subtract the two samples to keep the rest of the scenery in phase.
func advance(delta: float, elapsed: float = -1.0) -> float:
	var before := contact
	age += delta
	if muted:
		var duration := delta if elapsed < 0.0 else elapsed
		retreat += duration
		force = maxf(0.0, force - duration * 4.6)
	arrange()
	return delta if opening else maxf(0.0, contact - before)


static func shot_time(seconds: float) -> float:
	if seconds <= 0.0:
		return READY
	# Vector3 timing keys have single-precision components. Pin the
	# metal contact exactly when a seek lands on the authored beat.
	if absf(seconds - WIND_UP) < 0.0000001:
		return 0.0
	if absf(seconds - IGNITION) < 0.0000001:
		return STILL_END
	if seconds >= RELEASE:
		return FLAT + (seconds - RELEASE)
	for i in range(1, TIMING.size()):
		var b := TIMING[i]
		if seconds > b.x:
			continue
		var a := TIMING[i - 1]
		var dt := b.x - a.x
		var u := (seconds - a.x) / dt
		var blend := u * u * (3.0 - 2.0 * u)
		return lerpf(a.y, b.y, blend) + dt * u * (1.0 - u) * (a.z * (1.0 - u) - b.z * u)
	return FLAT


func arrange() -> void:
	if opening:
		contact = READY
		fold = 1.0 - ease_arc((age - UNROLL) / (INTRO - UNROLL))
		rotation = -1.11 * (1.0 - ease_arc(age / 2.36)) + 0.16 * fold
		chase = 1.0 - smoothstep(1.33, 2.75, age)
		azimuth = -1.89 * (1.0 - smoothstep(0.0, 1.69, age))
	else:
		contact = shot_time(age)
		var travel := contact - READY
		# The long fan hesitates with a gap of 65 degrees. The closing
		# stroke is the part of the cycle nearest the slow-motion hold.
		var fan := 0.82 * ease_arc((travel - 0.065) / 1.12)
		var latch := 0.074 * ease_arc(1.0 + contact / 0.247)
		latch += 0.106 * ease_arc(1.0 + contact / 0.066)
		fold = (fan + latch) * (1.0 - ease_arc((contact - UNLATCH) / (FLAT - UNLATCH)))
		rotation = polarity * 0.83 * (2.0 * ease_arc((travel - 0.81) / 4.27) - 1.0) * smoothstep(0.49, 1.0, fold)
		chase = smoothstep(0.12, 0.88, travel) * (1.0 - smoothstep(3.30, FLAT, contact))
		azimuth = TAU * revolution((contact - 0.21) / 3.49)
	shot_weight = 1.0 - ease_arc(retreat / 0.46)
	if not muted:
		cue = contact
		shot_age = age
	if not muted or light_time > STILL_END:
		light_time = contact
	charge = smoothstep(-1.19, -0.096, light_time) * (1.0 - smoothstep(0.003, 0.113, light_time)) * force
	# Last inhalation, metal contact, pressure striking the camera.
	# Do not run a pressure pulse past a cancelled latch.
	compression = ease_arc((light_time + 0.07) / 0.056) * (1.0 - ease_arc((light_time - 0.002) / 0.021)) * force
	surge = ease_arc((light_time - 0.004) / 0.027) * (1.0 - ease_arc((light_time - 0.043) / 0.096)) * force
	flash = smoothstep(0.003, 0.018, light_time) * exp(-maxf(0.0, light_time - 0.032) * 8.16) * force
	# The wheel travels towards the eye while a spherical pressure front
	# overtakes it. No light or recoil can start on an interrupted hold.
	var fire := force if light_time > STILL_END else 0.0
	dolly = ease_arc((age - IGNITION) / 0.327) * (1.0 - ease_arc((age - 3.06) / 0.516)) * fire
	front = maxf(0.0, (age - WAVE_START) / (TRANSIT - WAVE_START)) if fire > 0.0 and age < 3.57 else 0.0
	var passage := maxf(age - TRANSIT + 0.103, 0.0)
	jolt = sin(36.0 * passage) * smoothstep(0.0, 0.091, passage) * exp(-5.54 * passage) * fire
	jolt *= 1.0 - smoothstep(0.56, 0.87, passage)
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
	return Vector4(charge, flash, clampf(light_time, READY, 2.0), force)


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
