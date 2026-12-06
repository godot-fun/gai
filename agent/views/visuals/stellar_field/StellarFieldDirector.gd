class_name StellarFieldDirector
extends RefCounted

## Authoring brain of [StellarField]: one act timeline, one camera rig, and the smoothed scalars
## that the shaders read as uniforms. The effect forwards agent events here and nothing else,
## so a run never fights the autopilot over the same value.
##
## Acts: BIRTH -> DRIFT -> SPIN -> COLLAPSE -> DETONATE -> REFORM -> DRIFT ...
## An idle universe plays the cycle by itself; agent events (stream, tools, turns) drive the
## same acts directly, so the film and the app share one language.

enum Act { BIRTH, DRIFT, SPIN, COLLAPSE, DETONATE, REFORM }

## Universe forms. The order is the shader's `form_weights[]` slot order, so a new form is
## appended here — never inserted — and its generator added at the matching slot in
## sf_particle.gdshader.
enum Form { DUST, GALAXY, NEBULA, HELIX, SINGULARITY, KNOT, LATTICE, RING, LOGO, EMBLEM }

## Weight slots. This also sizes `uniform float form_weights[10]` in the particle shader; change
## both together (the unit test reads the shader source to keep them in sync).
const FORM_COUNT := 10

## Forms the autopilot rotates through, ordered so organic and engineered shapes alternate and the
## cycle lands on the hole, which is where the collapse act naturally takes over. DUST is the birth
## cloud, never a destination.
const FORM_ORDER: Array[int] = [Form.GALAXY, Form.KNOT, Form.NEBULA, Form.LATTICE, Form.HELIX, Form.RING, Form.LOGO, Form.EMBLEM, Form.SINGULARITY]

const ACT_SECONDS := {
	Act.BIRTH: 3.8,
	Act.DRIFT: 7.0,
	Act.SPIN: 4.6,
	Act.COLLAPSE: 4.0,
	Act.DETONATE: 1.3,
	Act.REFORM: 5.0,
}

## The shortest time an act may appear on screen. Tool events arrive in bursts (a three-second
## tool finishes in milliseconds in a fast run), and without this floor the film would cut a
## collapse or a morph one frame in and the particles would never settle. Requests that arrive
## inside the floor are coalesced and played once the current act has had its screen time.
const ACT_MIN_SECONDS := {
	Act.BIRTH: 2.8,
	Act.DRIFT: 1.2,
	Act.SPIN: 1.2,
	Act.COLLAPSE: 3.2,
	Act.DETONATE: 1.3,
	Act.REFORM: 3.4,
}

const IDLE_SECONDS := 9.0
const END_SECONDS := 2.8

## One shot per form: lens, orbit angle, dutch tilt and an off-axis lens shift, so each form
## reads as its own camera set-up instead of the same frame with different particles.
const SHOTS := {
	Form.DUST: {"elevation": 0.58, "azimuth": -0.35, "distance": 3.6, "zoom": 0.78, "roll": 0.0, "shift": Vector2.ZERO},
	Form.GALAXY: {"elevation": 0.42, "azimuth": -0.70, "distance": 2.35, "zoom": 1.15, "roll": -0.30, "shift": Vector2(0.01, 0.0)},
	Form.NEBULA: {"elevation": 0.14, "azimuth": -0.15, "distance": 2.60, "zoom": 1.3, "roll": 0.12, "shift": Vector2(0.03, 0.0)},
	Form.HELIX: {"elevation": 0.22, "azimuth": -1.25, "distance": 2.15, "zoom": 1.1, "roll": -0.18, "shift": Vector2(0.03, 0.0)},
	Form.SINGULARITY: {"elevation": 0.60, "azimuth": 0.35, "distance": 2.75, "zoom": 1.25, "roll": -0.10, "shift": Vector2.ZERO},
	Form.KNOT: {"elevation": 0.30, "azimuth": -0.85, "distance": 2.25, "zoom": 1.20, "roll": 0.20, "shift": Vector2(0.02, 0.0)},
	Form.LATTICE: {"elevation": 0.46, "azimuth": -0.60, "distance": 2.45, "zoom": 1.10, "roll": -0.26, "shift": Vector2(0.0, 0.015)},
	# High enough to see the lanes: a ring seen edge-on is a line.
	Form.RING: {"elevation": 0.40, "azimuth": -0.45, "distance": 2.30, "zoom": 1.15, "roll": -0.14, "shift": Vector2(0.0, -0.01)},
	# Square on the mark: the letters are built in the XY plane, so only a frontal camera reads them.
	Form.LOGO: {"elevation": 0.03, "azimuth": 0.0, "distance": 2.15, "zoom": 1.20, "roll": 0.0, "shift": Vector2(0.04, 0.015)},
	# The badge is a ring, so it needs a little more air around it than the wordmark does.
	Form.EMBLEM: {"elevation": 0.02, "azimuth": 0.0, "distance": 2.20, "zoom": 1.20, "roll": 0.0, "shift": Vector2.ZERO},
}


## Critically damped scalar spring: every camera channel rides one.
class Channel extends RefCounted:
	var value := 0.0
	var velocity := 0.0
	var target := 0.0
	var frequency := 2.4

	func snap(to: float) -> void:
		value = to
		target = to
		velocity = 0.0
		pass

	func kick(impulse: float) -> void:
		velocity += impulse
		pass

	func update(delta: float) -> float:
		var omega := frequency * TAU
		velocity += ((target - value) * omega * omega - velocity * 2.0 * omega) * delta
		value += velocity * delta
		return value


var time := 0.0
var act := Act.BIRTH
var act_time := 0.0
var idle_time := 0.0

var ending := false
var viewport := Vector2(1280.0, 720.0)
## Tool bursts that arrived while the current act still owns the screen. They are replayed in
## order once that act has played its minimum time, so nothing is dropped — only delayed.
var queued_collapse := false
var detonate_owed := false

var form_weights := PackedFloat32Array()
var form_target := PackedFloat32Array()
var form_index := 0
var morph_energy := 0.0
var form_seed := 1.0

var collapse := 0.0
var collapse_target := 0.0
var blast := 0.0
var blast_age := 99.0
var spin := 0.0
var spin_rate := 0.16
var spin_boost := 0.0
var turbulence := 0.35
var energy := 0.55
var energy_target := 0.55
var exposure := 1.0
var exposure_target := 1.0
var flash := 0.0
var hole_world_radius := 0.15

var cam_pos := Vector3(0.0, 1.0, 2.4)
var cam_right := Vector3.RIGHT
var cam_up := Vector3.UP
var cam_forward := Vector3.FORWARD
var shake := Vector2.ZERO

var channel_elevation := Channel.new()
var channel_azimuth := Channel.new()
var channel_distance := Channel.new()
var channel_zoom := Channel.new()
var channel_roll := Channel.new()
var channel_shift_x := Channel.new()
var channel_shift_y := Channel.new()


func _init() -> void:
	reset()
	pass


func reset() -> void:
	time = 0.0
	act = Act.BIRTH
	act_time = 0.0
	idle_time = 0.0
	ending = false
	form_weights = one_hot(Form.GALAXY)
	form_target = form_weights.duplicate()
	form_index = 0
	morph_energy = 0.0
	collapse = 0.0
	collapse_target = 0.0
	blast = 0.0
	blast_age = 99.0
	spin = 0.0
	spin_rate = 0.16
	spin_boost = 0.0
	energy = 0.55
	energy_target = 0.55
	exposure = 1.0
	exposure_target = 1.0
	flash = 0.0
	queued_collapse = false
	detonate_owed = false
	shots_snap(Form.GALAXY)
	update_camera(0.0)
	pass


## Big bang: the cloud is held far away and the camera cranes down into it.
func begin_run() -> void:
	reset()
	form_seed = randf_range(1.0, 40.0)
	form_weights = one_hot(Form.DUST)
	form_target = one_hot(Form.GALAXY)
	form_index = 0
	channel_distance.snap(6.2)
	channel_zoom.snap(0.52)
	channel_elevation.snap(0.95)
	apply_shot(Form.GALAXY)
	enter_act(Act.BIRTH)
	flash = 1.0
	pass


func update(delta: float) -> void:
	time += delta
	act_time += delta
	idle_time += delta
	# A quiet app lets the field settle: the stream's heat bleeds back to the baseline.
	if idle_time > IDLE_SECONDS and not ending:
		energy_target = lerpf(energy_target, 0.78, 1.0 - exp(-0.6 * delta))
	if not ending:
		resolve_next_act()

	collapse = lerpf(collapse, collapse_target, 1.0 - exp(-2.4 * delta))
	blast = lerpf(blast, 0.0, 1.0 - exp(-0.9 * delta))
	blast_age += delta
	flash = maxf(0.0, flash - delta * 3.4)
	energy = lerpf(energy, energy_target, 1.0 - exp(-3.0 * delta))
	exposure = lerpf(exposure, exposure_target, 1.0 - exp(-3.5 * delta))
	spin_boost = maxf(0.0, spin_boost - delta * 0.42)
	spin_rate = lerpf(spin_rate, 0.16 + spin_boost + collapse * 2.8, 1.0 - exp(-2.2 * delta))
	spin += spin_rate * delta
	turbulence = 0.26 + energy * 0.30 + collapse * 0.55
	hole_world_radius = 0.13 + collapse * 0.06 + form_weights[Form.SINGULARITY] * 0.10

	var drift := 0.0
	for index in range(form_weights.size()):
		form_weights[index] = lerpf(form_weights[index], form_target[index], 1.0 - exp(-1.5 * delta))
		drift += absf(form_target[index] - form_weights[index])
	morph_energy = clampf(drift, 0.0, 1.0)
	update_camera(delta)
	pass


## Picks the next act, but never before the current one has had its minimum screen time. A
## pending tool collapse wins over the autopilot; the owed blast follows the collapse, so a
## tool that finishes in one frame still gets its full collapse and detonation.
func resolve_next_act() -> void:
	if act_time < minimum_seconds(act):
		return
	if queued_collapse and act != Act.COLLAPSE:
		queued_collapse = false
		enter_act(Act.COLLAPSE)
		return
	if detonate_owed:
		detonate_owed = false
		enter_act(Act.DETONATE)
		return
	if act == Act.COLLAPSE:
		# No tool is holding the hole any more: let it bloom once the film has lingered.
		if act_time > float(ACT_SECONDS[act]) * 2.5:
			enter_act(Act.DETONATE)
		return
	if act_time > float(ACT_SECONDS[act]):
		advance_autopilot()
	pass


## Advances the film one act. Timers live in [method update]; this only stages the next act.
func advance_autopilot() -> void:
	match act:
		Act.BIRTH:
			enter_act(Act.DRIFT)
		Act.DRIFT:
			enter_act(Act.SPIN)
		Act.SPIN:
			enter_act(Act.COLLAPSE)
		Act.COLLAPSE:
			enter_act(Act.DETONATE)
		Act.DETONATE:
			enter_act(Act.REFORM)
		Act.REFORM:
			enter_act(Act.DRIFT)
	pass


func enter_act(next: Act) -> void:
	act = next
	act_time = 0.0
	match next:
		Act.BIRTH:
			flash = 1.0
			energy_target = 0.85
			exposure_target = 1.12
			collapse_target = 0.0
		Act.DRIFT:
			energy_target = 0.62
			exposure_target = 1.0
			collapse_target = 0.0
		Act.SPIN:
			spin_boost = 1.2
			energy_target = 1.0
			collapse_target = 0.12
		Act.COLLAPSE:
			collapse_target = 1.0
			spin_boost = 1.5
			energy_target = 1.05
			exposure_target = 0.9
			channel_distance.target = float(SHOTS[Form.SINGULARITY]["distance"])
			channel_zoom.target = 1.75
		Act.DETONATE:
			detonate()
		Act.REFORM:
			collapse_target = 0.0
			energy_target = 0.75
			exposure_target = 1.0
			morph_next()
	pass


func detonate() -> void:
	blast = 1.0
	blast_age = 0.0
	flash = 1.0
	collapse = 0.16
	collapse_target = 0.0
	energy = 1.05
	energy_target = 0.85
	# The blast is watched from the wide shot: pull back, then let the springs settle.
	apply_shot(FORM_ORDER[form_index] as Form)
	channel_distance.kick(1.6)
	pass


func morph_next() -> void:
	form_index = (form_index + 1) % FORM_ORDER.size()
	morph_to(FORM_ORDER[form_index] as Form)
	pass


func morph_to(form: Form) -> void:
	form_target = one_hot(form)
	apply_shot(form)
	pass


## One-hot weight vector: the shader's whole input for "this form only". Everything else blends
## two of these during a morph.
static func one_hot(form: Form) -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	weights.resize(FORM_COUNT)
	weights[form] = 1.0
	return weights


func apply_shot(form: Form) -> void:
	var shot: Dictionary = SHOTS[form]
	channel_elevation.target = shot["elevation"]
	channel_azimuth.target = nearest_angle(channel_azimuth.value, shot["azimuth"])
	channel_distance.target = shot["distance"]
	channel_zoom.target = shot["zoom"]
	channel_roll.target = shot["roll"]
	var shift: Vector2 = shot["shift"]
	channel_shift_x.target = shift.x
	channel_shift_y.target = shift.y
	pass


func shots_snap(form: Form) -> void:
	apply_shot(form)
	channel_elevation.snap(channel_elevation.target)
	channel_azimuth.snap(channel_azimuth.target)
	channel_distance.snap(channel_distance.target)
	channel_zoom.snap(channel_zoom.target)
	channel_roll.snap(channel_roll.target)
	channel_shift_x.snap(channel_shift_x.target)
	channel_shift_y.snap(channel_shift_y.target)
	pass


func update_camera(delta: float) -> void:
	channel_elevation.update(delta)
	channel_azimuth.update(delta)
	channel_distance.update(delta)
	channel_zoom.update(delta)
	channel_roll.update(delta)
	channel_shift_x.update(delta)
	channel_shift_y.update(delta)

	var elevation := clampf(channel_elevation.value, -1.35, 1.35)
	var azimuth := channel_azimuth.value
	var distance := maxf(channel_distance.value, 0.8)
	var orbit := Vector3(cos(elevation) * sin(azimuth), sin(elevation), cos(elevation) * cos(azimuth))
	cam_pos = orbit * distance
	var forward := -orbit.normalized()
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(forward).normalized()
	var roll := channel_roll.value
	if absf(roll) > 0.0001:
		right = right.rotated(forward, roll)
		up = up.rotated(forward, roll)
	cam_right = right
	cam_up = up
	cam_forward = forward

	var amplitude := collapse * collapse * 7.0 + blast * 16.0 + flash * 4.0
	shake = Vector2(sin(time * 47.0), cos(time * 39.0)) * amplitude
	pass


func focal(viewport_height: float) -> float:
	return maxf(viewport_height * channel_zoom.value, 60.0)


## Screen-space parameters the effect needs: reticle centre, projected origin and the radius
## the post lens should draw.
func screen_shift() -> Vector2:
	return Vector2(channel_shift_x.value, channel_shift_y.value)


func project_origin(center: Vector2) -> Vector2:
	var focal_px := focal(viewport.y)
	var to_origin := -cam_pos
	var depth := maxf(to_origin.dot(cam_forward), 0.08)
	return center + Vector2(to_origin.dot(cam_right), -to_origin.dot(cam_up)) * (focal_px / depth)


func hole_radius_pixels() -> float:
	var depth := maxf((-cam_pos).dot(cam_forward), 0.08)
	return focal(viewport.y) / depth * hole_world_radius


func shock_radius() -> float:
	return blast_age * 0.42


func shock_strength() -> float:
	if blast_age > 2.2:
		return 0.0
	return maxf(0.0, 1.0 - blast_age / 2.2) * blast * 1.6


# ---------------------------------------------------------------- agent events

func on_turn_start() -> void:
	idle_time = 0.0
	energy_target = minf(energy_target + 0.15, 1.1)
	spin_boost = minf(spin_boost + 0.25, 1.6)
	pass


func on_message_update(chunk_length: int, reasoning: bool) -> void:
	idle_time = 0.0
	energy_target = clampf(energy_target + float(chunk_length) * 0.0035, 0.55, 1.15)
	spin_boost = minf(spin_boost + (0.10 if reasoning else 0.04), 1.6)
	pass


func on_message_complete() -> void:
	idle_time = 0.0
	exposure_target = 1.05
	energy_target = clampf(energy_target + 0.1, 0.55, 1.15)
	pass


func on_tool_start(_tool_name: String) -> void:
	idle_time = 0.0
	energy_target = minf(energy_target + 0.12, 1.1)
	spin_boost = minf(spin_boost + 0.18, 1.6)
	# A second tool during a collapse only deepens it; anything else collapses from the start.
	if act == Act.COLLAPSE:
		collapse_target = 1.0
		return
	queued_collapse = true
	if act_time >= minimum_seconds(act):
		queued_collapse = false
		enter_act(Act.COLLAPSE)
	pass


func on_tool_end(is_error: bool) -> void:
	idle_time = 0.0
	if is_error:
		flash = 1.0
		energy = 1.1
	# A blast is already on screen: the film does not need a second one for this tool.
	if act == Act.DETONATE:
		return
	if act == Act.COLLAPSE and act_time >= minimum_seconds(Act.COLLAPSE):
		enter_act(Act.DETONATE)
		return
	# The tool finished before its collapse had time to play, so the pair still has to happen:
	# keep the collapse queued (if it never started) and owe the blast for after it.
	detonate_owed = true
	if act != Act.COLLAPSE:
		queued_collapse = true
	pass


## Run over: everything falls into the horizon and the film holds until it is faded out.
func finish(_error_message: String) -> void:
	ending = true
	collapse_target = 1.0
	energy_target = 1.0
	exposure_target = 0.92
	spin_boost = 1.3
	channel_distance.target = minf(channel_distance.target, 1.9)
	channel_zoom.target = 1.9
	pass


static func end_animation_seconds() -> float:
	return END_SECONDS


## The floor an act may be cut short to. See [constant ACT_MIN_SECONDS].
static func minimum_seconds(act_value: Act) -> float:
	return float(ACT_MIN_SECONDS[act_value])


static func nearest_angle(from: float, to: float) -> float:
	return to + TAU * roundf((from - to) / TAU)
