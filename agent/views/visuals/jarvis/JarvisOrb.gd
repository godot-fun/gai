class_name JarvisOrb
extends Node3D

## One clock runs the rotating lattice, the gyroscopes and the pulse across their surfaces.
@onready var neuron_net := JarvisOrbNeuronNet.new()
@onready var rings := JarvisOrbRings3D.new()
@onready var char_overlay := JarvisOrbCharOverlay.new()
var palette := OrbColorController.new()
var nucleus: ShaderMaterial
var phase := OrbPhase.Phase.IDLE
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


func _ready() -> void:
	add_child(neuron_net)
	neuron_net.build(palette)
	add_child(rings)
	rings.build(palette)
	add_child(char_overlay)
	build_core()
	set_deployment(0.0)
	reset_growth()
	pass


func build_core() -> void:
	var core := MeshInstance3D.new()
	core.name = "Nucleus"
	var sphere := SphereMesh.new()
	sphere.radius = OrbVisualScale.CORE_RADIUS
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 64
	sphere.rings = 32
	core.mesh = sphere
	nucleus = palette.make_material(preload("jarvis_core.gdshader"))
	core.material_override = nucleus
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var radiance := MeshInstance3D.new()
	radiance.name = "Radiance"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.8
	radiance.mesh = quad
	radiance.material_override = palette.make_material(preload("jarvis_radiance.gdshader"), -12)
	radiance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(radiance)
	pass


func _process(delta: float) -> void:
	advance(delta)
	pass


func advance(delta: float) -> void:
	elapsed += delta
	wave.w += delta
	pointer_age += delta
	var look := (1.0 - smoothstep(0.78, 1.08, aim.length())) * (1.0 - smoothstep(0.55, 2.0, pointer_age))
	attention = attention.lerp(Vector3(aim.x * look, aim.y * look, look), 1.0 - exp(-9.0 * delta))
	stream_level *= exp(-3.6 * delta)
	form = form.lerp(OrbPhase.form(phase), 1.0 - exp(-5.2 * delta))
	energy = lerpf(energy, OrbPhase.intensity(phase), 1.0 - exp(-4.5 * delta))
	signal_time += delta * (0.55 + energy * 1.1 + stream_level * 0.38)
	# Integrate the direction as well as the speed so changing phase never
	# teleports a packet halfway down its path.
	flow_time += delta * (0.26 - 0.99 * form.x + 0.55 * form.y + 0.86 * form.z) * (1.0 + stream_level * 0.34)
	neuron_net.advance(delta, elapsed, signal_time)
	neuron_net.rotation += Vector3(-attention.y, attention.x, 0.0) * 0.16
	rings.advance(delta, elapsed, signal_time, phase, form, deployment)
	palette.sync_palette(phase, delta)
	var shape := Vector4(form.x, form.y, form.z, rings.alignment)
	var activity := Vector4(attention.x, attention.y, attention.z, stream_level)
	palette.animate(Vector4(elapsed, signal_time, energy, flow_time), wave, shape, activity)
	char_overlay.display_color = palette.display_color
	pass


func point_at(normalized_position: Vector2) -> void:
	aim = normalized_position
	pointer_age = 0.0
	pass


func set_deployment(value: float) -> void:
	deployment = value
	for material in palette.materials:
		material.set_shader_parameter(&"deployment", deployment)
	char_overlay.modulate.a = smoothstep(0.8, 1.0, value)
	pass


func set_phase(new_phase: OrbPhase.Phase, stopped: bool = false) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	var result := 0
	if OrbPhase.is_terminal(phase) and not stopped:
		result = -1 if phase == OrbPhase.Phase.ERROR else 1
	nucleus.set_shader_parameter(&"result", result)
	if phase != OrbPhase.Phase.IDLE:
		pulse(OrbPhase.is_terminal(phase))
	pass


## Don't restart a wave for every streaming token. Let it travel to the far side first.
func pulse(force: bool = false) -> void:
	if not force and wave.w < 0.55:
		return
	var axis := Vector3(sin(elapsed * 2.3), cos(elapsed * 1.3), 0.45).normalized()
	wave = Vector4(axis.x, axis.y, axis.z, 0.0)
	pass


## Growth tracks the incoming stream, including long sentences still awaiting punctuation.
func receive_chunk(text: String) -> void:
	stream_char_total += text.length()
	rings.pending_chars += text.length()
	stream_level = 1.0 - (1.0 - stream_level) * exp(-float(text.length()) / 38.0)
	neuron_net.apply_growth(stream_char_total)
	if wave.w > 1.15:
		pulse()
	pass


func reset_growth() -> void:
	stream_char_total = 0
	elapsed = 0.0
	signal_time = 0.0
	wave.w = 2.0
	energy = 0.0
	form = Vector3.ZERO
	flow_time = 0.0
	stream_level = 0.0
	aim = Vector2.ZERO
	attention = Vector3.ZERO
	pointer_age = 3.0
	neuron_net.reset_growth()
	char_overlay.reset()
	set_phase(OrbPhase.Phase.IDLE)
	palette.sync_palette(phase, 0.0, true)
	rings.reset()
	advance(0.0)
	pass
