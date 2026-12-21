extends RefCounted

## World-space flight through moving orbits. A pose separates where the lens is
## from where it points so a nadir view can tilt up to the horizon at low altitude.
const Encounter := preload("res://agent/views/visuals/solar_system/SolarEncounter.gd")
const Pose := Encounter.Pose
const Observation := preload("res://agent/views/visuals/solar_system/SolarObservation.gd")
const Event := Director.Route.Event
const Director := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const SIDE := [1.0, -1.0, 1.0, 1.0, 1.0, 1.0, 1.0, -1.0, 1.0]
const DISTANCE := [3.32, 3.26, 4.08, 3.55, 4.40, 4.94, 4.37, 3.53, 3.56]
const HEIGHT := [0.053, 0.077, 0.09, 0.059, 0.074, 0.0, 0.094, 0.069, 0.275]
const ARC := [0.95, 1.14, 1.01, 0.87, 1.09, 0.0, 0.94, 1.02, 1.04]
const TURN := [-0.26, -0.35, 0.0, 0.66, 1.86, 0.0, -0.44, -0.92, 0.51]
const LIFT := [0.051, 0.112, 0.0, 0.055, 0.089, 0.0, 0.104, 0.17, 0.086]
const DIP := [0.165, 0.073, 0.089, 0.19, 0.158, 0.0, 0.006, 0.127, 0.088]
const BANK := [0.23, -0.31, -0.17, -0.24, 0.27, 0.0, 0.45, -0.32, -0.13]
## Centre a rotating landmark under the low pass. Each pair gives the time
## within the dive and the body's east longitude, measured in local radians.
const LANDMARKS := {
	Director.MARS: Vector2(0.76, 2.46),
	Director.JUPITER: Vector2(0.91, -0.287),
	Director.NEPTUNE: Vector2(0.78, -0.252),
}
const TRACK_END := 0.815
const RING_CROSSING := 0.64
const GAP := 0.816 * 2.4


## If a moving target passes the opposite meridian, continue around the same arc.
## A fresh shortest-path slerp on each frame can switch sides halfway through.
class Swing:
	var rotation := Quaternion.IDENTITY

	func interpolate(from: Basis, to: Basis, t: float) -> Basis:
		var delta := (from.transposed() * to).get_rotation_quaternion()
		rotation = -delta if rotation.dot(delta) < 0.0 else delta
		var q := Quaternion.IDENTITY.slerp(rotation, t) if rotation.w >= 0.0 else Quaternion.IDENTITY.slerpni(rotation, t)
		return from * Basis(q)


var route := Director.Route.new()
var encounter := Encounter.new()
var observation := Observation.new()
var bridge_pole := Vector3.UP
var belt_target := Director.JUPITER
var centers := PackedVector3Array()
var poles := PackedVector3Array()
var radii := PackedFloat32Array()
var surrounds := PackedVector2Array()
var belt_frame := Transform3D.IDENTITY
var belt_offset := 0.0
var uranus_side := 1.0
var aspect := 1.0
var portrait := 0.0
var last_take := Director.Shot.WIDE
var departure := Swing.new()
var capture := Swing.new()
var pull := Swing.new()
var exit_anchor := -1
var exit_pose := Transform3D.IDENTITY
var exit_pole := Vector3.UP


func _init() -> void:
	centers.resize(Director.SUBJECTS.size())
	poles.resize(centers.size())
	radii.resize(centers.size())
	surrounds.resize(centers.size())
	poles[Director.SUN] = Vector3.UP
	pass


func set_body(id: int, center: Vector3, pole: Vector3, radius: float, extent: Vector2) -> void:
	centers[id] = center
	poles[id] = pole
	radii[id] = radius
	surrounds[id] = extent
	pass


## Place the local cluster once, ahead of Mars and on the inbound side of the next world.
## The path and the rocks then orbit together, even when activity changes speed.
func set_belt(director: Director, angle: float, radius: float) -> void:
	if director.take == Director.Shot.TRACK and director.subject == Director.MARS and last_take != director.take:
		belt_target = director.destination
		var giant := centers[belt_target]
		belt_offset = atan2(-giant.z, giant.x) - angle - 0.57 - route.belt_bias
	var frame := Basis(Vector3.UP, belt_offset + angle)
	var slope := route.views[Director.MARS].latitude * 0.32
	belt_frame = Transform3D(frame * Basis(Vector3.RIGHT, slope), frame.x * radius)
	pass


## Tangent planes through the eye bound a 3D circle without projecting a sampled polyline.
## For slope u the plane normal is (1, 0, u). Its distance to the centre equals the circle
## radius times the length of that normal projected into the orbit plane.
static func projected_limits(center: float, depth: float, axis: float, normal_z: float, radius: float) -> Vector2:
	var r2 := radius * radius
	var a := depth * depth - r2 * (1.0 - normal_z * normal_z)
	var b := center * depth - r2 * axis * normal_z
	var c := center * center - r2 * (1.0 - axis * axis)
	var spread := sqrt(maxf(0.0, b * b - a * c))
	return Vector2(b - spread, b + spread) / a


## Bound the complete moving orbit so a moon never forces a sudden lens change.
## The projected ellipse may extend much further toward the near rim than the far one.
func fit_lens(basis: Basis, pole: Vector3, distance: float, extent: Vector2) -> float:
	var axis := basis * pole
	var center := basis * (Vector3.FORWARD * distance)
	var x := projected_limits(center.x, -center.z, axis.x, axis.z, extent.x).abs()
	var y := projected_limits(center.y, -center.z, axis.y, axis.z, extent.x).abs()
	var near := -center.z - extent.x * sqrt(maxf(0.0, 1.0 - axis.z * axis.z)) - extent.y
	var pad := extent.y / maxf(0.1, near)
	var width := maxf(x.x, x.y)
	var height := maxf(y.x, y.y)
	width += pad * sqrt(1.0 + width * width)
	height += pad * sqrt(1.0 + height * height)
	return maxf(width / aspect, height) / 0.936


func hero(id: int, u: float) -> Pose:
	var t := lerpf(1.0 - TRACK_END, TRACK_END, smoothstep(0.0, 1.0, u))
	var path := Director.angles(id, t)
	var style := route.views[id]
	# Return to the geographic bearing before a timed ground pass.
	var constrained := LANDMARKS.has(id) or id == Director.EARTH
	var mix_in := 1.0 - smoothstep(0.36, 1.0, u) if constrained else 1.0
	var side: float = SIDE[id] * (1.0 if constrained else style.side)
	path.x += style.angle * mix_in
	path.y += style.latitude * mix_in
	path.z += style.roll * mix_in
	var pole := poles[id]
	var light := -centers[id].normalized()
	var normal := light.slide(pole).normalized()
	var roll := path.z
	if id == Director.SUN:
		normal = Vector3.BACK
	elif id == Director.URANUS:
		# A planet on its side has a vanishing subsolar azimuth at solstice.
		normal = (Vector3.BACK + 0.52 * light).slide(pole).normalized()
		path.x += 1.45 * smoothstep(0.05, 0.95, -light.dot(normal))
		path.y *= uranus_side
	var diagonal := id == Director.EARTH or id == Director.JUPITER or id == Director.SATURN
	roll = lerpf(roll, -0.68, portrait * (1.0 if diagonal else 0.56))
	normal = normal.rotated(pole, path.x * side) * cos(path.y) + pole * sin(path.y)
	var frame := Basis.looking_at(-normal, pole) * Basis(Vector3.BACK, roll)
	var range_ratio: float = DISTANCE[id] + (0.5 - t) * 0.48
	var lens := 1.0 / (Director.frame_diameter(id, aspect, t) * sqrt(range_ratio * range_ratio - 1.0))
	lens *= style.lens
	var offset := Director.framing_offset(id, side, aspect, t, portrait)
	var axis := Director.optical_axis(Vector3(offset.x * lens, offset.y * lens, -1.0).normalized())
	if surrounds[id].x > 0.0:
		var local_pole := frame.transposed() * pole
		for iteration in 2:
			var fit := fit_lens(axis, local_pole, range_ratio, surrounds[id])
			lens = maxf(lens, fit)
			axis = Director.optical_axis(Vector3(offset.x * lens, offset.y * lens, -1.0).normalized())
	return Pose.new(centers[id], frame, radii[id] * range_ratio, lens, axis.transposed())


## Retain forward angular velocity as we leave the surface. Transfer starts
## by sampling the same arc just beyond its endpoint, decaying into the climb.
static func fly_arc(t: float) -> float:
	if t > 1.0:
		return 1.0 + 0.67 * (t - 1.0)
	return t * t * (2.33 - 1.33 * t)


## Move on a great circle. Tilt by the analytic limb angle, so the terrain
## stays below the horizon even as the camera descends by an order of magnitude.
func skim(id: int, u: float) -> Pose:
	var view := hero(id, 1.0)
	var style := route.views[id]
	var dive := smoothstep(0.0, 0.62, u)
	var travel := fly_arc(u)
	var altitude := exp(lerpf(log(view.distance / radii[id] - 1.0), log(HEIGHT[id] * style.rise), dive))
	altitude += LIFT[id] * smoothstep(0.71, 1.03, u)
	var heading: float = TURN[id]
	if LANDMARKS.has(id):
		# The framing roll changes on a tall display. Unbank to the same
		# geographic bearing before crossing the storm or valley.
		var north := view.radial.transposed() * poles[id]
		heading += Director.angles(id, TRACK_END).z - atan2(north.x, north.y)
	var path_scale := style.arc
	if LANDMARKS.has(id):
		path_scale = lerpf(path_scale, 1.0, smoothstep(0.31, 0.72, u))
	var arc: float = ARC[id] * travel * path_scale
	if id == Director.EARTH:
		# Round the night side on the way down. Follow the subsolar meridian
		# back across the terminator so dawn breaks ahead of the camera.
		var sun := view.radial.transposed() * -view.center.normalized()
		heading = atan2(-sun.x, sun.y)
		arc = (acos(clampf(sun.z, -1.0, 1.0)) - 2.39) * smoothstep(0.26, 0.57, u)
		arc += ARC[id] * fly_arc(maxf(0.0, (u - 0.47) / 0.53))
	var turn := heading * smoothstep(0.0, 0.57, u)
	view.radial = view.radial * Basis(Vector3.BACK, turn) * Basis(Vector3.RIGHT, -arc)
	view.distance = (1.0 + altitude) * radii[id]
	var horizon := asin(1.0 / (1.0 + altitude))
	var pitch: float = horizon * smoothstep(0.08, 0.68, u) - DIP[id] * dive
	var bank: float = BANK[id] * sin(PI * travel) - 0.44 * BANK[id] * smoothstep(0.62, 0.97, u)
	bank += style.bank * sin(PI * clampf(u, 0.0, 1.0))
	view.tilt = view.tilt.slerp(Basis.IDENTITY, dive) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
	view.lens = lerpf(view.lens, lerpf(0.625, 0.94, portrait) * lerpf(1.0, style.lens, 0.58), dive)
	return view


## The intersection of the centre ray and the unit globe in its unspun frame.
func landmark_rotation(id: int, anchor: Basis) -> float:
	var mark: Vector2 = LANDMARKS[id]
	var view := skim(id, mark.x)
	var ray := -view.transform().basis.z
	var tangent := (view.radial.z * (view.distance / radii[id])).slide(ray)
	var surface := tangent - ray * sqrt(maxf(0.0, 1.0 - tangent.length_squared()))
	var site := anchor.transposed() * surface
	return atan2(site.x, site.z) - mark.y


func ring_frame() -> Transform3D:
	var pole := poles[Director.SATURN]
	var normal := hero(Director.SATURN, 1.0).radial.z.slide(pole).normalized()
	var sweep := route.ring_sweep * route.views[Director.SATURN].side
	var at_gap := normal.rotated(pole, sweep * smoothstep(0.0, 1.0, RING_CROSSING))
	var basis := Basis.looking_at(-at_gap, pole).scaled(Vector3.ONE * radii[Director.SATURN])
	return Transform3D(basis, centers[Director.SATURN])


## Dive into the Cassini Division at a shallow angle. The radial component
## carries the camera inwards as its azimuth sweeps along the ice stream.
func rings(u: float) -> Pose:
	var view := hero(Director.SATURN, 1.0)
	var pole := poles[Director.SATURN]
	var radius := radii[Director.SATURN]
	var start := view.radial.z * (view.distance / radius)
	var enter := smoothstep(0.0, 0.56, u)
	var travel := smoothstep(0.0, 1.0, u)
	var style := route.views[Director.SATURN]
	var angle := travel * route.ring_sweep * style.side
	var outward := start.slide(pole).normalized().rotated(pole, angle)
	var d := RING_CROSSING - u
	var r := lerpf(start.slide(pole).length(), GAP + d * 1.58, enter)
	var h := lerpf(start.dot(pole), d * (1.18 + 0.72 * style.latitude + 4.5 * d * d), enter)
	var eye := outward * r + pole * h
	var center_frame := Basis.looking_at(-eye, pole)
	var orbit := Basis.looking_at(-outward, pole)
	var heading := 0.77 + 0.41 * smoothstep(0.45, 0.74, u)
	var pitch := lerpf(-0.22, 0.30, smoothstep(0.43, 0.89, u))
	var bank := lerpf(-0.17, 0.22, smoothstep(0.25, 0.88, u))
	bank = (bank + 0.37 * style.bank) * style.side
	var course := orbit * Basis(Vector3.UP, -heading * style.side) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
	var offset := center_frame.transposed() * view.radial * view.tilt
	view.tilt = offset.slerp(center_frame.transposed() * course, enter)
	view.radial = center_frame
	view.distance = eye.length() * radius
	view.lens = lerpf(view.lens, lerpf(0.76, 1.05, portrait), enter)
	return view


## Local X is radial, -Z is prograde. The path crosses the belt midplane twice.
static func belt_position(s: float) -> Vector3:
	return Vector3(1.48 * s - 0.19 * s * s, 0.43 * s * s - 0.104 + 0.084 * sin(PI * s), -2.75 * s)


func belt(u: float) -> Pose:
	var s := 2.0 * smoothstep(0.0, 1.0, u) - 1.0
	var point := belt_frame * belt_position(s)
	var look := belt_frame.basis * (belt_position(s + 0.18) - belt_position(s))
	# Let the next planet emerge between the receding fragments before the climb.
	var giant := (centers[belt_target] - point).normalized()
	look = look.normalized().slerp(giant, 0.72 * smoothstep(0.46, 0.97, u))
	var roll := 0.19 * sin(s * PI) - 0.07 + route.views[Director.MARS].bank * cos(1.7 * s)
	var view := Basis.looking_at(look, Vector3.UP) * Basis(Vector3.BACK, roll)
	return Pose.new(point - view.z * 2.85, view, 2.85, lerpf(0.68, 0.99, portrait))


func low_pass(id: int, u: float) -> Pose:
	return rings(u) if id == Director.SATURN else skim(id, u)


## An inclined transfer may cross the ecliptic on the far side of a
## neighbouring world. Lift the camera onto a smooth local overpass before
## that crossing. The end frames themselves remain pinned to their targets.
func overpass(point: Vector3, anchor: int, t: float) -> Vector3:
	var coast := minf(t, 1.0 - t)
	var weight := smoothstep(0.025, 0.16, coast)
	var shoulder := 2.8 * smoothstep(0.09, 0.24, coast)
	for id in centers.size():
		if id == anchor:
			continue
		var offset := point - centers[id]
		var rim := radii[id] * 1.32 + 0.1
		if offset.y > rim + 0.4:
			continue
		# Begin a high deflection farther out so a fast crossing can
		# rise and settle gradually. Leave both endpoint poses intact.
		var rise := rim - offset.y
		var reach := rim + 1.84 + shoulder * maxf(0.0, rise) / (1.0 + maxf(0.0, rise))
		var d := offset.x * offset.x + offset.z * offset.z
		if d > reach * reach:
			continue
		var height := 0.5 * (rise + sqrt(rise * rise + 0.12)) * smoothstep(-0.4, 0.0, rise)
		point.y += weight * height * (1.0 - smoothstep(rim, reach, sqrt(d)))
	return point


## The two halves meet on the same elevated parabola with matching tangent.
## Relative to each end, interpolate radius and direction separately. Even
## antipodal destinations must leave the near planet on the outside.
func transfer(director: Director, t: float) -> Pose:
	var coast := minf(t, 0.42)
	coast *= (1.0 - coast / 0.84) * director.duration / director.timing.z
	var source: Pose
	var target: Pose
	var style := route.views[director.subject]
	if director.take == Director.Shot.INTERCEPT:
		source = low_pass(director.subject, 1.0 + coast)
		target = encounter.chase(route, 0.0)
	else:
		match director.launch:
			Director.Shot.PLUMES:
				source = encounter.tiger_stripes(style, 1.0)
			Director.Shot.BELT:
				source = belt(1.0)
			Director.Shot.COMET:
				source = encounter.chase(route, 1.0)
			Director.Shot.ASSIST:
				var seconds := Director.ASSIST_SECONDS - Encounter.PERIAPSIS_TIME + coast * director.timing.z
				source = encounter.assist(style, seconds)
			_:
				source = low_pass(director.subject, 1.0 + coast)
		target = belt(0.0) if director.entering_belt() else hero(director.destination, 0.0)
	var a := source.center
	var b := target.center
	if director.take == Director.Shot.INTERCEPT:
		b = encounter.meeting
	if director.after_belt:
		a = source.transform().origin + source.radial.z
		source.distance = 1.0
	var between := b - a
	var height := clampf(1.14 + 0.22 * between.length(), 2.5, 8.0) * style.lift
	if director.take == Director.Shot.INTERCEPT:
		# The comet is already well above the ecliptic. On a nearly vertical
		# rendezvous a high arch would turn the sightline through the zenith.
		height = minf(height, 0.28 * Vector2(between.x, between.z).length())
	var lift := Vector3.UP * height + between.cross(Vector3.UP) * style.bend
	var s := t * t * t * (10.0 - 15.0 * t + 6.0 * t * t)
	var rail := a.lerp(b, s) + lift * (4.0 * s * (1.0 - s))
	var course := Basis.looking_at((between - lift * (4.0 * s)).normalized(), Vector3.UP)
	var lens := clampf(5.8 / between.length(), 0.255, 0.50) * lerpf(1.0, 1.74, portrait)
	if director.entering_belt() or director.after_belt or director.take == Director.Shot.INTERCEPT:
		lens = lerpf(0.52, 0.84, portrait)
	if t < 0.5:
		var climb := smoothstep(0.0, 0.5, t)
		var heading := departure.interpolate(source.radial * source.tilt, course, climb)
		var outward := (between + lift * (4.0 * (1.0 - s))).normalized()
		var start := -source.radial.z if director.after_belt else source.radial.z
		# A spherical control point avoids a spike in speed when leaving the
		# underside of Saturn almost directly opposite the next destination.
		# The view over Enceladus is upside down. Lift toward Saturn's
		# north pole regardless of which way the camera itself is rolled.
		var north := poles[Director.SATURN] if director.subject == Director.SATURN else Vector3.UP
		var tangent := north.slide(start).normalized()
		var bend := tangent * maxf(0.0, -outward.dot(start)) * 1.45
		var control := (start + outward + bend).normalized()
		var leaving_comet := director.take == Director.Shot.TRANSFER and director.launch == Director.Shot.COMET
		if leaving_comet:
			# Climb to the same side of the orbital plane as the pursuit.
			# The comet's normal stays fixed as it rounds perihelion.
			control = (Vector3.UP + 2.0 * route.chase_side * encounter.comet_frame.basis.z).normalized()
		var direction := start.slerp(control, climb).slerp(control.slerp(outward, climb), climb)
		var r := rail.distance_to(a)
		r = lerpf(Vector2(r, source.distance).length(), r, smoothstep(0.23, 0.50, t))
		var point := a + direction * r
		point = overpass(point, -1 if leaving_comet else director.subject, t)
		return Pose.new(point - heading.z * 2.0, heading, 2.0, lerpf(source.lens, lens, climb))
	var descend := smoothstep(0.5, 1.0, t)
	var frame := capture.interpolate(course, target.radial, descend)
	var distance := rail.distance_to(b)
	distance = lerpf(distance, Vector2(distance, target.distance).length(), smoothstep(0.50, 0.77, t))
	if director.take == Director.Shot.INTERCEPT:
		# Separate the anticipated bearing from the live nucleus. Keep the
		# second half of the arc outside its current location, even at perihelion.
		b = b.lerp(target.center, smoothstep(0.5, 0.78, t))
	var eye := b + frame.z * distance
	var anchor := director.destination if director.take != Director.Shot.INTERCEPT and not director.entering_belt() else -1
	var correction := overpass(eye, anchor, t) - eye
	return Pose.new(b + correction, frame, distance, lerpf(lens, target.lens, descend), Basis.IDENTITY.slerp(target.tilt, descend))


## Join two paths in the host's reference frame. Arc over its pole first,
## so even opposite sides of the planet can share a continuous shot.
func bridge(source: Pose, target: Pose, t: float) -> Pose:
	var a := source.transform().origin - encounter.host
	var b := target.transform().origin - encounter.host
	var u := smoothstep(0.0, 1.0, t)
	var start := a.normalized().slerp(bridge_pole, u)
	var finish := bridge_pole.slerp(b.normalized(), u)
	var radius := lerpf(a.length(), b.length(), u)
	radius += encounter.radius * 1.25 * sin(PI * u)
	var direction := start.slerp(finish, u)
	var point := encounter.host + direction * radius
	# Transport both orientations to the same tangent plane before
	# blending roll. This keeps the primary in the shot as we arc over it.
	var first := source.radial * source.tilt
	var last := target.radial * target.tilt
	var frame_a := first * Director.optical_axis(first.transposed() * -a.normalized())
	var frame_b := last * Director.optical_axis(last.transposed() * -b.normalized())
	var left := Basis(Quaternion(a.normalized(), bridge_pole)) * frame_a
	var right := Basis(Quaternion(b.normalized(), bridge_pole)) * frame_b
	var frame := Basis(Quaternion(bridge_pole, direction)) * departure.interpolate(left, right, u)
	var pickup := smoothstep(0.0, 0.60, t)
	var release := smoothstep(0.41, 1.0, t)
	frame = frame * (frame_a.transposed() * first).slerp(Basis.IDENTITY, pickup)
	frame = frame * Basis.IDENTITY.slerp(frame_b.transposed() * last, release)
	var lens := lerpf(source.lens, target.lens, u) + 0.17 * sin(PI * u)
	return Pose.new(point - frame.z * encounter.radius, frame, encounter.radius, lens)


## Both views orbit the same centre. Ease the altitude logarithmically and
## transport the roll separately from the look-ahead so the eye stays outside.
func blend_view(source: Pose, target: Pose, amount: float) -> Pose:
	source.radial = departure.interpolate(source.radial, target.radial, amount)
	source.distance = exp(lerpf(log(source.distance), log(target.distance), amount))
	source.lens = lerpf(source.lens, target.lens, amount)
	source.tilt = source.tilt.slerp(target.tilt, amount)
	return source


func observation_pass(director: Director) -> Pose:
	var id := director.subject
	var event := route.event_for(id)
	var t := director.phase
	var progress := director.pass_phase()
	if event == Event.NONE:
		return skim(id, progress)
	var view := route.views[id]
	var target: Pose
	var amount := smoothstep(0.0, 0.34, t) * (1.0 - smoothstep(0.66, 1.0, t))
	match event:
		Event.ALIGNMENT:
			target = Observation.alignment(centers[id], view, t, aspect)
		Event.RELAY:
			target = observation.relay(centers[id], poles[id], radii[id], view, t, aspect)
			amount = smoothstep(0.0, 0.275, t) * (1.0 - smoothstep(0.713, 1.0, t))
		Event.OCCULTATION:
			target = Observation.occultation(centers[id], poles[id], radii[id], view, t, aspect)
			amount = smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.744, 1.0, t))
		Event.CLOUDS:
			target = observation.morning_star(centers[id], poles[id], radii[id], view, t, aspect)
			amount = smoothstep(0.0, 0.318, t) * (1.0 - smoothstep(0.68, 1.0, t))
		Event.METEORS:
			target = observation.meteors(centers[id], poles[id], radii[id], view, t, aspect)
			amount = smoothstep(0.0, 0.29, t) * (1.0 - smoothstep(0.69, 1.0, t))
		Event.FLARE:
			target = observation.eruption(radii[id], view, t, aspect)
		Event.STORM:
			target = observation.cyclone(centers[id], radii[id], view, t, aspect)
		Event.AURORA:
			target = observation.polar_night(centers[id], poles[id], radii[id], view, t, aspect)
			# Save the run across the terminator for after the curtains.
			progress -= 0.21 * smoothstep(0.0, 0.51, t) * (1.0 - smoothstep(0.58, 1.0, t))
			amount = smoothstep(0.0, 0.34, t) * (1.0 - smoothstep(0.54, 0.83, t))
	return blend_view(skim(id, progress), target, amount)


func south_pole(director: Director) -> Pose:
	var target := encounter.tiger_stripes(route.views[Director.SATURN], director.phase)
	if director.phase >= 0.32:
		return target
	var coast := minf(director.elapsed, 1.14)
	coast *= 1.0 - coast / 2.28
	return bridge(rings(1.0 + coast / director.timing.z), target, director.phase / 0.32)


func shadow_crossing(director: Director) -> Pose:
	var view := route.views[Director.EARTH]
	var target := Observation.eclipse(encounter, radii[Director.SUN], view, director.phase)
	if director.phase >= 0.34:
		return target
	var coast := minf(director.elapsed, 1.55)
	coast *= 1.0 - coast / 3.10
	var source := skim(Director.EARTH, 1.0 + coast / director.timing.z)
	return bridge(source, target, director.phase / 0.34)


func approach_moon(director: Director) -> Pose:
	var view := route.views[director.subject]
	var target := encounter.moon_pass(view, 0.0)
	if director.eclipse_pass():
		var shadow := Observation.eclipse(encounter, radii[Director.SUN], view, 1.0)
		return bridge(shadow, target, director.phase)
	var coast := minf(director.phase, 0.35)
	coast *= (1.0 - coast / 0.70) * director.duration / director.timing.z
	var source := skim(director.subject, 1.0 + coast)
	return bridge(source, target, director.phase)


## Pick up the inbound hyperbola before periapsis with a matching tangent.
func slingshot(director: Director) -> Pose:
	var style := route.views[director.subject]
	var time := director.elapsed - Encounter.PERIAPSIS_TIME
	var conic := encounter.assist(style, time)
	if time >= -1.84:
		return conic
	var t := director.elapsed / (Encounter.PERIAPSIS_TIME - 1.84)
	var coast := minf(director.elapsed, 1.5)
	coast *= 1.0 - coast / 3.0
	var source: Pose
	if style.satellite >= 0:
		source = encounter.moon_pass(style, 1.0 + coast / Director.MOON_SECONDS)
	else:
		source = skim(director.subject, 1.0 + coast / director.timing.z)
	return bridge(source, conic, t)


func at_stage(director: Director) -> Pose:
	match director.take:
		Director.Shot.TRACK:
			return hero(director.subject, director.phase)
		Director.Shot.SKIM:
			return observation_pass(director)
		Director.Shot.ECLIPSE:
			return shadow_crossing(director)
		Director.Shot.PLUMES:
			return south_pole(director)
		Director.Shot.RINGS:
			return low_pass(director.subject, director.pass_phase())
		Director.Shot.BELT:
			return belt(director.phase)
		Director.Shot.TRANSFER, Director.Shot.INTERCEPT:
			return transfer(director, director.phase)
		Director.Shot.COMET:
			return encounter.chase(route, director.phase)
		Director.Shot.RENDEZVOUS:
			return approach_moon(director)
		Director.Shot.MOON:
			return encounter.moon_pass(route.views[director.subject], director.phase)
		Director.Shot.ASSIST:
			return slingshot(director)
	return hero(director.subject, 0.0)


## Use the planet as the pivot for portraits. In transit the framing point
## can lie inside another body, so latch the eye relative to the nearest one.
## A spherical quadratic via high latitude avoids a sudden flip at the nadir.
func join_wide(view: Pose, director: Director, wide: Transform3D, wide_fov: float) -> void:
	var anchored := director.take in [Director.Shot.APPROACH, Director.Shot.TRACK, Director.Shot.SKIM, Director.Shot.RINGS]
	# The conjunction is framed from a heliocentric point, which Mercury
	# can cross as the atlas contracts. Preserve the transit pose on exit.
	if director.observing(Event.ALIGNMENT):
		anchored = false
	var scale := director.orbit_scale()
	if exit_anchor < 0 or (anchored and exit_anchor != director.subject):
		exit_anchor = director.subject
		exit_pose = view.transform()
		if not anchored:
			var nearest := INF
			for id in centers.size():
				var gap := exit_pose.origin.distance_to(centers[id]) - radii[id]
				if gap < nearest:
					exit_anchor = id
					nearest = gap
		exit_pose.origin -= centers[exit_anchor]
		var bearing := exit_pose.origin.normalized()
		exit_pole = Vector3.UP
		if bearing.y < -0.64:
			var across := bearing.slide(Vector3.UP)
			if across.length_squared() < 0.06:
				across = wide.basis.x
			exit_pole = (across.normalized() + Vector3.UP * 0.84).normalized()

	var pivot := centers[exit_anchor]
	var axis := wide.origin - pivot / scale
	var near := view.radial.z if anchored else exit_pose.origin.normalized()
	var far := axis.normalized()
	var weight := director.weight
	var u := weight - 0.33 * weight * (1.0 - weight)
	var start := far.slerp(exit_pole, u)
	var finish := exit_pole.slerp(near, u)
	var direction := start.slerp(finish, u)
	var distance := view.distance if anchored else exit_pose.origin.length()
	var radius := exp(lerpf(log(axis.length()), log(distance), weight))
	var point := pivot + direction * radius
	if anchored:
		# Parallel transport both rolls to the pole. The optical pivot remains
		# fixed in frame even as the orbit lifts and the planet scale opens.
		var alignment := Director.optical_axis(wide.basis.transposed() * -far)
		var left := Basis(Quaternion(far, exit_pole)) * wide.basis * alignment
		var right := Basis(Quaternion(near, exit_pole)) * view.radial
		var turn := Basis(Quaternion(exit_pole, direction))
		view.radial = turn * pull.interpolate(left, right, weight)
		view.tilt = alignment.transposed().slerp(view.tilt, weight)
	else:
		view.radial = pull.interpolate(wide.basis, exit_pose.basis, weight)
		view.tilt = Basis.IDENTITY
	view.lens = lerpf(tan(deg_to_rad(wide_fov) * 0.5), view.lens, weight)
	view.distance = 0.0
	view.center = point
	pass


## The atlas camera continues to orbit off screen. Project the same reference
## onto both lenses to join it from any point, including a stopped fly-through.
func frame(camera: Camera3D, director: Director, wide: Transform3D, wide_fov: float) -> void:
	route = director.route
	encounter.portrait = portrait
	encounter.aspect = aspect
	if last_take != director.take:
		# Hold the side of approach through Uranus' equinox.
		var approaching := director.take == Director.Shot.APPROACH and director.subject == Director.URANUS
		var inbound := director.take == Director.Shot.TRANSFER and director.destination == Director.URANUS and not director.entering_belt()
		if approaching or inbound:
			uranus_side = 1.0 if centers[Director.URANUS].dot(poles[Director.URANUS]) <= 0.0 else -1.0
		if director.observing(Event.FLARE):
			observation.acquire(hero(Director.SUN, 1.0).radial)
		if director.take in [Director.Shot.RENDEZVOUS, Director.Shot.ASSIST, Director.Shot.ECLIPSE, Director.Shot.PLUMES]:
			var north := poles[director.subject]
			var eye := camera.position - centers[director.subject]
			var bias := eye.normalized()
			if director.take == Director.Shot.ASSIST:
				bias += encounter.assist(route.views[director.subject], -2.68).radial.z
			bridge_pole = north if bias.dot(north) >= 0.0 else -north
		departure.rotation = Quaternion.IDENTITY
		capture.rotation = Quaternion.IDENTITY
		pull.rotation = Quaternion.IDENTITY
		last_take = director.take
	if director.weight >= 1.0 or director.shot == Director.Shot.WIDE:
		exit_anchor = -1
	if last_take == Director.Shot.WIDE:
		camera.transform = wide
		camera.fov = wide_fov
		return
	var view := at_stage(director)
	if director.weight < 1.0:
		join_wide(view, director, wide, wide_fov)
	camera.transform = view.transform()
	camera.fov = clampf(rad_to_deg(2.0 * atan(view.lens)), 1.0, 150.0)
	pass
