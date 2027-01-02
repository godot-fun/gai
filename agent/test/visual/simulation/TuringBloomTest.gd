extends RefCounted


func buds_belong_to_the_session_and_call_test() -> void:
	var effect := TuringBloom.new()
	effect.on_agent_start(11)
	effect.on_tool_execution_start(11, "read", ReadTool.NAME, {})
	effect.on_tool_execution_start(11, "read", ReadTool.NAME, {})
	effect.on_tool_execution_start(12, "read", ReadTool.NAME, {})
	assert(effect.buds.size() == 2)
	assert(effect.buds[0].site != effect.buds[1].site)
	effect.on_tool_execution_end(12, "read", ReadTool.NAME, AgentToolResult.error("missing"))
	assert(effect.buds[0].released < 0.0 and not effect.buds[0].failed)
	assert(effect.buds[1].released == 0.0 and effect.buds[1].failed)
	effect.step_field(TuringBloom.TOOL_RELEASE)
	assert(effect.buds.size() == 1 and effect.buds[0].session == 11)
	effect.on_session_detached(11)
	effect.step_field(TuringBloom.TOOL_RELEASE)
	assert(effect.buds.is_empty() and effect.target_dissolve == 0.0)
	effect.free()
	pass


func busy_tools_reuse_a_fading_bud_first_test() -> void:
	var effect := TuringBloom.new()
	effect.on_agent_start(1)
	for i in TuringBloom.BUD_SITES.size():
		effect.on_tool_execution_start(1, str(i), GrepTool.NAME, {})
	var site := effect.buds[1].site
	effect.on_tool_execution_end(1, "1", GrepTool.NAME, AgentToolResult.ok(""))
	effect.step_field(0.1)
	effect.on_tool_execution_start(1, "new", ReadTool.NAME, {})
	assert(effect.buds.size() == TuringBloom.BUD_SITES.size())
	assert(effect.buds[0].key == "0")
	assert(effect.buds.back().site == site and effect.buds.back().released < 0.0)
	for i in 100:
		effect.on_tool_execution_start(1, "extra%d" % i, ReadTool.NAME, {})
	assert(effect.buds.size() == TuringBloom.BUD_SITES.size())
	assert(effect.impulse_shapes.size() == SimulationEffect.MAX_IMPULSES)
	effect.free()
	pass


func interrupted_bloom_starts_clean_test() -> void:
	var effect := TuringBloom.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", ReadTool.NAME, {})
	for i in 100:
		effect.on_message_update(1, "a burst of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.seed_budget <= TuringBloom.SEED_COST * 3.0)
	effect.step_field(0.2)
	await effect.on_agent_end(1, "Stop..")
	effect.step_field(0.3)
	assert(effect.dissolve > 0.0 and effect.failure_tint == 0.0)
	assert(effect.seed_budget == 0.0 and effect.activity_floor == 0.0)
	effect.on_agent_start(2)
	assert(effect.buds.is_empty() and effect.impulse_shapes.is_empty())
	assert(effect.target_dissolve == 0.0 and effect.dissolve == 0.0)
	assert(effect.vitality == 0.0 and effect.pattern_mix == 0.0)
	assert(effect.current_growth() == TuringBloom.IDLE_GROWTH)
	await effect.on_agent_end(2, "failed")
	assert(effect.failure_tint == 1.0)
	effect.free()
	pass


func only_moving_the_pointer_stirs_pollen_test() -> void:
	var effect := TuringBloom.new()
	effect.size = Vector2(1200, 800)
	effect.on_agent_start(1)
	var point := Vector2(0.45, 0.56)
	effect.follow_pointer(point, 1.0 / 60.0)
	assert(effect.breeze_strength == 0.0)
	for i in 24:
		point.x += 0.014
		effect.follow_pointer(point, 1.0 / 60.0)
	assert(effect.breeze_strength > 0.5)
	for i in 120:
		effect.follow_pointer(point, 1.0 / 60.0)
	assert(effect.breeze_strength < 0.01)
	assert(effect.pointer_uv.is_equal_approx(point))
	effect.free()
	pass


func resize_preserves_the_culture_and_hide_releases_the_canvas_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := TuringBloom.new()
	tree.root.add_child.call_deferred(effect)
	await effect.ready
	effect.size = Vector2(800, 1200)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for i in range(SimulationEffect.RESET_FRAMES + 2):
		await tree.process_frame
	var texture := effect.chain.get_texture()
	var elapsed := effect.field_time
	assert(effect.garden.size.y > effect.garden.size.x and elapsed > 0.0)
	assert(effect.garden.gui_disable_input and effect.display_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect.size = Vector2(3840, 2160)
	effect.on_viewport_size_changed()
	assert(effect.garden.size.x > effect.garden.size.y)
	assert(effect.garden.size.x * effect.garden.size.y <= TuringBloom.MAX_CANVAS_PIXELS)
	assert(effect.field_time == elapsed and effect.reset_frames == 0)
	assert(effect.chain.get_texture() == texture and effect.chain.running)
	effect.set_visual_visible(false, false)
	assert(not effect.chain.running and effect.garden.size == Vector2i(2, 2))
	effect.set_visual_visible(true, false)
	await tree.process_frame
	await tree.process_frame
	assert(effect.garden.size.x > 2 and effect.chain.running)
	effect.free()
	pass
