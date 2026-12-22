class_name LiquidMercury
extends RefCounted

## Reduced model for MERCURY OCEAN. A pressure pulse draws a bead out of the
## surface. Once the bridge pinches off the bead has its own momentum until
## it intersects the moving body again. Positions are in sculpture space.

const COUNT := 6
const OPENING_AXIS := Vector3(0.82, 0.44, -0.37)
const SAMPLE_COUNT := 128
const MAX_STEP := 1.0 / 120.0
const PINCH_HEIGHT := 3.16
const DRAW_START := -1.62
const BURIED := -2.0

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
	var closing_speed := 0.0
	var feed_speed := 0.0
	var stretch := 1.0
	var stretch_speed := 0.0
	var throat := -1.0
	var pressure := 0.0
	var wave_strength := 0.0
	var origin := Vector3.UP
	var strain := 0.0
	var strain_rate := 0.0

	func begin(normal: Vector3, size: float, state: Phase) -> void:
		phase = state
		axis = normal
		direction = normal
		origin = normal
		radius = size
		elapsed = 0.0
		reach = PINCH_HEIGHT
		return_rate = 1.0
		stretch = 1.0
		throat = -1.0
		pressure = 0.0
		height = size * DRAW_START
		speed = 0.0
		closing_speed = 0.0
		feed_speed = 0.0
		velocity = Vector3.ZERO
		stretch_speed = 0.0
		strain = 0.0
		strain_rate = 0.0
		wave_strength = 0.0
		pass


var sites: Array[Drop] = []
var samples := PackedVector3Array()
## Payloads are ordered by active site. Resting sites cost no distance samples.
var drops := PackedVector4Array()
var necks := PackedVector4Array()
var ripples := PackedVector4Array()
var wave_strengths := PackedFloat32Array()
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
var impact_axis := Vector3.ZERO
var pearl_source: Drop
var held: Drop
var armed := false
var rearm_at := 0.0
var pull_axis := Vector3.ZERO
var pull_height := 0.0
var grip := 0.0

var phase := 0.0
var drive := Vector3.ZERO
var drive_rate := Vector3.ZERO
var up := Vector3.UP
var motion := Vector4.ZERO
var squeeze := 0.0
var squeeze_rate := 0.0
var strain_tensor := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
var radius_scale := 1.0
var center_offset := Vector3.ZERO
var free_volume := 0.0
var bridge_volume := 0.0
var satellite := Vector4.ZERO


func _init() -> void:
	drops.resize(COUNT)
	necks.resize(COUNT)
	ripples.resize(COUNT)
	wave_strengths.resize(COUNT)
	for i in COUNT:
		sites.append(Drop.new())
		drops[i] = Vector4(0.0, 0.0, 0.0, 0.15)
	for i in SAMPLE_COUNT:
		var y := (i + 0.5) * 2.0 / SAMPLE_COUNT - 1.0
		var a := i * 2.39996323
		var r := sqrt(1.0 - y * y)
		samples.append(Vector3(r * cos(a), y, r * sin(a)))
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
	for site in sites:
		site.phase = Phase.REST
	last_time = engine.time
	last_seed = engine.seed_value
	next_site = 0
	current = Vector3.ZERO
	current_target = Vector3.ZERO
	last_axis = Vector3.ZERO
	rebound = 0.0
	since_release = 0.0
	impact_axis = Vector3.ZERO
	pearl_source = null
	strain_tensor = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	held = null
	armed = false
	rearm_at = 0.0
	grip = 0.0
	next_lift = 0.0
	phase = engine.flow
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
		phase += dt * (0.22 * flow + drive.x * 0.85 + engine.energy * 0.3 + engine.climax.twist * 1.6)
		motion = Vector4((0.606 + drive.x * 1.56) * sin(phase * 0.35) + current.x * 0.16, 0.4 + drive.x * 0.74 + current.y * 0.12,
			0.19 + 0.10 * drive.z + 0.04 * drive.y, 0.012 + 0.007 * drive.y)
		next_lift -= dt * (flow + 0.22 * engine.energy + 0.52 * engine.pressure + 0.32 * smoothstep(2.6, 4.8, since_release))
		if next_lift <= 0.0:
			lift(engine)
		for drop in sites:
			if drop.phase != Phase.REST:
				step_drop(drop, dt)
		update_strain()
	pack_surfaces()
	pass


## A draw stretches the whole bath along its axis. The two transverse
## directions contract equally, keeping the first-order volume change zero.
func update_strain() -> void:
	var diagonal := Vector3.ZERO
	var mixed := Vector3.ZERO
	for i in range(-1, COUNT):
		var axis := up
		var amplitude := -squeeze
		if i >= 0:
			var drop := sites[i]
			if drop.phase == Phase.REST:
				continue
			axis = drop.direction
			amplitude = drop.strain
			if drop.phase == Phase.MERGE:
				amplitude *= 1.0 - smoothstep(1.20, 1.68, drop.elapsed)
		diagonal += (axis * axis * 1.5 - Vector3.ONE * 0.5) * amplitude
		mixed += Vector3(axis.y * axis.z, axis.x * axis.z, axis.x * axis.y) * (1.5 * amplitude)
	strain_tensor = Basis(Vector3(diagonal.x, mixed.z, mixed.y), Vector3(mixed.z, diagonal.y, mixed.x), Vector3(mixed.y, mixed.x, diagonal.z))
	pass


## Keep the angular profile in sync with mercury_radius in LiquidSdf.
## Evaluating the very same surface at a bead's foot gives a moving
## contact point, even when the drop lands on the back of a passing wave.
func radial_profile(n: Vector3) -> float:
	var q := Vector2(n.x, n.z).rotated(motion.x + n.y * motion.y)
	var big := sin(q.x * 2.1 + phase * 0.8) * sin(n.y * 2.4 - phase * 0.6) * sin(q.y * 1.8 + phase * 0.55)
	var ripple := sin(10.0 * n.y + 3.2 * sin(q.x * 3.0 + phase) - phase * 2.0 + q.y * 4.0)
	return 1.0 + big * motion.z + ripple * motion.w + n.dot(strain_tensor * n)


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
		pull_height = reach - radial_profile(axis) * radius_scale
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
	drop.begin(axis, 0.158, Phase.PULL)
	held = drop
	pull_axis = axis
	pull_height = reach - radial_profile(axis) * radius_scale
	rearm_at = engine.time + 1.5
	next_lift = maxf(next_lift, 1.2)
	pass


func pull_bridge(drop: Drop, dt: float) -> void:
	var top := drop.radius * PINCH_HEIGHT
	var target := BURIED * drop.radius
	if held == drop:
		drop.axis = drop.axis.lerp(pull_axis, LiquidFrequencyEngine.approach(7.0, dt)).normalized()
		target = clampf(pull_height, target, top + 0.12)
	elif drop.height > 0.72 * top and drop.speed >= 0.0:
		target = top + 0.08
	feed_bridge(drop, target, top, 9.4, dt)
	if drop.phase == Phase.FLIGHT:
		held = null
	elif held != drop and drop.height < -0.8 * drop.radius and drop.speed < 0.0:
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
		var height := radial_profile(n) - 1.0
		var score := 2.4 * height + 0.21 * n.dot(current) + 0.72 * rim * rebound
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
	drop.begin(axis, radius, Phase.DRAW)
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
	last_axis = axis
	current_target = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	next_site = (next_site + 1) % COUNT
	# A broad crest leaves less liquid for its neighbours. Short-lived
	# surges can still draw up two beads before either has returned.
	var cost := 0.27 * pow(radius / 0.16, 3.0)
	next_lift += rng.randf_range(0.64, 3.25) + cost
	if opening:
		next_lift = maxf(next_lift, 2.28)
	opening = false
	pass


func step_drop(drop: Drop, dt: float) -> void:
	# On contact, elapsed tracks capillary time for the neck, ripple and
	# strain together. The incoming velocity stays in real seconds.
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
	var stress := 0.42 * drop.pressure if drop.phase == Phase.DRAW or drop.phase == Phase.PULL else 0.0
	drop.strain_rate += (32.0 * (stress - drop.strain) - 4.6 * drop.strain_rate) * dt
	drop.strain += drop.strain_rate * dt
	pass


## A release briefly draws fluid away from other crests. On re-entry
## the rim travels over the metal with the same speed as in sd_mercury.
## Delay its push until the front reaches this site.
func surface_head(axis: Vector3) -> float:
	var head := 0.21 * smoothstep(2.65, 4.85, since_release)
	head -= 0.16 * (1.0 - smoothstep(0.0, 0.68, since_release))
	for wave in sites:
		if wave.phase != Phase.MERGE or wave.elapsed >= 1.6:
			continue
		var age := wave.elapsed
		var distance := axis.distance_to(wave.origin) - (age * 1.12 + 0.82 * wave.radius)
		var width := 0.24 + 0.18 * age
		head += 0.25 * wave.wave_strength * exp(-1.9 * age - distance * distance / (width * width))
	return head


## The target height is the sum of two overlapping feeds. A damped
## meniscus lags this pressure, occasionally retreats, then either pinches
## or drains back in place. Use its actual launch speed for the free bead.
func stretch_bridge(drop: Drop, dt: float) -> void:
	var t := drop.elapsed / drop.duration
	var first := smoothstep(0.0, drop.rise, t)
	var second := smoothstep(drop.refill, 1.08, t)
	var pause := smoothstep(0.65 * drop.rise, 0.70, t) * (1.0 - smoothstep(0.70, 1.03, t))
	var head := drop.crest * first + (drop.supply - drop.crest) * second - drop.loss * pause
	head += (0.135 * drive.z + surface_head(drop.direction) + 0.46 * squeeze) * first
	head *= 1.0 - smoothstep(1.095, 1.52, t)
	# A long, heavy column rising from an existing bulge needs less
	# extra height to break. Re-evaluate the load as the bath moves.
	var radius := radial_profile(drop.direction) * radius_scale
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
	var damping := 1.54 + 0.15 * absf(drop.feed_speed)
	drop.feed_speed += omega * (omega * (target - drop.height) - damping * drop.feed_speed) * dt
	var fullness := smoothstep(1.46, 1.76, drop.center.length() + drop.radius)
	var terminal := lerpf(0.78, 0.39, fullness)
	var limit := 1.05 if drop.feed_speed < 0.0 else lerpf(1.28, terminal, smoothstep(0.0, top, drop.height))
	drop.speed = drop.feed_speed / pow(1.0 + pow(drop.feed_speed / limit, 4.0), 0.25)
	drop.height += drop.speed * dt
	var draw := clampf(inverse_lerp(DRAW_START * drop.radius, top, drop.height), 0.0, 1.0)
	var previous := drop.direction
	var fall := -up.slide(drop.axis)
	drop.direction = (drop.axis + fall * (0.072 * draw)).normalized()
	drop.center = drop.direction * (radial_profile(drop.direction) * radius_scale + drop.height)
	if dt > 0.0:
		var lateral := (drop.direction - previous).slide(drop.direction) * (drop.center.length() / dt)
		drop.velocity = drop.direction * drop.speed + lateral.limit_length(0.32)
	drop.span = top
	shape_bridge(drop, draw, dt)
	if drop.height >= top:
		since_release = 0.0
		drop.phase = Phase.FLIGHT
		drop.elapsed = 0.0
		drop.origin = drop.direction
		drop.wave_strength = drop.pressure / (drop.radius * 0.46)
		drop.strain_rate -= drop.radius * 0.68 * drop.wave_strength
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
	drop.height = drop.center.length() - radial_profile(drop.direction) * radius_scale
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
		rebound = clampf(rebound + strength * pow(drop.radius / 0.19, 3.0), 0.0, 1.4)
	drop.phase = Phase.MERGE
	drop.return_rate = clampf(pow(0.17 / drop.radius, 0.84) * (0.83 + 0.245 * strength), 0.74, 1.54)
	drop.origin = drop.direction
	drop.wave_strength = strength
	drop.elapsed = 0.0
	drop.pressure = 0.0
	drop.throat = -1.0
	drop.strain_rate -= drop.radius * 2.05 * strength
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
	var surface := radial_profile(drop.direction) * radius_scale
	var depth := lerpf(drop.center.length() - surface, drop.height, smoothstep(0.0, 0.28, age))
	drop.speed += rate * (21.0 * rate * (BURIED * r - depth) - 7.95 * drop.speed) * dt
	drop.height = depth + dt * drop.speed
	drop.center = drop.direction * (surface + drop.height)
	oscillate(drop, 1.0 - drop.wave_strength * 0.22 * exp(-age * 4.2), dt)
	drop.pressure = -r * drop.wave_strength * 0.81 * sin(age * 9.3) * exp(-age * 2.9) * (1.0 - smoothstep(1.20, 1.68, age))
	if age >= 1.68:
		drop.phase = Phase.REST
	pass


## Integrate the same two Gaussian footprints as sd_mercury. On the unit
## sphere squared chord length is uniform on [0, 4], so their weighted
## mean is (1.34 / 2 - 0.34) * 6.9 * r² / 4. The bridge and the blend
## with the bulb are approximated by a flared collar, in sphere volumes.
func collar_volume(drop: Drop) -> float:
	var r := drop.radius
	var h := drop.height / r
	var mouth := drop.center.length() - drop.height
	var rim := 1.708 * r * r * mouth * mouth * drop.pressure
	var collar := 0.56 * smoothstep(-1.58, 0.36, h) * smoothstep(-0.86, 0.02, drop.throat)
	if drop.phase == Phase.MERGE:
		# The widest contact patch occurs near the equator of the bead.
		collar = 1.23 * exp(-1.52 * h * h) * smoothstep(0.0, 0.13, drop.elapsed)
	var column := 0.75 * maxf(0.0, h - drop.stretch) * pow(maxf(0.0, drop.throat), 2.0)
	return rim + r * r * r * (collar + column)


## A sufficiently wide bridge can leave a tiny satellite at its narrowest
## point. It inherits a little of the outward momentum and is recaptured
## by the bath while the larger drop is still near the top of its arc.
func update_satellite(drop: Drop) -> void:
	var r := drop.radius
	if drop != pearl_source:
		return
	var h := drop.height
	var fraction := smoothstep(0.16, 0.19, r)
	var point := Vector3.ZERO
	if drop.phase == Phase.DRAW:
		fraction *= smoothstep(drop.span - 0.48 * r, drop.span, h)
		point = drop.center - drop.direction * (0.58 * h + 0.15 * r) - up.slide(drop.direction) * (0.075 * r)
	elif drop.phase == Phase.FLIGHT and drop.elapsed < 0.72:
		var t := drop.elapsed
		var base := radial_profile(drop.origin) * radius_scale
		var height := 0.42 * drop.span - 0.15 * r + 0.14 * drop.wave_strength * t - 1.52 * t * t
		point = drop.origin * (base + height) - up.slide(drop.origin) * (0.075 * r + 0.33 * t * t)
		fraction *= 1.0 - smoothstep(0.52, 0.72, t)
	else:
		return
	var size := r * 0.19 * fraction
	if size > satellite.w:
		satellite = Vector4(point.x, point.y, point.z, size)
	pass


## The radial integrals of volume and first moment use the third and
## fourth powers respectively. The fine travelling waves are unbudgeted.
func pack_surfaces() -> void:
	active_count = 0
	free_volume = 0.0
	bridge_volume = 0.0
	satellite = Vector4.ZERO
	center_offset = Vector3.ZERO
	for drop in sites:
		if drop.phase == Phase.REST:
			continue
		var r := drop.radius
		var cap := clampf(0.5 + 0.5 * drop.height / (r * drop.stretch), 0.0, 1.0)
		var amount := r * r * r * cap * cap * (3.0 - 2.0 * cap)
		update_satellite(drop)
		var collar := collar_volume(drop)
		free_volume += amount
		bridge_volume += collar
		center_offset -= drop.center * amount + drop.direction * collar
		var p := drop.center
		var axis := drop.origin
		var age := -2.0
		if drop.phase == Phase.FLIGHT:
			age = -drop.elapsed
		elif drop.phase == Phase.MERGE:
			age = drop.elapsed
		drops[active_count] = Vector4(p.x, p.y, p.z, r)
		necks[active_count] = Vector4(drop.stretch, drop.height, drop.throat, drop.pressure)
		ripples[active_count] = Vector4(axis.x, axis.y, axis.z, age)
		wave_strengths[active_count] = drop.wave_strength
		active_count += 1
	free_volume += satellite.w * satellite.w * satellite.w
	var volume := 0.0
	var moment := Vector3.ZERO
	for n in samples:
		var r := radial_profile(n)
		volume += r * r * r
		moment += n * (r * r * r * r)
	radius_scale = pow((1.0 - free_volume - bridge_volume) * SAMPLE_COUNT / volume, 1.0 / 3.0)
	center_offset -= moment * (0.75 * pow(radius_scale, 4.0) / SAMPLE_COUNT)
	pass


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("u_mercury_grip", grip)
	material.set_shader_parameter("u_mercury_motion", motion)
	material.set_shader_parameter("u_mercury_shape", Vector2(phase, radius_scale))
	material.set_shader_parameter("u_mercury_up", up)
	material.set_shader_parameter("u_mercury_strain", strain_tensor)
	material.set_shader_parameter("u_mercury_offset", center_offset)
	material.set_shader_parameter("u_drop_count", active_count)
	material.set_shader_parameter("u_satellite", satellite)
	material.set_shader_parameter("u_drops", drops)
	material.set_shader_parameter("u_necks", necks)
	material.set_shader_parameter("u_ripples", ripples)
	material.set_shader_parameter("u_wave_strengths", wave_strengths)
	pass
