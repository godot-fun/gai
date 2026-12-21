class_name StellarFieldDirector
extends RefCounted

## Drives [StellarField] from agent events and one continuous camera timeline.
## When the agent is quiet the same acts play automatically.

enum Act { BIRTH, DRIFT, SPIN, COLLAPSE, DETONATE, REFORM }

## Array indices in the particle, backdrop and light shaders follow this order.
enum Form { DUST, GALAXY, NEBULA, HELIX, SINGULARITY, KNOT, LATTICE, RING, LOGO, EMBLEM }

const FORM_COUNT := 10

## The opening dust cloud is the only form outside this cycle.
const FORM_ORDER: Array[int] = [Form.GALAXY, Form.KNOT, Form.NEBULA, Form.LATTICE, Form.HELIX, Form.RING, Form.LOGO, Form.EMBLEM, Form.SINGULARITY]

const ACT_SECONDS := {
	Act.BIRTH: 3.8,
	Act.DRIFT: 7.0,
	Act.SPIN: 4.6,
	Act.COLLAPSE: 4.0,
	Act.DETONATE: 1.3,
	Act.REFORM: 5.0,
}

## Hold fast tool calls until the current shot or morph has had time to settle.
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
const MORPH_SECONDS := 2.15
const RELEASE_SECONDS := 0.24
const PULSE_SECONDS := 1.55

## Lens, viewing angles, roll and off-axis shift for each destination.
const SHOTS := {
	Form.DUST: {"elevation": 0.75, "azimuth": -0.9, "distance": 5.6, "zoom": 1.15, "roll": 0.42, "shift": Vector2.ZERO},
	Form.GALAXY: {"elevation": 0.54, "azimuth": -0.58, "distance": 3.55, "zoom": 1.58, "roll": 0.29, "shift": Vector2(0.012, -0.05)},
	Form.NEBULA: {"elevation": 0.20, "azimuth": -0.15, "distance": 3.25, "zoom": 1.38, "roll": -0.31, "shift": Vector2(0.0, -0.015)},
	Form.HELIX: {"elevation": 0.14, "azimuth": -0.55, "distance": 3.25, "zoom": 1.63, "roll": 0.98, "shift": Vector2.ZERO},
	Form.SINGULARITY: {"elevation": 0.27, "azimuth": 0.35, "distance": 3.30, "zoom": 1.55, "roll": -0.19, "shift": Vector2.ZERO},
	Form.KNOT: {"elevation": 1.30, "azimuth": -0.85, "distance": 3.85, "zoom": 1.81, "roll": 0.10, "shift": Vector2(0.0, -0.01)},
	Form.LATTICE: {"elevation": 0.32, "azimuth": -0.60, "distance": 3.60, "zoom": 1.80, "roll": -0.22, "shift": Vector2(0.0, -0.02)},
	# High enough to see the lanes: a ring seen edge-on is a line.
	Form.RING: {"elevation": 0.44, "azimuth": -0.45, "distance": 3.50, "zoom": 1.73, "roll": 0.31, "shift": Vector2(0.01, -0.04)},
	# Square on the mark: the letters are built in the XY plane, so only a frontal camera reads them.
	Form.LOGO: {"elevation": 0.03, "azimuth": 0.0, "distance": 2.65, "zoom": 1.49, "roll": 0.0, "shift": Vector2.ZERO},
	# The badge is a ring, so it needs a little more air around it than the wordmark does.
	Form.EMBLEM: {"elevation": 0.02, "azimuth": 0.0, "distance": 2.90, "zoom": 1.42, "roll": 0.0, "shift": Vector2.ZERO},
}


## One critically damped scalar spring per camera channel.
class Channel extends RefCounted:
	var value := 0.0
	var velocity := 0.0
	var target := 0.0
	var frequency := 0.61

	func snap(to: float) -> void:
		value = to
		target = to
		velocity = 0.0
		pass

	func kick(impulse: float) -> void:
		velocity += impulse
		pass

	func update(delta: float) -> float:
		# Exact critical damping keeps the same crane path at 20 and 120 Hz.
		var omega := frequency * TAU
		var offset := value - target
		var slope := velocity + offset * omega
		var decay := exp(-omega * delta)
		value = target + (offset + slope * delta) * decay
		velocity = (velocity - omega * slope * delta) * decay
		return value


var time := 0.0
var act := Act.BIRTH
var act_time := 0.0
var idle_time := 0.0

var ending := false
var end_time := 0.0
var viewport := Vector2(1280.0, 720.0)
## Requests during a protected act share the next collapse and detonation.
var queued_collapse := false
var detonate_owed := false
var active_tools := 0

var form_weights := PackedFloat32Array()
var form_target := PackedFloat32Array()
var form_index := 0
var morph_energy := 0.0
var form_seed := 1.0
var morph_from := PackedFloat32Array()
var morph_time := 0.0

var collapse := 0.0
var collapse_target := 0.0
var blast := 0.0
var blast_age := 99.0
var release_from := 0.0
var pulse_age := PULSE_SECONDS
var pulse_temperature := 0.0
var spin := 0.0
var spin_rate := 0.105
var spin_boost := 0.0
var energy := 0.55
var energy_target := 0.55
var exposure := 1.0
var exposure_target := 1.0
var flash := 0.0
var hole_world_radius := 0.13

var cam_pos := Vector3(0.0, 1.0, 2.4)
var cam_right := Vector3.RIGHT
var cam_up := Vector3.UP
var cam_forward := Vector3.FORWARD
var shake := Vector2.ZERO
var aim_offset := Vector2.ZERO
var dive := Channel.new()
var orbit_side := 1.0
var roll := 0.0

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
	dive.frequency = 0.26
	dive.snap(0.0)
	orbit_side = 1.0
	act = Act.BIRTH
	act_time = 0.0
	idle_time = 0.0
	ending = false
	end_time = 0.0
	form_weights = one_hot(Form.GALAXY)
	form_target = form_weights.duplicate()
	morph_from = form_weights.duplicate()
	morph_time = MORPH_SECONDS
	form_index = 0
	morph_energy = 0.0
	collapse = 0.0
	collapse_target = 0.0
	blast = 0.0
	blast_age = 99.0
	release_from = 0.0
	pulse_age = PULSE_SECONDS
	pulse_temperature = 0.0
	spin = 0.0
	spin_rate = 0.105
	spin_boost = 0.0
	energy = 0.55
	energy_target = 0.55
	exposure = 1.0
	exposure_target = 1.0
	flash = 0.0
	hole_world_radius = 0.13
	queued_collapse = false
	detonate_owed = false
	active_tools = 0
	shots_snap(Form.GALAXY)
	update_camera(0.0)
	pass


## The camera descends into an expanding cloud at the start of a run.
func begin_run() -> void:
	reset()
	form_seed = randf_range(1.0, 40.0)
	form_weights = one_hot(Form.DUST)
	shots_snap(Form.DUST)
	channel_distance.snap(6.2)
	channel_zoom.snap(0.96)
	channel_elevation.snap(0.42)
	morph_to(Form.GALAXY)
	enter_act(Act.BIRTH)
	update_camera(0.0)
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
	else:
		end_time += delta

	blast_age += delta
	pulse_age = minf(PULSE_SECONDS, pulse_age + delta)
	if act == Act.DETONATE and not ending:
		collapse = release_from * (1.0 - smoothstep(0.0, RELEASE_SECONDS, blast_age))
	else:
		var infall_speed := 2.35 if ending else 1.72
		collapse = lerpf(collapse, collapse_target, 1.0 - exp(-infall_speed * delta))
	blast = exp(-0.95 * blast_age) if blast_age < 8.0 else 0.0
	flash = maxf(0.0, flash - delta * 3.4)
	energy = lerpf(energy, energy_target, 1.0 - exp(-3.0 * delta))
	exposure = lerpf(exposure, exposure_target, 1.0 - exp(-3.5 * delta))
	spin_boost = maxf(0.0, spin_boost - delta * 0.42)
	spin_rate = lerpf(spin_rate, 0.105 + spin_boost * 0.18 + collapse * 0.52, 1.0 - exp(-2.2 * delta))
	spin = fposmod(spin + spin_rate * delta, TAU)
	if morph_time < MORPH_SECONDS:
		morph_time = minf(morph_time + delta, MORPH_SECONDS)
		var progress := smoothstep(0.0, MORPH_SECONDS, morph_time)
		for index in FORM_COUNT:
			form_weights[index] = lerpf(morph_from[index], form_target[index], progress)
		morph_energy = 4.0 * progress * (1.0 - progress)
	hole_world_radius = lerpf(0.13 + form_weights[Form.SINGULARITY] * 0.10, 0.188, collapse)
	update_camera(delta)
	pass


## Give queued tool calls priority after the current act's minimum duration.
func resolve_next_act() -> void:
	if act_time < minimum_seconds(act):
		return
	if queued_collapse and act != Act.COLLAPSE and act != Act.DETONATE:
		queued_collapse = false
		enter_act(Act.COLLAPSE)
		return
	if act == Act.COLLAPSE and detonate_owed and active_tools == 0:
		detonate_owed = false
		enter_act(Act.DETONATE)
		return
	if act == Act.COLLAPSE and active_tools > 0:
		# Keep the watchdog for interrupted sessions that never send a matching tool end.
		if act_time > float(ACT_SECONDS[act]) * 2.5:
			enter_act(Act.DETONATE)
		return
	if act_time > float(ACT_SECONDS[act]):
		advance_autopilot()
	pass


## Stage the next act. [method update] advances the clocks.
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
	var previous := act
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
			spin_boost = 1.6
			energy_target = 1.0
			channel_zoom.target *= 1.055
		Act.COLLAPSE:
			collapse_target = 1.0
			spin_boost = 1.5
			energy_target = 1.05
			exposure_target = 0.9
			frame_disk()
		Act.DETONATE:
			detonate()
		Act.REFORM:
			collapse_target = 0.0
			energy_target = 0.75
			exposure_target = 1.0
			if previous == Act.DETONATE:
				apply_shot(FORM_ORDER[form_index] as Form)
			else:
				morph_next()
	pass


func detonate() -> void:
	blast = 1.0
	blast_age = 0.0
	flash = 1.0
	active_tools = 0
	detonate_owed = false
	release_from = collapse
	collapse_target = 0.0
	energy = 1.05
	energy_target = 0.85
	dive.target = 0.0
	dive.kick(-1.44 * dive.value)
	channel_distance.target = 4.1
	channel_zoom.target = 1.29
	channel_distance.kick(2.1)
	# The expanding shell hides the change of geometry. Hold the camera on
	# the shock front until reform, when the first new strands become visible.
	form_index = (form_index + 1) % FORM_ORDER.size()
	morph_to(FORM_ORDER[form_index] as Form, false)
	pass


func morph_next() -> void:
	form_index = (form_index + 1) % FORM_ORDER.size()
	morph_to(FORM_ORDER[form_index] as Form)
	pass


func morph_to(form: Form, move_camera: bool = true) -> void:
	morph_from = form_weights.duplicate()
	morph_time = 0.0
	form_target = one_hot(form)
	if move_camera:
		apply_shot(form)
	pass


## Set one form at full weight as the next morph target.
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


func frame_disk() -> void:
	if dive.value < 0.005:
		orbit_side = 1.0 if form_index % 2 == 0 else -1.0
	dive.target = 0.50 if ending else 1.0
	channel_elevation.target = 0.32
	channel_roll.target = -0.23 * orbit_side
	channel_distance.target = 3.20
	channel_zoom.target = 1.71
	channel_shift_x.target = 0.0
	channel_shift_y.target = -0.015
	pass


func update_camera(delta: float) -> void:
	channel_elevation.update(delta)
	channel_azimuth.update(delta)
	channel_distance.update(delta)
	channel_zoom.update(delta)
	channel_roll.update(delta)
	channel_shift_x.update(delta)
	channel_shift_y.update(delta)

	# Skim the near arm as the first stars form. The camera clears the disk
	# and reaches the wide shot before the opening can give way to a tool.
	var skim := morph_from[Form.DUST] * (1.0 - smoothstep(1.04, 3.24, time))
	skim *= smoothstep(0.08, 0.89, time) * (1.0 - smoothstep(0.0, 0.68, collapse))
	# The orbit keeps moving after the matter settles. The slower dolly has its
	# own velocity so releasing a tool cannot snap the camera out of a close-up.
	var push := clampf(dive.update(delta), 0.0, 1.0)
	var travel := 1.0 - form_weights[Form.LOGO] - form_weights[Form.EMBLEM]
	var elevation := channel_elevation.value + 0.065 * sin(time * 0.39) * travel
	elevation = clampf(elevation - 0.38 * skim - 0.14 * push, -1.4, 1.4)
	var azimuth := channel_azimuth.value + 0.18 * sin(time * 0.24) * travel
	azimuth += orbit_side * 0.88 * push - 0.83 * skim
	var distance := maxf(channel_distance.value - 1.30 * skim - 1.21 * push, 1.85)
	distance *= 1.0 + 0.028 * sin(time * 0.51)
	aim_offset = Vector2(0.084, 0.085) * skim + Vector2(0.21 * orbit_side, -0.086) * push * (1.0 - push)
	var orbit := Vector3(cos(elevation) * sin(azimuth), sin(elevation), cos(elevation) * cos(azimuth))
	cam_pos = orbit * distance
	var forward := -orbit.normalized()
	var right := forward.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(forward).normalized()
	roll = channel_roll.value + 0.059 * sin(time * 0.32) * travel
	roll += 0.46 * orbit_side * push - 0.52 * skim
	# On a tall canvas the helix has room to stand upright.
	roll -= 0.76 * form_weights[Form.HELIX] * (1.0 - collapse) * (1.0 - smoothstep(0.7, 1.45, viewport.aspect()))
	if absf(roll) > 0.0001:
		right = right.rotated(forward, roll)
		up = up.rotated(forward, roll)
	cam_right = right
	cam_up = up
	cam_forward = forward

	var amplitude := minf(viewport.x, viewport.y) * 0.006 * exp(-7.0 * blast_age)
	shake = Vector2(sin(blast_age * 35.0), sin(blast_age * 27.0)) * amplitude
	pass


func focal(viewport_height: float) -> float:
	var wide := form_weights[Form.GALAXY] + form_weights[Form.RING] + form_weights[Form.LOGO]
	var framing := lerpf(1.03 + 0.39 * wide, 1.26, collapse)
	return viewport_height * channel_zoom.value * minf(1.0, viewport.aspect() / framing)


## The last orbit contracts to a point before VisualEffect fades the remaining afterglow.
func finale() -> float:
	return smoothstep(1.12, END_SECONDS - 0.24, end_time)


func horizon() -> float:
	var disk := form_target[Form.SINGULARITY] * form_weights[Form.SINGULARITY] * smoothstep(2.25, 3.35, blast_age)
	return maxf(smoothstep(0.32, 0.76, collapse), disk)


## A crest runs through the existing stars, one per phrase at most. Chunks arriving
## mid-wave keep driving energy and rotation without restarting the crest.
func stream_pulse() -> Vector3:
	var progress := pulse_age / PULSE_SECONDS
	var power := smoothstep(0.0, 0.11, progress) * (1.0 - smoothstep(0.64, 1.0, progress))
	return Vector3(progress * 1.55, pulse_temperature, power * (1.0 - collapse))


## The off-axis lens shift is expressed as a fraction of the viewport.
func screen_shift() -> Vector2:
	return Vector2(channel_shift_x.value, channel_shift_y.value) + aim_offset


func project_origin(center: Vector2) -> Vector2:
	var focal_px := focal(viewport.y)
	var to_origin := -cam_pos
	var depth := maxf(to_origin.dot(cam_forward), 0.08)
	return center + Vector2(to_origin.dot(cam_right), -to_origin.dot(cam_up)) * (focal_px / depth)


func hole_radius_pixels() -> float:
	var depth := maxf((-cam_pos).dot(cam_forward), 0.08)
	var release := 1.0
	if act == Act.DETONATE:
		# An end event can arrive half way through the release. Resume at the
		# radius visible at that instant, then ease into the final orbit.
		var remaining := 1.0 - smoothstep(0.0, RELEASE_SECONDS, blast_age - end_time)
		release = lerpf(remaining, 1.0, smoothstep(0.0, 0.52, end_time))
	return focal(viewport.y) / depth * hole_world_radius * release


func shock_radius() -> float:
	return (0.089 + 1.055 * (1.0 - exp(-blast_age * 1.86))) * minf(viewport.aspect(), 1.0)


func shock_strength() -> float:
	if blast_age > 2.2:
		return 0.0
	return (1.0 - smoothstep(0.15, 2.2, blast_age)) * blast


# ---------------------------------------------------------------- agent events

func on_turn_start() -> void:
	idle_time = 0.0
	energy_target = minf(energy_target + 0.15, 1.1)
	spin_boost = minf(spin_boost + 0.25, 1.6)
	pass


func on_message_update(chunk_length: int, reasoning: bool) -> void:
	idle_time = 0.0
	if pulse_age >= PULSE_SECONDS:
		pulse_age = 0.0
		pulse_temperature = 0.045 if reasoning else 0.92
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
	active_tools += 1
	energy_target = minf(energy_target + 0.12, 1.1)
	spin_boost = minf(spin_boost + 0.18, 1.6)
	# Overlapping tools share the disk that is already on screen.
	if act == Act.COLLAPSE:
		collapse_target = 1.0
		return
	queued_collapse = true
	if act_time >= minimum_seconds(act) and act != Act.DETONATE:
		queued_collapse = false
		enter_act(Act.COLLAPSE)
	pass


func on_tool_end(is_error: bool) -> void:
	if active_tools == 0:
		return
	idle_time = 0.0
	if is_error:
		flash = 1.0
		energy = 1.1
	active_tools -= 1
	if active_tools > 0:
		return
	if act == Act.COLLAPSE and act_time >= minimum_seconds(Act.COLLAPSE):
		enter_act(Act.DETONATE)
		return
	# Even a one-frame tool call gets its full collapse and blast.
	detonate_owed = true
	if act != Act.COLLAPSE:
		queued_collapse = true
	pass


## Bring the current act to a close even if a tool or a blast is in progress.
func finish(_error_message: String) -> void:
	ending = true
	active_tools = 0
	queued_collapse = false
	detonate_owed = false
	collapse_target = 1.0
	energy_target = 1.0
	exposure_target = 0.92
	spin_boost = 1.3
	frame_disk()
	pass


static func end_animation_seconds() -> float:
	return END_SECONDS


## The floor an act may be cut short to. See [constant ACT_MIN_SECONDS].
static func minimum_seconds(act_value: Act) -> float:
	return float(ACT_MIN_SECONDS[act_value])


static func nearest_angle(from: float, to: float) -> float:
	return to + TAU * roundf((from - to) / TAU)
