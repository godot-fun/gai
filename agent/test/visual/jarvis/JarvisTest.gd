extends RefCounted


func make_stage(size: Vector2i = Vector2i(960, 640)) -> SubViewport:
	var stage := SubViewport.new()
	stage.size = size
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var effect := JarvisControl.new()
	stage.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	await tree.process_frame
	return stage


## A packet, the hub's solid body, its shell and five coiled fibers all look
## up the same physical site. The graph must reach every fork exactly once.
func connected_layers_test() -> void:
	var net := JarvisOrbNeuronNet.new()
	net.build(OrbColorController.new())
	assert(net.field.sites.size() == OrbGrowth.ANCHORS)
	assert(net.image.get_size() == Vector2i(OrbGrowth.ANCHORS, net.ROUTE_ROWS + net.BUD_ROWS))
	assert(net.image.get_format() == Image.FORMAT_RGBAF)
	assert(net.conduit_instances.instance_count == net.HUBS * net.STRANDS)
	assert(net.fins.instance_count == net.HUBS)
	assert(net.branch_instances.instance_count == OrbGrowth.ANCHORS)
	assert(net.packet_instances.instance_count == net.HUBS * 2)
	assert(net.node_instances.instance_count == OrbGrowth.NEURON_MAX)
	for batch: MultiMeshInstance3D in net.get_children():
		var material := batch.material_override as ShaderMaterial
		assert(material.get_shader_parameter(&"lattice") == net.atlas)
		assert(not material.shader.code.contains("depth_test_disabled"))
	if DisplayServer.get_name() != "headless":
		var reachable := PackedByteArray()
		reachable.resize(OrbGrowth.ANCHORS)
		for i in net.HUBS:
			reachable[i] = 1
			for j in net.STRANDS:
				var lane := net.conduit_instances.get_instance_custom_data(j * net.HUBS + i)
				assert(lane.r == i and lane.g == i and lane.b == j)
		for i in net.HUBS * net.BRANCHES:
			var fork := net.branch_instances.get_instance_custom_data(i)
			assert(reachable[int(fork.r)] == 1 and reachable[int(fork.g)] == 0)
			assert(int(fork.r) % net.HUBS == int(fork.g) % net.HUBS)
			reachable[int(fork.g)] = 1
		assert(reachable.count(1) == OrbGrowth.ANCHORS)
	net.free()
	pass


func growth_reuses_meshes_and_retains_endpoints_test() -> void:
	var stage := await make_stage(Vector2i(1600, 1040))
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	var net := orb.neuron_net
	var nodes := net.node_instances
	var links := net.link_instances
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MIN)
	orb.receive_chunk("a".repeat(24))
	orb.advance(0.5)
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MIN + 1)
	orb.receive_chunk("x".repeat(9999))
	orb.advance(0.5)
	assert(nodes.visible_instance_count > OrbGrowth.NEURON_MIN and nodes.visible_instance_count < OrbGrowth.NEURON_MAX)
	assert(links.visible_instance_count == (nodes.visible_instance_count - OrbGrowth.ANCHORS) * net.CHILD_LINKS)
	orb.advance(4.0)
	assert(net.node_instances == nodes and net.link_instances == links)
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MAX)
	assert(links.visible_instance_count == links.instance_count)
	if DisplayServer.get_name() != "headless":
		for i in net.data.size():
			var site := nodes.get_instance_custom_data(OrbGrowth.ANCHORS + i)
			assert(site.r != site.g and site.r < OrbGrowth.ANCHORS and site.g < OrbGrowth.ANCHORS)
			for j in net.CHILD_LINKS:
				assert(site == links.get_instance_custom_data(net.CHILD_LINKS * i + j))
		assert(net.read_bud(OrbGrowth.NEURON_MIN - OrbGrowth.ANCHORS).a == 0.5)
	control.set_visual_visible(false, false)
	assert(nodes.visible_instance_count == OrbGrowth.NEURON_MIN)
	stage.free()
	pass


## The smallest layouts sprout real branch tips before the denser layer
## is affordable. A birth must never reveal a link with no visible endpoint.
func compact_growth_and_birth_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	var net := orb.neuron_net
	for side: int in [215, 320, 420, 520, 600, 640, 810]:
		orb.set_detail(side)
		orb.reset_growth()
		var initial := net.node_instances.visible_instance_count
		assert(initial >= 2 * OrbGrowth.HUBS and initial < net.capacity)
		orb.receive_chunk("光".repeat(7000))
		orb.advance(1.6)
		var half := net.node_instances.visible_instance_count
		assert(initial < half and half < net.capacity)
		for i in range(initial, half):
			if i < OrbGrowth.ANCHORS:
				assert(is_equal_approx(net.image.get_pixel(i, 1).a, 1.6))
			else:
				assert(is_equal_approx(net.read_bud(i - OrbGrowth.ANCHORS).a, 1.6))
		orb.advance(2.5)
		assert(net.node_instances.visible_instance_count == net.capacity)
		assert(net.link_instances.visible_instance_count == maxi(0, net.capacity - OrbGrowth.ANCHORS) * net.CHILD_LINKS)
		orb.reset_growth()
		assert(net.node_instances.visible_instance_count == initial)
		assert(net.image.get_pixel(OrbGrowth.HUBS * 2, 1).a == 0.0)
		assert(net.read_bud(0).a == 0.0)
	stage.free()
	pass


func concurrent_tool_routes_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	var traffic := orb.neuron_net.traffic
	control.set_visual_visible(true, false)
	var args: Dictionary[String, Variant] = {}
	for i in traffic.HUBS:
		control.on_tool_execution_start(1, str(i), "read", args)
	control.on_tool_execution_start(1, "0", "read", args)
	assert(traffic.load_count.count(1) == traffic.HUBS)
	control.on_tool_execution_start(2, "0", "read", args)
	orb.advance(0.5)
	assert(traffic.load_count.count(2) == 1 and traffic.light.count(1.0) == traffic.HUBS)
	control.on_message_update(2, "思考", OpenAiClient.STREAM_KIND_REASONING)
	control.on_tool_execution_end(1, "0", "read", AgentToolResult.ok("done"))
	control.on_tool_execution_end(1, "0", "read", AgentToolResult.ok("duplicate"))
	assert(traffic.load_count.count(1) == traffic.HUBS and orb.phase == OrbPhase.Phase.TOOL_EXEC)
	control.on_session_detached(1)
	orb.advance(0.5)
	assert(traffic.load_count.count(1) == 1 and traffic.load_count.count(0) == traffic.HUBS - 1 and traffic.light.count(1.0) == 1)
	assert(orb.phase == OrbPhase.Phase.TOOL_EXEC)
	control.on_tool_execution_end(2, "0", "read", AgentToolResult.ok("done"))
	assert(orb.phase == OrbPhase.Phase.REASONING and control.active_tools.is_empty())
	control.set_visual_visible(false, false)
	assert(traffic.load_count.count(0) == traffic.HUBS and traffic.light.count(0.0) == traffic.HUBS)
	stage.free()
	pass


func return_trip_and_detach_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	var net := orb.neuron_net
	var traffic := net.traffic
	for failed in [false, true]:
		assert(net.port_instances.visible_instance_count == 3 * net.HUBS)
		assert(net.packet_instances.visible_instance_count == 0)
		control.on_tool_execution_start(2, "1", "read", {} as Dictionary[String, Variant])
		var id: int = control.active_tools[2]["1"]
		var result := AgentToolResult.error("failed") if failed else AgentToolResult.ok("done")
		control.on_tool_execution_end(2, "1", "read", result)
		orb.advance(0.016)
		assert(traffic.extension[id] > 0.0 and traffic.response[id].w == 0.0)
		assert(net.port_instances.visible_instance_count == 5 * net.HUBS)
		assert(net.packet_instances.visible_instance_count == net.HUBS)
		for frame in 18:
			orb.advance(1.0 / 60.0)
		var first := traffic.response[id]
		assert(net.packet_instances.visible_instance_count == 2 * net.HUBS)
		assert(first.x > 0.8 and first.y < 0.0 and first.w == 1.0)
		assert(first.z == (-1.0 if failed else 1.0))
		control.on_message_update(2, "更多文字", OpenAiClient.STREAM_KIND_CONTENT)
		orb.advance(0.13)
		assert(traffic.response[id].x < first.x and traffic.response[id].x > 0.0)
		assert(traffic.last_arrival == -1)
		orb.advance(0.36)
		assert(traffic.last_arrival == id and traffic.flash == first.z)
		assert(orb.last_flash == first.z and orb.wave.w == 0.0)
		orb.advance(1.54)
		assert(traffic.extension[id] == 0.0 and absf(orb.last_flash) < 0.001)
	control.on_tool_execution_start(3, "gone", "write", {} as Dictionary[String, Variant])
	control.on_session_detached(3)
	orb.advance(0.64)
	assert(traffic.last_arrival == -1 and traffic.response.count(Vector4.ZERO) == traffic.HUBS)
	stage.free()
	pass


## The packet landing and the optical impulse must share a rendered frame.
func same_frame_return_flash_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	control.on_tool_execution_start(1, "read", "read", {} as Dictionary[String, Variant])
	control.on_tool_execution_end(1, "read", "read", AgentToolResult.ok("done"))
	control._process(0.30)
	control._process(JarvisTraffic.TRANSIT)
	var lens := control.bloom.composite.get_shader_parameter(&"lens") as Vector4
	assert(orb.last_flash == 1.0 and lens.y == 1.0)
	assert(is_equal_approx(lens.x, orb.radius * OrbVisualScale.projected_shell_radius(1.0)))
	assert(control.char_overlay.display_color == orb.palette.display_color)
	stage.free()
	pass


func spring_rewiring_without_teleport_test() -> void:
	var stage := await make_stage(Vector2i(1280, 900))
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	var net := orb.neuron_net
	orb.set_phase(OrbPhase.Phase.REASONING)
	orb.advance(0.98)
	var changed := false
	for i in 30:
		orb.advance(0.11)
		var index := net.candidate
		var bond := net.read_bud(index)
		if bond.r != bond.g:
			assert(is_equal_approx(bond.b, orb.elapsed))
			assert(bond.a == 0.0 and bond.g != net.data[index].r)
			assert(bond.r == net.data[index].g)
			orb.reset_growth()
			assert(net.read_bud(index) == Color(bond.r, bond.r, 0.0, 0.0))
			changed = true
			break
	assert(changed)
	stage.free()
	pass


func shared_hub_delivers_multiple_results_test() -> void:
	var traffic := JarvisTraffic.new()
	var image := Image.create_empty(OrbGrowth.ANCHORS, 4, false, Image.FORMAT_RGBAF)
	for i in traffic.HUBS * 2:
		traffic.open("read", 0.0)
	assert(traffic.load_count.count(2) == traffic.HUBS)
	traffic.close(3, false)
	traffic.close(3, true)
	var arrivals: Array[float] = []
	for i in 105:
		traffic.advance(1.0 / 60.0, 1.0, image)
		if traffic.last_arrival == 3:
			arrivals.append(traffic.flash)
	assert(arrivals == [1.0, -1.0])
	assert(traffic.load_count[3] == 0 and traffic.load_count.count(2) == traffic.HUBS - 1)
	pass


func simultaneous_return_prioritizes_failure_test() -> void:
	var traffic := JarvisTraffic.new()
	var image := Image.create_empty(OrbGrowth.ANCHORS, 4, false, Image.FORMAT_RGBAF)
	var a := traffic.open("read", 0.7)
	var b := traffic.open("write", 0.7)
	assert(a != b)
	traffic.close(mini(a, b), true)
	traffic.close(maxi(a, b), false)
	for i in 48:
		traffic.advance(1.0 / 60.0, 1.0, image)
		if traffic.last_arrival >= 0:
			break
	assert(traffic.last_arrival == mini(a, b) and traffic.flash == JarvisTraffic.KIND_ERROR)
	assert(traffic.load_count.count(0) == traffic.HUBS and traffic.response.count(Vector4.ZERO) == traffic.HUBS)
	pass


func coupled_motion_and_deep_reasoning_test() -> void:
	var stage := await make_stage()
	var effect := stage.get_child(0) as JarvisControl
	effect.set_visual_visible(true, false)
	var orb := effect.jarvis_orb
	var field := orb.neuron_net.field
	orb.set_phase(OrbPhase.Phase.REASONING)
	var previous := field.sites.duplicate()
	for i in 312:
		if i % 7 == 0:
			orb.receive_chunk("深度推理", true)
		orb.advance(1.0 / 60.0)
		for j in OrbGrowth.ANCHORS:
			assert(field.sites[j].is_finite() and field.sites[j].length() <= 1.222)
			assert(previous[j].distance_to(field.sites[j]) < 0.09)
			previous[j] = field.sites[j]
	assert(orb.depth > 0.98 and orb.rings.fold.visible and orb.waiting < 0.01)
	assert((orb.rings.fold.get_node("Corners") as MultiMeshInstance3D).multimesh.instance_count == 16)
	assert((orb.rings.fold.get_node("Edges") as MultiMeshInstance3D).multimesh.instance_count == 32)
	var target := 4
	field.recovery[target] = 0.0
	field.ignite(target)
	orb.advance(0.08)
	orb.advance(0.016)
	assert(field.charge[target] > 0.5)
	assert(field.charge[OrbGrowth.branch(target, 0)] > 0.7)
	assert(field.sites[target] != field.goals[target])
	orb.advance(5.0)
	assert(orb.waiting > 0.99 and orb.energy < 0.4)
	orb.receive_chunk("继续", true)
	orb.advance(0.6)
	assert(orb.waiting < 0.1 and orb.energy > 0.9)
	stage.free()
	pass


## Waiting opens the eye, then the rails. This motion must never synthesize
## text activity, touch the stream history or launch a tool request.
func resting_motion_and_reengagement_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.on_agent_start(1)
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	orb.advance(5.5)
	var eye_open := false
	var rails_open := false
	for frame in 360:
		orb.advance(1.0 / 60.0)
		if orb.rest_lift(0.0) > 0.97 and orb.rest_lift(1.0) < 0.5:
			eye_open = true
		if orb.rest_lift(1.0) > 0.97 and orb.rest_lift(0.0) < 0.5:
			assert(eye_open and orb.rings.axes[0].x < 0.5)
			rails_open = true
		assert(orb.neuron_net.packet_instances.visible_instance_count == 0)
	assert(eye_open and rails_open)
	assert(orb.rings.sample_index == 0 and orb.stream_char_total == 0)
	control.on_message_update(1, "恢复", OpenAiClient.STREAM_KIND_CONTENT)
	orb.advance(0.7)
	assert(orb.phase == OrbPhase.Phase.GENERATING and orb.waiting < 0.05)
	assert(orb.rest_lift(0.0) < 0.05 and orb.rest_lift(1.0) < 0.05)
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


func tool_gaze_and_pointer_priority_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var orb := control.jarvis_orb
	control.on_tool_execution_start(4, "id", "read", {} as Dictionary[String, Variant])
	var port: int = control.active_tools[4]["id"]
	for frame in 18:
		orb.advance(1.0 / 60.0)
	var site := orb.neuron_net.field.sites[port]
	var bearing := Vector2(site.x, site.y).normalized()
	assert(orb.reactor.aim.dot(bearing) > 0.26)
	# Aim the pointer directly away from the active tool. Its response
	# should still land, without stealing the gaze back from the user.
	orb.point_at(-bearing * 0.71)
	control.on_tool_execution_end(4, "id", "read", AgentToolResult.ok("done"))
	for frame in 31:
		orb.advance(1.0 / 60.0)
	assert(orb.last_flash > 0.7)
	assert(orb.reactor.aim.dot(bearing) < -0.24)
	orb.set_phase(OrbPhase.Phase.SUCCESS)
	orb.advance(1.0)
	assert(orb.reactor.aim.length() < 0.001)
	assert(orb.reactor.aperture.rotation.length() < 0.001)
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
	assert(layers[0].size == Vector2i(320, 320))
	control.set_visual_visible(false, false)
	assert(not control.is_processing_input() and orb.attention == Vector3.ZERO)
	assert(control.sub_viewport.size == Vector2i(2, 2))
	for layer in layers:
		assert(layer.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		assert(layer.size == Vector2i(2, 2))
	control.set_visual_visible(true, false)
	assert(control.sub_viewport.size == Vector2i(431, 431))
	assert(layers[0].size == Vector2i(216, 216))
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


## A partial open can reverse at any point. Geometry must never appear with
## a fallback shader, and staged materials must retain their earlier uniforms.
func staged_layers_survive_reversal_test() -> void:
	var stage := await make_stage(Vector2i(480, 480))
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	var layers := orb.palette.layers
	assert(not layers.is_empty())
	for layer in layers:
		assert(not layer.instance.visible and layer.material.shader == null)
	control.on_agent_start(1)
	control.set_visual_visible(true, true)
	orb.set_deployment(0.21)
	var prepared := 0
	for layer in layers:
		assert(layer.instance.visible == (layer.threshold <= orb.deployment))
		if layer.instance.visible:
			assert(layer.material.shader == layer.program)
			prepared += 1
	assert(prepared > 0 and prepared < layers.size())
	orb.set_deployment(0.01)
	for layer in layers:
		assert(not layer.instance.visible)
		if layer.threshold <= 0.21:
			assert(layer.material.shader == layer.program)
	control.set_visual_visible(true, false)
	for layer in layers:
		assert(layer.instance.visible and layer.material.shader == layer.program)
		assert(layer.material.get_shader_parameter(&"deployment") == 1.0)
		assert(is_equal_approx(layer.material.get_shader_parameter(&"detail"), OrbVisualScale.detail(480.0)))
	control.set_visual_visible(false, false)
	for layer in layers:
		assert(not layer.instance.visible and layer.material.shader == layer.program)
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


## A real queued run arrives with animated=false while the old control is
## still visible. Reverse its in-flight collapse and unwind the existing seal.
func queued_run_unwinds_previous_seal_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	control.set_visual_visible(true, false)
	control.char_overlay.enqueue_sentence("上一轮内容")
	control.on_tool_execution_start(1, "1", "read", {} as Dictionary[String, Variant])
	control.on_tool_execution_end(1, "1", "read", AgentToolResult.error("failure"))
	orb.set_phase(OrbPhase.Phase.SUCCESS)
	orb.advance(0.84)
	control.set_visual_visible(false, true)
	control.orb_tween.custom_step(0.27)
	var progress := orb.deployment
	assert(progress > 0.0 and progress < 1.0)
	control.on_agent_start(2)
	control.set_visual_visible(true, false)
	assert(is_equal_approx(orb.deployment, progress) and control.orb_tween.is_valid())
	assert(control.char_overlay.captions.is_empty() and orb.neuron_net.traffic.flash == 0.0)
	orb.advance(0.016)
	assert(orb.phase == OrbPhase.Phase.AWAKE and orb.seal == OrbPhase.Phase.SUCCESS)
	assert(orb.rings.alignment > 0.95 and orb.radius > 0.4)
	control.orb_tween.custom_step(0.62)
	orb.advance(0.86)
	assert(orb.deployment == 1.0 and orb.seal == OrbPhase.Phase.IDLE)
	assert(control.visible and orb.rings.alignment == 0.0)
	stage.free()
	pass


func completion_brings_orbits_into_alignment_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var orb := control.jarvis_orb
	control.set_visual_visible(true, false)
	for terminal in [OrbPhase.Phase.SUCCESS, OrbPhase.Phase.ERROR, OrbPhase.Phase.STOPPED]:
		orb.set_phase(OrbPhase.Phase.REASONING)
		orb.advance(0.1)
		orb.set_phase(terminal)
		assert(orb.wave.w == 0.0)
		orb.advance(0.8)
		assert(orb.rings.alignment == 1.0)
		var material := orb.reactor.lens.material_override as ShaderMaterial
		var behavior := material.get_shader_parameter(&"behavior") as Vector4
		assert(behavior.z == (1.0 if terminal == OrbPhase.Phase.SUCCESS else (-1.0 if terminal == OrbPhase.Phase.ERROR else 0.0)))
		for axis in orb.rings.axes:
			assert(axis == Vector3.ZERO)
		var tissue := orb.neuron_net
		if terminal == OrbPhase.Phase.SUCCESS:
			for i in OrbGrowth.HUBS:
				var site := tissue.field.sites[i]
				assert(absf(site.z) < 0.001)
				assert(is_equal_approx(site.length(), 0.897 if i % 2 == 0 else 0.643))
		orb.set_phase(OrbPhase.Phase.AWAKE)
		orb.advance(0.9)
		assert(orb.rings.alignment == 0.0 and orb.rings.axes[0].x > 0.7)
	stage.free()
	pass


func excerpt_lanes_fit_and_reset_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var overlay := control.char_overlay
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


func fixed_layout_and_theme_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	var overlay := control.char_overlay
	overlay.enqueue_sentence("Changing the viewport while a message is visible.")
	var original_rect := control.viewport_container.get_rect()
	var original_theme := ThemeColor.current_theme
	var light := ThemeColor.is_light_theme()
	var background := Colors.app_background
	var palette := control.jarvis_orb.palette
	var detail := palette.detail
	stage.size = Vector2i(250, 480)
	await stage.get_tree().process_frame
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK if light else ThemeColor.ThemeEnum.LIGHT
	ThemeColor.refresh_derived_colors()
	control.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	control._process(0.6)
	overlay._process(0.6)
	overlay.enqueue_sentence("Another excerpt")
	control.set_visual_visible(true, false)
	var original_tint := palette.tint
	var display_color := palette.display_color
	var retained_theme := palette.light_theme
	var glow_theme: bool = control.bloom.composite.get_shader_parameter(&"light_theme")
	var fixed_rect := control.viewport_container.get_rect() == original_rect
	var fixed_detail := control.sub_viewport.size == Vector2i(640, 640) and palette.detail == detail
	var fixed_captions := overlay.size == Vector2(960, 640) and overlay.captions.size() == 2
	for caption in overlay.captions:
		fixed_captions = fixed_captions and caption.label.get_theme_color("font_outline_color") == background
	control.set_visual_visible(false, false)
	control.set_visual_visible(true, false)
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	assert(retained_theme == light and glow_theme == light)
	assert(display_color.is_equal_approx(VisualColor.appearance_color(original_tint)))
	assert(fixed_rect and fixed_detail and fixed_captions)
	assert(palette.light_theme != light and control.bloom.composite.get_shader_parameter(&"light_theme") != light)
	assert(control.sub_viewport.size == Vector2i(250, 250))
	stage.free()
	pass


func portrait_and_small_window_test() -> void:
	var stage := await make_stage()
	var control := stage.get_child(0) as JarvisControl
	var overlay := control.char_overlay
	assert(control.camera.keep_aspect == Camera3D.KEEP_HEIGHT)
	var tree := stage.get_tree()
	for viewport_size: Vector2i in [Vector2i(420, 740), Vector2i(250, 480), Vector2i(1536, 1024), Vector2i(640, 480)]:
		stage.size = viewport_size
		await tree.process_frame
		control.set_visual_visible(true, false)
		overlay.enqueue_sentence("A new run")
		overlay._process(0.1)
		var side := mini(viewport_size.x, viewport_size.y)
		assert(control.sub_viewport.size == Vector2i.ONE * side)
		assert(control.viewport_container.get_global_rect().get_center().distance_to(control.size * 0.5) < 1.0)
		assert(overlay.size == Vector2(viewport_size))
		assert(overlay.captions.is_empty() == (side < overlay.MIN_SHORT_SIDE))
		if not overlay.captions.is_empty():
			var label := overlay.captions[0].label
			var pixels := clampi(roundi(side * 0.018), Typography.label_medium, Typography.headline_small)
			assert(label.get_theme_font_size("font_size") == pixels)
			assert(Rect2(Vector2.ZERO, overlay.size).encloses(label.get_rect()))
		control.set_visual_visible(false, false)
	stage.free()
	pass


func detail_and_reset_test() -> void:
	var stage := await make_stage()
	var effect := stage.get_child(0) as JarvisControl
	effect.set_visual_visible(true, false)
	var orb := effect.jarvis_orb
	var net := orb.neuron_net
	orb.receive_chunk("星".repeat(8800))
	orb.advance(4.0)
	var detailed := net.node_instances.mesh
	var previous := -1
	for side: int in [128, 215, 256, 320, 420, 510, 640, 880, 1024, 2160]:
		orb.set_detail(side)
		var count := net.node_instances.visible_instance_count
		assert(count >= previous and count <= OrbGrowth.NEURON_MAX)
		previous = count
		var compact := side < OrbVisualScale.COMPACT_SIDE
		assert((net.node_instances.mesh != detailed) == compact)
		if side < 420:
			assert(net.link_instances.visible_instance_count == 0)
		if count < OrbGrowth.ANCHORS:
			assert(net.branch_instances.visible_instance_count + OrbGrowth.HUBS == count)
		else:
			assert(net.link_instances.visible_instance_count == (count - OrbGrowth.ANCHORS) * net.CHILD_LINKS)
	assert(previous == OrbGrowth.NEURON_MAX)
	control_reset(effect)
	stage.free()
	pass


func control_reset(effect: JarvisControl) -> void:
	effect.set_visual_visible(false, false)
	var orb := effect.jarvis_orb
	assert(orb.neuron_net.node_instances.visible_instance_count == OrbGrowth.NEURON_MIN)
	assert(orb.neuron_net.traffic.load_count.count(0) == OrbGrowth.HUBS and orb.neuron_net.traffic.credit == 0.0)
	assert(orb.rings.pending_chars == 0 and orb.depth == 0.0 and orb.waiting == 0.0)
	assert(orb.phase == OrbPhase.Phase.IDLE and orb.stream_char_total == 0)
	pass


## Compare two draws of exactly the same moving eye. The frontal tracks,
## fins and lights must leave the central disk clear even in a tight spiral.
func unobstructed_lens_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := await make_stage(Vector2i(480, 480))
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	control.process_mode = Node.PROCESS_MODE_DISABLED
	var orb := control.jarvis_orb
	var view := control.sub_viewport
	orb.set_phase(OrbPhase.Phase.AWAKE)
	orb.receive_chunk("光".repeat(9000))
	for i in 26:
		if i == 8:
			orb.set_phase(OrbPhase.Phase.REASONING)
		if i == 24:
			orb.set_phase(OrbPhase.Phase.GENERATING)
		orb.point_at(Vector2.from_angle(i * 0.241) * 0.86)
		for step in 16:
			if step % 8 == 0:
				orb.receive_chunk("流".repeat(60), i < 24)
			orb.advance(1.0 / 60.0)
		if i not in [6, 9, 23, 25]:
			continue
		await RenderingServer.frame_post_draw
		var full := view.get_texture().get_image()
		orb.rings.hide()
		orb.neuron_net.hide()
		await RenderingServer.frame_post_draw
		var lens := view.get_texture().get_image()
		orb.rings.show()
		orb.neuron_net.show()
		var axis := orb.reactor.aperture.transform.basis.z
		var center := Vector2i(control.camera.unproject_position(axis * orb.radius * 0.126))
		var radius := floori(orb.radius * OrbVisualScale.projected_shell_radius(view.size.x) * 0.52)
		assert(radius > 24 and full.get_pixelv(center).a == 1.0)
		assert(full.get_data() != lens.get_data())
		for x in range(-radius, radius + 1, 2):
			for y in range(-radius, radius + 1, 2):
				if x * x + y * y <= radius * radius:
					var pixel := center + Vector2i(x, y)
					assert(full.get_pixelv(pixel) == lens.get_pixelv(pixel))
	stage.free()
	pass


## The UI must remain visible between the solid structures, even after bloom.
func transparent_gaps_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stage := await make_stage(Vector2i(512, 512))
	stage.transparent_bg = true
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	control.process_mode = Node.PROCESS_MODE_DISABLED
	var orb := control.jarvis_orb
	for light in [false, true]:
		orb.palette.set_light_theme(light)
		control.bloom.composite.set_shader_parameter(&"light_theme", light)
		for phase in [OrbPhase.Phase.REASONING, OrbPhase.Phase.TOOL_EXEC]:
			orb.set_phase(phase)
			for i in 90:
				control._process(1.0 / 60.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var frame := stage.get_texture().get_image()
			assert(frame.get_pixel(256, 256).a == 1.0)
			var samples := 0
			var clear := 0
			for i in 128:
				var ray := Vector2.from_angle(TAU * i / 128.0)
				for radius in range(120, 192, 4):
					samples += 1
					if frame.get_pixelv(Vector2i(256, 256) + Vector2i(ray * radius)).a < 0.1:
						clear += 1
			assert(clear > samples * 0.35)
	stage.free()
	pass


## Read both the 3D and final framebuffers with all halos and captions
## excluded. A bar at z=0 must occlude only the far sample, never the near one.
func opaque_near_and_far_spheres_test() -> void:
	var stage := await make_stage()
	stage.transparent_bg = true
	var control := stage.get_child(0) as JarvisControl
	control.set_visual_visible(true, false)
	control.process_mode = Node.PROCESS_MODE_DISABLED
	var orb := control.jarvis_orb
	var net := orb.neuron_net
	orb.advance(0.016)
	assert(control.sub_viewport.transparent_bg)
	assert(net.node_instances.mesh is SphereMesh and net.packet_instances.mesh is SphereMesh)
	assert(orb.rings.motes.mesh is SphereMesh and net.grains.mesh is SphereMesh)
	for path in ["Neurons", "Satellites", "MainNerves", "Forks", "Packets", "Flux", "Mantle", "Fins"]:
		var body := net.get_node(path) as MultiMeshInstance3D
		var material := body.material_override as ShaderMaterial
		assert(not material.shader.code.contains("ALPHA"))
		assert(material.shader.code.contains("depth_draw_opaque"))
	for path in ["Tracks", "Stardust", "Tesseract/Corners", "Tesseract/Edges"]:
		var body := orb.rings.get_node(path) as MultiMeshInstance3D
		var material := body.material_override as ShaderMaterial
		assert(not material.shader.code.contains("ALPHA"))
		assert(material.shader.code.contains("depth_draw_opaque"))
	for node in orb.reactor.find_children("*", "GeometryInstance3D"):
		var material := (node as GeometryInstance3D).material_override as ShaderMaterial
		assert(material.shader.code.contains("depth_draw_opaque"))
		assert(not material.shader.code.contains("ALPHA"))
	if DisplayServer.get_name() != "headless":
		orb.reactor.hide()
		orb.rings.hide()
		for batch: MultiMeshInstance3D in net.get_children():
			batch.visible = batch.name == "Neurons"
		net.node_instances.visible_instance_count = 2
		var sites: Array[Vector3] = [Vector3(-0.68, 0.0, 0.63), Vector3(0.68, 0.0, -0.63)]
		for i in sites.size():
			var p := sites[i]
			net.image.set_pixel(i, 0, Color(p.x, p.y, p.z, 0.0))
		net.atlas.update(net.image)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := control.sub_viewport.get_texture().get_image()
		var final_image := stage.get_texture().get_image()
		var margin := Vector2i(control.viewport_container.get_global_rect().position)
		var gap := image.get_size() / 2
		assert(image.get_pixelv(gap).a == 0.0 and final_image.get_pixelv(gap + margin).a == 0.0)
		assert(image.get_pixel(0, 0).a == 0.0 and final_image.get_pixel(0, 0).a == 0.0)
		var bar := MeshInstance3D.new()
		var strip := QuadMesh.new()
		strip.size = Vector2(2.0, 0.025)
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color.MAGENTA
		bar.mesh = strip
		bar.material_override = paint
		orb.add_child(bar)
		await RenderingServer.frame_post_draw
		var crossed := control.sub_viewport.get_texture().get_image()
		for site in sites:
			var center := Vector2i(control.camera.unproject_position(site).round())
			var changed := 0
			for dx in range(-4, 5):
				for dy in range(-4, 5):
					var pixel := center + Vector2i(dx, dy)
					assert(image.get_pixelv(pixel).a == 1.0 and final_image.get_pixelv(pixel + margin).a == 1.0)
					if image.get_pixelv(pixel) != crossed.get_pixelv(pixel):
						changed += 1
			assert(changed == 0 if site.z > 0 else changed > 0)
	stage.free()
	pass
