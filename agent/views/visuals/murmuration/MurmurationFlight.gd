extends RefCounted

## Moving cross sections of a flock. Each bird keeps its own place along the flight,
## across a curved sheet and through its thickness. Turning the sheet edge-on makes
## a dense crease without attracting thousands of birds to the same point.

const Duet := preload("res://agent/views/visuals/murmuration/MurmurationDuet.gd")
const SAMPLES := 128
const CENTER := 0
const SPAN := 1
const BEND := 2
const DEPTH := 3
const BRANCH := 4
const ROWS := 8
const FIRST_GLIDE := 5.0
const GLIDE_INTERVAL := 37.0
const OPENINGS := [2.87, 8.26, 13.93, 18.74]

## Catmull-Rom waypoints in the usable sky. The third coordinate is distance toward
## the viewer. Successive turns carry the front of the flock back across its wake.
const COURSE := [
	Vector3(0.10, 0.66, -0.30), Vector3(0.31, 0.34, -0.13), Vector3(0.61, 0.54, 0.21),
	Vector3(0.83, 0.24, 0.02), Vector3(0.57, 0.21, -0.32), Vector3(0.46, 0.64, 0.04),
	Vector3(0.16, 0.53, 0.33), Vector3(0.31, 0.22, -0.06), Vector3(0.72, 0.61, -0.19),
	Vector3(0.88, 0.44, 0.14), Vector3(0.62, 0.22, 0.36), Vector3(0.28, 0.63, 0.02),
	Vector3(0.18, 0.34, -0.36), Vector3(0.57, 0.40, 0.06), Vector3(0.75, 0.73, 0.29),
	Vector3(0.88, 0.35, -0.04), Vector3(0.58, 0.17, -0.30), Vector3(0.36, 0.53, -0.03),
	Vector3(0.59, 0.69, 0.34), Vector3(0.73, 0.36, 0.08), Vector3(0.33, 0.19, -0.12),
]

var duet := Duet.new()
var duet_rate := 0.0
var clock := 0.0
var progress := 0.0
var reach := 0.0
var focus := 0.0
var heat := 0.0
var gathering := 0.0
var orbit_time := 0.0
var orbit_form := Vector3.ZERO
var separation := 0.0
var opening := 0
var anchor := Vector2.ZERO
var split := Vector2.ZERO
var glide := 0.0
var beat := 0.0
var shoulder := Vector3.ZERO
var forward := Vector3.ZERO
var across := Vector3.ZERO
var sky := Vector2.ONE
var top := 0.0
var scale := 1.0
var points := PackedVector3Array()
var speeds := PackedVector3Array()
var records := Image.create_empty(SAMPLES, ROWS * 2, false, Image.FORMAT_RGBF)


func _init() -> void:
	points.resize(SAMPLES * ROWS)
	speeds.resize(SAMPLES * ROWS)
	pass


func reset(extent: Vector2, session_id: int) -> void:
	clock = -1.0 / 60.0
	opening = posmod(session_id - 1, OPENINGS.size())
	progress = OPENINGS[opening]
	reach = 2.98
	focus = 0.0
	heat = 0.0
	gathering = 0.0
	orbit_time = 0.0
	anchor = Vector2.ZERO
	split = Vector2.ZERO
	speeds.fill(Vector3.ZERO)
	layout(extent)
	# Prime the derivatives before the first visible frame.
	sample(0.0)
	advance(1.0 / 60.0, false, 0.0, Vector2.ZERO, Vector2.ZERO)
	pass


func layout(extent: Vector2) -> void:
	var previous_sky := sky
	var previous_scale := scale
	top = minf(AgentLayout.toolbar_height, extent.y * 0.18)
	sky = extent - Vector2(0.0, top)
	scale = minf(sky.x, sky.y) / 672.0
	# Retain the last flight direction while dragging a window or paused.
	var ratio := Vector3(sky.x / previous_sky.x, sky.y / previous_sky.y, scale / previous_scale)
	for i in speeds.size():
		speeds[i] *= ratio
	pass


func advance(delta: float, reasoning: bool, energy: float, primary: Vector2, secondary: Vector2) -> void:
	clock += delta
	focus = lerpf(focus, 1.0 if reasoning else 0.0, 1.0 - exp(-delta * 2.1))
	heat = lerpf(heat, energy, 1.0 - exp(-delta * 3.8))
	progress += delta * (0.63 - 0.17 * focus + 0.38 * heat + 0.05 * sin(clock * 0.81))
	var length := 3.06 - 0.72 * focus + 0.85 * heat + 0.32 * sin(clock * 0.59)
	reach = lerpf(reach, length, 1.0 - exp(-delta * 0.78))
	var active := primary != Vector2.ZERO
	var follow := 1.0 - exp(-delta * 3.2)
	if active:
		var margin := Vector2.ONE * minf(sky.x, sky.y) * 0.31
		var inset := Vector2(0.0, top)
		primary = primary.clamp(inset + margin, inset + sky - margin)
		secondary = secondary.clamp(inset + margin, inset + sky - margin)
		if gathering < 0.001:
			anchor = primary
			split = Vector2.ZERO
		else:
			anchor = anchor.lerp(primary, follow)
		split = split.lerp(secondary - primary, follow)
	gathering = move_toward(gathering, 1.0 if active else 0.0, delta * 0.84)
	orbit_time = orbit_time + delta if gathering > 0.0 else 0.0
	sample(delta)
	pass


func course(at: float) -> Vector3:
	var index := floori(at)
	var start: Vector3 = COURSE[posmod(index, COURSE.size())]
	return start.cubic_interpolate(COURSE[posmod(index + 1, COURSE.size())], COURSE[posmod(index - 1, COURSE.size())],
			COURSE[posmod(index + 2, COURSE.size())], at - index)


## Two branches of the same flock. Each cross section consists of a centre and
## three axes. Store their derivatives too, so turns follow the actual motion.
func sample(delta: float) -> void:
	var unit := minf(sky.x, sky.y)
	var phase := clock * 0.69
	var velocity_blend := 1.0 - exp(-14.0 * delta)
	var passage := wrapf(clock - FIRST_GLIDE, -GLIDE_INTERVAL * 0.5, GLIDE_INTERVAL * 0.5)
	separation = smoothstep(0.04, 0.46, split.length() / unit)
	# Each figure returns to a circular flight before the next turn.
	var turn := maxf(0.0, orbit_time - 2.78) / 9.0
	orbit_form = Vector3.ZERO
	orbit_form[floori(turn) % 3] = smoothstep(0.0, 1.0, 0.5 - 0.5 * cos(TAU * turn))
	glide = smoothstep(-2.60, -0.71, passage) * (1.0 - smoothstep(0.58, 2.65, passage))
	var previous := duet.weight
	duet.sample(clock, GLIDE_INTERVAL, sky, top, opening, gathering)
	if delta > 0.0:
		duet_rate = (duet.weight - previous) / delta
	if glide > 0.0:
		pose_glide(passage, unit)
	for i in SAMPLES:
		var u := float(i) / (SAMPLES - 1)
		var at := progress - reach * (1.0 - u)
		var center := course(at)
		center.x += 0.036 * sin(phase * 0.71 + at * 1.7)
		center.y += 0.074 * sin(phase + at * 2.1) + 0.025 * sin(4.1 * at - phase * 0.49)
		center = Vector3(center.x * sky.x, top + (0.052 + center.y * 0.91) * sky.y, center.z * unit)

		# The leading edge enters a roost first. The rear continues to fly through
		# the previous turn until the change of direction reaches it.
		var orbit := smoothstep(0.24 * (1.0 - u), 1.0 - 0.24 * u, gathering)
		var wave := u * TAU - phase * 1.83
		var taper := pow(maxf(0.0, sin(PI * u)), 0.56)
		var width := unit * (0.04 + taper * (0.165 + 0.054 * sin(wave) + 0.046 * cos(wave * 1.91 + phase)))
		width *= (0.45 + 0.83 * u) * (1.0 + 0.19 * focus - 0.21 * heat - 0.14 * orbit)
		var twist := u * 5.7 - phase * 1.24 + 0.76 * sin(wave * 1.47)
		var slant := 0.81 * sin(phase * 0.87 + u * 5.12) + 0.35 * sin(wave * 2.3)
		var cross_axis := Vector3(sin(slant), cos(slant), 0.0)
		var along := Vector3(cross_axis.y, -cross_axis.x, 0.0)
		var span := width * (cross_axis * cos(twist) + Vector3.BACK * sin(twist) + along * 0.29)
		var bend := width * (along * (0.64 + 0.44 * sin(wave)) + cross_axis * 0.71 * sin(twist))
		var depth := width * (Vector3.BACK * cos(twist) - cross_axis * sin(twist) - along * 0.42)
		var fork := unit * taper * Vector3(0.106 * cos(wave * 0.78), 0.183 * sin(wave + 1.7), 0.23)
		fork *= 0.54 + 0.46 * sin(phase * 0.74)
		var flock := Transform3D(span, bend, depth, center)
		var branch := Transform3D(span * 0.65, bend * -0.57, depth * 0.79, center + fork)
		if orbit > 0.0:
			flock = blend_frame(flock, vortex(u, unit, false), orbit)
			branch = blend_frame(branch, vortex(u, unit, true), orbit)
		if glide > 0.0 and orbit < 1.0:
			# Stagger the turn instead of easing the whole shape twice. A new
			# roost can interrupt the glide at any point in the stroke.
			var tip := absf(2.0 * u - 1.0)
			var spread := smoothstep(-2.6 + 0.49 * tip, -0.71, passage)
			var release := smoothstep(0.58, 2.65 - 0.48 * tip, passage)
			flock = blend_frame(flock, wing_section(u), spread * (1.0 - release) * (1.0 - orbit))
			branch = blend_frame(branch, body_section(u), glide * (1.0 - orbit))
		set_frame(0, i, flock, delta, velocity_blend)
		set_frame(BRANCH, i, branch, delta, velocity_blend)
	pass


## A tool rolls up the flock. The inner stream winds in front of the outer
## one, then moves to a second centre when another tool is far enough away.
## A sustained call folds the ring into a figure eight, a trefoil knot,
## then a five-lobed rosette. Carry the tangent around every crossing so
## the front and back edges of a stream stay separate in projection.
func vortex(u: float, unit: float, inner: bool) -> Transform3D:
	var crossing := orbit_form.x
	var knot := orbit_form.y
	var petals := orbit_form.z
	var origin := anchor + split if inner else anchor
	var arc := u * 7.82 + 1.17 * clock + 0.23 * sin(0.84 * clock + u * TAU)
	if inner:
		arc += 2.57 + 0.62 * sin(0.81 * clock)
	var tilt := 0.31 * sin(0.63 * clock) - 0.14 + (0.62 if inner else 0.0) * separation
	var pitch := 0.83 + 0.129 * cos(0.73 * clock)
	var sweep := lerpf(sin(arc), sin(2.0 * arc), crossing)
	var slope := lerpf(cos(arc), 2.0 * cos(2.0 * arc), crossing)
	var radial := Vector3((1.13 + 0.29 * crossing) * cos(arc), pitch * sweep, 0.56 * sin(arc))
	var tangent := Vector3(-sin(arc), pitch * slope, 0.56 * cos(arc))
	if knot > 0.0:
		var loop := Vector3(0.427 * (sin(arc) + 2.0 * sin(2.0 * arc)), 0.382 * (cos(arc) - 2.0 * cos(2.0 * arc)), -0.67 * sin(3.0 * arc))
		var direction := Vector3(0.427 * (cos(arc) + 4.0 * cos(2.0 * arc)), 0.382 * (4.0 * sin(2.0 * arc) - sin(arc)), -2.01 * cos(3.0 * arc))
		var twist := Basis(Vector3.UP, 0.38 * sin(clock * 0.53)) * Basis(Vector3.RIGHT, 0.27 * sin(clock * 0.41))
		radial = radial.lerp(twist * loop, knot)
		tangent = tangent.lerp(twist * direction, knot)
	if petals > 0.0:
		var theta := arc + (PI / 5.0 if inner else 0.0)
		var bloom := 1.01 + 0.31 * cos(5.0 * arc)
		var angle := theta - 0.096 * sin(5.0 * arc)
		var spoke := Vector3(cos(angle), 0.93 * sin(angle), 0.0)
		var sweep_axis := Vector3(-sin(angle), 0.93 * cos(angle), 0.0)
		var loop := spoke * bloom + Vector3.BACK * 0.57 * sin(5.0 * arc)
		var direction := sweep_axis * bloom * (1.0 - 0.48 * cos(5.0 * arc)) - spoke * 1.55 * sin(5.0 * arc)
		radial = radial.lerp(loop, petals)
		tangent = tangent.lerp(direction + Vector3.BACK * 2.85 * cos(5.0 * arc), petals)
	tangent = tangent.normalized()
	var roll := 2.0 * arc - clock * 1.43
	var size := unit * (1.0 - 0.20 * separation)
	var radius := 0.209 + 0.137 * u + 0.019 * sin(roll * 1.24)
	var width := 0.049 + 0.064 * sin(PI * u) + 0.012 * cos(roll)
	width *= 1.0 - 0.51 * knot - 0.33 * petals
	if inner:
		radius *= 0.70 + 0.21 * separation + 0.135 * knot
		width *= 0.58 + 0.24 * separation
	var centre := radial * radius + Vector3.BACK * (0.024 * cos(3.0 * arc) + (0.16 if inner else 0.0))
	var span := width * (radial + tangent * (0.85 + 0.41 * sin(roll)))
	var bend := width * (0.33 * radial + 0.46 * tangent + 0.52 * Vector3.BACK)
	var depth := width * (0.79 * Vector3.BACK + 0.19 * radial + 0.62 * tangent)
	var result := Transform3D(span * size, bend * size, depth * size, centre * size).rotated(Vector3.BACK, tilt)
	result.origin += Vector3(origin.x, origin.y, 0.0)
	return result


## Once in a long pass, the two sheets line up in perspective: one describes
## both wings, the other the breast and trailing tail. They never stop flying.
func pose_glide(t: float, unit: float) -> void:
	var radius := minf(sky.x * 0.424, unit * (0.706 + 0.047 * t))
	var bank := 0.40 + 0.19 * sin(t * 1.39)
	var mirror := 1.0 if (opening + roundi((clock - FIRST_GLIDE) / GLIDE_INTERVAL)) % 2 == 0 else -1.0
	shoulder = Vector3(sky.x * (0.50 + mirror * (0.037 + t * 0.061)), top + sky.y * (0.421 - t * 0.067), unit * 0.18)
	forward = radius * Vector3(mirror * sin(bank), -cos(bank), 0.0)
	across = radius * Vector3(mirror * cos(bank), sin(bank), 0.0)
	beat = 2.93 * t - 0.42
	pass


func wing_section(u: float) -> Transform3D:
	var side := u * 2.0 - 1.0
	var f := absf(side)
	# Project each bone separately. The hand lags the forearm, so the wrist
	# reaches the top of a stroke before the outermost feathers do.
	var wrist := minf(f, 0.48)
	var finger := f - wrist
	var inner := 0.49 * sin(beat) + side * 0.22
	var outer := 0.71 * sin(beat - 0.83 - 0.59 * finger) + side * 0.18
	var projected := wrist * cos(inner) + finger * cos(outer)
	var sweep := pow(finger / 0.52, 1.89)
	var leading := 0.152 + 0.099 * sin(f * PI) - (0.52 + 0.078 * sin(beat - 0.73)) * sweep
	var chord := (0.255 + 0.114 * sin(f * PI)) * pow(1.0 - f * f, 0.81)
	var center := shoulder + forward * (leading - 0.5 * chord) + across * signf(side) * projected
	var height := Vector3.BACK * across.length()
	center += height * (wrist * sin(inner) + finger * sin(outer))
	var span := (forward * 0.48 - across * (0.17 * side) + height * 0.12 * cos(beat - f)) * chord
	return Transform3D(span, -height * 0.051, 0.009 * across + height * 0.115, center)


func body_section(u: float) -> Transform3D:
	var tail := 1.0 - smoothstep(0.0, 0.38, u)
	var chest := 0.062 * smoothstep(0.28, 0.61, u) * (1.0 - smoothstep(0.65, 0.818, u))
	var head := 0.035 * smoothstep(0.775, 0.864, u)
	var bill := smoothstep(0.884, 0.953, u)
	var width := (0.041 + tail * 0.168 + chest + head) * (1.0 - 0.86 * bill) * (1.0 - smoothstep(0.95, 1.0, u))
	var look := smoothstep(0.70, 1.06, u)
	var yaw := 0.095 * tail * sin(beat * 0.54 - u * 3.1) + 0.136 * look + 0.045 * bill
	var center := shoulder + forward * (1.134 * u - 0.69) + across * yaw
	var height := Vector3.BACK * across.length()
	center += height * (0.095 + 0.15 * head + 0.19 * tail * cos(beat + u * 6.1))
	return Transform3D((across - forward * 0.52 * look) * width, -forward * 0.03 * tail, height * 0.13, center)


## Blend the axes directly: these frames carry shear, bending and thickness.
func blend_frame(a: Transform3D, b: Transform3D, weight: float) -> Transform3D:
	return Transform3D(a.basis.x.lerp(b.basis.x, weight), a.basis.y.lerp(b.basis.y, weight),
			a.basis.z.lerp(b.basis.z, weight), a.origin.lerp(b.origin, weight))


func set_frame(row: int, i: int, frame: Transform3D, delta: float, blend: float) -> void:
	set_row(row + CENTER, i, frame.origin, delta, blend)
	set_row(row + SPAN, i, frame.basis.x, delta, blend)
	set_row(row + BEND, i, frame.basis.y, delta, blend)
	set_row(row + DEPTH, i, frame.basis.z, delta, blend)
	pass


func set_row(row: int, i: int, point: Vector3, delta: float, blend: float) -> void:
	var index := row * SAMPLES + i
	if delta > 0.0:
		var speed := (point - points[index]) / delta
		speeds[index] = speeds[index].lerp(speed, blend)
	points[index] = point
	pass


func write_records() -> void:
	# Packed Vector3 values map directly to three consecutive float channels.
	var data := points.to_byte_array()
	data.append_array(speeds.to_byte_array())
	records.set_data(SAMPLES, ROWS * 2, false, Image.FORMAT_RGBF, data)
	pass


func location(data: PackedVector3Array, tag: float, lane: Vector3) -> Vector3:
	var i := roundi(tag * (SAMPLES - 1)) + int(lane.z) * BRANCH * SAMPLES
	return data[i] + data[SPAN * SAMPLES + i] * lane.x + data[BEND * SAMPLES + i] * (lane.x * lane.x - 0.34) \
			+ data[DEPTH * SAMPLES + i] * lane.y
