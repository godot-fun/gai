extends RefCounted

## The three rails bend around a common centre. One full turn places the
## nine rods 40 degrees apart. The extra radius keeps the *inner* deck
## clear even halfway through the turn, when the outer rail is widest.
const ANGLE := TAU / 9.0
const BASE := 3.38
const RADIUS := 1.0 / ANGLE + BASE
const UNROLL := 1.48
const INTRO := 2.88
## Only the mechanism and light use remapped time. Streaming and tool
## feedback continue on the event clock during the hold.
const MATE := 2.36
const INSERT := MATE + 0.23
const SWING := INSERT + 0.188
const SEAL := SWING + 0.087
## The race indexes first. One sear releases all nine slides, then
## the camera recoils and clears the rim before the light drains away.
const WIND_UP := 3.60
const TRIP := WIND_UP - 0.158
const SETTLED := WIND_UP + 0.384
const DRAW_IN := WIND_UP + 0.257
## Relative poses on the slow clock. The hinge barrels must be coaxial
## before the pin can drop. The last turn traps it under the cam.
const MATED := -0.033
const PINNED := -0.012
const STILL_RATE := 0.0024
const HOLD := 0.75
const IGNITION := WIND_UP + HOLD
const PINPOINT := IGNITION - 0.046
const STILL_END := HOLD * STILL_RATE
const CREST := IGNITION + 0.22
const WAVE_START := IGNITION + 0.066
const TRANSIT := IGNITION + 0.52
const LOCK := IGNITION + 2.59
const RELEASE := LOCK + 1.28
const CYCLE := RELEASE + 1.13
const REST := CYCLE - RELEASE
const READY := -1.38
const UNLATCH := 2.97
const FLAT := 4.39

## (elapsed seconds, seconds relative to the latch, playback rate).
## A cubic Hermite segment preserves both the pose and its velocity at
## every cut. Ease into the latch and coast as the crown opens.
const TIMING: Array[Vector3] = [
	Vector3(0.0, READY, 1.0), Vector3(0.536, -0.855, 0.76),
	Vector3(1.037, -0.58, 0.46), Vector3(1.452, -0.38, 0.449),
	Vector3(1.726, -0.25, 0.523), Vector3(1.986, -0.114, 0.461),
	Vector3(2.12, -0.066, 0.262), Vector3(MATE, MATED, 0.117),
	Vector3(INSERT, PINNED, 0.049), Vector3(SWING, -0.007, 0.016), Vector3(SEAL, -0.0056, 0.015),
	Vector3(WIND_UP - 0.09, -0.09 * STILL_RATE, STILL_RATE),
	Vector3(WIND_UP, 0.0, STILL_RATE), Vector3(IGNITION, STILL_END, STILL_RATE),
	Vector3(IGNITION + 0.061, 0.0081, 0.159), Vector3(CREST, 0.036, 0.261),
	Vector3(IGNITION + 0.39, 0.088, 0.331), Vector3(TRANSIT + 0.12, 0.21, 0.68),
	Vector3(IGNITION + 1.35, 1.04, 1.49), Vector3(IGNITION + 2.0, 2.10, 1.59),
	Vector3(LOCK, UNLATCH, 1.14), Vector3(RELEASE, FLAT, 1.0)
]

var age := 0.0
var opening := true
## Alternate the direction of rotation only on an accepted turn.
var polarity := 1.0
var fold := 1.0
var rotation := 0.0
## Signed time from the final locking detent. A wheel already present
## at the opening must never play the impact.
var contact := READY
## On cancellation the mechanism coasts, but the lighting cannot run
## past a contact the user never saw.
var light_time := READY
## Hold the framing cue on interruption while the mechanism coasts.
var cue := READY
var shot_age := 0.0
var shot_weight := 1.0
var retreat := 0.0
var force := 0.0
var muted := false
var charge := 0.0
var compression := 0.0
var axial := 0.0
var lock_age := -WIND_UP
var collapse := 0.0
var burst := 0.0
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
	else:
		contact = shot_time(age)
		var travel := contact - READY
		# Fan, take up the slack on the outer ring, then engage the hinge.
		# The last fraction travels into a hard stop before the pin drops.
		var fan := 0.82 * ease_arc((travel - 0.065) / 1.12)
		var latch := 0.109 * ease_arc((contact + 0.253) / 0.156)
		latch += 0.071 * ease_arc((contact + 0.104) / (MATED + 0.104))
		var unroll := ease_arc((contact - UNLATCH) / (FLAT - UNLATCH))
		fold = (1.0 if contact >= MATED else fan + latch) * (1.0 - unroll)
		var bank := -0.618 * smoothstep(0.45, 0.81, fold) * (1.0 - ease_arc((contact + 0.404) / 0.358))
		var turn := 0.86 * ease_arc((contact - STILL_END) / 3.46) * smoothstep(0.49, 1.0, fold)
		rotation = polarity * (bank + turn)
	shot_weight = 1.0 - ease_arc(retreat / 0.46)
	if not muted:
		cue = contact
		# The metered stroke and the light must cross zero on the same
		# sample as shot_time, including after hundreds of small steps.
		shot_age = age
		if contact == 0.0:
			shot_age = WIND_UP
		elif contact == STILL_END:
			shot_age = IGNITION
	if not muted or light_time > STILL_END:
		light_time = contact
	charge = smoothstep(-1.19, -0.096, light_time) * (1.0 - smoothstep(0.003, 0.113, light_time)) * force
	# Last inhalation, metal contact, pressure striking the camera.
	# Do not run a pressure pulse past a cancelled latch.
	compression = ease_arc((light_time + 0.07) / 0.056) * (1.0 - ease_arc((light_time - 0.002) / 0.021)) * force
	# Settle square to the audience at the final stop. The first
	# motion after the hold is the perspective change of the dolly.
	axial = ease_arc((shot_age - SEAL) / (TRIP - SEAL)) * (1.0 - ease_arc((light_time - STILL_END) / 0.026)) * force
	# The stops, returning light and the first burst use the shutter
	# clock. On rollback this clock freezes and only the exposure falls.
	var beat := 0.0 if opening else shot_age
	lock_age = HOLD if beat == IGNITION else beat - WIND_UP
	var intake := clampf((beat - DRAW_IN) / (PINPOINT - DRAW_IN), 0.0, 1.0)
	collapse = intake * intake * (1.61 - 0.61 * intake)
	var fired := lock_age - HOLD
	burst = smoothstep(0.0, 0.026, fired) * (1.0 - smoothstep(0.028, 0.173, fired)) * force
	surge = ease_arc((light_time - 0.004) / 0.027) * (1.0 - ease_arc((light_time - 0.043) / 0.096)) * force
	flash = smoothstep(0.003, 0.018, light_time) * exp(-maxf(0.0, light_time - 0.032) * 8.16) * force
	# The wheel travels towards the eye while a spherical pressure front
	# overtakes it. No light or recoil can start on an interrupted hold.
	var fire := force if light_time > STILL_END else 0.0
	dolly = ease_arc((age - IGNITION) / 0.327) * (1.0 - ease_arc((age - IGNITION - 0.33) / 0.516)) * fire
	front = maxf(0.0, (age - WAVE_START) / (TRANSIT - WAVE_START)) if fire > 0.0 and age < TRANSIT + 0.32 else 0.0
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


## The same presentation sample drives the metal, sparks and optics.
## Seconds since contact, inward travel, seconds since ignition, flash.
func impact() -> Vector4:
	return Vector4(lock_age, collapse, lock_age - HOLD, burst)


func light() -> Vector4:
	return Vector4(charge, flash, clampf(light_time, READY, 2.0), force)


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
