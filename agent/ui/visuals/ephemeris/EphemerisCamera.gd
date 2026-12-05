class_name EphemerisCamera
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
const FORM_COUNT := EphemerisUniverse.FORM_COUNT

## One shot per form, in [enum EphemerisUniverse.Form] order.
const SHOTS: Array[Dictionary] = [
	# GALAXY — wide 3/4 hero, subject pushed right to balance the frame
	{"dist": 1.0, "az": -0.18, "el": 0.36, "roll": -0.07, "fov": 44.0, "shift_x": 0.16, "shift_y": -0.05},
	# BLACK HOLE — long lens, near the disk plane, dead-centre icon
	{"dist": 1.08, "az": 0.0, "el": 0.06, "roll": 0.0, "fov": 30.0, "shift_x": 0.0, "shift_y": 0.02},
	# DNA — close, dutch-tilted, the helix cuts the frame diagonally
	{"dist": 0.82, "az": 0.55, "el": 0.12, "roll": 0.16, "fov": 38.0, "shift_x": -0.04, "shift_y": 0.0},
	# NEBULA — wide-angle, camera floating inside the gas
	{"dist": 0.82, "az": -0.7, "el": 0.22, "roll": -0.05, "fov": 58.0, "shift_x": 0.0, "shift_y": 0.04},
	# SINGULARITY — perfectly symmetrical, telephoto, confrontational
	{"dist": 1.0, "az": 0.0, "el": 0.0, "roll": 0.0, "fov": 34.0, "shift_x": 0.0, "shift_y": 0.0},
	# PULSAR — close and slightly off the spin axis, so both beams cross the frame
	{"dist": 0.86, "az": 0.24, "el": 0.2, "roll": -0.03, "fov": 36.0, "shift_x": -0.1, "shift_y": 0.02},
	# PLANET RING — just above the ring plane: high enough to open the ring ellipse, low enough
	# that it stays an ellipse and not a disk
	{"dist": 0.95, "az": -0.4, "el": 0.3, "roll": -0.05, "fov": 40.0, "shift_x": 0.1, "shift_y": -0.02},
	# WORMHOLE — dead on the axis, a wide lens looking straight down the throat
	{"dist": 1.04, "az": 0.0, "el": 0.0, "roll": 0.0, "fov": 46.0, "shift_x": 0.0, "shift_y": 0.0},
	# SUPERNOVA — slightly above and off-axis, so the shell reads as a hollow sphere
	{"dist": 0.84, "az": 0.26, "el": 0.2, "roll": 0.03, "fov": 40.0, "shift_x": -0.06, "shift_y": 0.02},
	# GLOBULAR CLUSTER — long lens, dead centre, the crowd fills the frame
	{"dist": 0.88, "az": 0.0, "el": 0.08, "roll": 0.0, "fov": 30.0, "shift_x": 0.0, "shift_y": 0.0},
	# COSMIC WEB — the widest lens of the set, from above the web's plane
	{"dist": 0.86, "az": -0.52, "el": 0.34, "roll": 0.05, "fov": 52.0, "shift_x": 0.05, "shift_y": 0.02},
	# COMET — near the orbital plane, slight dutch, so both tails run across the frame
	{"dist": 0.9, "az": -0.14, "el": 0.1, "roll": 0.06, "fov": 42.0, "shift_x": 0.04, "shift_y": 0.0},
	# GALAXY MERGER — 3/4 from above, the pair sits on the diagonal
	{"dist": 1.0, "az": 0.2, "el": 0.32, "roll": -0.1, "fov": 46.0, "shift_x": 0.0, "shift_y": 0.02},
	# STELLAR STREAM — wide, rolled, so the ribbon cuts corner to corner
	{"dist": 0.86, "az": 0.0, "el": 0.14, "roll": -0.16, "fov": 50.0, "shift_x": 0.0, "shift_y": 0.0},
	# BIPOLAR NEBULA — 3/4 just above the waist, so both lobes open across the frame
	{"dist": 0.92, "az": 0.3, "el": 0.26, "roll": 0.05, "fov": 44.0, "shift_x": -0.06, "shift_y": 0.0},
	# CORONA LOOPS — low over the limb and close, so the disc and the arches fill the frame
	{"dist": 0.84, "az": 0.0, "el": 0.1, "roll": -0.06, "fov": 40.0, "shift_x": 0.0, "shift_y": -0.04},
	# DARK NEBULA — flat on the sheet, wide and rolled, so the rift runs diagonally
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
		pass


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
func update(universe: EphemerisUniverse, delta: float, time: float, fit: float, parallax: Vector2, portrait: bool) -> void:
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

	# handheld operator: slow, layered, never mechanical
	var handheld_az := sin(time * 0.13) * 0.035 + sin(time * 0.071 + 1.3) * 0.025
	var handheld_el := sin(time * 0.097 + 0.4) * 0.025 + sin(time * 0.041) * 0.02
	var a := az + handheld_az
	var e := clampf(el + handheld_el, -1.35, 1.35)
	var orbit := Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e))
	cam_pos = orbit * radius
	cam_forward = -orbit.normalized()
	cam_right = cam_forward.cross(Vector3.UP)
	if cam_right.length_squared() < 0.0001:
		cam_right = Vector3.RIGHT
	cam_right = cam_right.normalized()
	cam_up = cam_right.cross(cam_forward).normalized()
	var tilt := roll + sin(time * 0.17) * 0.01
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
	shift = Vector2(shift_x, shift_y)
	distance = radius
	pass


func explode(power: float) -> void:
	kick_velocity += 2.6 * power
	pass


## Snap every channel to the shot of [param form] (used on run start and by tests).
func snap_shot(form: int) -> void:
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
	pass


## Screen-space centre of the projection: the frame centre plus the off-axis lens shift.
func center(frame: Vector2) -> Vector2:
	return frame * 0.5 + Vector2(shift.x, -shift.y) * frame * 0.5
	pass


## How deep the singularity sits in view space (negative in front of the camera).
func origin_view_z() -> float:
	return -cam_pos.length()
	pass


## Radius the post lens should draw, in the normalized units the lens shader works in.
func hole_radius_normalized(viewport_height: float) -> float:
	var tan_v := tan(deg_to_rad(maxf(view_fov, 8.0) * 0.5))
	return 1.0 / (2.0 * maxf(cam_pos.length(), 0.05) * tan_v)
	pass
