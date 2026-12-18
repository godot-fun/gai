extends RefCounted

## A single travelling front drives the copper, the luminous filament and the
## follow camera. Positive distance is measured outwards from the CPU pin.
const LAUNCH := 0.22
const CLIMB := 0.86
const ARC_LENGTH := 165.0
const DieTrip := preload("DieFlight.gd")
const RECOVER := DieTrip.DURATION

const HORIZONTAL_LANE := 56
const VERTICAL_LANE := 26

var die := DieTrip.new()
var half := Vector2.ZERO
var lane := HORIZONTAL_LANE
var route: CircuitBoard.Route
var rail_time := 0.0
var impact_time := 0.0
var time := 0.0
var front := 0.0
var origin := Vector3.ZERO
var current := Vector3.ZERO
var chip := Vector3.ZERO
var speed := 0.0
var impact := 0.0
var strength := 0.0
var release := 0.0
var outward := Vector3.LEFT
var across := Vector3.BACK


func configure(board: CircuitBoard) -> void:
	# Use the longer axis. Lane six runs between the capacitor and resistor rows.
	lane = HORIZONTAL_LANE if board.built_size.x >= board.built_size.y else VERTICAL_LANE
	half = board.built_size / (2 * board.unit)
	route = board.traces[lane]
	outward = Vector3.LEFT if lane == HORIZONTAL_LANE else Vector3.BACK
	across = Vector3.BACK if lane == HORIZONTAL_LANE else Vector3.LEFT
	origin = rail(0)
	# A layout change must not rewind an impact that has already happened.
	if board.elapsed == 0.0 or rail_time == 0.0:
		rail_time = minf(route.length / 188.0, 3.55)
		impact_time = LAUNCH + rail_time + CLIMB
	pass


func rail(distance: float) -> Vector3:
	var point := route.sample(clampf(distance, 0, route.length))
	# Extend the straightaways for the trailing camera and the preview tangent.
	return Vector3(point.x, 3.4, point.y) + outward * (minf(distance, 0) + maxf(distance - route.length, 0))


func smooth_rail(distance: float) -> Vector3:
	# Integrate a linear turn across each elbow, keeping velocity continuous.
	var result := origin + distance * outward
	var previous := outward
	for i in range(1, route.points.size() - 1):
		var axis := (route.points[i + 1] - route.points[i]).normalized()
		var next := Vector3(axis.x, 0, axis.y)
		var d := distance - route.distances[i]
		var ramp := maxf(0, d + 30.0)
		result += (next - previous) * (d if d >= 30.0 else ramp * ramp / 120.0)
		previous = next
	return result


func path(distance: float) -> Vector3:
	if distance >= 0:
		return rail(distance)
	# Jump the contact and clear the tallest moving wafer before landing.
	var t := clampf(-distance / ARC_LENGTH, 0, 1)
	var apex := chip + Vector3.UP * 34
	return origin.bezier_interpolate(origin + Vector3.UP * 84, apex + outward * 64, chip, t)


func real_time_start() -> float:
	return impact_time + DieTrip.IGNITION - 0.16


func illumination_time() -> float:
	return impact_time + DieTrip.IGNITION + DieTrip.SPREAD


func update(clock: float, target: Vector3) -> void:
	time = clock
	chip = target
	var progress := clampf((time - LAUNCH) / rail_time, 0, 1)
	var eased := progress - 0.64 * progress * (1.0 - progress) * (1.0 - progress)
	var lift := clampf((time - LAUNCH - rail_time) / CLIMB, 0.0, 1.6)
	# Let the camera catch up just before the strike, then drain the tail.
	if lift < 1:
		lift += 0.70 * lift * lift * lift * (1.0 - lift)
	front = (1.0 - eased) * route.length - lift * ARC_LENGTH
	var age := time - impact_time
	die.update(age, chip, outward * 39 + across * 24)
	current = path(front) if age < 0 else die.world(die.leader)
	var approach := 1.0 - smoothstep(-0.20, 0.01, age)
	var plunge := smoothstep(0.02, 0.36, age)
	speed = smoothstep(0.12, 0.95, time) * maxf(approach, plunge) * (1.0 - smoothstep(DieTrip.BREACH, DieTrip.BREACH + 0.62, age))
	impact = smoothstep(-0.045, 0.015, age) * (1.0 - smoothstep(0.015, 0.18, age))
	strength = 1.0 - smoothstep(DieTrip.IGNITION, DieTrip.IGNITION + 0.20, age)
	release = smoothstep(DieTrip.IGNITION + 0.58, RECOVER, age)
	pass


## Follow the same route with a rounded line through each miter. The electrical
## front still takes the exact corners. A short look-ahead anticipates the bank.
func apply(camera: Camera3D, aspect: float, orbit_aim: Vector3) -> void:
	if die.time >= 0.0:
		die.apply(camera, aspect, orbit_aim, half, release)
		return
	var opening := 1.0 - smoothstep(0, 0.96, time)
	var near_pin := 1.0 - smoothstep(0, 76, front)
	var climb := clampf(-front / ARC_LENGTH, 0, 1)
	var bank := 0.0
	var eye: Vector3
	var aim: Vector3
	if front >= 0:
		var behind := front + 33 + 21 * opening
		var pilot := smooth_rail(behind)
		var inbound := (pilot - smooth_rail(behind + 36)).normalized()
		var outbound := (smooth_rail(behind - 44) - pilot).normalized()
		bank = inbound.cross(outbound).y * 0.43 * smoothstep(0, 28, front)
		var sway := sin(progress_angle()) * (1 - near_pin) * 3.0
		eye = pilot + across * (sway + 15 * opening)
		eye.y = 11.8 + 30 * opening + 1.9 * sin(progress_angle() * 1.5) * (1 - near_pin)
		eye.y += near_pin * (14.0 + 9.0 * (1.0 - clampf(front / 76, 0, 1)))
		aim = smooth_rail(front).lerp(smooth_rail(front - 33), 0.30)
		aim.y += 3.5 + near_pin * 2.0
	else:
		var start := smooth_rail(33)
		start.y = 34.8
		var top := chip + Vector3.UP * 37
		eye = start.bezier_interpolate(start - outward * 42 + Vector3.UP * 49, top + outward * 91 + across * 32, top + outward * 39 + across * 24, climb)
		aim = current + (Vector3.UP * 5.5 - outward * 9.9) * (1 - climb)
		bank = -0.15 * sin(PI * climb)
	# Reduce lateral lead on very narrow viewports, retaining the vertical tilt.
	var portrait := 1.0 - smoothstep(0.23, 0.79, aspect)
	if portrait > 0:
		var center := smooth_rail(front).lerp(current, 0.33) if front >= 0 else current
		aim.x = lerpf(aim.x, center.x, portrait * 0.9)
		aim.z = lerpf(aim.z, center.z, portrait * 0.9)
	camera.fov = 63 + 12 * speed - 9 * opening
	camera.position = eye
	camera.basis = Basis.looking_at(aim - eye, Vector3.UP) * Basis(Vector3.BACK, bank)
	pass


func progress_angle() -> float:
	return (route.length - front) * 0.035


func trail(gap: float) -> Vector3:
	if die.time < 0.0:
		return path(minf(front + gap, route.length + 3))
	if die.time < DieTrip.DIVE:
		var extra := gap * die.scale - die.distance * DieTrip.UNIT
		if extra > 0:
			return path(extra - ARC_LENGTH)
	return die.trail(gap)


## Three camera-facing filaments follow the bend and lift off the copper
## together. The core and two fine strands share the same depth-tested mesh.
func draw_filaments(mesh: ImmediateMesh, camera: Camera3D) -> void:
	if mesh.get_surface_count() > 0:
		mesh.clear_surfaces()
	if strength <= 0:
		return
	var spiral := smoothstep(28, 142, die.rise) * (1.0 - smoothstep(0.22, 0.58, die.reveal))
	for strand in 3:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 52:
			var t := i / 51.0
			var gap := t * (90.0 if strand == 0 else 56.0)
			var p := trail(gap)
			var tangent := (trail(gap + 1) - trail(gap - 1)).normalized()
			var side := tangent.cross(camera.position - p).normalized()
			var width := 1.95 * (1 - t * 0.8) * die.scale
			if strand > 0:
				var angle := gap * 0.25 - time * 9.0 + strand * PI
				var radius := smoothstep(0, 13, gap) * 2.9 * die.scale
				var offset := (side * cos(angle) + tangent.cross(side) * sin(angle)) * radius
				if spiral > 0.0:
					var azimuth := gap * 0.14 - die.time * 7.5 + strand * PI
					var arm := Vector3(cos(azimuth), 0, sin(azimuth))
					var winding := spiral * smoothstep(0, 36, die.rise - gap * die.scale / die.UNIT)
					offset = offset.lerp(arm * radius * (3.7 + 7.5 * t), winding)
					side = side.lerp(arm, winding).normalized()
				p += offset
				width *= 0.19 + 0.63 * spiral
			mesh.surface_set_uv(Vector2(t, 0))
			mesh.surface_add_vertex(p - side * width)
			mesh.surface_set_uv(Vector2(t, 1))
			mesh.surface_add_vertex(p + side * width)
		mesh.surface_end()
	var arc_time := die.time - DieTrip.IGNITION
	if arc_time > -0.40 and arc_time < 0.2:
		discharge(mesh, camera, arc_time)
	pass


## Split the emerging charge into eight arcs, one to the head of each bank.
## The tips meet the pin row just as the surge starts in the copper.
func discharge(mesh: ImmediateMesh, camera: Camera3D, age: float) -> void:
	for bank in 8:
		var arm := Vector3.RIGHT.rotated(Vector3.UP, -(bank >> 1) * PI * 0.5)
		var lateral := arm.cross(Vector3.UP)
		var end := arm * CircuitBoard.PIN + lateral * (44 if bank % 2 else -44) + Vector3.UP * 4
		var radius := smoothstep(-0.40, -0.08, age)
		var spread := smoothstep(-0.39 + 0.012 * (bank % 3), 0.0, age)
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in 26:
			var t := i / 25.0
			var u := t * spread
			var arc := current.bezier_interpolate(current + arm * 54 + Vector3.UP * 22, end + Vector3.UP * 91, end, u)
			var twist := sin(bank * 2.45 + u * 21 + age * 18) + 0.34 * cos(bank + u * 52 - age * 44)
			arc += lateral * sin(PI * u) * (twist * 4.2 + 8.0)
			var width := (6.3 - 2.35 * t) * radius
			var offset := lateral.slide(camera.basis.z).normalized() * width
			mesh.surface_set_uv(Vector2(t * 0.26, 0))
			mesh.surface_add_vertex(arc - offset)
			mesh.surface_set_uv(Vector2(t * 0.26, 1))
			mesh.surface_add_vertex(arc + offset)
		mesh.surface_end()
	pass
