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
		orb.advance(0.7)
		assert(orb.rings.alignment == 1.0)
		for band in orb.rings.bands:
			assert(band.basis.z.normalized().is_equal_approx(Vector3.BACK))
		orb.set_phase(OrbPhase.Phase.AWAKE)
		orb.advance(0.7)
		assert(orb.rings.alignment == 0.0)
		assert(orb.rings.bands[1].rotation.x > 1.0)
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
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	control.process_mode = Node.PROCESS_MODE_DISABLED
	var net := control.jarvis_orb.neuron_net
	assert(control.sub_viewport.transparent_bg)
	assert(net.node_instances.mesh is SphereMesh)
	var material := (net.get_node("Neurons") as MultiMeshInstance3D).material_override as ShaderMaterial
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
		for i in sites.size():
			var pose := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.13), sites[i])
			net.node_instances.set_instance_transform(i, pose)
			net.corona_instances.set_instance_transform(i, pose)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := control.sub_viewport.get_texture().get_image()
		assert(image.get_pixel(0, 0).a == 0.0)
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
					if image.get_pixelv(pixel) != crossed.get_pixelv(pixel):
						changed += 1
			assert(changed == 0 if site.z > 0 else changed > 0)
	stage.free()
	pass
