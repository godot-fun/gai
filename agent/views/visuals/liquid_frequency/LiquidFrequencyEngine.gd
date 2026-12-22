class_name LiquidFrequencyEngine
extends RefCounted

## Per-frame state shared by every part of LIQUID FREQUENCY, ported from the reference's
## `engine.ts`. One instance is updated once per frame before anything renders, and every material
## reads its uniforms from here, so the liquid, the shards, the dust and the post pass cannot drift
## apart. Nothing here allocates per frame except the rare ring event.
##
## The four sculpture modes are the reference's four presets — CHROME HEART, MERCURY OCEAN,
## SHATTERED REALITY and SINGULARITY. SHATTERED REALITY has no liquid term of its own: the shard
## cloud is the sculpture, which is why the mode weights still carry a slot for it.

const MODE_CHROME_HEART := 0
const MODE_MERCURY_OCEAN := 1
const MODE_SHATTERED_REALITY := 2
const MODE_SINGULARITY := 3
const MODE_COUNT := 4

## Ring events produced this frame: x = strength, y = 1 for a big camera-facing shockwave.
class RingEvent extends RefCounted:
	var strength: float = 0.0
	var big: bool = false

	func _init(p_strength: float = 0.0, p_big: bool = false) -> void:
		strength = p_strength
		big = p_big
		pass


class Mouse extends RefCounted:
	var x: float = 0.0
	var y: float = 0.0
	var inside: bool = false
	var last_move: float = -10.0
	var strength: float = 0.0
	var world := Vector3.ZERO
	var wake := Vector3.ZERO
	var ray_o := Vector3.ZERO
	var ray_d := Vector3(0.0, 0.0, -1.0)


var signals := LiquidFrequencySignals.new()
var climax := LiquidFrequencyClimax.new()
var mouse := Mouse.new()

var time: float = 0.0
var flow: float = 0.0
## The surface lags a beat by a few frames. Specular flashes still respond immediately.
var pressure := 0.0
var swell := 0.0
var current := 0.0
var stream: float = 0.0
var orbit: float = 0.0
var dust_phase: float = 0.0
var env_phase: float = 0.0

var mode: int = 0
var mode_a: int = 0
var mode_b: int = 0
var mode_t: float = 10.0
var mode_w := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
var seed_value: int = 0

## The reference's fixed studio key direction and accent, hoisted so [method apply_uniforms] never
## rebuilds them per material per frame.
var key_dir := Vector3(0.45, 0.8, 0.4).normalized()
var accent := Color(0.62, 0.74, 1.0)

## Uniform payloads rebuilt in place every frame instead of allocated per material.
var wave_vectors := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var wave_sources := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var mode_weight := Vector4(1.0, 0.0, 0.0, 0.0)

var bass: float = 0.0
var mid: float = 0.0
var treble: float = 0.0
var energy: float = 0.0
var kick: float = 0.0
var onset: float = 0.0
var pulse: float = 0.0
var breath: float = 0.0
var release: float = 0.0
var env_flash: float = 0.0
var shake: float = 0.0
var reveal: float = 1.0

## 4 × (age seconds, strength) beat shockwaves travelling over the liquid.
var waves := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
## One-frame impulses consumed by the shard simulation.
var pending_shock: float = 0.0
var shard_shock: float = 0.0
var burst: float = 0.0
var ring_events: Array[RingEvent] = []

## Sculpture orientation: object → world, and its inverse.
var rot := Basis.IDENTITY
var rot_inv := Basis.IDENTITY
var yaw: float = 0.0

## Studio environment, advanced here so every chrome surface shares one light rig.
var env_yaw: float = 0.0
var env_rot := Basis.IDENTITY
var env_intensity: float = 1.0
var env_phase_value: float = 0.0
var env_rim_dir := Vector3(0.0, 0.0, -1.0)
var env_rim_strength: float = 1.4
## Studio gain: a light interface needs a dimmer metal so the chrome keeps its silhouette.
var chrome_gain: float = 1.0

var last_ring_at: float = -10.0
var manual_cooldown_until: float = 0.0


func set_mode(mode_index: int) -> void:
	if mode_index == mode or mode_index < 0 or mode_index >= MODE_COUNT:
		return
	mode_a = mode_b
	mode_b = mode_index
	mode_t = 0.0
	mode = mode_index
	push_wave(0.7)
	pass


## The origin is frozen in material space, so a ripple follows a rotating body.
func push_wave(strength: float, origin: Vector3 = Vector3.ZERO) -> void:
	for index in range(3, 0, -1):
		wave_sources[index] = wave_sources[index - 1]
		waves[index * 2] = waves[(index - 1) * 2]
		waves[index * 2 + 1] = waves[(index - 1) * 2 + 1]
	if origin.is_zero_approx():
		origin = Vector3(sin(flow * 1.9 + 0.5), 0.65 * cos(flow), cos(flow * 1.9 + 0.5)).normalized()
	wave_sources[0] = origin
	waves[0] = 0.0
	waves[1] = strength
	pass


func on_beat(strength: float, origin: Vector3 = Vector3.ZERO) -> void:
	push_wave(strength, origin)
	shard_shock = maxf(shard_shock, strength)
	if strength > 0.55 and time - last_ring_at > 0.32:
		ring_events.append(RingEvent.new(strength, false))
		last_ring_at = time
	pass


## A tap can land between frames. Hold its impulse until the simulation consumes it.
func pulse_at(strength: float = 1.0) -> void:
	pulse = maxf(pulse, strength)
	pending_shock = maxf(pending_shock, strength)
	last_ring_at = -10.0
	var source := rot_inv * mouse.world / maxf(liquid_scale(), 0.001)
	on_beat(strength, source if mouse.inside and source.length_squared() < 3.24 else Vector3.ZERO)
	pass


func trigger_climax(kind: String = "run") -> bool:
	if climax.is_active():
		return false
	if kind == "manual" and time < manual_cooldown_until:
		return false
	var triggered := false
	if kind == "drop":
		triggered = climax.trigger(LiquidFrequencyClimax.DROP_PRE, LiquidFrequencyClimax.DROP_SCATTER,
			LiquidFrequencyClimax.DROP_GATHER, LiquidFrequencyClimax.DROP_REFORM)
	else:
		triggered = climax.trigger(LiquidFrequencyClimax.RUN_PRE, LiquidFrequencyClimax.RUN_SCATTER,
			LiquidFrequencyClimax.RUN_GATHER, LiquidFrequencyClimax.RUN_REFORM)
	if triggered and kind == "manual":
		manual_cooldown_until = time + 1.5
	return triggered


func update(delta: float) -> void:
	var dt := clampf(delta, 0.0, 1.0 / 20.0)
	time += dt
	signals.update(dt)

	reveal += (1.0 - reveal) * approach(1.2, dt)
	pulse *= exp(-dt * 5.0)
	bass = signals.bass
	mid = signals.mid
	treble = signals.treble
	energy = signals.energy
	onset = signals.onset
	kick = maxf(signals.kick, pulse)
	pressure += (kick - pressure) * approach(22.0, dt)
	swell += (bass - swell) * approach(12.0, dt)
	breath = 0.5 + 0.5 * sin(time * 0.9)

	shard_shock = pending_shock
	pending_shock = 0.0
	for index in MODE_COUNT:
		waves[index * 2] += dt
	if signals.beat:
		on_beat(signals.beat_strength)

	var c := climax
	c.update(dt)
	burst = 0.0
	if c.burst:
		burst = 1.0
		ring_events.append(RingEvent.new(1.7, true))
		ring_events.append(RingEvent.new(1.1, false))
		push_wave(1.4)
	if c.reseed:
		seed_value = (seed_value + 1) % 64

	for index in MODE_COUNT:
		wave_vectors[index] = Vector2(waves[index * 2], waves[index * 2 + 1])

	var k_w := approach(2.2, dt)
	var total := 0.0
	for index in MODE_COUNT:
		mode_w[index] += ((1.0 if index == mode else 0.0) - mode_w[index]) * k_w
		total += mode_w[index]
	for index in MODE_COUNT:
		mode_w[index] /= maxf(total, 1e-5)
	mode_weight = Vector4(mode_w[0], mode_w[1], mode_w[2], mode_w[3])
	mode_t += dt

	flow += dt * (0.22 + mid * 0.85 + energy * 0.3 + c.twist * 1.6)
	current += dt * (0.52 + mid * 0.68 + energy * 0.45 + c.twist * 1.6)
	stream += dt * (0.5 + treble * 3.2 + c.charge * 2.0)
	orbit += dt * (0.5 + energy * 1.5)
	dust_phase += dt * (0.45 + treble * 2.4 + energy * 0.6 + c.explode * 0.3)
	env_phase += dt * (0.04 + treble * 0.5 + onset * 0.9)
	release = minf(0.5, pow(treble, 1.6) * 0.38 + c.charge * 0.25)

	# The sculpture always turns, and the run's activity accelerates it.
	yaw += dt * (0.1 + mid * 0.4 + energy * 0.15 + c.twist * 1.4)
	var pitch := 0.22 * sin(flow * 0.23) - 0.08
	var roll := 0.16 * sin(flow * 0.17 + 1.0) + c.twist * 0.25
	rot = Basis.from_euler(Vector3(pitch, yaw, roll), EULER_ORDER_YXZ)
	rot_inv = rot.transposed()

	var m := mouse
	var active := m.inside and time - m.last_move < 1.5
	m.strength += ((1.0 if active else 0.0) - m.strength) * approach(6.0 if active else 1.5, dt)

	env_flash = minf(2.5, kick * 0.8 + onset * 0.35 + c.flash * 1.6)
	shake = kick * 0.5 + c.charge * 0.6 + c.flash * 1.2

	advance_environment(dt)
	signals.clear_impulses()
	pass


## The reference's EngineDriver: one slowly turning studio, brighter as the run reveals itself.
func advance_environment(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.05)
	var c := climax
	env_yaw += dt * (0.035 + energy * 0.05 + kick * 0.24)
	env_rot = Basis(Vector3.UP, env_yaw)
	env_intensity = (0.04 + 0.96 * reveal * reveal) * chrome_gain
	env_phase_value = env_phase
	env_rim_strength = (1.1 + energy * 1.4 + treble * 1.4 + c.flash * 3.0 + c.charge * 1.5) * reveal * chrome_gain
	pass


## Push every shared uniform into one material: studio environment plus the liquid SDF inputs.
## Called once per frame for each surface, so all chrome in the scene reflects the same lights.
func apply_uniforms(material: ShaderMaterial) -> void:
	var scale := liquid_scale()
	material.set_shader_parameter("u_env_rot", env_rot)
	material.set_shader_parameter("u_env_i", env_intensity)
	material.set_shader_parameter("u_env_flash", env_flash)
	material.set_shader_parameter("u_env_phase", env_phase_value)
	material.set_shader_parameter("u_rim_dir", env_rim_dir)
	material.set_shader_parameter("u_rim_str", env_rim_strength)
	material.set_shader_parameter("u_key_dir", key_dir)
	material.set_shader_parameter("u_time", time)
	material.set_shader_parameter("u_flow", flow)
	material.set_shader_parameter("u_bass", swell)
	material.set_shader_parameter("u_mid", mid)
	material.set_shader_parameter("u_treble", treble)
	material.set_shader_parameter("u_energy", energy)
	material.set_shader_parameter("u_kick", pressure)
	material.set_shader_parameter("u_breath", breath)
	material.set_shader_parameter("u_mode_w", mode_weight)
	material.set_shader_parameter("u_twist", climax.twist)
	material.set_shader_parameter("u_charge", maxf(climax.charge, maxf(0.0, signals.tension - 0.7) * 0.25))
	material.set_shader_parameter("u_scale", maxf(scale, 0.001))
	material.set_shader_parameter("u_heat", climax.heat)
	material.set_shader_parameter("u_collapse", climax.collapse * mode_w[MODE_SINGULARITY])
	material.set_shader_parameter("u_accent", accent)
	material.set_shader_parameter("u_rot", rot_inv)
	material.set_shader_parameter("u_mouse_obj", rot_inv * mouse.world / maxf(scale, 1e-3))
	material.set_shader_parameter("u_mouse_str", mouse.strength * (1.0 - climax.explode))
	pass


## Radius of the sculpture in world units; the mesh that carries the raymarch is scaled by it.
func liquid_scale() -> float:
	return climax.liquid * (0.82 + 0.18 * reveal)



static func approach(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
