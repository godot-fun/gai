class_name GalaxyUniverse
extends RefCounted

## Cosmic state machine — port of `src/app/Universe.ts`.
##
## It owns *which* form the swarm is becoming, how far the current morph has travelled, the
## after-shock of a detonation and the breathing of the collapse heartbeat. Nothing here
## touches the GPU: the effect reads these scalars and pushes them to the shaders.
##
## Live tool events illuminate the spiral arms. Manual previews can still
## enqueue morphs and detonations independently of the agent's animation.

## Ids 0-4 are the original five. The fourteen after them extend the set with the same rules (one
## procedural function per form, seeds in, no state): see `galaxy_shapes.gdshaderinc`. Form ids are
## shader ids, so new forms are only ever appended.
enum Form { GALAXY, BLACK_HOLE, DNA, NEBULA, SINGULARITY, PULSAR, RINGS, WORMHOLE, SUPERNOVA, GLOBULAR_CLUSTER, COSMIC_WEB, COMET, GALAXY_MERGER, STELLAR_STREAM, HOURGLASS, CORONA, UMBRA, GAI, GAI_NAME }

const FORM_COUNT := 19
const BLACK_HOLE := Form.BLACK_HOLE
const WORMHOLE := Form.WORMHOLE

## The order the swarm visits forms in, not their id order: neighbours always differ in
## silhouette and in density, so a run never blends a diffuse form into another diffuse form.
const FORM_ORDER: Array[int] = [
	Form.GALAXY,
	Form.COMET,
	Form.UMBRA,
	Form.BLACK_HOLE,
	Form.DNA,
	Form.PULSAR,
	Form.NEBULA,
	Form.HOURGLASS,
	Form.RINGS,
	Form.CORONA,
	Form.WORMHOLE,
	Form.SUPERNOVA,
	Form.GLOBULAR_CLUSTER,
	Form.COSMIC_WEB,
	Form.GALAXY_MERGER,
	Form.STELLAR_STREAM,
	Form.GAI,
	Form.GAI_NAME,
	Form.SINGULARITY,
]

## Seconds a morph takes. The browser uses 2.8 s for a cinematic; an agent's tool calls need
## the new form to read sooner, and the morph is staggered per particle so it stays fluid.
const MORPH_SECONDS := 1.7
## A burst of tools may not build an endless queue of form changes. Deliberately not
## `FORM_COUNT`: five queued morphs is already close to ten seconds of backlog.
const MAX_QUEUED_FORMS := 5
## Two blasts inside this window collapse into one: a fast tool burst must not strobe.
const BLAST_MIN_SECONDS := 1.1
const END_SECONDS := 2.6
const WAVE_START := -1.2
const WAVE_END := 6.0

var form_a: int = Form.GALAXY
var form_b: int = Form.GALAXY
var morph := 1.0
var pending_forms := 0

var collapse := 0.0
var collapse_target := 0.0
var recover := 1.0
var blast := 0.0
var blast_power := 0.0
var blast_age := 99.0
var pending_blast := false

var spin_boost := 0.0
var spin_target := 0.0
var galaxy_angle := 1.76
var wave_radius := WAVE_END
var wave_pending := false
var retreat := 0.0
var flight_age := 0.0
var disk_time := 0.0
var dna_angle := 0.0

var birth := 1.0
## How strongly the telescope's diffraction spikes are drawn. Smoothed, because it is built from
## `recover`, which a detonation resets to zero: a hard cut makes the brightest stars in the frame
## blink out on every tool call.
var spike_level := 1.0
var flash := 0.0
var shake := 0.0
var shock_r := 0.0
var shock_amp := 0.0

var implode := 0.0
var time_scale := 1.0
var pulse := 0.0

var energy := 0.55
var energy_target := 0.55
var exposure := 1.0
var exposure_target := 1.0
var time := 0.0

var ending := false
var hole_kill := 0.0
var slowmo := 0.0
var birthing := false
var pulse_phase := 0.0
var idle_time := 0.0


func reset() -> void:
	wave_radius = WAVE_END
	wave_pending = false
	retreat = 0.0
	flight_age = 0.0
	form_a = Form.GALAXY
	form_b = Form.GALAXY
	morph = 1.0
	pending_forms = 0
	collapse = 0.0
	collapse_target = 0.0
	recover = 1.0
	blast = 0.0
	blast_power = 0.0
	blast_age = 99.0
	pending_blast = false
	spin_boost = 0.0
	spin_target = 0.0
	birth = 1.0
	flash = 0.0
	shake = 0.0
	shock_r = 0.0
	shock_amp = 0.0
	implode = 0.0
	time_scale = 1.0
	pulse = 0.0
	energy = 0.55
	energy_target = 0.55
	exposure = 1.0
	exposure_target = 1.0
	spike_level = 1.0
	ending = false
	hole_kill = 0.0
	slowmo = 0.0
	birthing = false
	pulse_phase = 0.0
	idle_time = 0.0
	pass


## Big bang: the swarm is scattered into a primordial shell and condenses into the galaxy.
func rebirth() -> void:
	var angular_seed := galaxy_angle
	reset()
	galaxy_angle = angular_seed
	birth = 0.0
	birthing = true
	flash = 1.0
	morph = 1.0
	form_a = Form.GALAXY
	form_b = Form.GALAXY
	pass


func update(delta: float) -> void:
	time += delta
	if not ending:
		flight_age += delta
	idle_time += delta
	# bullet time: hold briefly near-frozen right after a detonation, then ease back
	slowmo = maxf(0.0, slowmo - delta * (0.9 if slowmo > 0.85 else 1.3))
	time_scale = 1.0 - 0.85 * smooth01(0.0, 1.0, slowmo)
	var dt := delta * time_scale

	# a morph always lands before the next tool's form change starts
	if morph >= 1.0 and pending_forms > 0 and birth > 0.45:
		pending_forms -= 1
		advance_form()
	if morph < 1.0:
		morph = minf(1.0, morph + dt / MORPH_SECONDS)

	# mass gathering / falling back: a run's finale sinks faster so it lands before the fade
	if collapse < collapse_target:
		collapse = minf(collapse_target, collapse + dt * (0.6 if ending else 0.22))
	else:
		collapse = maxf(collapse_target, collapse - dt * 0.35)

	blast_age += dt
	recover = smooth01(0.25, 3.4, blast_age)
	# a blast may dim the spikes, never switch them off: they are the brightest thing on screen
	spike_level = lerpf(spike_level, 0.5 + 0.5 * recover, 1.0 - exp(-3.5 * dt))
	blast = maxf(0.0, blast_power * (1.0 - blast_age / 1.5))
	if pending_blast and blast_age > BLAST_MIN_SECONDS:
		pending_blast = false
		detonate(0.35 + 0.65 * collapse)

	spin_boost += (spin_target - spin_boost) * minf(1.0, dt * 1.8)
	galaxy_angle += dt * (0.052 + spin_boost * 0.26 + (1.0 - birth) * 0.57)
	if ending:
		retreat = minf(1.0, retreat + delta / END_SECONDS)
	if wave_pending and wave_radius >= WAVE_END and birth >= 0.6:
		wave_radius = WAVE_START
		wave_pending = false
	wave_radius = minf(WAVE_END, wave_radius + dt * 1.86)
	disk_time += dt * (1.0 + collapse * 2.6 + spin_boost * 0.6)
	dna_angle += dt * (0.35 + spin_boost * 0.8)

	if birthing:
		birth = minf(1.0, birth + dt / 2.7)
		if birth >= 1.0:
			birthing = false

	# heartbeat: faster and harder the more mass is gathered
	if collapse > 0.02:
		var before := pulse_phase
		pulse_phase += dt * (0.7 + 2.6 * collapse)
		if floorf(pulse_phase) != floorf(before):
			shake = maxf(shake, 0.12 * collapse)
		pulse = exp(-fmod(pulse_phase, 1.0) * 9.0) * smooth01(0.05, 0.4, collapse)
	else:
		pulse *= exp(-delta * 8.0)
		pulse_phase = 0.0

	# a quiet app lets the field cool back to its baseline heat
	if idle_time > 6.0:
		energy_target = lerpf(energy_target, 0.55, 1.0 - exp(-0.7 * delta))
		spin_boost = maxf(0.0, spin_boost - delta * 0.3)
	energy = lerpf(energy, energy_target, 1.0 - exp(-3.0 * delta))
	exposure = lerpf(exposure, exposure_target, 1.0 - exp(-3.5 * delta))

	flash *= exp(-delta * 7.0)
	shake *= exp(-delta * 2.4)
	shock_r += dt * (0.75 + shock_amp * 0.5)
	shock_amp *= exp(-dt * 1.3)
	hole_kill *= exp(-dt * 0.6)
	pass


## Eased weight (0..1) of a form in the current blend.
func form_weight(form: int) -> float:
	var m := smooth01(0.0, 1.0, morph)
	var weight := 0.0
	if form_a == form:
		weight += 1.0 - m
	if form_b == form:
		weight += m
	return minf(1.0, weight)


## Gas follows the settled stars. Let it disperse during a blast or collapse.
func disk_weight() -> float:
	var visibility := smooth01(0.24, 0.95, birth) * (1.0 - smooth01(0.0, 0.55, collapse))
	# A blast resets recover instantly. Ease out with the same envelope as the bright stars.
	return form_weight(Form.GALAXY) * visibility * smooth01(0.5, 1.0, spike_level)


## Diffraction-spike weight for the particle shader, continuous through a detonation.
func spike_strength() -> float:
	return spike_level * (1.0 - form_weight(BLACK_HOLE)) * (1.0 - collapse)


## How strongly the black-hole lens and its shadow should be drawn.
func hole_strength() -> float:
	var from_form := form_weight(BLACK_HOLE) * (1.0 - hole_kill) * recover
	return maxf(from_form, smooth01(0.12, 0.85, collapse))


## Event horizon radius in world units.
func horizon_radius() -> float:
	var c := smooth01(0.12, 0.85, collapse)
	return maxf(0.55 * form_weight(BLACK_HOLE), 0.18 + 0.42 * c)


## Fraction of the swarm destined to fall through the horizon.
func consume() -> float:
	return smooth01(0.3, 1.0, collapse) * 0.78


## Jump straight to a form (autopilot, tests, preview).
func set_form(form: int) -> void:
	var target := posmod(form, FORM_COUNT)
	if target == form_b:
		return
	form_a = form_b
	form_b = target
	morph = 0.0
	pass


## Manual form preview: the request is queued and played as soon as the swarm is steady.
func request_form_change() -> void:
	pending_forms = mini(pending_forms + 1, MAX_QUEUED_FORMS)
	idle_time = 0.0
	spin_boost = minf(spin_boost + 0.5, 2.4)
	energy_target = minf(energy_target + 0.16, 1.25)
	pass


func advance_form() -> void:
	form_a = form_b
	form_b = next_form(form_b)
	morph = 0.0
	spin_boost = minf(spin_boost + 0.5, 2.4)
	energy_target = minf(energy_target + 0.12, 1.25)
	pass


## The form after [param form] in the curated [constant FORM_ORDER] cycle.
static func next_form(form: int) -> int:
	var index := FORM_ORDER.find(form)
	if index < 0:
		return FORM_ORDER[0]
	return FORM_ORDER[(index + 1) % FORM_ORDER.size()]


## Detonate: the last breath before a blast, then the blast itself.
func detonate(power: float) -> void:
	blast_power = power
	blast = power
	blast_age = 0.0
	slowmo = 1.0
	recover = 0.0
	flash = maxf(flash, 0.5 + power * 0.7)
	shake = maxf(shake, power)
	shock_r = 0.0
	shock_amp = 0.6 + power
	hole_kill = 1.0
	collapse = 0.0
	collapse_target = 0.0
	energy_target = minf(energy_target + 0.25, 1.3)
	pass


## A tool finished: punctuation, throttled so a burst of tools does not strobe the frame.
func request_blast() -> void:
	idle_time = 0.0
	if blast_age < BLAST_MIN_SECONDS:
		return
	detonate(0.35 + 0.65 * maxf(collapse, 0.35))
	pass


## Consecutive tool events coalesce into at most one follow-up wave.
func light_arms() -> void:
	if ending:
		return
	idle_time = 0.0
	energy_target = minf(energy_target + 0.12, 1.25)
	if wave_radius > 0.45:
		wave_pending = true
	pass


## Leave the galaxy intact as the camera climbs above it.
func pull_back() -> void:
	ending = true
	wave_pending = false
	energy_target = 0.55
	exposure_target = 0.78
	pass


## Manual collapse: everything falls into the horizon and the film holds until it is faded out.
func finish() -> void:
	ending = true
	collapse_target = 1.0
	energy_target = 1.0
	exposure_target = 0.92
	spin_boost = 1.3
	pass


static func end_animation_seconds() -> float:
	return END_SECONDS


## Smoothstep over an explicit range, clamped to 0..1.
static func smooth01(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(edge1 - edge0, 0.00001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
