extends RefCounted


func tool_zone_scorches_and_success_reforms_test() -> void:
	var effect := EmberSnap.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.zones.size() == 1)
	assert(effect.zones[0].target == EmberSnap.ACTIVE_PROGRESS)
	for _index in range(60):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones[0].progress > 0.5)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	for _index in range(120):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones.is_empty())
	effect.free()
	pass


func ambient_embers_stay_alive_between_tools_test() -> void:
	var effect := EmberSnap.new()
	# VisualControl shows the effect for the whole run and hides it only after the last session.
	effect.visible = true
	effect.on_agent_start(1)
	assert(effect.is_active())
	assert(effect.has_work())
	for _index in range(30):
		effect.step_ember_snap(1.0 / 60.0)
	var settled := effect.ambient_embers
	assert(settled > 0.01)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	for _index in range(30):
		effect.step_ember_snap(1.0 / 60.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	for _index in range(60):
		effect.step_ember_snap(1.0 / 60.0)
	assert(is_equal_approx(effect.ambient_embers, settled))
	effect.on_agent_end(1, "")
	effect.visible = false
	for _index in range(30):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.ambient_embers == 0.0)
	effect.free()
	pass


func zone_tracks_ignition_and_completion_seconds_test() -> void:
	var effect := EmberSnap.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	for _index in range(30):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones[0].ignite_seconds > 0.45)
	assert(effect.zones[0].complete_seconds < 0.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(effect.zones[0].complete_seconds == 0.0)
	for _index in range(30):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones[0].complete_seconds > 0.45)
	effect.free()
	pass


func completed_zone_lingers_for_the_closing_bloom_test() -> void:
	var effect := EmberSnap.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	for _index in range(60):
		effect.step_ember_snap(1.0 / 60.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	for _index in range(50):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones.size() == 1)
	assert(effect.zones[0].progress <= 0.0)
	for _index in range(30):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones.is_empty())
	effect.free()
	pass


func failed_zone_keeps_red_embers_until_turn_end_test() -> void:
	var effect := EmberSnap.new()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.zones[0].failed)
	assert(effect.zones[0].red == 1.0)
	assert(effect.zones[0].target == 1.0)
	effect.on_turn_end(1)
	assert(effect.zones[0].target == 0.0)
	for _index in range(120):
		effect.step_ember_snap(1.0 / 60.0)
	assert(effect.zones.is_empty())
	effect.free()
	pass


func answer_stream_adds_activity_but_reasoning_does_not_test() -> void:
	var effect := EmberSnap.new()
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.activity_energy == 0.0)
	effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.activity_energy > 0.0)
	effect.free()
	pass


func end_snap_uses_error_intensity_test() -> void:
	var effect := EmberSnap.new()
	await effect.on_agent_end(1, "network error")
	assert(effect.end_target == EmberSnap.ERROR_END_PROGRESS)
	assert(effect.end_red == 1.0)
	effect.free()
	pass


func factory_creates_ember_snap_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.EMBER_SNAP)
	assert(effect != null)
	assert(effect.get_script().get_global_name() == "EmberSnap")
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect := EmberSnap.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.snap_material != null)
	assert(effect.snap_material.shader != null)
	effect.set_visual_visible(true, false)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.apply_shader_state()
	assert(effect.snap_material.get_shader_parameter("zone_count") == 1)
	var stages: PackedVector4Array = effect.snap_material.get_shader_parameter("zone_fx2")
	assert(stages.size() == EmberSnap.MAX_ZONES)
	assert(stages[0].y < 0.0)
	assert(stages[0].z == 1.0)
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	effect.apply_shader_state()
	stages = effect.snap_material.get_shader_parameter("zone_fx2")
	assert(stages[0].y == 0.0)
	assert(stages[0].z == 0.0)
	effect.queue_free()
	await scene_tree.process_frame
	pass
