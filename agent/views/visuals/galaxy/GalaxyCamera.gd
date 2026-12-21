class_name GalaxyCamera
extends RefCounted

## Per-form cinematography — port of `src/app/CameraRig.ts`.
##
## A "shot" is how a cinematographer would frame one form: lens, distance, orbit angle, dutch
## tilt and where the subject sits in the frame (lens shift). The shots blend through
## critically damped springs, so a morph moves the camera like a dolly instead of cutting.
##
## The WebGL piece also slides cinemascope bars in for the climax; this port has no letterbox,
## so the climax is carried by the dolly-zoom, the roll and the blast kick alone.

const BASE_FOV := 50.0
const FLIGHT_START := 1.9
const FLIGHT_ARRIVAL := 16.0
const DISK_INCLINATION := 0.34
const FLIGHT_PERIOD := 96.0
const FIRST_ENCOUNTER := 19.6
const ENCOUNTER_INTERVAL := 34.0
const CLUSTER_OFFSET := 11.0
const CLUSTER_SPEED := 0.79
const FORM_COUNT := GalaxyUniverse.FORM_COUNT

## One shot per form, in [enum GalaxyUniverse.Form] order.
const SHOTS: Array[Dictionary] = [
	# GALAXY — wide 3/4 hero, subject pushed right to balance the frame
	{"dist": 0.735, "az": -0.19, "el": 0.12, "roll": -0.42, "fov": 32.0, "shift_x": 0.035, "shift_y": 0.02},
	# BLACK HOLE — long lens, near the disk plane, dead-centre icon
	{"dist": 0.93, "az": 0.0, "el": 0.06, "roll": 0.0, "fov": 30.0, "shift_x": 0.0, "shift_y": 0.02},
	# DNA — close, dutch-tilted, the helix cuts the frame diagonally
	{"dist": 0.82, "az": 0.55, "el": 0.12, "roll": 0.16, "fov": 38.0, "shift_x": -0.04, "shift_y": 0.0},
	# NEBULA — wide-angle, camera floating inside the gas
	{"dist": 0.82, "az": -0.7, "el": 0.22, "roll": -0.05, "fov": 58.0, "shift_x": 0.0, "shift_y": 0.04},
	# SINGULARITY — perfectly symmetrical, telephoto, confrontational
	{"dist": 1.0, "az": 0.0, "el": 0.0, "roll": 0.0, "fov": 34.0, "shift_x": 0.0, "shift_y": 0.0},
	# PULSAR — close and slightly off the spin axis, so both beams cross the frame
	{"dist": 0.71, "az": 0.24, "el": 0.2, "roll": -0.03, "fov": 36.0, "shift_x": -0.1, "shift_y": 0.02},
	# RINGS — just above the ring plane: high enough to open the ring ellipse, low enough
	# that it stays an ellipse and not a disk
	{"dist": 0.95, "az": -0.4, "el": 0.3, "roll": -0.05, "fov": 40.0, "shift_x": 0.1, "shift_y": -0.02},
	# WORMHOLE — dead on the axis, a wide lens looking straight down the throat
	{"dist": 1.04, "az": 0.0, "el": 0.0, "roll": 0.0, "fov": 46.0, "shift_x": 0.0, "shift_y": 0.0},
	# SUPERNOVA — slightly above and off-axis, so the shell reads as a hollow sphere
	{"dist": 0.84, "az": 0.26, "el": 0.2, "roll": 0.03, "fov": 40.0, "shift_x": -0.06, "shift_y": 0.02},
	# GLOBULAR CLUSTER — long lens, dead centre, the crowd fills the frame
	{"dist": 0.69, "az": 0.0, "el": 0.08, "roll": 0.0, "fov": 30.0, "shift_x": 0.0, "shift_y": 0.0},
	# COSMIC WEB — the widest lens of the set, from above the web's plane
	{"dist": 0.86, "az": -0.52, "el": 0.34, "roll": 0.05, "fov": 52.0, "shift_x": 0.05, "shift_y": 0.02},
	# COMET — near the orbital plane, slight dutch, so both tails run across the frame
	{"dist": 0.68, "az": -0.14, "el": 0.1, "roll": 0.32, "fov": 42.0, "shift_x": -0.13, "shift_y": -0.11},
	# GALAXY MERGER — 3/4 from above, the pair sits on the diagonal
	{"dist": 1.0, "az": 0.2, "el": 0.32, "roll": -0.1, "fov": 46.0, "shift_x": 0.0, "shift_y": 0.02},
	# STELLAR STREAM — wide, rolled, so the ribbon cuts corner to corner
	{"dist": 0.86, "az": 0.0, "el": 0.14, "roll": -0.16, "fov": 50.0, "shift_x": 0.0, "shift_y": 0.0},
	# HOURGLASS — 3/4 just above the waist, so both lobes open across the frame
	{"dist": 0.92, "az": 0.3, "el": 0.26, "roll": 0.05, "fov": 44.0, "shift_x": -0.06, "shift_y": 0.0},
	# CORONA — low over the limb and close, so the disc and the arches fill the frame
	{"dist": 0.84, "az": 0.0, "el": 0.1, "roll": -0.06, "fov": 40.0, "shift_x": 0.0, "shift_y": -0.04},
	# UMBRA — flat on the sheet, wide and rolled, so the rift runs diagonally
	{"dist": 1.02, "az": 0.0, "el": 0.04, "roll": 0.1, "fov": 48.0, "shift_x": 0.0, "shift_y": 0.0},
	# GAI — the brand mark: dead centre, square on, close enough to fill the height
	{"dist": 0.6, "az": 0.0, "el": 0.0, "roll": 0.0, "fov": 40.0, "shift_x": 0.0, "shift_y": 0.0},
	# GAI NAME — the word is three letters wide, so the lens comes in until it spans the frame
	{"dist": 0.4, "az": 0.0, "el": 0.0, "roll": 0.0, "fov": 40.0, "shift_x": 0.0, "shift_y": 0.0},
]

const KEYS: Array[String] = ["dist", "az", "el", "roll", "fov", "shift_x", "shift_y"]


## Critically damped spring: camera moves start and settle like a real dolly.
class Spring:
	var value := 0.0
	var velocity := 0.0

	func _init(start: float) -> void:
		value = start
		pass

	func snap(to: float) -> void:
		value = to
		velocity = 0.0
		pass

	func kick(impulse: float) -> void:
		velocity += impulse
		pass

	func step(target: float, delta: float, half_life: float) -> float:
		var omega := 2.0 / maxf(half_life, 0.001)
		var offset := value - target
		var tmp := (velocity + omega * offset) * delta
		var decay := exp(-omega * delta)
		velocity = (velocity - omega * tmp) * decay
		value = target + (offset + tmp) * decay
		return value


var springs: Dictionary = {}
var kick := 0.0
var kick_velocity := 0.0
var pulse := 0.0

var view_fov := 44.0
var shift := Vector2.ZERO
var distance := 0.0
var cam_pos := Vector3(0.0, 1.0, 2.4)
var cam_right := Vector3.RIGHT
var cam_up := Vector3.UP
var cam_forward := Vector3.FORWARD
var immersion := 0.0
var flight_position := Vector3.ZERO
var flight_velocity := Vector3.ZERO
## Local view coordinates, with positive depth in front and Y down. W holds the physical radius.
var giant := Vector4.ZERO
var companion := Vector4.ZERO
var giant_light := 0.0
var giant_heat := 0.0
## A star-forming region on the far side of the encounter. XY and Z share
## the local flight scale. W orients the cloud and its subclusters together.
var nursery := Vector4.ZERO
var nursery_light := 0.0
var nursery_speed := CLUSTER_SPEED


func _init() -> void:
	snap_shot(0)
	pass


## Distance at which a 3.9 x 4.6 world frame fits the viewport, from the base 50° lens.
static func fit_distance(aspect: float) -> float:
	var tan_v := tan(deg_to_rad(BASE_FOV * 0.5))
	var tan_h := tan_v * maxf(aspect, 0.05)
	return maxf(3.9 / tan_v, 4.6 / tan_h)


func spring(key: String) -> Spring:
	return springs[key] as Spring


## Critically damped blend of the shots of the forms currently on screen.
func update(universe: GalaxyUniverse, delta: float, time: float, fit: float, parallax: Vector2, portrait: bool) -> void:
	var target: Dictionary = {}
	for key: String in KEYS:
		target[key] = 0.0
	var weight_sum := 0.0
	for form in range(FORM_COUNT):
		var weight := universe.form_weight(form)
		if weight <= 0.0:
			continue
		weight_sum += weight
		for key: String in KEYS:
			target[key] = float(target[key]) + float(SHOTS[form][key]) * weight
	for key: String in KEYS:
		target[key] = float(target[key]) / maxf(weight_sum, 0.001)
	if portrait:
		# a 9:16 frame has no room for lateral framing; tilt instead of shifting
		target["shift_x"] = float(target["shift_x"]) * 0.2
		target["roll"] = float(target["roll"]) * 0.6
		target["fov"] = minf(float(target["fov"]) + 6.0, 66.0)

	var c := universe.collapse
	var ce := c * c * (3.0 - 2.0 * c)
	# collapse: sink to the disk plane, roll slowly, and dolly-zoom (Vertigo):
	# the lens opens while the camera pushes in, so space itself seems to stretch
	target["el"] = float(target["el"]) * (1.0 - ce) + 0.07 * ce
	target["roll"] = float(target["roll"]) + ce * 0.22 * sin(time * 0.35)
	target["shift_x"] = float(target["shift_x"]) * (1.0 - ce)
	target["shift_y"] = float(target["shift_y"]) * (1.0 - ce)
	target["fov"] = float(target["fov"]) + ce * 26.0
	target["dist"] = float(target["dist"]) * (1.0 - 0.12 * ce)
	# implosion: a sharp breath in
	target["dist"] = float(target["dist"]) * (1.0 - 0.18 * universe.implode)
	target["fov"] = float(target["fov"]) - 8.0 * universe.implode

	# birth: crane down from high above through the dust
	var be := 1.0 - pow(1.0 - universe.birth, 3.0)
	target["dist"] = float(target["dist"]) * (1.0 + 1.5 * (1.0 - be))
	target["el"] = float(target["el"]) + 0.9 * (1.0 - be)
	target["roll"] = float(target["roll"]) - 0.25 * (1.0 - be)

	# A long orbit continues through tool events. Follow a different part of the
	# near arm on each pass. The squared sine joins the idle path at zero speed.
	var disk := universe.form_weight(GalaxyUniverse.Form.GALAXY)
	var departure := GalaxyUniverse.smooth01(0.0, 0.85, universe.retreat)
	var phase := inverse_lerp(GalaxyUniverse.WAVE_START, GalaxyUniverse.WAVE_END, universe.wave_radius)
	var approach := disk * pow(sin(PI * phase), 2.0) * (1.0 - departure)
	var orbit_phase := sin(time * 0.156 + 0.4)
	var travel := sin(time * 0.45 - 1.2)
	var elevation := 0.10 + 0.18 * orbit_phase - 0.13 * approach + 0.33 * departure
	var framing := 1.0 - approach * (0.19 + 0.055 * travel) + 0.39 * departure
	if portrait:
		# Place the major axis on the long diagonal so the arms use the full height.
		target["roll"] = lerpf(float(target["roll"]), -0.99, disk)
		framing *= 0.82
		elevation -= 0.06
	target["dist"] = float(target["dist"]) * lerpf(1.0, framing, disk)
	target["az"] = float(target["az"]) + disk * 0.21 * sin(time * 0.104) + approach * 0.16 * travel
	# Keep the camera on the lit side of the disk even at full pointer deflection.
	target["el"] = float(target["el"]) + disk * maxf(elevation, -0.147)
	target["roll"] = float(target["roll"]) + disk * (0.075 * sin(time * 0.097) + 0.1 * departure)
	target["shift_x"] = float(target["shift_x"]) + approach * travel * (0.05 if portrait else 0.14)
	target["shift_y"] = float(target["shift_y"]) + approach * (0.08 if portrait else 0.055) * cos(time * 0.45)
	target["fov"] = float(target["fov"]) + 4.0 * approach
	var half_life := 0.08 if universe.implode > 0.0 else 0.9
	var dist := spring("dist").step(float(target["dist"]), delta, half_life)
	var az := spring("az").step(float(target["az"]) + parallax.x * 0.12, delta, 1.1)
	var el := spring("el").step(float(target["el"]) + parallax.y * 0.08, delta, 1.1)
	var roll := spring("roll").step(float(target["roll"]), delta, 1.3)
	var shot_fov := spring("fov").step(float(target["fov"]), delta, half_life)
	var shift_x := spring("shift_x").step(float(target["shift_x"]), delta, 1.4)
	var shift_y := spring("shift_y").step(float(target["shift_y"]), delta, 1.4)

	# blast: the camera is thrown back, then drifts home on a soft spring
	kick_velocity += (-kick * 14.0 - kick_velocity * 5.0) * delta
	kick += kick_velocity * delta
	pulse = universe.pulse

	# `dist` is framing size, `fov` is perspective: distance compensates, so telephoto shots
	# compress space, wide shots exaggerate it, and an FOV ramp is a dolly-zoom
	var lens := tan(deg_to_rad(25.0)) / tan(deg_to_rad(shot_fov * 0.5))
	var radius := fit * dist * lens * (1.0 + kick * 0.18 - pulse * 0.025 * c)

	# Descend from the establishing shot to a low pass inside the spiral arms.
	# The widening lens keeps the core in view as the camera physically advances.
	var descent := GalaxyUniverse.smooth01(FLIGHT_START, FLIGHT_ARRIVAL, universe.flight_age)
	immersion = disk * descent * (1.0 - departure)
	var cruise := sin(time * 0.142)
	var inner_radius := (1.84 + 0.24 * cruise) * (1.0 - approach * 0.075)
	radius = exp(lerpf(log(maxf(0.01, radius)), log(inner_radius), immersion))
	shot_fov = lerpf(shot_fov, (77.0 if portrait else 67.0) + 3.0 * approach, immersion)

	# handheld operator: slow, layered, never mechanical
	var handheld_az := sin(time * 0.13) * 0.035 + sin(time * 0.071 + 1.3) * 0.025
	var handheld_el := sin(time * 0.097 + 0.4) * 0.025 + sin(time * 0.041) * 0.02
	var a := az + handheld_az
	var e := clampf(el + handheld_el, -1.35, 1.35)
	var orbit := Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e))
	# Construct the inner orbit in disk coordinates so even a long pass
	# cannot clip through the dust sheet. The core drifts off the optical axis.
	var bearing := a * 0.52 + 0.74 * sin(time * 0.057) + 0.21 * sin(time * 0.103)
	# Crest the arm in the stretch of open sky between encounters.
	var bearing_phase := PI * (universe.flight_age - FIRST_ENCOUNTER + 2.0) / ENCOUNTER_INTERVAL
	var coast := pow(sin(bearing_phase), 4.0) * smoothstep(24.0, 34.0, universe.flight_age)
	var latitude := 0.155 + 0.036 * sin(time * 0.18) + 0.015 * parallax.y + 0.16 * coast
	var inner := Vector3(sin(bearing) * cos(latitude), sin(latitude), cos(bearing) * cos(latitude))
	inner = inner.rotated(Vector3.RIGHT, DISK_INCLINATION)
	orbit = orbit.slerp(inner, immersion).normalized()
	cam_pos = orbit * radius
	cam_forward = -orbit.normalized()
	cam_right = cam_forward.cross(Vector3.UP)
	if cam_right.length_squared() < 0.0001:
		cam_right = Vector3.RIGHT
	cam_right = cam_right.normalized()
	cam_up = cam_right.cross(cam_forward).normalized()
	# Bank relative to the real horizon of the disk during the close pass.
	var normal := Vector3.UP.rotated(Vector3.RIGHT, DISK_INCLINATION)
	var level := cam_up.signed_angle_to(normal.slide(cam_forward).normalized(), cam_forward)
	var bank := (0.47 if portrait else 0.13) + 0.16 * sin(time * 0.19) - (0.24 if portrait else 0.61) * coast
	var tilt := lerp_angle(roll, -level - bank, immersion) + sin(time * 0.17) * 0.01
	cam_right = cam_right.rotated(cam_forward, -tilt)
	cam_up = cam_up.rotated(cam_forward, -tilt)

	# a detonation throws the operator's hands off the camera
	if universe.shake > 0.002:
		var amount := universe.shake * universe.shake * 0.3
		cam_pos.x += (sin(time * 91.0) + sin(time * 57.3)) * amount
		cam_pos.y += (sin(time * 77.7) + sin(time * 43.1)) * amount
		cam_right = cam_right.rotated(cam_forward, sin(time * 63.0) * amount * 0.06)
		cam_up = cam_up.rotated(cam_forward, sin(time * 63.0) * amount * 0.06)

	view_fov = shot_fov + kick * 9.0
	var look := Vector2(0.1 * sin(time * 0.22) - 0.13 * cos(bearing_phase), 0.09 * cos(time * 0.14))
	shift = Vector2(shift_x, shift_y).lerp(look, immersion)
	# Local stars have their own distance scale. Integrate the heading instead
	# of teleporting the star volume when the camera banks or the window resizes.
	var speed := (0.1 + 0.69 * immersion + 0.25 * approach) * (1.0 - departure)
	flight_velocity = cam_forward * speed + cam_right * (0.057 * immersion * sin(0.24 * time))
	flight_position += flight_velocity * delta
	# All repeating volumes divide 96 exactly. Bound precision loss on long runs.
	flight_position = flight_position.posmod(FLIGHT_PERIOD)
	distance = radius
	pass


## A grazing pass along a chord outside the star. Brake near closest approach
## and carry the star through the side of the frustum. Recycle it behind the eye.
func frame_encounter(universe: GalaxyUniverse, aspect: float) -> void:
	var age := universe.flight_age
	# Swap routes midway through the two-second gap between light envelopes.
	var index := maxi(0, floori((age - FIRST_ENCOUNTER + 16.0) / ENCOUNTER_INTERVAL))
	var until := FIRST_ENCOUNTER + index * ENCOUNTER_INTERVAL - age
	var visibility := universe.disk_weight() * smoothstep(0.18, 0.6, immersion)
	visibility *= 1.0 - smoothstep(0.0, 0.57, universe.retreat)
	giant_heat = 0.5 - 0.5 * cos(index * 2.64)
	var binary := smoothstep(0.64, 0.9, giant_heat)
	giant_light = smoothstep(-1.0, 0.5, until + 2.6 * binary) * (1.0 - smoothstep(10.0, 15.0, until))
	giant_light *= visibility
	var wide := smoothstep(0.65, 1.56, aspect)
	var side := 1.0 if index % 2 == 0 else -1.0
	var angle := lerpf(-1.17, -0.48, wide) + 0.16 * sin(index * 2.4 + until * 0.17)
	var depth := until * (0.54 + 0.018 * until * until)
	var heading := Vector2.from_angle(angle) * side
	var impact := heading * (1.46 + 0.13 * sin(index * 1.67) + 0.046 * maxf(0.0, depth))
	# Keep coasting past nearby objects during the climb. Reversing the
	# entire path would bring an already departed giant back into the frame.
	var elapsed := universe.retreat * GalaxyUniverse.END_SECONDS
	var exit_travel := elapsed * (1.0 + 1.7 * elapsed * elapsed)
	var pullback := 18.0 * smoothstep(0.0, 0.65, universe.retreat)
	depth += lerpf(-0.54 * exit_travel, pullback, smoothstep(2.4, 4.7, until))
	giant = Vector4(impact.x, impact.y, depth, 0.54 - 0.11 * giant_heat)
	# On hot passes a small companion emerges from behind the primary.
	# Its inclined circular orbit is still on the far side at conjunction.
	var phase := (3.55 - until) * 0.118
	var secondary := impact - heading * (1.34 * sin(phase)) + heading.orthogonal() * (0.19 * cos(phase))
	var radius := 0.136 * binary * (1.0 - smoothstep(5.5, 7.0, until))
	companion = Vector4(secondary.x, secondary.y, depth + 1.326 * cos(phase), radius)
	var to_cluster := until + CLUSTER_OFFSET
	var orientation := lerpf(-1.05, -0.47, wide) + 0.47 * sin(2.15 * index)
	var offset := Vector2(-0.47 * side, 0.27 * cos(index * 1.7))
	nursery = Vector4(offset.x, offset.y, (to_cluster - exit_travel) * CLUSTER_SPEED, orientation)
	nursery_speed = CLUSTER_SPEED * (1.0 + 5.1 * elapsed * elapsed)
	nursery_light = visibility * smoothstep(-6.0, -2.7, to_cluster) * (1.0 - smoothstep(7.0, 12.0, to_cluster))
	pass


func explode(power: float) -> void:
	kick_velocity += 2.6 * power
	pass


## Snap every channel to the shot of [param form] (used on run start and by tests).
func snap_shot(form: int) -> void:
	flight_position = Vector3.ZERO
	flight_velocity = Vector3.ZERO
	immersion = 0.0
	giant = Vector4.ZERO
	companion = Vector4.ZERO
	giant_light = 0.0
	giant_heat = 0.0
	nursery = Vector4.ZERO
	nursery_light = 0.0
	nursery_speed = CLUSTER_SPEED
	var shot: Dictionary = SHOTS[posmod(form, FORM_COUNT)]
	if springs.is_empty():
		for key: String in KEYS:
			springs[key] = Spring.new(float(shot[key]))
		return
	for key: String in KEYS:
		spring(key).snap(float(shot[key]))
	pass


## Pixels per world unit at the subject, from the current vertical field of view.
func focal(viewport_height: float) -> float:
	return maxf(viewport_height * 0.5 / tan(deg_to_rad(maxf(view_fov, 8.0) * 0.5)), 60.0)


## Screen-space centre of the projection: the frame centre plus the off-axis lens shift.
func center(frame: Vector2) -> Vector2:
	return frame * 0.5 + Vector2(shift.x, -shift.y) * frame * 0.5


## How deep the singularity sits in view space (negative in front of the camera).
func origin_view_z() -> float:
	return -cam_pos.length()


## Radius the post lens should draw, in the normalized units the lens shader works in.
func hole_radius_normalized(viewport_height: float) -> float:
	var tan_v := tan(deg_to_rad(maxf(view_fov, 8.0) * 0.5))
	return 1.0 / (2.0 * maxf(cam_pos.length(), 0.05) * tan_v)
