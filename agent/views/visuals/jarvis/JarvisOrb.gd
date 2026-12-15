class_name JarvisOrb
extends Node3D

## The reactor, living lattice and three tracks share one physical clock.
## Event timing is independent of the entrance and exit choreography.
@onready var neuron_net := JarvisOrbNeuronNet.new()
@onready var rings := JarvisOrbRings3D.new()
@onready var reactor := JarvisNucleus.new()

var palette := OrbColorController.new()
var phase := OrbPhase.Phase.IDLE
var phase_age := 0.0
var seal := OrbPhase.Phase.IDLE
var stream_char_total := 0
var elapsed := 0.0
var signal_time := 0.0
var energy := 0.0
var deployment := 0.0
var wave := Vector4(0.0, 1.0, 0.0, 2.0)
var form := Vector3.ZERO
var flow_time := 0.0
var stream_level := 0.0
var aim := Vector2.ZERO
var attention := Vector3.ZERO
var pointer_age := 3.0
var quiet_time := 0.0
var spin := 0.13
var lock_angle := 0.0
var breath := 0.0
var breath_phase := 0.0
var waiting := 0.0
var depth := 0.0
var radius := OrbVisualScale.CORE_RADIUS
var aperture := 0.52
var last_flash := 0.0


func _ready() -> void:
	palette.set_deployment(deployment)
	add_child(neuron_net)
	neuron_net.build(palette)
	add_child(rings)
	rings.build(palette)
	add_child(reactor)
	reactor.build(palette)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.8
	JarvisGeometry.surface(self, "Radiance", quad, palette.make_material(preload("jarvis_radiance.gdshader"), -12))
	set_deployment(0.0)
	reset_growth()
	pass


func set_detail(short_side: float) -> void:
	var detail := OrbVisualScale.detail(short_side)
	palette.set_detail(detail)
	neuron_net.set_detail(short_side)
	rings.set_detail(short_side)
	reactor.set_detail(short_side)
	pass


func advance(delta: float) -> void:
	elapsed += delta
	phase_age += delta
	wave.w += delta
	pointer_age += delta
	quiet_time += delta
	var look := (1.0 - smoothstep(0.78, 1.08, aim.length())) * (1.0 - smoothstep(0.55, 2.0, pointer_age))
	attention = attention.lerp(Vector3(aim.x * look, aim.y * look, look), 1.0 - exp(-9.0 * delta))
	stream_level *= exp(-3.6 * delta)
	var idle := smoothstep(1.5, 4.1, quiet_time) if not OrbPhase.is_terminal(phase) else 0.0
	waiting = lerpf(waiting, idle, 1.0 - exp(-4.8 * delta))
	var deep := smoothstep(1.8, 4.8, phase_age) if phase == OrbPhase.Phase.REASONING else 0.0
	depth = lerpf(depth, deep, 1.0 - exp(-3.1 * delta))
	form = form.lerp(OrbPhase.form(phase), 1.0 - exp(-5.2 * delta))
	energy = lerpf(energy, OrbPhase.intensity(phase) * (1.0 - 0.67 * waiting), 1.0 - exp(-4.5 * delta))
	var focus := 1.0 - 0.56 * depth * exp(-55.0 * pow(sin(signal_time * 0.56), 2.0))
	var drive := (0.37 + energy * 1.02 + stream_level * 0.47) * focus * (1.0 - rings.alignment)
	signal_time += delta * drive
	spin += delta * (0.12 + 0.15 * form.x - 0.28 * form.y - 0.04 * form.z) * drive * (1.0 - rings.alignment)
	flow_time += delta * (0.22 - 1.06 * form.x + 0.66 * form.y + 0.58 * form.z) * (1.0 + stream_level * 0.48)
	breath = 0.73 * sin(1.66 * elapsed + 0.48 * sin(0.67 * elapsed)) + 0.27 * sin(3.1 * elapsed)
	breath_phase = 1.07 * elapsed + 0.36 * sin(0.51 * elapsed)
	var traffic := neuron_net.traffic
	traffic.advance(delta, deployment, neuron_net.image)
	rings.advance(delta, self)
	if rings.alignment == 0.0 and not OrbPhase.is_terminal(phase):
		seal = OrbPhase.Phase.IDLE
	neuron_net.advance(delta, self)
	if traffic.last_arrival >= 0:
		var axis := neuron_net.field.sites[traffic.last_arrival].normalized()
		wave = Vector4(axis.x, axis.y, axis.z, 0.0)
	last_flash = traffic.flash
	advance_optics(delta)
	reactor.advance(delta, self)
	palette.sync_palette(phase, delta)
	var shape := Vector4(form.x, form.y, form.z, rings.alignment)
	var activity := Vector4(attention.x, attention.y, attention.z, stream_level)
	var outcome := 1.0 if seal == OrbPhase.Phase.SUCCESS else (-1.0 if seal == OrbPhase.Phase.ERROR else 0.0)
	var behavior := Vector4(depth, waiting, outcome, phase_age)
	var optics := Vector4(radius, aperture, last_flash, breath_phase)
	palette.animate(Vector4(elapsed, signal_time, energy, flow_time), wave, shape, activity, behavior, optics)
	pass


## The resting motion travels from the eye to the rails. Match rest_lift()
## in the shared shader. No packets or activity events are generated.
func rest_lift(distance: float) -> float:
	var lift := 0.5 - 0.5 * cos(breath_phase - 1.47 * distance)
	return lift * lift * waiting * (1.0 - attention.z) * (1.0 - rings.alignment)


func advance_optics(delta: float) -> void:
	var terminal := rings.alignment
	var flash := exp(-6.3 * wave.w)
	var kick := sin(10.6 * phase_age) * exp(-4.6 * phase_age)
	var awake := 1.0 - form.x - form.y - form.z
	var lift := rest_lift(0.0)
	var aperture_goal := 0.72 - 0.34 * form.x + 0.054 * form.y + 0.058 * form.z
	aperture_goal += 0.071 * breath - 0.15 * attention.z + 0.21 * absf(last_flash) + 0.14 * kick
	aperture_goal += 0.084 * sin(signal_time * 4.17) * energy - 0.21 * waiting + 0.265 * lift
	aperture = lerpf(aperture, clampf(lerpf(aperture_goal, 0.87, terminal), 0.1, 0.96), 1.0 - exp(-10.0 * delta))
	var compact := 1.0 - palette.detail
	var target := 0.406 + 0.019 * awake - 0.011 * form.y + 0.009 * form.z - 0.038 * waiting + 0.041 * lift
	var ordered := 0.437 if seal == OrbPhase.Phase.SUCCESS else 0.341
	target = lerpf(target, ordered, terminal) + 0.009 * breath + 0.012 * flash + 0.039 * compact
	var opening := smoothstep(0.022, 0.346, deployment)
	target *= opening * (1.0 + 0.105 * sin(opening * PI) + 0.024 * absf(last_flash))
	radius = maxf(0.0001, target)
	pass


func point_at(normalized_position: Vector2) -> void:
	aim = normalized_position
	pointer_age = 0.0
	pass


func set_deployment(value: float) -> void:
	deployment = clampf(value, 0.0, 1.0)
	palette.set_deployment(deployment)
	visible = deployment > 0.0
	pass


func set_phase(new_phase: OrbPhase.Phase) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	phase_age = 0.0
	quiet_time = 0.0
	if OrbPhase.is_terminal(phase):
		seal = phase
		lock_angle = snappedf(spin, TAU / 6.0)
	if phase == OrbPhase.Phase.AWAKE:
		neuron_net.traffic.send_input()
	if phase != OrbPhase.Phase.IDLE:
		pulse(OrbPhase.is_terminal(phase))
	pass


## Pace the large waves independently from individual packets on the fibers.
func pulse(force: bool = false) -> void:
	if not force and wave.w < 0.65:
		return
	var axis := Vector3(sin(elapsed * 2.3), cos(elapsed * 1.3), 0.45).normalized()
	wave = Vector4(axis.x, axis.y, axis.z, 0.0)
	pass


func receive_chunk(text: String, reasoning: bool = false) -> void:
	var count := text.length()
	if count == 0:
		return
	quiet_time = 0.0
	stream_char_total += count
	rings.pending_chars += count
	stream_level = 1.0 - (1.0 - stream_level) * exp(-count / 38.0)
	neuron_net.apply_growth(stream_char_total)
	neuron_net.traffic.feed(count, reasoning)
	if wave.w > 1.45:
		pulse()
	pass


func reset_growth() -> void:
	stream_char_total = 0
	phase = OrbPhase.Phase.IDLE
	seal = OrbPhase.Phase.IDLE
	phase_age = 0.0
	elapsed = 0.0
	signal_time = 0.0
	wave = Vector4(0.0, 1.0, 0.0, 2.0)
	energy = 0.0
	form = Vector3.ZERO
	flow_time = 0.0
	stream_level = 0.0
	aim = Vector2.ZERO
	attention = Vector3.ZERO
	pointer_age = 3.0
	quiet_time = 0.0
	spin = 0.13
	lock_angle = 0.0
	waiting = 0.0
	depth = 0.0
	aperture = 0.52
	reactor.aim = Vector2.ZERO
	neuron_net.reset_growth()
	palette.sync_palette(phase, 0.0, true)
	rings.reset()
	advance(0.0)
	pass
