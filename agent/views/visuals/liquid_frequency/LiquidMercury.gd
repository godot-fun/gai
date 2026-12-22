class_name LiquidMercury
extends RefCounted

## Reduced model for MERCURY OCEAN. A pressure pulse draws a bead out of the
## surface. Once the bridge pinches off the bead has its own momentum until
## it intersects the moving body again. Positions are in sculpture space.

const COUNT := 6
const RADII: Array[float] = [0.192, 0.148, 0.168, 0.184, 0.123, 0.151]
const DIRECTIONS: Array[Vector3] = [
	Vector3(0.82, 0.44, -0.37), Vector3(-0.62, -0.43, 0.68),
	Vector3(0.48, -0.42, -0.81), Vector3(-0.47, 0.73, 0.49),
	Vector3(0.38, 0.84, 0.45), Vector3(-0.3, -0.14, -0.94),
]
const SAMPLE_COUNT := 128
const MAX_STEP := 1.0 / 120.0
const PINCH_HEIGHT := 3.16
const DRAW_START := -1.62
const END_SLOPE := 0.98
const BURIED := -2.0

enum Phase { REST, DRAW, FLIGHT, MERGE, PULL }


class Drop extends RefCounted:
	var phase := Phase.REST
	var elapsed := 0.0
	var duration := 0.0
	var axis := Vector3.UP
	var direction := Vector3.UP
	var radius := 0.1
	var center := Vector3.ZERO
	var velocity := Vector3.ZERO
	var height := 0.0
	var speed := 0.0
	var stretch := 1.0
	var stretch_speed := 0.0
	var throat := -1.0
	var pressure := 0.0
	var impact := 0.0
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
		height = size * DRAW_START
		speed = 0.0
		velocity = Vector3.ZERO
		stretch_speed = 0.0
		strain = 0.0
		strain_rate = 0.0
		impact = 0.0
		pass


var sites: Array[Drop] = []
var samples := PackedVector3Array()
## Payloads are ordered by active site. Resting sites cost no distance samples.
var drops := PackedVector4Array()
var necks := PackedVector4Array()
var ripples := PackedVector4Array()
var active_count := 0
var next_site := 0
var next_lift := 0.0
var last_time := -1.0
var last_seed := -1
var cycle := 0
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
	for i in COUNT:
		sites.append(Drop.new())
		drops[i] = Vector4(0.0, 0.0, 0.0, RADII[i])
	for i in SAMPLE_COUNT:
		var y := (i + 0.5) * 2.0 / SAMPLE_COUNT - 1.0
		var a := i * 2.39996323
		var r := sqrt(1.0 - y * y)
		samples.append(Vector3(r * cos(a), y, r * sin(a)))
	pass


func reset(engine: LiquidFrequencyEngine) -> void:
	for site in sites:
		site.phase = Phase.REST
	last_time = engine.time
	last_seed = engine.seed_value
	next_site = 0
	cycle = 0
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
		phase += dt * (0.22 + drive.x * 0.85 + engine.energy * 0.3 + engine.climax.twist * 1.6)
		motion = Vector4((0.606 + drive.x * 1.56) * sin(phase * 0.35), 0.4 + drive.x * 0.74,
			0.19 + 0.10 * drive.z + 0.04 * drive.y, 0.012 + 0.007 * drive.y)
		next_lift -= dt * (1.0 + 0.18 * engine.energy + 0.22 * engine.pressure)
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
	drop.speed += (88.0 * (target - drop.height) - 15.5 * drop.speed) * dt
	drop.speed = clampf(drop.speed, -1.12, 1.06)
	var height := minf(top, drop.height + drop.speed * dt)
	var draw := clampf(inverse_lerp(DRAW_START * drop.radius, top, height), 0.0, 1.0)
	shape_bridge(drop, height, draw)
	if height >= top:
		held = null
		release_drop(drop, clampf(drop.speed * 0.66, 0.41, 0.68))
	elif held != drop and height < 0.0 and drop.speed < 0.0:
		drop.velocity = drop.direction * drop.speed
		land(drop, 0.32)
	pass


func lift(engine: LiquidFrequencyEngine) -> void:
	var i := next_site
	var drop := vacant_site(i)
	var seed_angle := cycle * 1.71 + last_seed * 0.83
	var r := RADII[i] * (1.0 + 0.055 * sin(seed_angle + i * 1.38) + 0.06 * engine.energy)
	var direction := DIRECTIONS[i].normalized().rotated(Vector3.UP, seed_angle)
	if drop == null or held != null or occupied(direction):
		next_lift = 0.32
		return
	drop.begin(direction, r, Phase.DRAW)
	drop.duration = (1.88 + 3.1 * (r - 0.15)) / (1.0 + 0.13 * engine.energy)
	next_site = (i + 1) % COUNT
	next_lift += 2.28 + 0.32 * cos(i * 3.51 + seed_angle)
	if next_site == 0:
		cycle += 1
	pass


func step_drop(drop: Drop, dt: float) -> void:
	drop.elapsed += dt
	match drop.phase:
		Phase.DRAW:
			stretch_bridge(drop)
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


func stretch_bridge(drop: Drop) -> void:
	var t := minf(drop.elapsed / drop.duration, 1.0)
	var r := drop.radius
	var draw := t * t * (3.0 - END_SLOPE + (END_SLOPE - 2.0) * t)
	var height := r * lerpf(DRAW_START, PINCH_HEIGHT, draw)
	shape_bridge(drop, height, draw)
	if t >= 1.0:
		release_drop(drop, r * (PINCH_HEIGHT - DRAW_START) * END_SLOPE / drop.duration)
	pass


func release_drop(drop: Drop, speed: float) -> void:
	drop.phase = Phase.FLIGHT
	drop.elapsed = 0.0
	drop.origin = drop.direction
	drop.strain_rate -= drop.radius * 0.68
	drop.speed = speed
	drop.velocity = drop.direction * speed - up.slide(drop.axis) * 0.095 - up.cross(drop.direction) * 0.075
	pass


func shape_bridge(drop: Drop, height: float, draw: float) -> void:
	var r := drop.radius
	var fall := -up.slide(drop.axis)
	drop.direction = (drop.axis + fall * (0.072 * draw)).normalized()
	drop.height = height
	drop.center = drop.direction * (radial_profile(drop.direction) * radius_scale + height)
	drop.stretch = 1.0 + 0.27 * smoothstep(0.25, 1.0, draw)
	# Inertial thinning of the waist accelerates as it approaches rupture.
	drop.throat = 0.78 * pow(clampf((1.0 - draw) * 1.58, 0.0, 1.0), 0.666667)
	drop.pressure = r * 0.46 * smoothstep(0.03, 0.74, draw)
	pass


## Second surface mode of a free drop. Small beads settle at a higher
## frequency. The axial and two radial stretches have unit determinant.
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
	var pull := 0.84 + 4.5 * maxf(0.0, drop.center.length() - 1.61)
	var acceleration := -drop.direction * pull - up * 0.23
	drop.center += (drop.velocity + 0.5 * dt * acceleration) * dt
	drop.velocity += acceleration * dt
	drop.direction = drop.center.normalized()
	drop.height = drop.center.length() - radial_profile(drop.direction) * radius_scale
	drop.speed = drop.velocity.dot(drop.direction)
	var approach := (1.0 - smoothstep(1.0, 2.25, drop.height / r)) * smoothstep(0.1, 0.65, -drop.speed)
	oscillate(drop, 1.0 + 0.165 * approach, dt)
	drop.throat = -pow(minf(1.0, age * 6.7), 1.40)
	drop.pressure = r * 0.46 * cos(age * 15.0) * exp(-age * 6.8)
	if drop.speed < 0.0 and drop.height <= r * (drop.stretch + 0.17):
		land(drop, clampf(-drop.speed, 0.4, 1.55))
	pass


func land(drop: Drop, strength: float) -> void:
	drop.phase = Phase.MERGE
	drop.origin = drop.direction
	drop.impact = strength
	drop.elapsed = 0.0
	drop.pressure = 0.0
	drop.throat = -1.0
	drop.strain_rate -= drop.radius * 2.05 * strength
	drop.speed *= 0.79
	pass


func absorb(drop: Drop, dt: float) -> void:
	var age := drop.elapsed
	var r := drop.radius
	# Momentum flattens the bead against the bath. The incoming flow first
	# excavates a dimple, then pushes a much slower mound back out.
	drop.speed += (21.0 * (BURIED * r - drop.height) - 7.35 * drop.speed) * dt
	drop.height += dt * drop.speed
	drop.direction = (drop.direction + drop.velocity.slide(drop.direction) * (dt * 0.7 * exp(-age * 8.0))).normalized()
	drop.center = drop.direction * (radial_profile(drop.direction) * radius_scale + drop.height)
	oscillate(drop, 1.0 - drop.impact * 0.22 * exp(-age * 4.2), dt)
	drop.pressure = -r * drop.impact * 0.81 * sin(age * 9.3) * exp(-age * 2.9) * (1.0 - smoothstep(1.20, 1.68, age))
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
	if r <= 0.16:
		return
	var h := drop.height
	var fraction := smoothstep(0.16, 0.19, r)
	var point := Vector3.ZERO
	if drop.phase == Phase.DRAW:
		fraction *= smoothstep(2.68, PINCH_HEIGHT, h / r)
		point = drop.center - drop.direction * (0.58 * h + 0.15 * r) - up.slide(drop.direction) * (0.075 * r)
	elif drop.phase == Phase.FLIGHT and drop.elapsed < 0.72:
		var t := drop.elapsed
		var base := radial_profile(drop.origin) * radius_scale
		var height := r * (0.42 * PINCH_HEIGHT - 0.15) + 0.14 * t - 1.52 * t * t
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
	pass
