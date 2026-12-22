class_name LiquidDust
extends Node3D

## Silver dust streams, ported from the reference's `fx.ts`. Every particle's orbit is analytic, so
## the only CPU work is the phase integration the effect already does per frame; the trails are
## built entirely in the vertex shader of one MultiMesh.

var material: ShaderMaterial
var multimesh: MultiMesh
var instance_node: MultiMeshInstance3D


func build(dust_total: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 991

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	# Sample more points along the curved path at the higher tiers.
	quad.subdivide_width = 4 if dust_total >= LiquidFrequencyQuality.HIGH_DUST else (2 if dust_total >= 6000 else 1)

	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = dust_total
	for index in dust_total:
		multimesh.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		multimesh.set_instance_transform(index, Transform3D.IDENTITY)

	material = ShaderMaterial.new()
	material.shader = preload("res://agent/views/visuals/liquid_frequency/LiquidDust.gdshader")
	# Draw order inside the transparent pass follows the reference: liquid, shards, orbit rings,
	# dust, shock rings.
	material.render_priority = 3
	# Preserve the filament when the tier samples it with fewer trails.
	material.set_shader_parameter("u_width", 0.009 * clampf(float(LiquidFrequencyQuality.HIGH_DUST) / dust_total, 1.0, 2.0))

	instance_node = MultiMeshInstance3D.new()
	instance_node.name = "DustInstances"
	instance_node.multimesh = multimesh
	instance_node.material_override = material
	instance_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance_node.custom_aabb = AABB(Vector3(-16.0, -16.0, -16.0), Vector3(32.0, 32.0, 32.0))
	instance_node.extra_cull_margin = 12.0
	add_child(instance_node)
	pass


func advance(engine: LiquidFrequencyEngine) -> void:
	if material == null:
		return
	engine.apply_uniforms(material)
	var c := engine.climax
	var shatter := engine.mode_w[LiquidFrequencyEngine.MODE_SHATTERED_REALITY]
	material.set_shader_parameter("u_phase", engine.dust_phase)
	material.set_shader_parameter("u_trail", 0.025 + engine.treble * 0.029 + shatter * 0.04 + c.explode * 0.058)
	material.set_shader_parameter("u_explode", c.explode)
	# Start the spiral facing the viewer, then leave it in world space.
	if engine.burst > 0.0 and engine.mouse.ray_o.length_squared() > 0.001:
		material.set_shader_parameter("u_launch", Basis.looking_at(-engine.mouse.ray_o.normalized(), Vector3.UP))
	material.set_shader_parameter("u_gather_rate", 1.0 / maxf(c.gather_seconds, 0.001))
	material.set_shader_parameter("u_burst_age", maxf(c.elapsed - c.pre, 0.0))
	material.set_shader_parameter("u_gather", c.gather)
	material.set_shader_parameter("u_collapse", c.collapse)
	# The reference adds its dust; here each trail is drawn over the chat with its own strength as
	# alpha, so the idle floor is higher than the reference's 0.22 to keep the streaks readable.
	var intensity := (0.97 + engine.treble * 1.0 + engine.energy * 0.28 + c.explode * 0.67 - c.flash * 0.58) * engine.reveal * (1.0 - shatter * 0.18)
	# A light interface cannot be brightened by a white trail, so the dust keeps a lower profile there.
	material.set_shader_parameter("u_light_theme", engine.chrome_gain < 1.0)
	material.set_shader_parameter("u_intensity", intensity * engine.chrome_gain)
	pass
