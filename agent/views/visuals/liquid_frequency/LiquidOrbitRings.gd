class_name LiquidOrbitRings
extends Node3D

## Chrome gimbal rings of the SINGULARITY mode, ported from the reference's `OrbitRings`. Four tori
## on independent tilts and spins; each carries a pulse of light running around the tube, and the
## whole rig scales with the mode weight, so the rings grow out of nothing as the mode fades in.

const ORBITS: Array[Dictionary] = [
	{"radius": 1.32, "tube": 0.026, "tilt": Vector2(0.32, -0.18), "speed": Vector2(0.06, 0.025), "run": 0.35},
	{"radius": 1.72, "tube": 0.016, "tilt": Vector2(0.4, 1.1), "speed": Vector2(-0.22, 0.27), "run": -0.25},
	{"radius": 1.98, "tube": 0.018, "tilt": Vector2(1.45, -0.5), "speed": Vector2(0.16, -0.1), "run": 0.2},
	{"radius": 2.24, "tube": 0.011, "tilt": Vector2(0.23, -0.24), "speed": Vector2(0.06, 0.05), "run": 0.12},
]

var meshes: Array[MeshInstance3D] = []
var materials: Array[ShaderMaterial] = []
var spin := PackedVector2Array()


func build() -> void:
	for index in ORBITS.size():
		var orbit: Dictionary = ORBITS[index]
		var torus := TorusMesh.new()
		torus.inner_radius = float(orbit["radius"]) - float(orbit["tube"])
		torus.outer_radius = float(orbit["radius"]) + float(orbit["tube"])
		torus.rings = 240
		torus.ring_segments = 14
		var material := ShaderMaterial.new()
		material.shader = preload("res://agent/views/visuals/liquid_frequency/LiquidOrbitRing.gdshader")
		material.render_priority = 2
		material.set_shader_parameter("u_speed", float(orbit["run"]))
		materials.append(material)
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "OrbitRing%d" % index
		mesh_instance.mesh = torus
		mesh_instance.material_override = material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh_instance)
		meshes.append(mesh_instance)
		spin.append(Vector2.ZERO)
	visible = false
	pass


func advance(delta: float, engine: LiquidFrequencyEngine) -> void:
	var weight := engine.mode_w[LiquidFrequencyEngine.MODE_SINGULARITY]
	visible = weight > 0.01
	if not visible:
		return
	var dt := minf(delta, 0.05)
	var c := engine.climax
	var blast := c.explode * (1.0 - c.gather)
	var rig_scale := pow(weight, 0.6) * (1.0 - 0.78 * c.collapse) * (1.0 + blast * 1.3 + engine.kick * 0.04)
	scale = Vector3.ONE * maxf(rig_scale, 0.001)
	var speed := 0.6 + engine.energy * 1.8 + c.charge * 3.0 + blast * 2.0
	for index in meshes.size():
		var orbit: Dictionary = ORBITS[index]
		var speeds: Vector2 = orbit["speed"]
		spin[index] = Vector2(spin[index].x + dt * speeds.x * speed, spin[index].y + dt * speeds.y * speed)
		var tilt: Vector2 = orbit["tilt"]
		meshes[index].transform.basis = Basis.from_euler(Vector3(
			tilt.x + spin[index].x,
			spin[index].y * 2.0,
			tilt.y + spin[index].y), EULER_ORDER_XYZ)
		engine.apply_uniforms(materials[index])
		apply_state(materials[index], 0.3 + engine.energy * 1.2 + engine.kick * 1.5 + c.charge * 2.0)
	pass


## Pushes one ring's running pulse; [method LiquidFrequency.prewarm] uses it to build the
## orbit-ring pipelines with real values.
func apply_state(material: ShaderMaterial, glow: float = 1.0) -> void:
	material.set_shader_parameter("u_glow", glow)
	pass
