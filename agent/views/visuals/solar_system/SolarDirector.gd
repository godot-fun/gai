extends RefCounted

## Camera choreography for the living orrery. All shot positions are relative to a
## moving planet. No scene transforms or simulation clocks are saved or restored.
enum Shot { WIDE, APPROACH, TRACK, RETURN }

const EARTH := 2
const JUPITER := 4
const SATURN := 5
const SUBJECTS := [EARTH, JUPITER, SATURN]
const OPENING := 3.25
const APPROACH := 3.25
const DWELL := 4.5
const RETURN := 3.2
const INTERVAL := 3.65
const CONCURRENT_RETURN := 1.9
const END_RETURN := 1.24

var shot := Shot.WIDE
var subject := -1
var next_subject := 0
var remaining := OPENING
var age := 0.0
var weight := 0.0
var velocity := 0.0
var isolation := 0.0
var return_time := 0.0
var return_duration := 0.0
var return_weight := 0.0
var return_tangent := 0.0
var side := 0.0
var bearing := 0.0
var drift := Vector2.ZERO


func start() -> void:
	next_subject = 0
	if shot != Shot.WIDE:
		request_wide(END_RETURN)
	else:
		remaining = OPENING
	pass


## A short pull-out can interrupt a push-in or an existing pull-out. Match the incoming
## velocity with a cubic Hermite tangent. The maximum of t(1-t)^2 precedes the
## midpoint, so a control point may exceed one even when the curve itself never does.
func request_wide(seconds: float) -> void:
	if shot == Shot.WIDE or (shot == Shot.RETURN and return_duration - return_time <= seconds):
		return
	shot = Shot.RETURN
	return_time = 0.0
	return_duration = maxf(0.38, seconds * sqrt(weight))
	return_weight = weight
	var limit := sqrt(12.0 * weight * maxf(0.0, 1.0 - weight))
	return_tangent = clampf(velocity * return_duration, -3.0 * weight, limit)
	pass


func advance(delta: float, concurrent: bool, ending: bool) -> void:
	if ending or concurrent:
		request_wide(END_RETURN if ending else CONCURRENT_RETURN)
	if shot == Shot.WIDE:
		if ending or concurrent:
			return
		remaining -= delta
		if remaining > 0.0:
			return
		delta = -remaining
		shot = Shot.APPROACH
		subject = SUBJECTS[next_subject]
		side = 0.0
		age = 0.0
	age += delta
	if shot == Shot.APPROACH:
		var t := minf(1.0, age / APPROACH)
		weight = smoothstep(0.0, 1.0, t)
		velocity = 6.0 * t * (1.0 - t) / APPROACH
		if t >= 1.0:
			shot = Shot.TRACK
			next_subject = (next_subject + 1) % SUBJECTS.size()
	if shot == Shot.TRACK and age >= APPROACH + DWELL:
		delta = age - APPROACH - DWELL
		request_wide(RETURN)
	if shot == Shot.RETURN:
		return_time += delta
		var t := minf(1.0, return_time / return_duration)
		weight = (1.0 - t) * (1.0 - t) * (return_weight * (1.0 + 2.0 * t) + return_tangent * t)
		velocity = (1.0 - t) * (return_tangent * (1.0 - 3.0 * t) - 6.0 * return_weight * t) / return_duration
		if t >= 1.0:
			remaining = INTERVAL - (return_time - return_duration)
			shot = Shot.WIDE
			subject = -1
			weight = 0.0
			velocity = 0.0
	isolation = smoothstep(0.13, 0.71, weight)
	pass


## Pick the nearer of two views of the terminator once per shot. A positive elevation
## relative to the planet's equator keeps Saturn's rings open even at an equinox.
func portrait_basis(center: Vector3, axis: Vector3, wide: Basis, progress: float, portrait: float) -> Basis:
	var toward := (-center).slide(axis).normalized()
	var phase := 1.52 if subject == EARTH else 1.20
	var elevation := 0.31
	var bank := 0.24
	if subject == JUPITER:
		elevation = 0.23
		bank = -0.11
	elif subject == SATURN:
		elevation = 0.25 + 0.43 * progress
		bank = -0.41
	if side == 0.0:
		# Allow for the planet's motion during the approach.
		var lead := toward.rotated(axis, 0.67 if subject == EARTH else 0.32)
		side = 1.0 if lead.rotated(axis, phase).dot(wide.z) > lead.rotated(axis, -phase).dot(wide.z) else -1.0
		bearing = 0.0
	phase += (0.5 - progress) * 0.74
	var entry := wide.z.slide(axis).normalized()
	var target := entry.signed_angle_to(toward.rotated(axis, phase * side), axis)
	# Unwrap across the back meridian. Softly bound the arc in the equatorial plane
	# so the departure cannot whirl halfway around a fast-moving planet.
	bearing += angle_difference(bearing, target)
	var equator := entry.rotated(axis, bounded_arc())
	var direction := equator * cos(elevation) + axis * sin(elevation)
	var roll := lerpf(bank, -0.68, portrait) + 0.13 * (progress - 0.5)
	return Basis.looking_at(-direction, axis) * Basis(Vector3.BACK, roll)


func bounded_arc() -> float:
	return 1.58 * tanh(bearing / 1.58)


## Screen-space diameter limits include the outer moon or the ring rim. The short axis
## limits the framing in a narrow chat panel, with extra room for a diagonal composition.
func frame_diameter(aspect: float, progress: float) -> float:
	var landscape := smoothstep(0.72, 1.28, aspect)
	match subject:
		JUPITER:
			return minf(0.48 + progress * 0.08, lerpf(0.352, 0.294, landscape) * aspect)
		SATURN:
			return minf(0.36 + progress * 0.11, lerpf(0.366, 0.35, landscape) * aspect)
	return minf(0.56 + progress * 0.15, lerpf(0.45, 0.39, landscape) * aspect)


## Transport the optical axis through the subject and interpolate its apparent diameter
## in log space. The actual dolly and the focal length can then move at different rates
## without letting a fast planet drift off screen or jump at either end of the shot.
func frame(camera: Camera3D, wide: Transform3D, wide_fov: float, aspect: float, portrait: float, center: Vector3, axis: Vector3, radius: float) -> void:
	var progress := clampf((age - APPROACH * 0.5) / (DWELL + (APPROACH + RETURN) * 0.5), 0.0, 1.0)
	var start := wide.basis.transposed() * (center - wide.origin)
	var aim := wide.basis * Basis(Quaternion(Vector3.FORWARD, start.normalized()))
	var close := portrait_basis(center, axis, aim, progress, portrait)
	var turn := smoothstep(0.23, 1.0, weight)
	var view := aim.slerp(close, turn)
	var wide_tan := tan(deg_to_rad(wide_fov) * 0.5)
	var start_distance := start.length()
	var start_size := radius / (sqrt(start_distance * start_distance - radius * radius) * wide_tan)
	var diameter := exp(lerpf(log(start_size), log(frame_diameter(aspect, progress)), weight))
	var distance := exp(lerpf(log(start_distance), log(radius * (12.0 - progress * 2.5)), weight * (0.30 + 0.70 * weight)))
	var lens := radius / (diameter * sqrt(distance * distance - radius * radius))
	var origin := center + view.z * distance
	var start_offset := Vector2(start.x, start.y) / (-start.z * wide_tan)
	var lead_room := minf(aspect, 2.1) * lerpf(0.20, 0.10, portrait)
	var end_offset := Vector2(side * (0.5 - progress) * lead_room, 0.045 - 0.03 * portrait)
	var offset := start_offset.lerp(end_offset, 1.0 - pow(1.0 - weight, 2.0))
	var ray := Vector3(offset.x * lens, offset.y * lens, -1.0).normalized()
	camera.transform = Transform3D(view * Basis(Quaternion(ray, Vector3.FORWARD)), origin)
	camera.fov = clampf(rad_to_deg(2.0 * atan(lens)), 1.0, 150.0)
	drift = Vector2(bounded_arc() * turn + start_offset.x * weight, start_offset.y * weight - 0.16 * turn)
	pass
