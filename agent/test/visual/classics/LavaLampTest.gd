extends RefCounted


func lava_start_fills_the_lamp_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	assert(effect.blobs.size() == LavaLamp.START_BLOBS)
	assert(effect.heater_power() == LavaLamp.RUN_HEAT)
	effect.free()
	pass


func lava_hot_wax_rises_and_cold_wax_sinks_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.running = true
	var hot := effect.add_blob("", Vector2(300.0, 400.0), LavaLamp.BASE_RADIUS, 0.5)
	hot.temperature = 1.0
	var cold := effect.add_blob("", Vector2(900.0, 300.0), LavaLamp.BASE_RADIUS, 0.5)
	cold.temperature = 0.0
	for _index in range(30):
		effect.step_lamp(1.0 / 60.0)
	assert(hot.position.y < 400.0)
	assert(cold.position.y > 300.0)
	effect.free()
	pass


func lava_stream_turns_up_the_heater_test() -> void:
	var effect := LavaLamp.new()
	effect.on_agent_start(1)
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.heater_power() == LavaLamp.REASONING_HEAT)
	for _index in range(10):
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.heater_power() > LavaLamp.RUN_HEAT)
	effect.free()
	pass


func lava_tool_blob_shoots_up_or_bursts_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	var blob := effect.find_blob("t1")
	assert(blob != null)
	assert(blob.position.is_equal_approx(SimulationEffect.tool_anchor("grep") * effect.size))
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(blob.temperature == 1.0 and blob.glow == 1.0)
	assert(effect.find_blob("t1") == null)
	effect.on_tool_execution_start(1, "t2", "shell", {} as Dictionary[String, Variant])
	var count := effect.blobs.size()
	effect.on_tool_execution_end(1, "t2", "shell", AgentToolResult.error("boom"))
	assert(effect.blobs.size() == count + 2)
	assert(effect.blobs[effect.blobs.size() - 1].error == 1.0)
	effect.free()
	pass


func lava_blob_cap_keeps_running_tool_blobs_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	for index in range(LavaLamp.MAX_BLOBS + 3):
		effect.on_tool_execution_start(1, "t%d" % index, "grep", {} as Dictionary[String, Variant])
	assert(effect.blobs.size() <= LavaLamp.MAX_BLOBS)
	assert(effect.find_blob("t%d" % (LavaLamp.MAX_BLOBS + 2)) != null)
	effect.free()
	pass


func lava_end_cools_and_drains_the_lamp_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	await effect.on_agent_end(1, "")
	assert(effect.heater_power() == 0.0)
	for _index in range(150):
		effect.step_lamp(1.0 / 60.0)
	assert(effect.blobs.is_empty())
	effect.free()
	pass


func lava_cycles_across_the_window_at_different_resolutions_test() -> void:
	for window_size: Vector2 in [Vector2(720, 960), Vector2(2560, 1440)]:
		var effect := LavaLamp.new()
		effect.size = window_size
		effect.rng.seed = 42
		effect.on_agent_start(1)
		var wax := effect.blobs[0]
		var reached_top := false
		var returned := false
		for _frame in range(1800):
			effect.step_lamp(1.0 / 60.0)
			if wax.position.y < window_size.y * 0.3:
				reached_top = true
			if reached_top and wax.position.y > window_size.y * 0.8:
				returned = true
				break
		assert(returned)
		effect.free()
	pass


func lava_resize_preserves_motion_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	var wax := effect.blobs[0]
	var pos := wax.position / effect.size
	var velocity := wax.velocity / effect.size
	var trail := wax.wake / effect.size
	effect.size = Vector2(800, 1080)
	effect.on_resized()
	assert((wax.position / effect.size).is_equal_approx(pos))
	assert((wax.velocity / effect.size).is_equal_approx(velocity))
	assert((wax.wake / effect.size).is_equal_approx(trail))
	effect.free()
	pass


func lava_burst_at_capacity_preserves_other_tools_test() -> void:
	var effect := LavaLamp.new()
	effect.on_agent_start(1)
	var count := LavaLamp.MAX_BLOBS - LavaLamp.START_BLOBS
	for index in range(count):
		effect.on_tool_execution_start(1, str(index), "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_end(1, "0", "grep", AgentToolResult.error("boom"))
	assert(effect.blobs.size() == LavaLamp.MAX_BLOBS)
	assert(effect.blobs[-1].error == 1.0 and effect.blobs[-2].error == 1.0)
	for index in range(1, count):
		assert(effect.find_blob(str(index)) != null)
	effect.free()
	pass


func lava_restores_currents_after_concurrent_tools_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	var initial := effect.blobs.duplicate()
	for index in range(LavaLamp.MAX_BLOBS):
		effect.on_tool_execution_start(1, str(index), "grep", {} as Dictionary[String, Variant])
	assert(effect.displaced.size() == initial.size())
	effect.size = Vector2(640, 360)
	effect.on_resized()
	for index in range(LavaLamp.MAX_BLOBS):
		effect.on_tool_execution_end(1, str(index), "grep", AgentToolResult.ok("done"))
	for _frame in range(300):
		effect.step_lamp(1.0 / 60.0)
	assert(effect.displaced.is_empty() and effect.blobs.size() == initial.size())
	for wax: LavaLamp.Blob in initial:
		assert(effect.blobs.has(wax) and is_equal_approx(wax.size_factor, 1.0))
		assert(wax.position.is_finite() and wax.wake.is_finite())
	effect.free()
	pass


func lava_surface_packs_live_drops_and_hides_after_drain_test() -> void:
	var effect := LavaLamp.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(1)
	for index in range(LavaLamp.MAX_BLOBS - LavaLamp.START_BLOBS):
		effect.on_tool_execution_start(1, str(index), "read", {} as Dictionary[String, Variant])
	var surface := LavaLamp.WaxSurface.new()
	effect.step_lamp(1.0 / 60.0)
	surface.render(effect.blobs, effect.size, effect.lamp_time, effect.presence, LavaLamp.wax_scale(effect.size))
	assert(surface.visible and surface.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(surface.lobe_count > effect.blobs.size() and surface.lobe_count <= LavaLamp.MAX_LOBES)
	for index in range(surface.lobe_count):
		assert(surface.shapes[index].is_finite() and surface.shapes[index].z > 0.0)
		assert(surface.effects[index].is_finite())
	await effect.on_agent_end(1, "")
	for _frame in range(120):
		effect.step_lamp(1.0 / 60.0)
	surface.render(effect.blobs, effect.size, effect.lamp_time, effect.presence, LavaLamp.wax_scale(effect.size))
	assert(not surface.visible)
	surface.free()
	effect.free()
	pass
