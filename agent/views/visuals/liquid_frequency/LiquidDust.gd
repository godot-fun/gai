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
	material.set_shader_parameter("u_phase", engine.dust_phase)
	material.set_shader_parameter("u_trail", 0.018 + engine.treble * 0.05 + c.explode * 0.05)
	material.set_shader_parameter("u_explode", c.explode * (1.0 - c.gather * 0.85))
	material.set_shader_parameter("u_sing", engine.mode_w[LiquidFrequencyEngine.MODE_SINGULARITY])
	material.set_shader_parameter("u_collapse", c.collapse)
	var shatter := engine.mode_w[LiquidFrequencyEngine.MODE_SHATTERED_REALITY]
	# The reference adds its dust; here each trail is drawn over the chat with its own strength as
	# alpha, so the idle floor is higher than the reference's 0.22 to keep the streaks readable.
	var intensity := (0.6 + engine.treble * 1.8 + engine.energy * 0.5 + c.explode * 1.0 + c.flash) * engine.reveal * (1.0 - shatter * 0.5)
	# A light interface cannot be brightened by a white trail, so the dust keeps a lower profile there.
	material.set_shader_parameter("u_intensity", intensity * engine.chrome_gain * engine.chrome_gain)
	pass
