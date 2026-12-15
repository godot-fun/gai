extends RefCounted


func connected_layers_test() -> void:
	var net := JarvisOrbNeuronNet.new()
	net.build(OrbColorController.new())
	assert(net.sites.size() == OrbGrowth.NEURON_MAX)
	var degree := PackedInt32Array()
	degree.resize(net.sites.size())
	var seen: Dictionary[Vector2i, bool] = {}
	var bridges := 0
	for pair in net.pairs:
		assert(pair.x >= 0 and pair.x < pair.y and pair.y < net.sites.size())
		assert(not seen.has(pair))
		seen[pair] = true
		degree[pair.x] += 1
		degree[pair.y] += 1
		if pair.x < net.SHELL_SITES and pair.y >= net.SHELL_SITES and pair.y < OrbGrowth.NEURON_MIN:
			bridges += 1
	assert(bridges == net.HUBS)
	for i in degree.size():
		if i < OrbGrowth.NEURON_MIN:
			assert(degree[i] >= 5)
		else:
			assert(degree[i] == net.CHILD_LINKS)
	net.free()
	pass


func growth_reuses_meshes_and_retains_endpoints_test() -> void:
	var net := JarvisOrbNeuronNet.new()
	net.build(OrbColorController.new())
	var nodes := net.node_instances
	var links := net.link_instances
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MIN)
	assert(links.visible_instance_count == net.base_link_count)
	net.apply_growth(24)
	net.advance(0.5, 0.5, 0.4)
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MIN + 1)
	assert(net.corona_instances.visible_instance_count == nodes.visible_instance_count)
	net.apply_growth(99999)
	net.advance(0.5, 1.0, 0.8)
	assert(nodes.visible_instance_count > OrbGrowth.NEURON_MIN and nodes.visible_instance_count < OrbGrowth.NEURON_MAX)
	assert(links.visible_instance_count == net.base_link_count + (nodes.visible_instance_count - OrbGrowth.NEURON_MIN) * net.CHILD_LINKS)
	net.apply_growth(1)
	net.advance(4.0, 5.0, 4.0)
	assert(net.node_instances == nodes and net.link_instances == links)
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MAX)
	assert(net.corona_instances.visible_instance_count == nodes.visible_instance_count)
	assert(links.visible_instance_count == net.pairs.size())
	if DisplayServer.get_name() != "headless":
		assert(nodes.get_instance_custom_data(OrbGrowth.NEURON_MIN).b == 0.5)
		assert(nodes.get_instance_custom_data(OrbGrowth.NEURON_MAX - 1).b == 5.0)
		for i in net.pairs.size():
			var pair := net.pairs[i]
			var pose := links.get_instance_transform(i)
			assert(pose.origin.distance_to(net.sites[pair.x]) < 0.0001)
			assert((pose.origin + pose.basis.x).distance_to(net.sites[pair.y]) < 0.0001)
			var start := nodes.get_instance_custom_data(pair.y).b
			assert(links.get_instance_custom_data(i).b == start)
			assert(net.corona_instances.get_instance_custom_data(pair.y).b == start)
	net.reset_growth()
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MIN)
	assert(net.corona_instances.visible_instance_count == nodes.visible_instance_count)
	assert(links.visible_instance_count == net.base_link_count)
	net.free()
	pass


func make_stage() -> SubViewport:
	var stage := SubViewport.new()
	stage.size = Vector2i(960, 640)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var effect := JarvisControl.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await tree.process_frame
	return stage


func conduit_endpoints_and_packet_seeds_test() -> void:
	var net := JarvisOrbNeuronNet.new()
	net.build(OrbColorController.new())
	var fibers := net.conduit_instances
	assert(fibers.instance_count == net.HUBS * net.STRANDS)
	assert(net.hub_seeds.size() == net.HUBS)
	if DisplayServer.get_name() != "headless":
		for hub in net.HUBS:
			var inner := net.SHELL_SITES + hub
			# Compatibility stores instance data at half precision. The transmitted
			# phase must still be bit-identical at both sites and on every fiber.
			var transmitted := net.node_instances.get_instance_custom_data(hub).g
			assert(absf(transmitted - net.hub_seeds[hub]) <= 1.0 / 2048.0)
			assert(net.node_instances.get_instance_custom_data(inner).g == transmitted)
			for strand in net.STRANDS:
				var index := hub * net.STRANDS + strand
				var pose := fibers.get_instance_transform(index)
				var data := fibers.get_instance_custom_data(index)
				assert(data.g == transmitted and data.a == float(hub))
				assert(pose.origin.distance_to(net.sites[inner]) < 0.0001)
				assert((pose.origin + pose.basis.x).distance_to(net.sites[hub]) < 0.0001)
	net.free()
	pass


func concurrent_tool_routes_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	var net := orb.neuron_net
	control.set_visual_visible(true, false)
	var args: Dictionary[String, Variant] = {}
	for i in net.HUBS:
		control.on_tool_execution_start(1, str(i), "read", args)
	control.on_tool_execution_start(1, "0", "read", args)
	assert(net.route_load.count(1) == net.HUBS)
	control.on_tool_execution_start(2, "0", "read", args)
	orb.advance(0.5)
	assert(net.route_load.count(2) == 1 and net.route_light.count(1.0) == net.HUBS)
	control.on_message_update(2, "思考", OpenAiClient.STREAM_KIND_REASONING)
	control.on_tool_execution_end(1, "0", "read", AgentToolResult.ok("done"))
	control.on_tool_execution_end(1, "0", "read", AgentToolResult.ok("duplicate"))
	assert(net.route_load.count(1) == net.HUBS and orb.phase == OrbPhase.Phase.TOOL_EXEC)
	control.on_session_detached(1)
	orb.advance(0.5)
	assert(net.route_load.count(1) == 1 and net.route_light.count(1.0) == 1)
	assert(orb.phase == OrbPhase.Phase.TOOL_EXEC)
	control.on_tool_execution_end(2, "0", "read", AgentToolResult.ok("done"))
	assert(orb.phase == OrbPhase.Phase.REASONING and control.active_tools.is_empty())
	orb.advance(0.5)
	assert(net.route_light.count(0.0) == net.HUBS)
	control.on_tool_execution_start(2, "1", "read", args)
	control.on_tool_execution_end(2, "1", "read", AgentToolResult.ok("done"))
	orb.advance(0.016)
	assert(net.route_light.count(0.0) == net.HUBS - 1)
	control.set_visual_visible(false, false)
	assert(net.route_load.count(0) == net.HUBS and net.route_light.count(0.0) == net.HUBS)
	stage.free()
	pass


func stream_history_and_form_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	var rings := orb.rings
	control.set_visual_visible(true, false)
	control.on_message_update(1, "想".repeat(21), OpenAiClient.STREAM_KIND_REASONING)
	orb.advance(rings.SAMPLE_INTERVAL * 0.5)
	assert(rings.pending_chars == 21 and rings.sample_index == 0)
	orb.advance(rings.SAMPLE_INTERVAL * 0.6)
	assert(rings.pending_chars == 0 and rings.sample_index == 1)
	assert(is_equal_approx(rings.activity_history[1], 1.0 - exp(-1.0)))
	orb.advance(1.0)
	assert(orb.form.x > 0.99 and orb.flow_time < 0.0)
	var before := orb.flow_time
	control.on_message_update(1, "输出", OpenAiClient.STREAM_KIND_CONTENT)
	assert(before == orb.flow_time)
	orb.advance(1.0)
	assert(orb.form.y > 0.99 and orb.flow_time > before)
	assert(rings.activity_history.count(0.0) == rings.SAMPLE_COUNT - 2)
	orb.advance(100.0)
	assert(rings.activity_history.count(0.0) == rings.SAMPLE_COUNT)
	var head := rings.sample_index
	orb.advance(1.0)
	assert(rings.sample_index == head)
	orb.receive_chunk("12345")
	control.set_visual_visible(false, false)
	assert(rings.sample_index == 0 and rings.pending_chars == 0 and orb.stream_level == 0.0)
	assert(orb.form == Vector3.ZERO and orb.flow_time == 0.0)
	stage.free()
	pass


func pointer_falloff_and_bloom_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	assert(not control.is_processing_input())
	control.set_visual_visible(true, false)
	assert(control.is_processing_input() and control.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	orb.point_at(Vector2(0.4, -0.3))
	orb.advance(0.45)
	assert(orb.attention.z > 0.95 and orb.attention.x > 0.38 and orb.attention.y < -0.28)
	orb.advance(2.0)
	assert(orb.attention.length() < 0.001)
	orb.point_at(Vector2(1.2, 0.0))
	orb.advance(0.45)
	assert(orb.attention.length() < 0.001)
	var layers := control.bloom.layers
	for i in layers.size():
		assert(layers[i].render_target_update_mode == SubViewport.UPDATE_ALWAYS)
		assert(layers[i].size == Vector2i.ONE * (320 >> i))
	stage.size = Vector2i(431, 960)
	await stage.get_tree().process_frame
	assert(layers[0].size == Vector2i(216, 216))
	orb.receive_chunk("保留进度")
	control.hide()
	assert(not control.is_processing_input() and not orb.can_process())
	assert(layers[0].render_target_update_mode == SubViewport.UPDATE_DISABLED)
	control.show()
	assert(orb.stream_char_total == 4 and orb.can_process())
	assert(layers[0].render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	control.set_visual_visible(false, false)
	assert(not control.is_processing_input() and orb.attention == Vector3.ZERO)
	for layer in layers:
		assert(layer.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	stage.free()
	pass


## Dispatch real viewport events through a translated, scaled overlay. The orb
## should track a move without taking the click away from the chat underneath.
func pointer_passes_through_to_controls_test() -> void:
	var stage := await make_stage()
	stage.handle_input_locally = true
	var effect := stage.get_child(0) as JarvisControl
	var button := Button.new()
	button.toggle_mode = true
	stage.add_child(button)
	stage.move_child(button, 0)
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.position = Vector2(24, 16)
	effect.scale = Vector2(0.92, 0.92)
	effect.set_visual_visible(true, false)
	stage.notify_mouse_entered()
	await stage.get_tree().process_frame
	var aim := Vector2(0.51, -0.26)
	var local := effect.size * 0.5 + aim * OrbVisualScale.projected_shell_radius(effect.size.y)
	var screen := effect.get_global_transform_with_canvas() * local
	var move := InputEventMouseMotion.new()
	move.position = screen
	move.global_position = screen
	stage.push_input(move, true)
	assert(effect.jarvis_orb.aim.distance_to(Vector2(aim.x, -aim.y)) < 0.001)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = screen
		click.global_position = screen
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		stage.push_input(click, true)
	assert(button.button_pressed)
	stage.free()
	pass


func run_events_and_interrupted_close_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	assert(not control.visible and not orb.can_process())
	control.on_agent_start(1)
	control.set_visual_visible(true, false)
	assert(orb.phase == OrbPhase.Phase.AWAKE and orb.deployment == 1.0)
	control.on_turn_start(1)
	control.on_message_update(1, "想".repeat(3500), OpenAiClient.STREAM_KIND_REASONING)
	orb.advance(0.3)
	assert(orb.phase == OrbPhase.Phase.REASONING and orb.energy > 0.5)
	assert(orb.neuron_net.target_growth == 0.5)
	var wave_age := orb.wave.w
	control.on_message_update(1, "继续", OpenAiClient.STREAM_KIND_REASONING)
	assert(orb.wave.w == wave_age)
	control.on_message_update(1, "完成", OpenAiClient.STREAM_KIND_CONTENT)
	assert(orb.phase == OrbPhase.Phase.GENERATING)
	control.on_tool_execution_start(1, "a", "read", {} as Dictionary[String, Variant])
	orb.advance(1.0)
	assert(orb.phase == OrbPhase.Phase.TOOL_EXEC and orb.rings.focus > 0.9)
	control.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("done"))
	control.on_turn_end(1)
	assert(orb.phase == OrbPhase.Phase.TURN_COOLDOWN)
	control.set_visual_visible(false, true)
	control.orb_tween.custom_step(0.3)
	assert(orb.deployment > 0.0 and orb.deployment < 1.0 and control.modulate.a == 1.0)
	control.on_agent_start(2)
	control.set_visual_visible(true, false)
	assert(control.visible and orb.deployment == 1.0 and not control.orb_tween.is_valid())
	control.set_visual_visible(false, false)
	assert(not control.visible and not orb.can_process())
	assert(orb.phase == OrbPhase.Phase.IDLE and orb.stream_char_total == 0)
	assert(orb.neuron_net.node_instances.visible_instance_count == OrbGrowth.NEURON_MIN)
	stage.free()
	pass


func completion_brings_orbits_into_alignment_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	control.set_visual_visible(true, false)
	for terminal in [OrbPhase.Phase.SUCCESS, OrbPhase.Phase.ERROR]:
		orb.set_phase(OrbPhase.Phase.REASONING)
		orb.advance(0.1)
		orb.set_phase(terminal)
		assert(orb.wave.w == 0.0)
		assert(orb.nucleus.get_shader_parameter(&"result") == (1 if terminal == OrbPhase.Phase.SUCCESS else -1))
		orb.advance(0.7)
		assert(orb.rings.alignment == 1.0)
		for band in orb.rings.bands:
			assert(band.basis.z.normalized().is_equal_approx(Vector3.BACK))
		orb.set_phase(OrbPhase.Phase.AWAKE)
		assert(orb.nucleus.get_shader_parameter(&"result") == 0)
		orb.advance(0.7)
		assert(orb.rings.alignment == 0.0)
		assert(orb.rings.bands[1].rotation.x > 1.0)
	orb.set_phase(OrbPhase.Phase.SUCCESS, true)
	assert(orb.nucleus.get_shader_parameter(&"result") == 0)
	stage.free()
	pass


func excerpt_lanes_fit_and_reset_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var overlay := control.jarvis_orb.char_overlay
	for i in overlay.LANES.size():
		assert(overlay.can_accept_display_load())
		overlay.enqueue_sentence("这是会被截断的长句。A long sentence.".repeat(30))
		assert(not overlay.can_accept_display_load())
		overlay._process(0.55)
	assert(not overlay.can_accept_display_load())
	for caption in overlay.captions:
		var rect := caption.label.get_rect()
		assert(Rect2(Vector2.ZERO, overlay.size).encloses(rect))
		assert(not rect.has_point(overlay.size * 0.5))
		for other in overlay.captions:
			if other != caption:
				assert(not rect.intersects(other.label.get_rect()))
	control.set_visual_visible(false, false)
	assert(overlay.captions.is_empty())
	stage.free()
	pass


func portrait_and_small_window_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var overlay := control.jarvis_orb.char_overlay
	overlay.enqueue_sentence("Changing the viewport while a message is visible.")
	assert(control.camera.keep_aspect == Camera3D.KEEP_HEIGHT)
	var tree := stage.get_tree()
	for viewport_size: Vector2i in [Vector2i(420, 740), Vector2i(250, 480), Vector2i(640, 480)]:
		stage.size = viewport_size
		await tree.process_frame
		overlay._process(0.1)
		assert(control.sub_viewport.size == viewport_size)
		var portrait := viewport_size.x < viewport_size.y
		assert(control.camera.keep_aspect == (Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT))
		var label := overlay.captions[0].label
		assert(label.visible == (viewport_size.x >= overlay.MIN_SHORT_SIDE))
		if label.visible:
			assert(Rect2(Vector2.ZERO, overlay.size).encloses(label.get_rect()))
	stage.free()
	pass


## With a graphics device this also reads the actual transparent framebuffer.
## Two enlarged sample spheres leave enough pixels to exclude the MSAA silhouette.
func opaque_near_and_far_spheres_test() -> void:
	var stage := await make_stage()
	stage.transparent_bg = true
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	control.process_mode = Node.PROCESS_MODE_DISABLED
	var net := control.jarvis_orb.neuron_net
	assert(control.sub_viewport.transparent_bg)
	assert(net.node_instances.mesh is SphereMesh)
	var bodies: Array[GeometryInstance3D] = [net.get_node("Neurons"), control.jarvis_orb.get_node("Nucleus")]
	for band in control.jarvis_orb.rings.bands:
		for swarm: MultiMeshInstance3D in band.get_children():
			if swarm.multimesh.mesh is SphereMesh:
				bodies.append(swarm)
	assert(bodies.size() == 4)
	for body in bodies:
		var material := body.material_override as ShaderMaterial
		assert(not material.shader.code.contains("ALPHA"))
		assert(material.shader.code.contains("depth_draw_opaque"))
	var filament := (net.get_node("Synapses") as MultiMeshInstance3D).material_override as ShaderMaterial
	assert(not filament.shader.code.contains("depth_test_disabled"))
	if DisplayServer.get_name() != "headless":
		var sites: Array[Vector3] = [Vector3(-0.57, 0.05, 0.81), Vector3(0.57, 0.05, -0.81)]
		net.rotation = Vector3.ZERO
		net.node_instances.visible_instance_count = sites.size()
		net.corona_instances.visible_instance_count = sites.size()
		net.link_instances.visible_instance_count = 0
		net.conduit_instances.visible_instance_count = 0
		control.jarvis_orb.rings.visible = false
		for i in sites.size():
			var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.13), sites[i])
			net.node_instances.set_instance_transform(i, pose)
			net.corona_instances.set_instance_transform(i, pose)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := control.sub_viewport.get_texture().get_image()
		var final_image := stage.get_texture().get_image()
		assert(image.get_pixel(0, 0).a == 0.0 and final_image.get_pixel(0, 0).a == 0.0)
		# A link crossing at z = 0 should paint over the rear sphere only.
		net.link_instances.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.4), Vector3(-1.2, 0.027, 0.0)))
		net.link_instances.set_instance_custom_data(0, Color(0.0, 1.0, 0.0, 1.0))
		net.link_instances.visible_instance_count = 1
		await RenderingServer.frame_post_draw
		var crossed := control.sub_viewport.get_texture().get_image()
		for site in sites:
			var center := Vector2i(control.camera.unproject_position(site).round())
			var changed := 0
			for dx in range(-6, 7):
				for dy in range(-6, 7):
					var pixel := center + Vector2i(dx, dy)
					assert(image.get_pixelv(pixel).a == 1.0)
					assert(final_image.get_pixelv(pixel).a == 1.0)
					if image.get_pixelv(pixel) != crossed.get_pixelv(pixel):
						changed += 1
			assert(changed == 0 if site.z > 0 else changed > 0)
	stage.free()
	pass
