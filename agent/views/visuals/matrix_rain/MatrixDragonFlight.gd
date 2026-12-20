extends RefCounted

## Each storm has its own random stream. Only the flight clock can start a new
## crossing. Rendering more frames, resizing or drawing rain consumes no rolls.
const DragonPath := preload("res://agent/views/visuals/matrix_rain/MatrixDragonPath.gd")
const Glimpse := preload("res://agent/views/visuals/matrix_rain/MatrixDragonGlimpse.gd")
const Passage := DragonPath.Passage
const STEP := 18.0
const REASONING_BOOST := 0.24
const BODY_STEPS := 80
const TAIL_STEPS := 10
const CLOUD_FEATHER := 145.0
const CLOUD_TRAVEL := 3600.0

var rng := RandomNumberGenerator.new()
var path := DragonPath.new()
var glimpse := Glimpse.new()
var pass_index := -1
var consecutive_glimpses := 0
var trips_since_glimpse := 0
var takeoff := 0.0
var duration := 0.0
var next_takeoff := 0.0
var entry_weight := 0.0
var exit_weight := 0.0
var spine := PackedVector4Array()
var view := Vector2.ZERO
var unit := 1.0
var facing := 1.0
var distance := 0.0
var airborne := false
var cloud_presence := 0.0
var cloud_bank := Vector4.ZERO
var detail := Vector4.ZERO
var immersion := Vector4.ZERO
var tilt := 0.0
var head := Vector2.ZERO
var antler_tip := Vector2.ZERO
var pearl := Vector2.ZERO


func _init() -> void:
	spine.resize(BODY_STEPS + TAIL_STEPS + 1)
	rng.randomize()
	restart()
	pass


func restart() -> void:
	pass_index = -1
	consecutive_glimpses = 0
	trips_since_glimpse = 0
	takeoff = 0.0
	duration = 0.0
	airborne = false
	cloud_presence = 0.0
	cloud_bank = Vector4.ZERO
	detail = Vector4.ZERO
	immersion = Vector4.ZERO
	distance = 0.0
	# A brief, variable prelude lets the rain arrive first even on short runs.
	next_takeoff = 0.05 + 2.35 * pow(rng.randf(), 2.0)
	pass


## Keep a dive and its return together. Between longer journeys the dragon
## may stir a cloud twice, but never repeat the same local gesture in a row.
func choose_passage() -> DragonPath.Passage:
	if pass_index > 0 and path.passage == Passage.DIVE:
		return Passage.EMERGE
	var chance := 0.46 if pass_index == 0 else 0.58
	if consecutive_glimpses > 0:
		chance = 0.31 if consecutive_glimpses == 1 else 0.0
	var roll := rng.randf()
	if trips_since_glimpse >= 2 or roll < chance:
		if consecutive_glimpses > 0:
			return Passage.ROLL if path.passage == Passage.PEEK else Passage.PEEK
		return Passage.PEEK if rng.randf() < 0.57 else Passage.ROLL
	var dive_chance := 0.68 if pass_index == 0 else 0.48
	return Passage.DIVE if roll < lerpf(chance, 1.0, dive_chance) else Passage.THROUGH


func choose_timing(kind: DragonPath.Passage, previous_span: float) -> void:
	# Give a similar beat two chances to change. Short and long passages
	# can still follow one another in any order.
	for attempt in 3:
		match kind:
			Passage.PEEK: duration = rng.randf_range(4.9, 6.7)
			Passage.ROLL: duration = rng.randf_range(3.9, 5.6)
			Passage.THROUGH: duration = rng.randf_range(7.4, 11.2)
			_: duration = rng.randf_range(5.9, 8.1)
		var rest: float
		if kind == Passage.PEEK or kind == Passage.ROLL:
			rest = rng.randf_range(0.8, 3.6)
		elif kind == Passage.DIVE:
			rest = rng.randf_range(0.85, 2.85)
		else:
			rest = 0.45 + 6.2 * pow(rng.randf(), 2.1)
		next_takeoff = takeoff + duration + rest
		if pass_index == 0 or absf(duration + rest - previous_span) >= 1.5:
			break
	pass


func begin_pass() -> void:
	var previous_span := next_takeoff - takeoff
	pass_index += 1
	takeoff = next_takeoff
	distance = 0.0
	var kind := choose_passage()
	choose_timing(kind, previous_span)
	if kind == Passage.PEEK or kind == Passage.ROLL:
		consecutive_glimpses += 1
		trips_since_glimpse = 0
		path.choose(rng, kind)
		glimpse.choose(rng)
		var look_left := path.entry.x >= 0.5 if kind == Passage.PEEK else rng.randf() < 0.5
		facing = 1.0 if look_left else -1.0
	else:
		consecutive_glimpses = 0
		if kind != Passage.EMERGE:
			trips_since_glimpse += 1
		entry_weight = rng.randf_range(0.012, 0.036) if kind == Passage.EMERGE else rng.randf_range(0.045, 0.11)
		exit_weight = rng.randf_range(0.16, 0.32)
		path.choose(rng, kind)
		facing = signf(path.entry.x - path.exit_point.x)
	view = Vector2.ZERO
	pass


## Store the projection scale in the length of each normal (zw). The same
## packed bones can describe a crossing, a local arch or a more tightly wound coil.
static func write_normals(joints: PackedVector4Array, direction: float, span: int = 2) -> void:
	for i in joints.size():
		var a := joints[maxi(0, i - span)]
		var b := joints[mini(joints.size() - 1, i + span)]
		var normal := Vector2(a.y - b.y, b.x - a.x).normalized() * direction * joints[i].z
		joints[i].z = normal.x
		joints[i].w = normal.y
	pass


## A second, smaller wave runs from the neck into the flexible end of the tail.
func pose(clock: float) -> void:
	for i in spine.size():
		var p := path.sample_track(distance - i * STEP)
		var u := float(i) / BODY_STEPS
		var scale := unit * DragonPath.FOCAL / p.z
		var sway := sin(2.18 * clock - u * 10.2) * (10.0 + 32.0 * u)
		sway += 17.0 * cos(clock * 3.47 - u * 19.0) * u * u
		var center := view * 0.5 + Vector2(p.x, p.y + sway) * scale
		spine[i] = Vector4(center.x, center.y, scale, 0.0)
	write_normals(spine, facing)
	var neck := spine[0]
	head = Vector2(neck.x, neck.y)
	var scale := Vector2(neck.z, neck.w).length()
	# Look ahead into a turn. A longer chord keeps the pearl from whipping
	# around the head at the tightest bends, particularly in tall windows.
	var look_ahead := maxf(150.0, view.y / unit * 0.13)
	var ahead := path.sample_track(distance + look_ahead)
	var behind := path.sample_track(distance - look_ahead)
	var chord := (behind / behind.z - ahead / ahead.z) * facing
	var width := maxf(chord.x, 0.50 * look_ahead / DragonPath.FOCAL)
	tilt = clampf(atan2(chord.y, width) * 0.67, -0.72, 0.72)
	tilt -= facing * (0.055 + 0.055 * sin(clock * 2.7))
	antler_tip = head + Vector2(89.0 * facing, -181.0).rotated(tilt) * scale
	var lead := Vector2((-206.0 + 10.0 * cos(clock)) * facing, 55.0 + 15.0 * sin(1.48 * clock))
	pearl = head + lead.rotated(tilt) * scale
	if path.passage != Passage.THROUGH:
		update_cloud(absf(lead.x))
	pass


## A fixed distance along the spine marks the cloud surface. Positive offsets
## lead the head (the pearl), negative offsets trail it (the back and tail).
## The shader evaluates the same profile for each individual glyph.
func exposure(offset: float = 0.0) -> float:
	if not airborne:
		return 0.0
	if path.passage == Passage.ROLL:
		return smoothstep(-immersion.z, immersion.z, immersion.w - absf(immersion.x + offset))
	if path.passage == Passage.PEEK:
		offset = minf(offset, 125.0)
	if immersion.y == 0.0:
		return 1.0
	return smoothstep(-immersion.z, immersion.z, (immersion.x + offset) * immersion.y)


func pose_glimpse(phase: float, departure: float) -> void:
	if path.passage == Passage.PEEK:
		glimpse.peek(spine, view, path.entry, unit, facing, phase, duration, departure)
	else:
		glimpse.roll(spine, STEP, view, path.entry, unit, facing, phase, departure)
		write_normals(spine, facing)
	tilt = glimpse.tilt
	detail = glimpse.detail
	cloud_bank = glimpse.bank
	immersion = glimpse.immersion
	head = Vector2(spine[0].x, spine[0].y)
	antler_tip = Vector2.ZERO
	pearl = Vector2.ZERO
	pass


func update_cloud(lead: float) -> void:
	var diving := path.passage == Passage.DIVE
	var center := (path.exit_point if diving else path.entry) * view
	var delta := distance - (path.exit_distance if diving else path.entry_distance)
	immersion = Vector4(delta, -1.0 if diving else 1.0, CLOUD_FEATHER, lead)
	var gather := smoothstep(-1020.0, -200.0, delta) if diving else smoothstep(0.0, 270.0, distance)
	var scatter := smoothstep(840.0, 1940.0, delta) if diving else smoothstep(150.0, 1240.0, delta)
	var glow := 1.0 - smoothstep(20.0, 390.0, absf(delta + 110.0))
	cloud_bank = Vector4(center.x, center.y, gather * (1.0 - scatter), glow)
	pass


## Stretch the visible sky when resizing, not the time spent behind a cloud.
## Both ends have a fixed hidden run. Blend the extra distance smoothly
## before a dive or after emergence so the nose never backs out of the mist.
func travel_distance(progress: float, total: float) -> float:
	if path.passage == Passage.THROUGH:
		return progress * total
	var stretch := smoothstep(0.0, 0.40, progress) if path.passage == Passage.DIVE else smoothstep(0.25, 1.0, progress)
	return progress * CLOUD_TRAVEL + stretch * (total - CLOUD_TRAVEL)


## Consume skipped passes without baking their curves. The gap starts only
## after the last joint has left the screen or followed the head into cloud.
func advance(size: Vector2, clock: float, departure: float = 0.0) -> void:
	unit = minf(size.x / 1050.0, size.y / 720.0)
	cloud_bank = Vector4.ZERO
	detail = Vector4.ZERO
	immersion = Vector4.ZERO
	while clock >= next_takeoff:
		begin_pass()
	airborne = pass_index >= 0 and clock < takeoff + duration
	if not airborne:
		cloud_presence = 0.0
		return
	var t := clock - takeoff
	cloud_presence = smoothstep(0.0, 1.2, minf(t, duration - t))
	var phase := t / duration
	if path.is_glimpse():
		view = size
		pose_glimpse(phase, departure)
		return
	if view != size:
		view = size
		path.project(view / unit)
	# A quick arrival eases into a glide, then the dragon accelerates away.
	var travel := phase * (1.0 - entry_weight - exit_weight)
	travel += entry_weight * (1.0 - pow(1.0 - phase, 12.0)) + exit_weight * smoothstep(0.43, 1.0, phase)
	var total := path.get_baked_length() + (BODY_STEPS + TAIL_STEPS) * STEP
	distance = travel_distance(travel, total)
	# Stopping must never pull a waiting dragon into view.
	if departure > 0.0 and distance >= path.entry_distance:
		distance = lerpf(distance, total, departure * departure)
	pose(clock + departure * 0.54)
	pass
