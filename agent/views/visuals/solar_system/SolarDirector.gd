extends RefCounted

## Choreography for one continuous camera. Subject IDs match the planet array.
## The Sun has a separate layer and a fixed centre, never a fictitious ninth orbit.
enum Shot { WIDE, APPROACH, TRACK, SKIM, RINGS, TRANSFER, BELT, RETURN, INTERCEPT, COMET, RENDEZVOUS, MOON, ASSIST, ECLIPSE, PLUMES }

const Route := preload("res://agent/views/visuals/solar_system/SolarRoute.gd")
const MERCURY := Route.MERCURY
const VENUS := Route.VENUS
const EARTH := Route.EARTH
const MARS := Route.MARS
const JUPITER := Route.JUPITER
const SATURN := Route.SATURN
const URANUS := Route.URANUS
const NEPTUNE := Route.NEPTUNE
const SUN := Route.SUN
const SUBJECTS := Route.SUBJECTS
const INTERCEPT_SECONDS := 5.95
const ECLIPSE_SECONDS := 14.5
const SHADOW_BRAKE := 0.32
const PLUME_SECONDS := 17.4
const PLUME_BRAKE := 0.23
const RENDEZVOUS_SECONDS := 5.3
const MOON_SECONDS := 6.5
const ASSIST_SECONDS := 8.0
const OPENING := 3.25
const CONCURRENT_RETURN := 1.9
const END_RETURN := 1.24
const TRACK_ORBIT_GAIN := 0.115
const ORBIT_RESPONSE := 2.5
const BELT_SECONDS := 6.0
const BELT_EXIT_SECONDS := 5.6
const REST := 3.4
## Opening approach, portrait, low pass, and onward flight (seconds).
## Only the first subject needs the opening approach. Mars has two legs via the belt.
const TIMING := {
	SUN: Vector4(3.25, 3.45, 4.7, 5.45),
	MERCURY: Vector4(3.30, 3.25, 5.15, 5.5),
	VENUS: Vector4(3.25, 3.4, 5.15, 5.65),
	EARTH: Vector4(3.25, 4.75, 6.15, 5.9),
	MARS: Vector4(3.30, 3.85, 5.25, 6.25),
	JUPITER: Vector4(3.25, 4.9, 5.65, 6.45),
	SATURN: Vector4(3.45, 4.15, 8.25, 6.65),
	URANUS: Vector4(3.30, 3.75, 5.35, 6.45),
	NEPTUNE: Vector4(3.30, 4.3, 5.8, 5.65),
}

var route := Route.new()
var pending: Route
var last_world := false
var launch := Shot.SKIM
var shot := Shot.WIDE
var take := Shot.WIDE
var subject := -1
var next_subject := 0
var destination := -1
var timing := Vector4.ZERO
var remaining := OPENING
var elapsed := 0.0
var duration := 0.0
var phase := 0.0
var after_belt := false
var weight := 0.0
var velocity := 0.0
var isolation := 0.0
var return_time := 0.0
var return_duration := 0.0
var return_weight := 0.0
var return_tangent := 0.0


## A fixed entry is useful for a single authored shot and its projection tests.
func start(cursor: int = 0) -> void:
	queue_route(Route.new(), cursor % SUBJECTS.size())
	pass


## Generate only at a lap boundary or on an explicit request. A new run may
## arrive while pulling away from a moon, so keep the old plan until WIDE.
func cruise(first: int = -1, key: int = -1, previous: Route = null) -> void:
	if key < 0:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		key = rng.randi()
		if pending != null:
			previous = pending
		elif route.key >= 0:
			previous = route
	var plan := choose_route(key, first, previous)
	queue_route(plan, SUBJECTS.find(plan.order.front()))
	pass


func queue_route(plan: Route, cursor: int) -> void:
	pending = plan
	next_subject = cursor
	if shot != Shot.WIDE:
		request_wide(END_RETURN)
	else:
		remaining = OPENING if plan.key < 0 else 2.28
	pass


func schedule(id: int) -> Vector4:
	var times: Vector4 = TIMING[id]
	times *= route.views[id].timing
	times.z += float(Route.OBSERVATION_TIME.get(route.event_for(id), 0.0))
	return times


func eclipse_pass() -> bool:
	return subject == EARTH and route.has_event(Route.Event.ECLIPSE)


func observing(event: Route.Event) -> bool:
	match event:
		Route.Event.NONE:
			return false
		Route.Event.ECLIPSE:
			return take == Shot.ECLIPSE
		Route.Event.PLUMES:
			return take == Shot.PLUMES
	return take == Shot.SKIM and route.event_for(subject) == event


## Keep a partial session's history accurate. A forced return before the
## observation leaves the unseen part of the itinerary available.
func remember_observation(before: float) -> void:
	var event := Route.Event.NONE
	var cue := 0.5
	match shot:
		Shot.SKIM:
			event = route.event_for(subject)
		Shot.ECLIPSE:
			event = Route.Event.ECLIPSE
			cue = 0.65
		Shot.PLUMES:
			event = Route.Event.PLUMES
			cue = 0.59
	if event != Route.Event.NONE and before < cue and phase >= cue:
		route.seen_events |= 1 << event
		# The last portrait already has a provisional next opener. Only
		# now can the next itinerary count this observation as played.
		if last_world and pending != null:
			reserve_next_lap()
	pass


## Intermediate passes carry their velocity into the transfer. Only the
## last pass comes to rest before the return lens opens on the whole system.
func pass_phase() -> float:
	if not last_world or (take == Shot.RINGS and route.has_event(Route.Event.PLUMES)):
		return phase
	var tail := 0.08 if subject == JUPITER else 0.17
	var t := clampf((phase - (1.0 - tail)) / tail, 0.0, 1.0)
	return phase + tail * t * t * (1.0 - t)


func begin(stage: Shot, seconds: float) -> void:
	if stage == Shot.TRANSFER:
		launch = shot
	shot = stage
	take = stage
	elapsed = 0.0
	duration = seconds
	phase = 0.0
	pass


func following_route() -> Route:
	if route.key < 0:
		return Route.new()
	return choose_route(route.successor, -1, route)


## Keep a four-bit history for the Galilean moons. Reject similar routes
## without consuming a live shot's RNG. Explicit openers take precedence.
static func choose_route(key: int, first: int, previous: Route) -> Route:
	var plan: Route
	var fallback: Route
	var history := 0
	if previous != null and previous.key >= 0:
		history = previous.seen_events
		if history == (1 << Route.Event.size()) - 2:
			history = 0
	for attempt in 128:
		plan = Route.new()
		plan.compose(key, first)
		if previous == null or previous.key < 0:
			return plan
		key = plan.successor
		if first < 0 and plan.order.front() in [previous.order.front(), previous.order.back()]:
			continue
		if plan.comet_host == previous.comet_host and first != plan.comet_host:
			continue
		if plan.events == previous.events:
			continue
		if plan.chase == previous.chase or plan.repeated_legs(previous.order) > 1:
			continue
		if previous.views[JUPITER].satellite < 0 and plan.views[JUPITER].satellite < 0:
			continue
		if previous.views[EARTH].satellite < 0 and plan.views[EARTH].satellite < 0:
			continue
		# Prefer an unseen observation until the whole catalogue has
		# played. Keep a valid route if this seed runs out of candidates.
		if (plan.events & ~history) == 0:
			if fallback == null:
				fallback = plan
			continue
		fallback = null
		break
	if fallback != null:
		plan = fallback
	plan.seen_events = history
	# Deal from the unused moons after picking the route. Otherwise the
	# last unseen moon would favour laps that skip Jupiter's moons.
	var seen := previous.visited_jovian
	var moon := plan.views[JUPITER].satellite
	if moon >= 0:
		if seen == 15:
			seen = 0
		while seen & (1 << moon) or moon == previous.views[JUPITER].satellite:
			moon = (moon + 1) % 4
		plan.views[JUPITER].satellite = moon
		seen |= 1 << moon
	plan.visited_jovian = seen
	return plan


func reserve_next_lap() -> void:
	pending = following_route()
	destination = pending.order.front()
	next_subject = SUBJECTS.find(destination)
	pass


func arrive() -> void:
	subject = SUBJECTS[next_subject]
	timing = schedule(subject)
	var index := route.order.find(subject) + 1
	last_world = index == route.order.size()
	if last_world:
		reserve_next_lap()
	else:
		destination = route.order[index]
		next_subject = SUBJECTS.find(destination)
	after_belt = false
	begin(Shot.TRACK, timing.y)
	pass


func continue_flight() -> void:
	match shot:
		Shot.APPROACH:
			arrive()
		Shot.TRACK:
			begin(Shot.RINGS if subject == SATURN else Shot.SKIM, timing.z)
		Shot.SKIM, Shot.RINGS, Shot.PLUMES:
			var view := route.views[subject]
			if shot == Shot.RINGS and route.has_event(Route.Event.PLUMES):
				begin(Shot.PLUMES, PLUME_SECONDS)
			elif last_world:
				request_wide(maxf(5.65, timing.w))
			elif route.comet_host == subject:
				begin(Shot.INTERCEPT, INTERCEPT_SECONDS)
			elif eclipse_pass():
				begin(Shot.ECLIPSE, ECLIPSE_SECONDS)
			elif view.satellite >= 0:
				begin(Shot.RENDEZVOUS, RENDEZVOUS_SECONDS)
			elif view.periapsis > 0.0:
				begin(Shot.ASSIST, ASSIST_SECONDS)
			else:
				begin(Shot.TRANSFER, timing.w)
		Shot.ECLIPSE:
			begin(Shot.RENDEZVOUS, RENDEZVOUS_SECONDS)
		Shot.INTERCEPT:
			begin(Shot.COMET, route.chase_time)
		Shot.RENDEZVOUS:
			begin(Shot.MOON, MOON_SECONDS)
		Shot.MOON:
			begin(Shot.ASSIST, ASSIST_SECONDS)
		Shot.COMET, Shot.ASSIST:
			begin(Shot.TRANSFER, timing.w)
		Shot.TRANSFER:
			if entering_belt():
				begin(Shot.BELT, BELT_SECONDS)
			else:
				arrive()
		Shot.BELT:
			after_belt = true
			begin(Shot.TRANSFER, BELT_EXIT_SECONDS)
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


## Consume residual time at every join. The optical pull is independent of the
## itinerary, so a stop never advances into the next orbit while withdrawing.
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
		if pending != null:
			route = pending
			pending = null
		subject = SUBJECTS[next_subject]
		timing = schedule(subject)
		after_belt = false
		begin(Shot.APPROACH, timing.x)
	while shot != Shot.RETURN:
		var step := minf(delta, duration - elapsed)
		delta -= step
		elapsed += step
		var before := phase
		phase = minf(1.0, elapsed / duration)
		remember_observation(before)
		if shot == Shot.APPROACH:
			weight = smoothstep(0.0, 1.0, phase)
			velocity = 6.0 * phase * (1.0 - phase) / duration
		if phase < 1.0:
			break
		continue_flight()
	if shot == Shot.RETURN:
		return_time += delta
		var t := minf(1.0, return_time / return_duration)
		weight = (1.0 - t) * (1.0 - t) * (return_weight * (1.0 + 2.0 * t) + return_tangent * t)
		velocity = (1.0 - t) * (return_tangent * (1.0 - 3.0 * t) - 6.0 * return_weight * t) / return_duration
		if t >= 1.0:
			remaining = REST - (return_time - return_duration)
			shot = Shot.WIDE
			take = Shot.WIDE
			subject = -1
			weight = 0.0
			velocity = 0.0
	isolation = smoothstep(0.13, 0.61, weight)
	pass


## Focus only the hero portrait. At the horizon and in transit the entire
## physical scene comes back into view, with the navigation graphics still off.
func portrait() -> float:
	match take:
		Shot.APPROACH, Shot.TRACK:
			return isolation
		Shot.SKIM, Shot.RINGS:
			if route.event_for(subject) != Route.Event.NONE:
				return isolation * (1.0 - smoothstep(0.036, 0.24, phase))
			return isolation * (1.0 - smoothstep(0.10, 0.46, phase))
		Shot.TRANSFER:
			if not entering_belt():
				return isolation * smoothstep(0.54, 0.90, phase)
	return 0.0


func entering_belt() -> bool:
	return subject == MARS and not after_belt


func focus_id() -> int:
	if take == Shot.TRANSFER and not entering_belt() and phase >= 0.5:
		return destination
	return subject


## Once the atlas markings have faded, open up the compressed orbital distances
## to leave room for a real fly-through. All bodies retain their own radii.
func orbit_scale() -> float:
	var t := clampf((weight - 0.50) * 2.0, 0.0, 1.0)
	return 1.0 + 1.65 * t * t * t * (10.0 + t * (6.0 * t - 15.0))


## Camera phase relative to the Sun, latitude above the equator and roll, in radians.
static func angles(id: int, t: float) -> Vector3:
	match id:
		SUN:
			# Cross the active regions against the rotation of the photosphere.
			return Vector3(0.61 - 1.10 * t, 0.31 - 0.48 * t, -0.21 + 0.37 * t)
		MERCURY:
			# A low crossing from grazing light into the cratered morning side.
			return Vector3(2.04 - 1.53 * t, -0.14 + 0.30 * t, -0.31 + 0.15 * t)
		VENUS:
			# Descend from the pole against the direction of the moving clouds.
			return Vector3(0.54 + 1.27 * t, 0.86 - 0.85 * t, 0.56 - 0.94 * t)
		EARTH:
			# Hold the illuminated horizon while the Moon crosses the foreground.
			return Vector3(0.74 + 1.36 * t, 0.31, 0.13 + 0.23 * t)
		MARS:
			# Climb across the equator to reveal the cap and the rust-coloured horizon.
			return Vector3(1.27 - 0.72 * t, -0.52 + 1.40 * t, -0.34 + 0.62 * t)
		JUPITER:
			# Cross the orbital plane of the Galilean moons before the storm transit.
			return Vector3(1.48 - 0.62 * t, 0.47 * t - 0.16, -0.25 + 0.34 * t)
		SATURN:
			# Rise from just above the rings and level the horizon as they open.
			return Vector3(1.74 - 1.03 * t, 0.024 + 0.79 * t, -0.70 + 0.53 * t)
		URANUS:
			# Bank past the nearly vertical ring plane and open the narrow ring gaps.
			return Vector3(-0.38 + 0.77 * t, 0.025 + 0.90 * t * t, -1.06 - 0.72 * t)
		NEPTUNE:
			return Vector3(0.71 + 0.66 * t, 0.39 - 0.89 * t, 0.29 - 0.60 * t)
	return Vector3.ZERO


## Diameter in screen heights. Respect both sides of the viewport, including
## the outer moon or ring rim in each composition.
static func frame_diameter(id: int, aspect: float, t: float) -> float:
	var short_axis := minf(1.0, aspect)
	var landscape := smoothstep(0.72, 1.28, aspect)
	match id:
		SUN:
			return short_axis * (0.52 + 0.23 * t)
		MERCURY:
			return short_axis * (0.62 + 0.20 * sin(PI * t))
		VENUS:
			return short_axis * (0.81 - 0.18 * t)
		EARTH:
			return minf(0.56 + t * 0.15, lerpf(0.424, 0.39, landscape) * aspect)
		MARS:
			return short_axis * (0.55 + 0.26 * t)
		JUPITER:
			return minf(0.48 + t * 0.08, lerpf(0.352, 0.294, landscape) * aspect)
		SATURN:
			return minf(0.36 + t * 0.11, lerpf(0.366, 0.35, landscape) * aspect)
		URANUS:
			return minf(0.43 - t * 0.04, aspect * 0.49)
		NEPTUNE:
			return short_axis * (0.71 + 0.08 * sin(TAU * t - 0.6))
	return 0.5 * short_axis


## Negative space leads the eye into the direction of travel. Horizontal
## excursions contract on tall canvases, vertical ones have room to grow.
static func framing_offset(id: int, side: float, aspect: float, t: float, portrait: float) -> Vector2:
	var span := minf(aspect, 2.1)
	var sweep := (t - 0.5) * 2.0
	match id:
		SUN:
			return Vector2(-0.19 * span * sweep, -0.095 * sweep)
		MERCURY:
			return Vector2(side * sweep * span * 0.27, 0.056 * cos(PI * t))
		VENUS:
			return Vector2(-side * span * 0.09 * sin(PI * t), sweep * 0.16)
		MARS:
			return Vector2(span * side * 0.09 * sin(TAU * t), -0.18 * sweep)
		JUPITER:
			return Vector2(-side * span * 0.046 * sin(PI * sweep), 0.045 * cos(PI * sweep))
		SATURN:
			return Vector2(-span * side * 0.073 * sweep, -0.08 * sweep)
		URANUS:
			return Vector2(span * 0.074 * sweep, -0.024)
		NEPTUNE:
			return Vector2(-side * span * 0.15 * sweep, -0.092 * sin(TAU * t))
	return Vector2(-side * sweep * span * lerpf(0.10, 0.05, portrait), 0.045 - 0.03 * portrait)


## A minimal swing from camera forward to a unit ray in the front hemisphere.
## Quaternion(from, to) treats nearly parallel vectors as identical, which holds a
## slowly crossing subject at screen centre for several frames on a long lens.
static func optical_axis(ray: Vector3) -> Basis:
	return Basis(Quaternion(ray.y, -ray.x, 0.0, 1.0 - ray.z).normalized())
