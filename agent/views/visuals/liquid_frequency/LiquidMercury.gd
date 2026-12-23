class_name LiquidMercury
extends RefCounted

## Reduced model for MERCURY OCEAN. A pressure pulse draws a bead out of the
## surface. Once the bridge pinches off the bead has its own momentum until
## it intersects the moving body again. Positions are in sculpture space.

const Body := preload("res://agent/views/visuals/liquid_frequency/LiquidMercuryBody.gd")
const COUNT := 6
const OPENING_AXIS := Vector3(0.82, 0.44, -0.37)
const SAMPLE_COUNT := 128
const MAX_STEP := 1.0 / 120.0
const PINCH_HEIGHT := 3.16
const DRAW_START := -1.62
const BURIED := -2.0
const CONTACT_SHARE := 0.32

enum Phase { REST, DRAW, FLIGHT, MERGE, PULL }


class Drop extends RefCounted:
	var phase := Phase.REST
	var elapsed := 0.0
	# Two pushes feed the same spring. The second can fail to overcome
	# surface tension, in which case the meniscus subsides without tearing.
	var duration := 0.0
	var rise := 0.0
	var crest := 0.0
	var refill := 0.0
	var supply := 0.0
	var loss := 0.0
	var reach := PINCH_HEIGHT
	var span := 0.0
	var return_rate := 1.0
	var axis := Vector3.UP
	var direction := Vector3.UP
	var radius := 0.1
	var center := Vector3.ZERO
	var velocity := Vector3.ZERO
	var height := 0.0
	var speed := 0.0
	var surface_speed := 0.0
	var closing_speed := 0.0
	var feed_speed := 0.0
	var stretch := 1.0
	var stretch_speed := 0.0
	var throat := -1.0
	var pressure := 0.0
	var upstream := Vector3.ZERO
	var lead := 0.0
	var fill := 0.0
	var gathering := 0.0
	var width_squared := 0.0
	var wave_strength := 0.0
	var pending_fraction := 0.0
	var origin := Vector3.UP

	func begin(normal: Vector3, size: float, state: Phase, stream: Vector3 = Vector3.ZERO) -> void:
		phase = state
		axis = normal
		direction = normal
		radius = size
		elapsed = 0.0
		reach = PINCH_HEIGHT
		return_rate = 1.0
		stretch = 1.0
		throat = -1.0
		pressure = 0.0
		upstream = -stream * radius
		lead = 0.0
		fill = 0.0
		focus_inlet(1.0 if state == Phase.DRAW or state == Phase.PULL else 0.0)
		height = size * DRAW_START
		speed = 0.0
		surface_speed = 0.0
		closing_speed = 0.0
		feed_speed = 0.0
		velocity = Vector3.ZERO
		stretch_speed = 0.0
		wave_strength = 0.0
		pending_fraction = 0.0
		pass

	## Fraction of the ellipsoid above the local tangent plane.
	func exposed() -> float:
		var cap := clampf(0.5 + 0.5 * height / (radius * stretch), 0.0, 1.0)
		return cap * cap * (3.0 - 2.0 * cap)

	func wave_front() -> float:
		return (1.12 if phase == Phase.MERGE else 0.99) * elapsed + 0.82 * radius

	## Evaluate the envelope once. Geometry and reflection both sample
	## this crest, inverse width, amplitude and contact strength.
	func wave_packet() -> Vector4:
		var impact := phase == Phase.MERGE
		if not impact and phase != Phase.FLIGHT:
			return Vector4.ZERO
		var gain := 0.285 if impact else 0.13
		var decay := 1.88 if impact else 2.8
		var lifetime := 1.60 if impact else 0.96
		var fade := smoothstep(0.0, 0.135, elapsed) * (1.0 - smoothstep(0.67 * lifetime, lifetime, elapsed))
		if not impact and speed < 0.0:
			fade *= smoothstep(1.2, 1.93, height / radius)
		var width := 0.068 + radius * 0.46 + 0.155 * elapsed
		return Vector4(wave_front(), 1.0 / width, radius * gain * fade * exp(-decay * elapsed), wave_strength)

	## Resolve the footprint once per substep. Pressure travels from
	## upstream into the neck as the broad supply narrows to a collar.
	func focus_inlet(remaining: float) -> void:
		gathering = remaining
		width_squared = 6.9 * radius * radius + gathering * (0.11 + 0.59 * radius)
		origin = direction
		if gathering > 0.0:
			origin = (direction + upstream * (gathering * (1.0 - fill))).normalized()
		pass

	## After release the footprint stays at the pinch point. After
	## landing the wake drifts with the tangential impact velocity.
	func wave_origin() -> Vector3:
		if phase != Phase.MERGE:
			return origin
		return (origin + velocity.slide(origin) * (0.26 * (1.0 - exp(-elapsed * 3.7)))).normalized()


var sites: Array[Drop] = []
var samples := PackedVector3Array()
## Payloads are ordered by active site. Resting sites cost no distance samples.
var drops := PackedVector4Array()
var necks := PackedVector4Array()
var ripples := PackedVector4Array()
var wavefronts := PackedVector4Array()
var profiles := PackedVector2Array()
var collecting: Array[Drop] = []
var active_count := 0
var next_site := 0
var next_lift := 0.0
var last_time := -1.0
var last_seed := -1
var rng := RandomNumberGenerator.new()
var run_seed := 0
var opening := true
var last_axis := Vector3.ZERO
var current := Vector3.ZERO
var current_target := Vector3.ZERO
var rebound := 0.0
var since_release := 0.0
var prior_head := -0.16
var impact_axis := Vector3.ZERO
var pearl_source: Drop
var pearl_start := Vector3.ZERO
var pearl_velocity := Vector3.ZERO
var held: Drop
var armed := false
var rearm_at := 0.0
var pull_axis := Vector3.ZERO
var pull_height := 0.0
var grip := 0.0

var phase := 0.0
var swell_phase := Vector3.ZERO
var drive := Vector3.ZERO
var drive_rate := Vector3.ZERO
var up := Vector3.UP
var motion := Vector4.ZERO
var squeeze := 0.0
var squeeze_rate := 0.0
var body := Body.new()
var radius_scale := 1.0
var center_offset := Vector3.ZERO
var free_volume := 0.0
var bridge_volume := 0.0
var satellite := Vector4.ZERO


func _init() -> void:
	drops.resize(COUNT)
	necks.resize(COUNT)
	ripples.resize(COUNT)
	wavefronts.resize(COUNT)
	profiles.resize(COUNT)
	for i in COUNT:
		sites.append(Drop.new())
		drops[i] = Vector4(0.0, 0.0, 0.0, 0.15)
	for i in SAMPLE_COUNT:
		var y := (i + 0.5) * 2.0 / SAMPLE_COUNT - 1.0
		var a := i * 2.39996323
		var r := sqrt(1.0 - y * y)
		var n := Vector3(r * cos(a), y, r * sin(a))
		samples.append(n)
		body.cache_direction(n)
	pass


## Keep the flow independent of other effects and the render frame rate.
## A live run gets fresh currents even in the same session. Previews can
## supply a known seed to reproduce a particular take.
func start_run(seed_value: int = -1) -> void:
	if seed_value < 0:
		rng.randomize()
		seed_value = rng.randi() + 1
	run_seed = seed_value
	last_time = -1.0
	pass


func reset(engine: LiquidFrequencyEngine) -> void:
	# When returning from another mode, discard the old invisible beads
	# but continue drawing from the same stream.
	var restart := last_time < 0.0 or last_seed != engine.seed_value or engine.time < last_time
	opening = restart and run_seed == 0 and engine.seed_value == 0
	if restart:
		rng.seed = run_seed ^ ((engine.seed_value + 1) * 0x4D413B)
		body.start_currents(rng.seed)
	collecting.clear()
	for site in sites:
		site.phase = Phase.REST
		site.gathering = 0.0
	last_time = engine.time
	last_seed = engine.seed_value
	next_site = 0
	current = Vector3.ZERO
	current_target = Vector3.ZERO
	last_axis = Vector3.ZERO
	rebound = 0.0
	since_release = 0.0
	prior_head = -0.16
	impact_axis = Vector3.ZERO
	pearl_source = null
	body.reset()
	held = null
	armed = false
	rearm_at = 0.0
	grip = 0.0
	next_lift = 0.0
	phase = engine.flow
	swell_phase = (Vector3(0.8, -0.6, 0.55) * phase).posmod(TAU)
	drive = Vector3(engine.mid, engine.treble, engine.swell)
	drive_rate = Vector3.ZERO
	squeeze = 0.0
	squeeze_rate = 0.0
	radius_scale = 1.0
	center_offset = Vector3.ZERO
	free_volume = 0.0
	pass


## Resuming this shape after a morph starts a fresh pull. Never integrate
## invisible time as one large step, even when a run begins partway through.
func advance(engine: LiquidFrequencyEngine, allow_pull: bool = true) -> void:
	if last_seed != engine.seed_value or last_time < 0.0 or engine.time < last_time or engine.time - last_time > 0.1:
		reset(engine)
	var delta := engine.time - last_time
	last_time = engine.time
	up = engine.rot_inv * Vector3.UP
	sample_pointer(engine, allow_pull)
	grip = lerpf(grip, 1.0 if held != null else 0.0, LiquidFrequencyEngine.approach(12.0 if held != null else 3.2, delta))
	var steps := maxi(1, ceili(delta / MAX_STEP - 0.00001))
	var dt := delta / steps
	var target := Vector3(engine.mid, engine.treble, engine.swell)
	for step in steps:
		# The substantial low frequency motion follows the signal with inertia.
		drive_rate += ((target - drive) * 85.0 - drive_rate * 14.0) * dt
		drive += drive_rate * dt
		squeeze_rate += (engine.pressure * 4.6 - squeeze * 42.0 - squeeze_rate * 4.9) * dt
		squeeze += squeeze_rate * dt
		# Broad currents persist between events. An impact briefly accelerates
		# the travelling swell and feeds the next lift along its advancing rim.
		current = current.lerp(current_target, LiquidFrequencyEngine.approach(0.87, dt))
		rebound *= exp(-1.35 * dt)
		since_release += dt
		var flow := 1.0 + current.z * 0.26 + 0.49 * rebound
		# The three components of the swell slide at different speeds.
		# The slower return current outlasts each turn of the rising flow.
		var travel := dt * (0.22 * flow + drive.x * 0.85 + engine.energy * 0.3 + engine.climax.twist * 1.6)
		phase += travel * (0.91 + 0.33 * body.transport.y)
		var advection := Vector3(0.68, -0.51, 0.47) - body.transport * Vector3(0.74, 0.81, 0.68)
		swell_phase = (swell_phase + advection * travel).posmod(TAU)
		motion = Vector4((0.606 + drive.x * 1.56) * sin(phase * 0.35) + current.x * 0.16, 0.4 + drive.x * 0.74 + current.y * 0.12,
			0.19 + 0.10 * drive.z + 0.04 * drive.y, 0.012 + 0.007 * drive.y)
		next_lift -= dt * (flow + 0.22 * engine.energy + 0.52 * engine.pressure + 0.32 * smoothstep(2.6, 4.8, since_release))
		if next_lift <= 0.0:
			lift(engine)
		for drop in sites:
			if drop.phase != Phase.REST:
				step_drop(drop, dt)
		body.advance(dt)
	pack_surfaces()
	pass


## A converging surface current carries the pattern into the future neck.
## During the volume solve only the gathering sites need to be visited.
func inlet_flow(n: Vector3, packed: bool = false) -> Vector3:
	var inlet := Vector3.ZERO
	var candidates := collecting if packed else sites
	for drop in candidates:
		if drop.gathering <= 0.0:
			continue
		var cosine := minf(1.0, n.dot(drop.origin))
		var bell := exp((2.0 * cosine - 2.0) / drop.width_squared)
		inlet += (drop.origin - n * cosine) * (1.85 * drop.gathering * drop.pressure * bell)
	return inlet


## Keep the angular profile in sync with mercury_radius in LiquidSdf.
## Evaluating the very same surface at a bead's foot gives a moving
## contact point, even when the drop lands on the back of a passing wave.
func radial_profile(n: Vector3, sample_index: int = -1) -> float:
	var inlet := Vector3.ZERO
	if sample_index < 0 or not collecting.is_empty():
		inlet = inlet_flow(n, sample_index >= 0)
	var axis := body.material_axis(n, inlet)
	var q := Vector2(axis.x, axis.z).rotated(motion.x + axis.y * motion.y)
	var wx := sin(q.x * 2.1 + swell_phase.x)
	var wz := sin(q.y * 1.8 + swell_phase.z)
	var big := wx * sin(axis.y * 2.4 + swell_phase.y) * wz
	var crest := sin(q.x * 2.7 + phase + 0.4 * wz)
	var fold := sin(8.6 * axis.y + 2.38 * crest - phase - swell_phase.z + swell_phase.y + q.y * 3.8)
	var under := sin(6.1 * q.y - 5.2 * axis.y + 2.5 * wx + swell_phase.x + swell_phase.z)
	var ripple := (0.83 + 0.16 * wz) * fold + (0.46 - 0.12 * crest) * under
	var vertical := up.dot(n)
	return 1.0 + big * motion.z + ripple * motion.w + body.displacement(n, sample_index) - squeeze * (1.5 * vertical * vertical - 0.5)


## The root sits on the moving surface, including other drops' shoulders
## and passing crests. Its own neck height is measured from underneath
## its meniscus. Keep in sync with mercury_surface in LiquidSdf.
func contact_radius(n: Vector3, source: Drop = null) -> float:
	var radius := radial_profile(n) * radius_scale
	for other in sites:
		if other == source or other.phase == Phase.REST:
			continue
		var cosine := minf(n.dot(other.wave_origin()), 1.0)
		var chord2 := 2.0 - 2.0 * cosine
		var inv_width2 := 1.0 / other.width_squared
		var bell := exp(-chord2 * inv_width2)
		# Minus half the spherical divergence of bell * axis.slide(n).
		# This raises the tip and draws the same amount out of the skirt.
		var rise := cosine - (1.0 - cosine * cosine) * inv_width2
		radius += other.pressure * bell * lerpf(1.34 * bell - 0.34, rise, other.gathering)
		var front := other.wave_packet()
		if front.z > 0.0:
			var s := (sqrt(chord2 + 0.001) - front.x) * front.y
			radius += (1.0 - 2.0 * s * s) * exp(-s * s) * front.z * front.w
	return radius


## A stroke can borrow any idle site. The source sequence remains independent
## of which slot happens to be carrying a drop.
func vacant_site(first: int) -> Drop:
	for i in COUNT:
		var drop := sites[(first + i) % COUNT]
		if drop.phase == Phase.REST:
			return drop
	return null


## Reserve the landing patch while a drop is in flight. The check runs
## during a stroke too, since a long swipe can cross another trajectory.
func occupied(axis: Vector3) -> bool:
	for drop in sites:
		if drop == held or drop.phase == Phase.REST or (drop.phase == Phase.MERGE and drop.height < 0.0):
			continue
		if axis.dot(drop.direction) > 0.77:
			return true
	return false


## An outward stroke can pick up the surface. Measure the closest point on
## the ray so the pull stays continuous as the ray leaves the proxy sphere.
## Moving across the background or orbiting the camera never arms it.
func sample_pointer(engine: LiquidFrequencyEngine, allow_pull: bool) -> void:
	var mouse := engine.mouse
	var fresh := mouse.inside and engine.time - mouse.last_move < 0.36
	var active := allow_pull and fresh and engine.mode_weight.y > 0.82 and not engine.climax.is_active()
	var point := mouse.ray_o - mouse.ray_d * mouse.ray_o.dot(mouse.ray_d)
	var local := engine.rot_inv * point / maxf(engine.liquid_scale(), 0.1) - center_offset
	var reach := local.length()
	var axis := local / maxf(reach, 0.001)
	if held != null:
		if not active or axis.dot(held.axis) < 0.68 or reach < 0.62 or occupied(axis):
			held = null
			return
		pull_axis = axis
		pull_height = reach - contact_radius(axis, held)
		return
	if not active or engine.time < rearm_at:
		armed = false
		return
	if reach < 0.70:
		armed = true
	if not armed or reach < 0.82 or mouse.strength < 0.15:
		return
	armed = false
	if reach > 1.45 or occupied(axis):
		return
	for site in sites:
		if site.phase == Phase.PULL:
			return
	# Borrow a dormant site well away from the next scheduled lift.
	var drop := vacant_site(next_site + COUNT / 2)
	if drop == null:
		return
	drop.begin(axis, 0.158, Phase.PULL, body.current_at(axis))
	held = drop
	pull_axis = axis
	pull_height = reach - contact_radius(axis, held)
	rearm_at = engine.time + 1.5
	next_lift = maxf(next_lift, 1.2)
	pass


func pull_bridge(drop: Drop, dt: float) -> void:
	var top := drop.radius * PINCH_HEIGHT
	var target := BURIED * drop.radius
	var demand := 0.0
	if held == drop:
		drop.axis = drop.axis.lerp(pull_axis, LiquidFrequencyEngine.approach(7.0, dt)).normalized()
		target = clampf(pull_height, target, top + 0.12)
		# Replace the cursor mound as grip fades it out. A short stroke
		# can still drain this supply without starting a new column.
		demand = lerpf(0.27, 0.90, smoothstep(-1.8, 0.15, target / drop.radius))
	elif drop.height > 0.72 * top and drop.speed >= 0.0:
		target = top + 0.08
	drop.fill = lerpf(drop.fill, demand, LiquidFrequencyEngine.approach(12.0, dt))
	feed_bridge(drop, target, top, 9.4, dt)
	if drop.phase == Phase.FLIGHT:
		held = null
	elif held != drop and drop.height < -0.8 * drop.radius and drop.gathering * drop.fill < 0.008:
		land(drop, 0.32)
	pass


## Prefer existing crests, especially the moving rim of a recent impact.
## Candidates are sampled only at a lift. The live surface then advects
## that site continuously, with no random impulses during the draw.
func choose_crest(view: Vector3) -> Vector3:
	var pick := Vector3.ZERO
	var best := -INF
	# If the last lift was hidden, favour a visible crest next. The camera
	# has no influence on a bead once it starts moving.
	var hidden := smoothstep(0.45, 0.91, -last_axis.dot(view))
	for i in 10:
		var y := rng.randf_range(-0.98, 0.98)
		var a := rng.randf_range(0.0, TAU)
		var r := sqrt(1.0 - y * y)
		var n := Vector3(r * cos(a), y, r * sin(a))
		var bias := rng.randf()
		if occupied(n):
			continue
		var rim := maxf(0.0, 1.0 - absf(n.dot(impact_axis) - 0.48) * 2.45)
		var height := contact_radius(n) - 1.0
		# Favour a ridge still carrying metal outward over an equally high
		# patch which is already draining.
		var rise := clampf(0.42 * body.rise_speed(n), -0.055, 0.055)
		var score := 2.4 * (height + rise) + 0.21 * n.dot(current) + 0.72 * rim * rebound
		score += 0.46 * bias - 0.54 * smoothstep(0.35, 0.93, n.dot(last_axis))
		score -= (0.16 + 0.28 * hidden) * smoothstep(0.48, 0.91, -n.dot(view))
		if score > best:
			pick = n
			best = score
	return pick


func lift(engine: LiquidFrequencyEngine) -> void:
	var drop := vacant_site(next_site)
	if drop == null or held != null:
		next_lift = 0.23
		return
	var axis := OPENING_AXIS.normalized() if opening else choose_crest(engine.rot_inv * engine.mouse.ray_o.normalized())
	if axis == Vector3.ZERO:
		next_lift = 0.19
		return
	var radius := 0.192 if opening else rng.randf_range(0.114, 0.194) + 0.009 * engine.energy
	drop.begin(axis, radius, Phase.DRAW, 1.95 * body.current_at(axis))
	if opening:
		# Keep the first unseeded crest in reach of the preview's macro lens.
		drop.duration = 1.92
		drop.rise = 0.56
		drop.crest = 0.685
		drop.refill = 0.53
		drop.supply = 1.069
		drop.loss = 0.068
	else:
		var load := radius / 0.16
		drop.reach = rng.randf_range(2.62, 3.38)
		drop.duration = rng.randf_range(1.19, 2.58) * sqrt(load) / (1.0 + engine.energy * 0.12)
		drop.rise = rng.randf_range(0.42, 0.74)
		drop.crest = rng.randf_range(0.47, 0.81)
		drop.refill = rng.randf_range(0.23, 0.81)
		drop.loss = rng.randf_range(0.0, 0.22) * smoothstep(0.28, 0.68, drop.refill)
		var reserve := rng.randf()
		drop.supply = 0.98 + 0.30 * reserve - 0.22 * (1.0 - smoothstep(0.0, 0.25, reserve))
		drop.supply += current.z * 0.067 + 0.068 * rebound + 0.13 * smoothstep(2.3, 4.6, since_release)
	# A stronger first push shortens the time available to gather metal.
	# A ridge already rising into the inlet can start lifting sooner.
	var head := drop.crest + surface_head(axis)
	var rise_time := drop.duration * drop.rise * sqrt(0.56 / maxf(0.56, head))
	var rising := tanh(8.0 * body.rise_speed(axis))
	drop.lead = clampf(0.48 * (1.16 - rise_time) - 0.14 * rising, 0.0, 0.46)
	last_axis = axis
	current_target = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	next_site = (next_site + 1) % COUNT
	# A broad crest leaves less liquid for its neighbours. Short-lived
	# surges can still draw up two beads before either has returned.
	var cost := 0.27 * pow(radius / 0.16, 3.0)
	next_lift += rng.randf_range(0.64, 3.25) + cost
	if opening:
		next_lift = maxf(next_lift, 2.28)
	else:
		# In quiet passages a strong cross-current can carry the returning
		# metal past the next feeding site. Preserve closely spaced surges.
		var crossflow := smoothstep(0.18, 0.93, body.transport.slide(axis).length())
		var recovery := smoothstep(1.88, 3.0, next_lift) * smoothstep(0.93, 1.075, drop.supply)
		var quiet := 1.0 - smoothstep(0.02, 0.34, engine.energy + engine.pressure)
		next_lift += 2.15 * crossflow * recovery * quiet * (1.0 - smoothstep(-0.78, 0.15, current_target.z))
	opening = false
	pass


func step_drop(drop: Drop, dt: float) -> void:
	# On contact, elapsed tracks capillary time for the neck and ripple.
	# The incoming velocity and bulk inertia stay in real seconds.
	drop.elapsed += dt * drop.return_rate
	match drop.phase:
		Phase.DRAW:
			stretch_bridge(drop, dt)
		Phase.PULL:
			pull_bridge(drop, dt)
		Phase.FLIGHT:
			advance_flight(drop, dt)
		Phase.MERGE:
			absorb(drop, dt)
	if drop.phase == Phase.DRAW or drop.phase == Phase.PULL:
		# Shoulder load depends on both the feed pressure and the weight
		# of the exposed cap. A thinning thread gradually loses its grip.
		var size := drop.radius / 0.19
		var exposed := smoothstep(-0.75, 2.5, drop.height / drop.radius)
		var load := 0.55 * drop.pressure / (0.46 * drop.radius) + 0.45 * exposed
		load *= 0.80 + 0.20 * smoothstep(0.0, 0.21, drop.throat)
		body.pull(drop.wave_origin(), size * size * load, dt)
	pass


## A neighbouring meniscus feels the pressure loss over a finite time.
## A second release can overlap the first without a step in the supply.
func shared_head() -> float:
	var head := 0.21 * smoothstep(2.65, 4.85, since_release)
	head -= 0.16 * (1.0 - smoothstep(0.0, 0.68, since_release))
	return lerpf(prior_head, head, smoothstep(0.0, 0.27, since_release))


## A release briefly draws fluid away from other crests. On re-entry
## the rim travels over the metal with the same speed as in sd_mercury.
## Delay its push until the front reaches this site.
func surface_head(axis: Vector3) -> float:
	var head := shared_head()
	for wave in sites:
		if wave.phase != Phase.MERGE or wave.elapsed >= 1.6:
			continue
		var age := wave.elapsed
		var distance := axis.distance_to(wave.wave_origin()) - wave.wave_front()
		var width := 0.24 + 0.18 * age
		head += 0.25 * wave.wave_strength * exp(-1.9 * age - distance * distance / (width * width))
	return head


## The target height is the sum of two overlapping feeds. A damped
## meniscus lags this pressure, occasionally retreats, then either pinches
## or drains back in place. Use its actual launch speed for the free bead.
func stretch_bridge(drop: Drop, dt: float) -> void:
	var t := maxf(0.0, drop.elapsed - drop.lead) / drop.duration
	var first := smoothstep(0.0, drop.rise, t)
	var second := smoothstep(drop.refill, 1.08, t)
	var pause := smoothstep(0.65 * drop.rise, 0.70, t) * (1.0 - smoothstep(0.70, 1.03, t))
	var head := drop.crest * first + (drop.supply - drop.crest) * second - drop.loss * pause
	head += (0.135 * drive.z + surface_head(drop.direction) + 0.46 * squeeze) * first
	head *= 1.0 - smoothstep(1.095, 1.52, t)
	# The first flow reaches a broad patch before the column can rise.
	var response := LiquidFrequencyEngine.approach(9.5 * sqrt(0.18 / drop.radius), dt)
	var inflow := smoothstep(0.0, drop.duration * drop.rise * 0.61 + drop.lead * 0.52, drop.elapsed)
	var demand := 0.62 * inflow + 0.38 * smoothstep(0.0, 0.40, head)
	drop.fill = lerpf(drop.fill, demand, response)
	# A long, heavy column rising from an existing bulge needs less
	# extra height to break. Re-evaluate the load as the bath moves.
	var radius := contact_radius(drop.direction, drop)
	var stretch := maxf(0.0, radius + (1.0 + drop.reach) * drop.radius - 1.64)
	var top := drop.radius * drop.reach - stretch * stretch / (0.17 + stretch)
	var target := lerpf(drop.radius * DRAW_START, top, head)
	# Advect the root with the surface. A retreating bead keeps moving
	# sideways even when its height is momentarily stationary.
	var axis := drop.axis
	var flow := current.cross(axis) + 0.6 * current.slide(axis)
	drop.axis = (axis + (0.074 * flow - 0.026 * up.cross(axis)) * dt).normalized()
	feed_bridge(drop, target, top, 16.0 / drop.duration, dt)
	if t > 1.1 and drop.height < -0.8 * drop.radius:
		land(drop, 0.22)
	pass


## The pressure spring and the actual delivery rate differ as the channel
## closes. Limit the flow progressively so neither a fast stroke nor a
## sudden surge changes the bead's velocity on the frame it comes free.
func feed_bridge(drop: Drop, target: float, top: float, omega: float, dt: float) -> void:
	var gap := drop.span - drop.height
	var start := drop.center
	var velocity := drop.velocity
	var speed := drop.speed
	var damping := 1.54 + 0.15 * absf(drop.feed_speed)
	drop.feed_speed += omega * (omega * (target - drop.height) - damping * drop.feed_speed) * dt
	# The advancing shoulder already supplies part of the tip velocity.
	# Throttle the feed upstream instead of braking a released bead.
	var tip := drop.center.length() + drop.radius * drop.stretch + maxf(0.0, center_offset.dot(drop.direction))
	var fullness := smoothstep(1.46, 1.76, tip)
	var terminal := lerpf(0.78, 0.39 - clampf(drop.surface_speed, 0.0, 0.18), fullness)
	var limit := 1.05 if drop.feed_speed < 0.0 else lerpf(1.28, terminal, smoothstep(0.0, top, drop.height))
	drop.speed = drop.feed_speed / pow(1.0 + pow(drop.feed_speed / limit, 4.0), 0.25)
	var last_surface := drop.center.length() - drop.height
	drop.height += drop.speed * dt
	var draw := clampf(inverse_lerp(DRAW_START * drop.radius, top, drop.height), 0.0, 1.0)
	var previous := drop.direction
	var fall := -up.slide(drop.axis)
	drop.direction = (drop.axis + fall * (0.072 * draw)).normalized()
	var surface := contact_radius(drop.direction, drop)
	drop.center = drop.direction * (surface + drop.height)
	if dt > 0.0:
		# Height is relative to moving metal. Keep the velocity of that
		# surface when the bead becomes an independent mass.
		if drop.elapsed > dt:
			drop.surface_speed = lerpf(drop.surface_speed, (surface - last_surface) / dt, LiquidFrequencyEngine.approach(38.0, dt))
		var lateral := (drop.direction - previous).slide(drop.direction) * (drop.center.length() / dt)
		drop.velocity = drop.direction * (drop.speed + clampf(drop.surface_speed, -0.28, 0.18)) + lateral.limit_length(0.32)
	# The moving pinch point can cross the tip between two substeps.
	# Hand the bead its velocity at that instant and use the rest for flight.
	var released := drop.height >= top
	var flight := 0.0
	if released and gap > 0.0:
		var overshoot := drop.height - top
		var fraction := overshoot / (gap + overshoot)
		flight = dt * fraction
		drop.center = drop.center.lerp(start, fraction)
		drop.direction = drop.center.normalized()
		drop.velocity = drop.velocity.lerp(velocity, fraction)
		drop.speed = lerpf(drop.speed, speed, fraction)
		top = lerpf(top, drop.span, fraction)
		drop.height = top
	drop.span = top
	shape_bridge(drop, draw, dt - flight)
	if released:
		if drop == pearl_source:
			# The waist carries only 42% of the relative extension, but
			# shares the angular motion of the whole column at release.
			pearl_start = waist_position(drop)
			var lateral := drop.velocity.slide(drop.direction) * (pearl_start.length() / drop.center.length())
			var outward := drop.velocity.dot(drop.direction) - 0.58 * drop.speed
			pearl_velocity = lateral + drop.direction * outward
		prior_head = shared_head()
		since_release = flight
		drop.phase = Phase.FLIGHT
		drop.speed = drop.velocity.dot(drop.direction)
		drop.elapsed = flight
		drop.wave_strength = drop.pressure / (drop.radius * 0.46)
		body.recoil(drop.origin, drop.wave_strength * pow(drop.radius / 0.19, 2.0))
		if flight > 0.0:
			advance_flight(drop, flight)
	pass


## As the feed slows, the tip rounds out and the waist fills back in.
## Retain the deformation and its velocity through separation and contact.
func shape_bridge(drop: Drop, draw: float, dt: float) -> void:
	var r := drop.radius
	var tension := smoothstep(-0.38, 0.88, drop.speed * sqrt(r / 0.18))
	var extension := 0.096 + 0.238 * tension - 0.024 * drop.direction.dot(up)
	oscillate(drop, 1.0 + extension * smoothstep(0.21, 1.0, draw), dt)
	# Inertial thinning of the waist accelerates as it approaches rupture.
	var remaining := clampf((1.0 - draw) * 1.58, 0.0, 1.0)
	var refill := 0.22 * (0.65 - tension) * smoothstep(0.41, 0.83, draw)
	drop.throat = 0.78 * (1.0 + refill) * pow(remaining, 2.0 / 3.0)
	drop.pressure = r * (0.28 + 0.26 * tension) * smoothstep(0.17, 0.74, draw)
	# Once the column has taken the gathered metal, a retreat cannot
	# draw it up a second time on the way back down.
	var supply := 1.0 - smoothstep(-0.92, 0.79, drop.height / r)
	if drop.phase == Phase.DRAW and drop.duration > 0.0:
		var age := drop.elapsed - drop.lead
		supply = minf(supply, 1.0 - smoothstep(0.90 * drop.duration, 1.09 * drop.duration, age))
	elif drop.phase == Phase.PULL and held != drop:
		supply = minf(supply, smoothstep(0.0, 0.12, drop.fill))
	drop.focus_inlet(minf(drop.gathering, supply))
	drop.pressure += 0.61 * r * drop.fill * drop.gathering
	if r > 0.16 and draw > 0.84 and pearl_source == null:
		pearl_source = drop
	pass


## Second surface mode. Small beads settle at a higher frequency.
## The axial and two radial stretches have unit determinant.
func oscillate(drop: Drop, target: float, dt: float) -> void:
	var omega := 17.0 * pow(0.18 / drop.radius, 1.5)
	drop.stretch_speed += ((target - drop.stretch) * omega * omega - 0.40 * omega * drop.stretch_speed) * dt
	drop.stretch += drop.stretch_speed * dt
	pass


func advance_flight(drop: Drop, dt: float) -> void:
	var r := drop.radius
	var age := drop.elapsed
	# Weak gravity bends the path below the launch site. The central force
	# reverses the radial motion without reversing the tangential velocity.
	var pull := 0.84 * pow(0.19 / r, 0.42) + 5.2 * maxf(0.0, drop.center.length() - 1.61)
	var acceleration := -drop.direction * pull - up * 0.23
	drop.center += (drop.velocity + 0.5 * dt * acceleration) * dt
	drop.velocity += acceleration * dt
	drop.direction = drop.center.normalized()
	# Impact depends on the relative motion of the bead and its landing
	# patch. Smooth out the small steps from the per-frame volume solve.
	var previous := drop.height
	drop.height = drop.center.length() - contact_radius(drop.direction, drop)
	drop.speed = drop.velocity.dot(drop.direction)
	if dt > 0.0:
		drop.closing_speed = lerpf(drop.closing_speed, (previous - drop.height) / dt, LiquidFrequencyEngine.approach(31.0, dt))
	var approach := (1.0 - smoothstep(1.0, 2.25, drop.height / r)) * smoothstep(0.1, 0.65, drop.closing_speed)
	oscillate(drop, 1.0 + 0.165 * approach, dt)
	var recoil := age * pow(0.185 / r, 1.15) * sqrt(drop.wave_strength)
	drop.throat = -pow(minf(1.0, recoil * 6.7), 1.40)
	drop.pressure = r * 0.46 * drop.wave_strength * cos(recoil * 15.0) * exp(-recoil * 6.8)
	if drop == pearl_source and age >= 0.72:
		pearl_source = null
	if drop.speed < 0.0 and drop.height <= r * (drop.stretch + 0.17):
		land(drop, clampf(drop.closing_speed, 0.4, 1.4))
	pass


func land(drop: Drop, strength: float) -> void:
	if drop == pearl_source:
		pearl_source = null
	if drop.phase == Phase.FLIGHT:
		impact_axis = drop.direction
		var mass := pow(drop.radius / 0.19, 3.0)
		rebound = clampf(rebound + strength * mass, 0.0, 1.4)
		drop.pending_fraction = drop.exposed()
		var initial := 1.0 - (1.0 - CONTACT_SHARE) * drop.pending_fraction
		body.impact(drop.direction, strength, drop.velocity.slide(drop.direction), initial * mass)
	drop.focus_inlet(0.0)
	drop.phase = Phase.MERGE
	drop.return_rate = clampf(pow(0.17 / drop.radius, 0.84) * (0.83 + 0.245 * strength), 0.74, 1.54)
	drop.wave_strength = strength
	drop.elapsed = 0.0
	drop.pressure = 0.0
	drop.throat = -1.0
	pass


func absorb(drop: Drop, dt: float) -> void:
	var age := drop.elapsed
	var r := drop.radius
	# Momentum flattens the bead against the bath. The incoming flow first
	# excavates a dimple, then pushes a much slower mound back out.
	var rate := drop.return_rate
	# Keep travelling in sculpture space at first contact. Only entrain
	# the bead in the moving surface as the contact patch spreads.
	var slide := drop.velocity.slide(drop.direction) * exp(-age * 7.0)
	drop.direction = (drop.center + slide * dt).normalized()
	var surface := contact_radius(drop.direction, drop)
	var depth := lerpf(drop.center.length() - surface, drop.height, smoothstep(0.0, 0.28, age))
	drop.speed += rate * (21.0 * rate * (BURIED * r - depth) - 7.95 * drop.speed) * dt
	drop.height = depth + dt * drop.speed
	drop.center = drop.direction * (surface + drop.height)
	oscillate(drop, 1.0 - drop.wave_strength * 0.22 * exp(-age * 4.2), dt)
	# Transfer the remaining impulse with the volume actually swallowed
	# by the bath. Track the smallest exposed cap so a passing trough
	# can't transfer the same momentum twice.
	var exposed := drop.exposed()
	if exposed < drop.pending_fraction:
		var absorbed := drop.pending_fraction - exposed
		drop.pending_fraction = exposed
		var mass := (1.0 - CONTACT_SHARE) * absorbed * pow(r / 0.19, 3.0)
		body.impact(drop.direction, drop.wave_strength, drop.velocity.slide(drop.direction), mass)
	drop.pressure = -r * drop.wave_strength * 0.81 * sin(age * 9.3) * exp(-age * 2.9) * (1.0 - smoothstep(1.20, 1.68, age))
	if age >= 1.68:
		drop.phase = Phase.REST
	pass


## The converging flow has zero angular mean. On the ordinary collar the
## two Gaussians have mean (1.34 / 2 - 0.34) * width² / 4. The bridge and blend
## with the bulb are approximated by a flared collar, in sphere volumes.
func collar_volume(drop: Drop) -> float:
	var r := drop.radius
	var h := drop.height / r
	var mouth := drop.center.length() - drop.height
	var rim := 0.2475 * (1.0 - drop.gathering) * drop.width_squared * mouth * mouth * drop.pressure
	# At the widest point the first-order terms cancel. Retain the
	# quadratic term from integrating the raised and drained patches.
	rim += 0.1875 * mouth * drop.pressure * drop.pressure * drop.gathering * drop.width_squared
	var collar := 0.56 * smoothstep(-1.58, 0.36, h) * smoothstep(-0.86, 0.02, drop.throat)
	if drop.phase == Phase.MERGE:
		# The widest contact patch occurs near the equator of the bead.
		collar = 1.23 * exp(-1.52 * h * h) * smoothstep(0.0, 0.13, drop.elapsed)
	var column := 0.75 * maxf(0.0, h - drop.stretch) * pow(maxf(0.0, drop.throat), 2.0)
	return rim + r * r * r * (collar + column)


func waist_position(drop: Drop) -> Vector3:
	var inset := 0.58 * drop.height + 0.15 * drop.radius
	return drop.center - drop.direction * inset - up.slide(drop.direction) * (0.075 * drop.radius)


## A sufficiently wide bridge can leave a tiny satellite at its narrowest
## point. It inherits a little of the outward momentum and is recaptured
## by the bath while the larger drop is still near the top of its arc.
func update_satellite(drop: Drop) -> void:
	var r := drop.radius
	if drop != pearl_source:
		return
	var fraction := smoothstep(0.16, 0.19, r)
	var point := Vector3.ZERO
	if drop.phase == Phase.DRAW:
		fraction *= smoothstep(drop.span - 0.48 * r, drop.span, drop.height)
		point = waist_position(drop)
	elif drop.phase == Phase.FLIGHT and drop.elapsed < 0.72:
		var t := drop.elapsed
		var fall := 1.52 * drop.origin + up.slide(drop.origin) * 0.33
		point = pearl_start + pearl_velocity * t - fall * t * t
		fraction *= 1.0 - smoothstep(0.52, 0.72, t)
	else:
		return
	var size := r * 0.19 * fraction
	satellite = Vector4(point.x, point.y, point.z, size)
	if size > 0.001:
		var gap := point.length() - contact_radius(point.normalized(), drop)
		var amount := size * size * size * smoothstep(-size, size, gap)
		free_volume += amount
		center_offset -= point * amount
	pass


## The radial integrals of volume and first moment use the third and
## fourth powers respectively. The fine travelling waves are unbudgeted.
func pack_surfaces() -> void:
	collecting.clear()
	active_count = 0
	free_volume = 0.0
	bridge_volume = 0.0
	satellite = Vector4.ZERO
	center_offset = Vector3.ZERO
	for drop in sites:
		if drop.phase == Phase.REST:
			continue
		var r := drop.radius
		var amount := r * r * r * drop.exposed()
		update_satellite(drop)
		var collar := collar_volume(drop)
		free_volume += amount
		bridge_volume += collar
		center_offset -= drop.center * amount + drop.direction * collar
		var p := drop.center
		var axis := drop.wave_origin()
		if drop.gathering > 0.0:
			# Even a balanced mound shifts the first moment. Weight the two
			# footprints by cos(angle) = 1 - chord²/2 before integrating.
			collecting.append(drop)
			var width2 := drop.width_squared
			var shift := 0.375 * width2 * width2 * (1.0 - 0.5 * width2) * drop.gathering
			center_offset -= axis * (shift * drop.pressure * pow(p.length() - drop.height, 3.0))
		var spread := sqrt(smoothstep(0.0, 0.24, drop.elapsed)) if drop.phase == Phase.MERGE else 0.0
		drops[active_count] = Vector4(p.x, p.y, p.z, r)
		necks[active_count] = Vector4(drop.stretch, drop.height, drop.throat, drop.pressure)
		ripples[active_count] = Vector4(axis.x, axis.y, axis.z, spread)
		profiles[active_count] = Vector2(1.0 / drop.width_squared, drop.gathering)
		wavefronts[active_count] = drop.wave_packet()
		active_count += 1
	var volume := 0.0
	var moment := Vector3.ZERO
	for i in SAMPLE_COUNT:
		var n := samples[i]
		var r := radial_profile(n, i)
		volume += r * r * r
		moment += n * (r * r * r * r)
	radius_scale = pow((1.0 - free_volume - bridge_volume) * SAMPLE_COUNT / volume, 1.0 / 3.0)
	center_offset -= moment * (0.75 * pow(radius_scale, 4.0) / SAMPLE_COUNT)
	pass


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("u_mercury_grip", grip)
	material.set_shader_parameter("u_mercury_motion", motion)
	material.set_shader_parameter("u_mercury_swell", swell_phase)
	# Keep the shader's single-precision angle small even on long runs.
	material.set_shader_parameter("u_mercury_shape", Vector2(fposmod(phase, TAU), radius_scale))
	material.set_shader_parameter("u_mercury_up", up)
	material.set_shader_parameter("u_mercury_squeeze", squeeze)
	body.apply(material)
	material.set_shader_parameter("u_mercury_offset", center_offset)
	material.set_shader_parameter("u_drop_count", active_count)
	material.set_shader_parameter("u_satellite", satellite)
	material.set_shader_parameter("u_drops", drops)
	material.set_shader_parameter("u_necks", necks)
	material.set_shader_parameter("u_ripples", ripples)
	material.set_shader_parameter("u_wavefronts", wavefronts)
	material.set_shader_parameter("u_pressure_profiles", profiles)
	pass
