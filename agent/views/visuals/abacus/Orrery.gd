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
var fold := 1.0
var rotation := 0.0
var chase := 1.0
var azimuth := 0.0
var bend := Vector4.ZERO
var center := Vector3.ZERO


## A quiet interval keeps overlapping tool calls and streaming carries
## from continually rewinding the same transition.
func start() -> void:
	age = 0.0
	opening = true
	arrange()
	pass


func summon() -> void:
	if age < (INTRO + 1.45 if opening else RELEASE + REST):
		return
	age = 0.0
	opening = false
	arrange()
	pass


func advance(delta: float) -> void:
	age += delta
	arrange()
	pass


func arrange() -> void:
	if opening:
		fold = 1.0 - ease_arc((age - UNROLL) / (INTRO - UNROLL))
		rotation = -1.11 * (1.0 - ease_arc(age / 2.36)) + 0.16 * fold
		chase = 1.0 - smoothstep(1.33, 2.75, age)
		azimuth = -1.89 * (1.0 - smoothstep(0.0, 1.69, age))
	else:
		fold = ease_arc(age / WIND_UP) * (1.0 - ease_arc((age - LOCK) / (RELEASE - LOCK)))
		rotation = 0.83 * (2.0 * ease_arc((age - 0.67) / 4.4) - 1.0) * smoothstep(0.53, 1.0, fold)
		chase = smoothstep(0.08, 1.09, age) * (1.0 - smoothstep(4.68, RELEASE, age))
		azimuth = TAU * revolution((age - 0.86) / 4.08)
	bend = curvature(fold)
	center = Vector3(0.0, bend.y - bend.z, 0.0)
	pass


## One turn at constant speed with short acceleration and braking ramps.
static func revolution(t: float) -> float:
	const RAMP := 0.173
	var u := clampf(t, 0.0, 1.0)
	if u < RAMP:
		return 0.5 * u * u / (RAMP * (1.0 - RAMP))
	if u > 1.0 - RAMP:
		return 1.0 - 0.5 * (1.0 - u) * (1.0 - u) / (RAMP * (1.0 - RAMP))
	return (u - 0.5 * RAMP) / (1.0 - RAMP)


static func ease_arc(t: float) -> float:
	var u := clampf(t, 0.0, 1.0)
	return u * u * u * (10.0 + u * (6.0 * u - 15.0))


## Vector shared with the rail shader: radians per rod, radius, rise, fold.
## The rise centres the fan as its two free ends sweep upwards.
static func curvature(amount: float) -> Vector4:
	if amount < 0.00001:
		return Vector4.ZERO
	var angle := amount * ANGLE
	var radius := 1.0 / angle + BASE
	var edge := cos(PI * amount)
	var rise := 0.5 * (radius * (1.0 - edge) + 3.14 * (sqrt(edge * edge + 0.01) - sqrt(1.01)))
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
