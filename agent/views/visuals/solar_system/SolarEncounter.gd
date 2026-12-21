extends RefCounted

## Local frames for the three moving encounters. A pose separates the curved
## path of the eye from the optical axis and the lens (tan of half the FOV).
const Director := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const Route := preload("res://agent/views/visuals/solar_system/SolarRoute.gd")
const PERIAPSIS_TIME := 5.72
const MOON_RATE := 0.125
const BRAKE_TIME := 0.48

## End of descent, lateral framing, bank and low altitude in moon radii.
## The order is shared by the surface materials and the preview selector.
const MOON_PATH := [
	Vector4(0.55, 0.00, 0.00, 0.085), # Moon, level Earthrise
	Vector4(0.49, 0.23, -0.38, 0.092), # Io, turn over the calderas
	Vector4(0.46, -0.25, 0.34, 0.083), # Europa, follow the ice
	Vector4(0.54, 0.37, 0.42, 0.098), # Ganymede, broad bank
	Vector4(0.61, -0.31, -0.26, 0.094), # Callisto, late descent
]


class Pose:
	var center: Vector3
	var radial: Basis
	var distance: float
	var lens: float
	var tilt: Basis

	func _init(anchor: Vector3, frame: Basis, length: float, tangent: float, offset: Basis = Basis.IDENTITY) -> void:
		center = anchor
		radial = frame
		distance = length
		lens = tangent
		tilt = offset
		pass

	func transform() -> Transform3D:
		return Transform3D(radial * tilt, center + radial.z * distance)


var comet_frame := Transform3D.IDENTITY
var meeting := Vector3.ZERO
var moon := Vector3.ZERO
var moon_radius := 0.0
var moon_type := 0
var host := Vector3.ZERO
var pole := Vector3.UP
var radius := 1.0
var orbit_normal := Vector3.UP
var destination := Vector3.ZERO
var portrait := 0.0
var aspect := 1.0


## Start in the wake, move out alongside the sunlit nucleus, then overtake
## it on the other side of closest approach. The orbital frame turns with it.
func chase(route: Route, t: float) -> Pose:
	var side := route.chase_side
	var sweep := smoothstep(0.0, 1.0, t)
	var pass_by := smoothstep(0.01, 0.55, t)
	var leave := smoothstep(0.61, 1.0, t)
	var azimuth := 1.13 - 2.12 * sweep + route.chase_lead * 0.51
	var elevation := 0.46 - 1.31 * pass_by + 0.56 * leave
	var range := 2.18 - 1.67 * pass_by + 0.96 * leave
	var roll := 0.84 - 1.58 * sweep + 0.35 * sin(PI * t)
	match route.chase:
		Route.Chase.WAKE:
			# Emerge through the plume before slipping under its root.
			azimuth += 0.16 - 0.44 * sin(PI * t)
			elevation += 1.24 * (1.0 - pass_by) + 0.32 * leave
			range += 0.68 * (1.0 - pass_by) - 0.052 * sin(PI * t)
			roll -= 0.91 * sin(PI * t) + 0.22
		Route.Chase.SUNWARD:
			# Approach in sunlight and turn to look back down the ion tail.
			azimuth += 0.4 * cos(PI * t)
			elevation = -0.24 - 1.18 * pass_by + 1.63 * smoothstep(0.47, 1.0, t)
			range += 0.081 * pass_by + 0.32 * leave
			roll = -0.76 + 1.58 * sweep - 0.38 * sin(TAU * t)
	var normal := Vector3(sin(azimuth), elevation, side * cos(azimuth)).normalized()
	var orbit := comet_frame.basis * Basis.looking_at(-normal, Vector3.UP)
	var bank := side * roll * (1.0 - 0.43 * portrait)
	orbit = orbit * Basis(Vector3.BACK, bank)
	var lens := lerpf(0.48 + 0.15 * pass_by, 0.90, portrait)
	var x := side * 0.34 * cos(PI * t) * minf(aspect, 1.9)
	var y := -0.22 - 0.16 * portrait + 0.19 * sin(PI * t)
	var offset := Director.optical_axis(Vector3(x * lens, y * lens, -1.0).normalized())
	return Pose.new(comet_frame.origin, orbit, range, lens, offset.transposed())


## The host starts below the local horizon. Cross the terminator in the
## tidally locked frame and tilt up as the larger globe rises above the rim.
func moon_pass(view: Route.View, t: float) -> Pose:
	var inward := (host - moon).normalized()
	var side := view.side
	# Use the moon's orbital tangent even at syzygy, where projecting
	# the sunlight onto the tangent plane would instantly flip the view.
	var overhead := inward.cross(pole).normalized() * side
	var sun_height := asin(clampf(-host.normalized().dot(pole), -1.0, 1.0))
	overhead = overhead.rotated(inward, side * (1.22 - sun_height + view.latitude * 0.4))
	var path: Vector4 = MOON_PATH[moon_type]
	var descent := smoothstep(0.0, path.x, t)
	var sweep := smoothstep(0.09, 1.04, t)
	var turn := sin(PI * sweep)
	overhead = overhead.rotated(inward, side * (path.y * sweep + view.angle * turn))
	var angle := lerpf(-1.39, 0.36 + view.latitude * 0.31, sweep)
	var normal := overhead * cos(angle) + inward * sin(angle)
	var tangent := inward * cos(angle) - overhead * sin(angle)
	var frame := Basis.looking_at(-normal, tangent)
	var altitude := exp(lerpf(log(2.78), log(path.w * view.rise), descent))
	altitude += 0.21 * smoothstep(0.83, 1.06, t)
	var horizon := asin(1.0 / (1.0 + altitude))
	var pitch := (horizon - 0.14) * smoothstep(0.06, 0.58, t)
	pitch += 0.43 * smoothstep(0.54, 1.0, t)
	var yaw := side * (path.y + view.bend * 0.62) * turn * (1.0 - 0.63 * portrait)
	var roll := side * (0.41 - 0.64 * sweep + path.z * turn) + view.bank * 0.43
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll)
	var lens := lerpf(0.46, 0.78, descent) * lerpf(1.0, view.lens, 0.61) + 0.37 * portrait
	return Pose.new(moon, frame, moon_radius * (1.0 + altitude), lens, tilt)


## Fly down the far side of Enceladus, then between the south-polar
## vents. In the tidally locked frame Saturn always lies on the -X axis.
## Express the resulting pose about Saturn for the following transfer.
func tiger_stripes(view: Route.View, t: float) -> Pose:
	var x := (moon - host).normalized()
	var frame := Basis(x, pole, x.cross(pole))
	var descent := smoothstep(0.25, 0.556, t)
	var cross_over := 0.46 * smoothstep(0.36, 0.68, t)
	cross_over += 0.33 * smoothstep(0.54, 0.94, t) + 0.21 * smoothstep(0.81, 1.0, t)
	var rise := smoothstep(0.82, 1.0, t)
	var along := 1.93 + 2.51 * (1.0 - descent) - 2.91 * cross_over
	var across := view.side * (1.58 - 1.34 * descent - 0.57 * cross_over + view.bend * 0.32)
	var height := 1.105 + (1.0 - descent) * 1.65 + 0.43 * rise
	var eye := moon - host + frame * Vector3(along, -height, across) * moon_radius
	var radial := Basis.looking_at(-eye, -pole)
	var aim := 1.76 - along
	var ahead := Vector3(-0.745 * (aim + sqrt(aim * aim + 0.16)), -1.138, -0.032 * view.side)
	var focus := moon - host + frame * ahead * moon_radius
	var course := Basis.looking_at((focus - eye).normalized(), -pole)
	course = course.slerp(radial, smoothstep(0.57, 0.92, t))
	var bank := view.side * (0.48 - 0.65 * cross_over - 0.075 * rise) + view.roll * 0.24
	var tilt := radial.transposed() * course * Basis(Vector3.BACK, bank)
	var lens := (0.395 + 0.26 * descent - 0.26 * rise) / minf(1.0, aspect)
	return Pose.new(host, radial, eye.length(), lens, tilt)


## Hyperbolic Kepler equation e sinh(H) - H = n t. Return position and its
## time derivative in the orbital plane. Length and time are scene units.
static func hyperbola(seconds: float, periapsis: float, eccentricity: float, mu: float) -> Vector4:
	var a := periapsis / (eccentricity - 1.0)
	var b := a * sqrt(eccentricity * eccentricity - 1.0)
	var n := sqrt(mu / (a * a * a))
	var mean := n * seconds
	var h := asinh(mean / eccentricity)
	for step in 5:
		h -= (eccentricity * sinh(h) - h - mean) / (eccentricity * cosh(h) - 1.0)
	var dh := n / (eccentricity * cosh(h) - 1.0)
	return Vector4(a * (eccentricity - cosh(h)), b * sinh(h), -a * sinh(h) * dh, b * cosh(h) * dh)


## The outgoing asymptote aims up toward the next orbit. Pass behind the
## moving primary to gain heliocentric speed while conserving energy locally.
func gravity_frame(view: Route.View) -> Basis:
	var line := destination - host
	var outgoing := (line.normalized() + Vector3.UP * 0.94).normalized()
	var motion := orbit_normal.cross(host).normalized()
	var trailing := -motion.slide(outgoing).normalized().rotated(outgoing, view.tilt)
	var c := 1.0 / view.eccentricity
	var s := sqrt(1.0 - c * c)
	var radial := trailing * s - outgoing * c
	var forward := trailing * c + outgoing * s
	return Basis(radial, forward, radial.cross(forward))


func assist(view: Route.View, seconds: float) -> Pose:
	var orbit := gravity_frame(view)
	var state := hyperbola(seconds, radius * view.periapsis, view.eccentricity, radius * radius * radius * 0.94)
	var eye := orbit.x * state.x + orbit.y * state.y
	var velocity := orbit.x * state.z + orbit.y * state.w
	var frame := Basis.looking_at(-eye, velocity.normalized())
	var bend := smoothstep(-2.8, 0.1, seconds)
	var climb := smoothstep(-0.2, 2.86, seconds)
	var pitch := lerpf(0.02, asin(radius / eye.length()) - 0.16, bend) + 0.97 * climb
	var bank := view.side * (0.21 - 0.67 * bend + 0.57 * climb) + view.bank * 0.3
	var tilt := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, bank)
	# The optical axis lifts over the horizon as the eye rounds the
	# primary. Let the destination slide into view before the long coast.
	if seconds > 0.12:
		var aim := (destination - host - eye).normalized()
		var swing := Director.optical_axis((frame * tilt).transposed() * aim)
		tilt = tilt * Basis.IDENTITY.slerp(swing, 0.98 * smoothstep(0.12, 2.44, seconds))
	var lens := (0.54 + 0.30 * bend - 0.31 * climb) * lerpf(1.0, view.lens, 0.57) + 0.34 * portrait
	return Pose.new(host, frame, eye.length(), lens, tilt)
