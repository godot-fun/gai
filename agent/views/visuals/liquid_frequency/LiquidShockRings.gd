class_name LiquidShockRings
extends Node3D

## Pool of eight expanding energy rings, ported from the reference's `ShockRings`. A ring fires on a
## strong beat or on the burst; the big ones face the camera like a lens shockwave, the small ones
## lie flat and tumble so the same event never looks twice the same.

const POOL_SIZE := 8
const SMALL_BASE := 2.4
const BIG_BASE := 7.5
const RING_COLOR := Vector3(0.82, 0.9, 1.0)

class RingState extends RefCounted:
	var age: float = 99.0
	var duration: float = 1.0
	var strength: float = 0.0
	var big: bool = false
	var base: float = SMALL_BASE


var states: Array[RingState] = []
var meshes: Array[MeshInstance3D] = []
var materials: Array[ShaderMaterial] = []
var next_index: int = 0
var rng := RandomNumberGenerator.new()


func build() -> void:
	rng.seed = 4242
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	for index in POOL_SIZE:
		var state := RingState.new()
		states.append(state)
		var material := ShaderMaterial.new()
		material.shader = preload("res://agent/views/visuals/liquid_frequency/LiquidShockRing.gdshader")
		material.render_priority = 4
		material.set_shader_parameter("u_color", RING_COLOR)
		materials.append(material)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "ShockRing%d" % index
		mesh_instance.mesh = quad
		mesh_instance.material_override = material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_instance.visible = false
		add_child(mesh_instance)
		meshes.append(mesh_instance)
	pass


func advance(delta: float, engine: LiquidFrequencyEngine, camera: Camera3D) -> void:
	var dt := minf(delta, 0.05)
	var reveal := engine.reveal
	var camera_basis := Basis.IDENTITY
	if camera != null:
		camera_basis = camera.global_transform.basis
	for event: LiquidFrequencyEngine.RingEvent in engine.ring_events:
		var index := next_index
		next_index = (index + 1) % POOL_SIZE
		var state := states[index]
		state.age = 0.0
		state.big = event.big
		state.strength = minf(1.8, event.strength) * reveal
		state.duration = 1.7 if event.big else 0.95 + event.strength * 0.25
		state.base = BIG_BASE if event.big else SMALL_BASE + event.strength * 1.6
		var mesh_instance := meshes[index]
		if event.big:
			mesh_instance.transform.basis = camera_basis
		else:
			var tilt := -PI * 0.5 + (rng.randf() - 0.5) * 0.9
			var yaw := rng.randf() * TAU
			var roll := (rng.randf() - 0.5) * 0.6
			mesh_instance.transform.basis = Basis.from_euler(Vector3(tilt, yaw, roll), EULER_ORDER_YXZ)
	engine.ring_events.clear()

	for index in POOL_SIZE:
		var state := states[index]
		var mesh_instance := meshes[index]
		state.age += dt
		var progress := state.age / maxf(state.duration, 0.001)
		mesh_instance.visible = progress < 1.0
		if not mesh_instance.visible:
			continue
		mesh_instance.scale = Vector3.ONE * state.base
		engine.apply_uniforms(materials[index])
		apply_state(materials[index], progress, state.strength)
	pass


## Pushes one ring's progress and strength; [method LiquidFrequency.prewarm] uses it to build the
## shock-ring pipelines with real values.
func apply_state(material: ShaderMaterial, progress: float, strength: float) -> void:
	material.set_shader_parameter("u_prog", progress)
	material.set_shader_parameter("u_str", strength)
	pass
