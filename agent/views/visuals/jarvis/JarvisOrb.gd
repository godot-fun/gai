class_name JarvisOrb
extends Node3D

## One clock runs the rotating lattice, the gyroscopes and the pulse across their surfaces.
@onready var neuron_net := JarvisOrbNeuronNet.new()
@onready var rings := JarvisOrbRings3D.new()
@onready var char_overlay := JarvisOrbCharOverlay.new()
var palette := OrbColorController.new()
var phase := OrbPhase.Phase.IDLE
var stream_char_total := 0
var elapsed := 0.0
var signal_time := 0.0
var energy := 0.0
var deployment := 0.0
var wave := Vector4(0.0, 1.0, 0.0, 2.0)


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
	core.material_override = palette.make_material(preload("jarvis_core.gdshader"))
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
	energy = lerpf(energy, OrbPhase.intensity(phase), 1.0 - exp(-4.5 * delta))
	signal_time += delta * (0.55 + energy * 1.3)
	neuron_net.advance(delta, elapsed, signal_time)
	rings.advance(delta, elapsed, signal_time, phase)
	palette.sync_palette(phase, delta)
	palette.animate(Vector3(elapsed, signal_time, energy), wave)
	char_overlay.display_color = palette.display_color
	pass


func set_deployment(value: float) -> void:
	deployment = value
	for material in palette.materials:
		material.set_shader_parameter(&"deployment", deployment)
	char_overlay.modulate.a = smoothstep(0.8, 1.0, value)
	pass


func set_phase(new_phase: OrbPhase.Phase) -> void:
	if phase == new_phase:
		return
	phase = new_phase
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
	neuron_net.reset_growth()
	char_overlay.reset()
	set_phase(OrbPhase.Phase.IDLE)
	palette.sync_palette(phase, 0.0, true)
	rings.focus = 0.0
	rings.alignment = 0.0
	advance(0.0)
	pass
