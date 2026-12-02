static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SNOW_BUS)
	assert(effect is SnowBus)
	effect.free()
	pass


func canvas_uses_the_thaw_shader_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SnowBus.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.canvas != null)
	assert(effect.layer != null)
	assert(effect.layer.host == effect)
	assert(effect.shader_material.shader == SnowBus.SKY_SHADER)
	# The buffer is opaque and the whole scene is drawn once, so the dark ground is never fully opaque.
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), SnowBus.BUFFER_OPACITY))
	assert(effect.display.texture == effect.composite_viewport.get_texture())
	assert(is_equal_approx(effect.display.modulate.a, SnowBus.OVERLAY_OPACITY))
	assert(effect.canvas.get_parent() == effect.composite_viewport)
	assert(effect.layer.get_parent() == effect.composite_viewport)
	assert(effect.composite_viewport.size == Vector2i(1280, 800))
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.set_visual_visible(false, false)
	assert(effect.composite_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("unit_scale"), effect.size.y / SnowBus.SOURCE_HEIGHT))
	# Ambient drift warms the world slowly on its own, so the first frames stay near frozen.
	assert(effect.shader_material.get_shader_parameter("progress") < 0.1)
	effect.free()
	pass


func agent_start_starts_frozen_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SnowBus.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 500.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.target_progress = 0.8
	effect.progress = 0.8
	effect.on_agent_start(1)
	assert(effect.elapsed == 0.0)
	assert(effect.progress == 0.0)
	assert(effect.target_progress == 0.0)
	assert(effect.trees.size() > 10)
	assert(effect.particles.size() == SnowBus.PARTICLE_COUNT)
	for tree_spec: SnowBus.Pine in effect.trees:
		assert(tree_spec.x >= 0.0 and tree_spec.x <= 1.0)
		assert(tree_spec.height >= 30.0 and tree_spec.height <= 70.0)
	for particle: SnowBus.Particle in effect.particles:
		assert(particle.position.x >= 0.0 and particle.position.x <= 1.0)
		assert(particle.position.y >= 0.0 and particle.position.y <= 1.0)
	effect.free()
	pass


func activity_thaws_the_world_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SnowBus.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 500.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	assert(effect.target_progress >= 0.10)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_progress > 0.10)
	var warmed := effect.target_progress
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_progress > warmed)
	effect.on_message_complete(1, null)
	assert(effect.target_progress == 1.0)
	# A failed tool cools the world again, but never below frozen.
	effect.target_progress = 0.5
	effect.on_tool_execution_end(1, "call-2", "shell", failing_result())
	assert(effect.target_progress < 0.5)
	assert(effect.target_progress >= 0.0)
	effect.free()
	pass


func warmth_moves_the_particles_the_other_way_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := SnowBus.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 500.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.progress = 0.0
	var start := effect.particles[0].position.y
	effect.step_particles(0.5)
	var falling := effect.particles[0].position.y
	effect.progress = 1.0
	effect.step_particles(0.5)
	var rising := effect.particles[0].position.y
	assert(falling != start)
	assert((falling - start) * (rising - falling) <= 0.0)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_snow_bus\""))
	pass


static func failing_result() -> AgentToolResult:
	var result := AgentToolResult.new()
	result.is_error = true
	return result
