extends RefCounted

## Observations share the flight's world space, including the actual spin of
## the photosphere, the longitude of the Red Spot, and the Moon's ephemeris.
const Director := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const Encounter := preload("res://agent/views/visuals/solar_system/SolarEncounter.gd")
const Pose := Encounter.Pose
const Route := Director.Route
const BEARINGS := [-0.506, -0.351, -0.201, -0.068, 0.072, 0.251, 0.398, 0.496]
const CONJUNCTION := 0.515
const SLOW_RATE := 0.11
const RUN_IN := 0.38
const RED_SPOT := Vector3(-0.28, -0.18, 0.95)
const CHART_FACES := [5, 9]
const CHART_RADIUS := 0.219

var spin := Basis.IDENTITY
var active_region := Basis.IDENTITY
var meteor_frame := Basis.IDENTITY
var spacecraft := Transform3D.IDENTITY
var cloud_frame := Basis.IDENTITY


func acquire(frame: Basis) -> void:
	# Fix the footpoints to the rotating photosphere, just inside
	# the limb as seen at the end of the initial portrait.
	var up := (frame.y + frame.z * 0.46).normalized()
	active_region = spin.transposed() * Basis(frame.x, up, frame.x.cross(up))
	pass


## Project a ray from the moving observation point out to each orbit.
## The angle at the planet follows directly from the sine rule.
static func bearing(id: int, orbit: float, view: Route.View) -> float:
	var angle: float = BEARINGS[id] * view.side
	return angle - asin(sin(angle) * observer_radius(view) / orbit)


static func observer_radius(view: Route.View) -> float:
	return 3.45 + view.angle


static func alignment_time(t: float) -> float:
	return lerpf(1.0, SLOW_RATE, smoothstep(0.0, RUN_IN, t) * (1.0 - smoothstep(0.65, 1.0, t)))


## Integrate the approach ramp up to the instant of conjunction.
static func alignment_lead() -> float:
	return 0.5 * RUN_IN * (1.0 - SLOW_RATE) + CONJUNCTION * SLOW_RATE


static func alignment(center: Vector3, view: Route.View, t: float, aspect: float) -> Pose:
	var azimuth := atan2(-center.z, center.x) - bearing(Director.MERCURY, center.length(), view)
	var outward := Vector3.RIGHT.rotated(Vector3.UP, azimuth)
	var slide := t - CONJUNCTION
	var eye := outward * (observer_radius(view) + slide * 2.08)
	eye += outward.cross(Vector3.UP) * (view.side * slide * 0.53)
	eye.y = center.y * 1.09 - slide * 2.21
	var roll := lerpf(1.29, 0.29, smoothstep(0.66, 1.31, aspect)) + slide * 0.33 + 0.12 * view.roll
	var frame := Basis.looking_at(outward, Vector3.UP) * Basis(Vector3.BACK, roll)
	var axis := Director.optical_axis(frame.transposed() * eye.direction_to(center))
	var lens := 0.685 * maxf(cos(roll) / aspect, sin(roll)) + 0.04
	# Account for the foreground disc as it crosses the short edge on
	# tall and ultrawide screens. Ease the aperture through the minimum.
	var ray := frame.transposed() * eye.direction_to(center)
	var margin := 0.083
	var extent := maxf((absf(ray.x) + margin) / aspect, absf(ray.y) + margin) / -ray.z
	var fit := 0.5 * (lens + extent + sqrt((lens - extent) ** 2 + 0.0016))
	lens = lerpf(lens, fit, smoothstep(0.23, 0.40, t) * (1.0 - smoothstep(0.60, 0.78, t)))
	return Pose.new(center, frame * axis, eye.distance_to(center), lens, axis.transposed())


## Move along the shadow cone. k is the ratio of the sines of the apparent
## half angles. The lateral pass crosses both internal contacts without a cut.
static func eclipse(encounter: Encounter, sun_radius: float, view: Route.View, t: float) -> Pose:
	var moon := encounter.moon
	var radius := encounter.moon_radius
	var k := 1.062 + 0.025 * view.roll
	var depth := moon.length() * radius / (sun_radius * k - radius)
	var axis := moon.normalized()
	# Bend the track away from the projected Earth at both ends. Take
	# the turn inside the umbra while the lateral offset is tiny.
	var earth := (encounter.host - moon).slide(axis)
	var east := encounter.pole.cross(axis).normalized()
	var plane := east.lerp(earth, smoothstep(0.23, 0.36, t)).normalized()
	var turn := 1.0 - 2.0 * smoothstep(0.55, 0.83, t)
	var direction := -1.0 if view.bend < 0.0 else 1.0
	var normal := plane.rotated(axis, direction * (0.61 + view.bank * 0.54) * turn) * direction
	var chord := -2.30 * (1.0 - smoothstep(0.26, 0.646, t)) + 2.28 * smoothstep(0.736, 1.0, t)
	chord += 0.17 * (t - 0.69)
	var offset := axis * depth + (normal.cross(axis) * chord + normal * (0.011 + 0.03 * view.angle)) * radius
	var frame := Basis.looking_at(-offset, Vector3.UP) * Basis(Vector3.BACK, view.roll * 1.34 + (t - 0.64) * view.angle - 0.22)
	var light := -(moon + offset).normalized()
	var locked := smoothstep(0.25, 0.62, t) * (1.0 - smoothstep(0.75, 1.0, t))
	var track := Director.optical_axis(frame.transposed() * light)
	var tilt := Basis.IDENTITY.slerp(track, 0.53 + 0.32 * locked)
	var diameter := 0.29 + (0.24 + 0.21 * view.latitude) * locked
	var lens := tan(asin(sun_radius / (moon + offset).length())) / (diameter * minf(1.0, encounter.aspect))
	return Pose.new(moon, frame, offset.length(), lens, tilt)


## Continue this orbit after closest approach. The antenna stays sunward
## while the camera leaves for the gravity assist and the onward flight.
func relay_orbit(center: Vector3, pole: Vector3, radius: float, view: Route.View, t: float) -> Basis:
	var sun := -center.normalized()
	var up := pole.slide(sun).normalized().rotated(sun, view.roll)
	var plane := Basis(up.cross(sun), up, sun)
	var orbit := plane * Basis(Vector3.UP, view.side * (1.13 + view.angle * 0.58 + (t - 0.5) * 1.36))
	var position := center + orbit.z * (2.27 * radius)
	var beam := Basis.looking_at(position.normalized(), up)
	var roll := view.side * (1.19 + view.bank * 0.34 - 0.79 * smoothstep(0.27, 0.58, t))
	spacecraft = Transform3D((beam * Basis(Vector3.BACK, roll)).scaled(Vector3.ONE * radius * 0.086), position)
	return plane


func relay(center: Vector3, pole: Vector3, radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var plane := relay_orbit(center, pole, radius, view, t)
	var position := spacecraft.origin
	var up := plane.y
	var pass_by := smoothstep(0.21, 0.74, t)
	var swing := view.side * (0.12 + 1.91 * pass_by)
	var elevation := 0.35 - 0.66 * pass_by + view.latitude
	var axis := (plane * Vector3(sin(swing), elevation, cos(swing))).normalized()
	var range := 0.96 - 0.612 * smoothstep(0.24, 0.56, t) + 0.85 * smoothstep(0.60, 0.83, t)
	var eye := position + axis * (range * radius)
	var radial := Basis.looking_at(center - eye, up)
	var heading := Basis.looking_at(-axis, up)
	var bank := -view.side * (0.11 - 0.18 * pass_by) + view.roll * 0.26
	var lens := (0.48 + 0.09 * pass_by) * (1.0 + 0.52 * (1.0 - smoothstep(0.54, 1.51, aspect)))
	var aim := Vector3(view.side * (0.25 - 0.53 * pass_by) * minf(aspect, 1.6), -0.11 + 0.15 * pass_by, -1.0 / lens)
	var track := Director.optical_axis(aim.normalized()).transposed()
	var frame := heading * Basis(Vector3.BACK, bank) * track
	# Read the star chart on the near side of the bus, then pick up
	# Neptune behind it. Frame the real disc on both sides of the pass.
	var close := smoothstep(0.435, 0.55, t) * (1.0 - smoothstep(0.59, 0.71, t))
	if close > 0.0:
		var face: int = CHART_FACES[1 if view.side > 0.0 else 0]
		var site := spacecraft * chart_site(face)
		var axis_to_site := Director.optical_axis(frame.transposed() * eye.direction_to(site))
		var pan := view.side * (0.57 - t) * 0.48
		frame = frame * Basis.IDENTITY.slerp(axis_to_site * Basis(Vector3.UP, pan), close)
		var size := (0.43 + 0.22 * view.angle) * minf(1.0, aspect)
		var macro := spacecraft.basis.x.length() * CHART_RADIUS / (eye.distance_to(site) * size)
		lens = exp(lerpf(log(lens), log(macro), close))
	return Pose.new(center, radial, eye.distance_to(center), lens, radial.transposed() * frame)


static func chart_site(face: int) -> Vector3:
	var normal := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (face + 0.5) / 10.0)
	return normal * 0.712 + Vector3.FORWARD * 0.766


## Place a shallow entry across the twilight limb. Local X follows the
## incoming stream, Y is the vertical through the breakup, Z faces the eye.
func meteors(center: Vector3, pole: Vector3, radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var sun := -center.normalized()
	var twilight := sun.cross(pole).normalized().rotated(sun, view.bank * 0.86) * view.side
	var up := (twilight + sun * (-0.081 + 0.15 * view.angle)).normalized()
	var back := (up.cross(sun) * view.side).normalized().rotated(up, 0.69 * view.side)
	meteor_frame = Basis(up.cross(back), up, back)
	var follow := t - 0.5
	var arc := 0.70 - 0.30 * smoothstep(0.23, 0.74, t)
	var offset := Vector3(follow * 1.14 * view.side, 1.001 - 0.045 * follow, arc)
	var eye := meteor_frame * offset
	var frame := Basis.looking_at(-eye, up)
	var aim := Vector3((follow * 1.37 - 0.044) * view.side, 1.022 - 0.161 * follow, 0.0)
	var pan := Basis.looking_at(meteor_frame * (aim - offset), up)
	var roll := view.roll * 0.34 + view.side * (0.18 + 0.54 * follow)
	var lens := (0.407 + 0.12 * smoothstep(0.52, 0.78, t)) / minf(1.0, aspect)
	return Pose.new(center, frame, radius * eye.length(), lens, frame.transposed() * pan * Basis(Vector3.BACK, roll))


## Follow a dawn meridian down to the tops of the cloud deck. The local
## X axis points at the Sun and the columns of vapour share this frame.
func morning_star(center: Vector3, pole: Vector3, radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var sun := -center.normalized()
	var across := pole.slide(sun).normalized().rotated(sun, view.bank * 1.34 + view.side * 0.59)
	cloud_frame = Basis(sun, across, sun.cross(across))
	var turn := smoothstep(0.18, 0.79, t)
	var dawn := 2.47 - 1.02 * turn
	var normal := cloud_frame * Vector3(cos(dawn), 0.0, sin(dawn))
	var frame := Basis.looking_at(-normal, sun)
	var plunge := smoothstep(0.19, 0.48, t)
	var height := 1.12 + 0.37 * (1.0 - plunge) + 0.052 * smoothstep(0.55, 0.79, t)
	var pitch := asin(1.043 / height) - 0.14 + 0.12 * turn
	var yaw := view.side * (0.43 - 0.69 * turn) + view.angle * 0.36
	var roll := view.side * (0.45 - 0.62 * turn) + view.roll * 0.27
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll)
	return Pose.new(center, frame, radius * height, (0.48 + 0.088 * plunge) / minf(1.0, aspect), tilt)


## Aim along the actual ray from the Sun through a moving point on the
## rings. Its foot crosses the dark limb and then each of the narrow bands.
static func occultation(center: Vector3, pole: Vector3, radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var outward := center.normalized()
	var along := outward.cross(pole).normalized() * view.side
	var pass_by := smoothstep(0.21, 0.81, t)
	var ring_radius := 0.60 + pass_by * 1.60
	var point := center + along * (ring_radius * radius)
	var depth := 3.93 - 2.31 * smoothstep(0.31, 0.74, t)
	var eye := point + point.normalized() * (depth * radius)
	var normal := eye.direction_to(center)
	var light := -eye.normalized()
	var bank := view.side * (0.83 - 0.51 * pass_by) + view.bank * 0.68
	var base := Basis.looking_at(light, along) * Basis(Vector3.BACK, bank)
	var inward := Director.optical_axis(base.transposed() * normal)
	var pitch := -0.08 + 0.158 * pass_by
	var tilt := inward.transposed() * Basis(Vector3.RIGHT, -pitch)
	var lens := (0.373 - 0.177 * smoothstep(0.25, 0.56, t) + 0.068 * smoothstep(0.58, 0.78, t)) / minf(aspect, 1.0)
	return Pose.new(center, base * inward, eye.distance_to(center), lens, tilt)


func polar_night(center: Vector3, pole: Vector3, radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var azimuth := view.side * (t - 0.46) * 2.93 + view.angle * 0.46
	var across := center.slide(pole).normalized().rotated(pole, azimuth)
	var rise := smoothstep(0.19, 0.69, t)
	var latitude := 0.10 + 0.36 * rise
	var altitude := 0.56 - 0.30 * rise
	var normal := across * cos(latitude) + pole * sin(latitude)
	var frame := Basis.looking_at(-normal, pole)
	var pitch := asin(1.0 / (1.0 + altitude)) - 0.115
	var bank := view.side * (0.51 - 0.54 * rise) + view.roll * 0.28
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, view.side * 0.20) * Basis(Vector3.BACK, bank)
	return Pose.new(center, frame, radius * (1.0 + altitude), (0.47 - 0.13 * rise) / minf(1.0, aspect), tilt)


func eruption(radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var region := spin * active_region
	var swing := (t - 0.44) * view.side * 1.53 + view.angle * 0.91
	var distance := 2.49 - 0.50 * smoothstep(0.21, 0.72, t)
	var normal := region.z.rotated(region.y, swing) * sqrt(1.0 - 1.0 / (distance * distance)) + region.y / distance
	var frame := Basis.looking_at(-normal, region.y)
	var plume := smoothstep(0.20, 0.49, t) * (1.0 - smoothstep(0.56, 0.79, t))
	var pitch := asin(1.0 / distance) + 0.018 + plume * 0.164
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, view.side * 0.19 + view.roll * 0.63 - swing * 0.48)
	var lens := (0.37 + 0.052 * smoothstep(0.38, 0.61, t)) / minf(1.0, aspect)
	return Pose.new(Vector3.ZERO, frame, radius * distance, lens, tilt)


func cyclone(center: Vector3, radius: float, view: Route.View, t: float, aspect: float) -> Pose:
	var site := spin * RED_SPOT.normalized()
	var east := spin.y.cross(site).normalized()
	var north := site.cross(east)
	var sweep := smoothstep(0.14, 0.84, t)
	var distance := 1.82 - 0.57 * sweep
	var normal := (site + east * view.side * (0.48 - 0.68 * sweep) + north * (0.18 - 0.13 * sweep)).normalized()
	var frame := Basis.looking_at(-normal, north)
	var target := site + east * (0.055 - 0.10 * sweep) * view.side
	var track := Director.optical_axis(frame.transposed() * (target - normal * distance).normalized())
	var bank := view.side * (0.66 - 1.21 * sweep) + view.roll * 0.22
	var lens := (0.375 + 0.137 * sweep) / minf(1.0, aspect)
	return Pose.new(center, frame, distance * radius, lens, track * Basis(Vector3.BACK, bank))
